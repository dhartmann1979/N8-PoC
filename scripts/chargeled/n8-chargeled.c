/*
 * n8-chargeled – Ladeanzeige über die Tastaturbeleuchtung (ELINK ym_258)
 *
 *  Netzteil dran, Akku lädt   -> Tastaturbeleuchtung "atmet" (weiches Pulsieren)
 *  Netzteil dran, Akku voll   -> Tastaturbeleuchtung dauerhaft an
 *  kein Netzteil              -> nichts; Android steuert die Tasten wieder selbst
 *  Rote/grüne LED             -> bleiben immer aus (Kernel-Trigger "none", Schreibrecht
 *                                für den Lights-HAL entzogen:
 *                                Besitzer root statt system)
 *
 * Alle LEDs des Geräts sind gpio-leds (nur an/aus). Das Atmen ist daher Software-PWM
 * mit 100 Hz. Solange das Netzteil steckt, hält der Dienst einen Wakelock
 * ("n8chargeled"), sonst friert das Muster ein, wenn das Gerät schläft.
 *
 * Ohne libc gebaut (statisch, freistehend, ARM-EABI-Syscalls), damit es ohne NDK
 * auf dem Linux-Rechner mit clang/lld kompiliert:
 *   clang --target=armv7a-linux-eabi -march=armv7-a -marm -Os -static -nostdlib \
 *         -ffreestanding -fno-stack-protector -fuse-ld=lld -Wl,-e,_start \
 *         -o n8-chargeled n8-chargeled.c
 *
 * Aufrufe:  n8-chargeled          Dienst (Endlosschleife)
 *           n8-chargeled restore  Rechte zurückgeben, Tastenlicht aus, Ende
 * Abschalten ohne Neubau: Datei /data/local/tmp/n8-chargeled-off anlegen
 * (Dienst gibt dann alles zurück und beendet sich; beim nächsten Start erneut geprüft).
 */

typedef unsigned long ulong;

/* ---------- Syscalls (ARM EABI) ---------- */
static long sc(long n, long a, long b, long c, long d) {
    register long r0 __asm__("r0") = a;
    register long r1 __asm__("r1") = b;
    register long r2 __asm__("r2") = c;
    register long r3 __asm__("r3") = d;
    register long r7 __asm__("r7") = n;
    __asm__ volatile("svc #0" : "+r"(r0) : "r"(r1), "r"(r2), "r"(r3), "r"(r7) : "memory");
    return r0;
}
#define SYS_exit 1
#define SYS_read 3
#define SYS_write 4
#define SYS_open 5
#define SYS_close 6
#define SYS_chown32 212
#define SYS_access 33
#define SYS_nanosleep 162

#define O_RDONLY 0
#define O_WRONLY 1

struct ts { long sec, nsec; };

static void sleep_us(long us) {
    struct ts t = { us / 1000000, (us % 1000000) * 1000 };
    sc(SYS_nanosleep, (long)&t, 0, 0, 0);
}

static int slen(const char *s) { int n = 0; while (s[n]) n++; return n; }

static int put(const char *path, const char *val) {
    long fd = sc(SYS_open, (long)path, O_WRONLY, 0, 0);
    if (fd < 0) return -1;
    long r = sc(SYS_write, fd, (long)val, slen(val), 0);
    sc(SYS_close, fd, 0, 0, 0);
    return r < 0 ? -1 : 0;
}

static int get(const char *path, char *buf, int max) {
    long fd = sc(SYS_open, (long)path, O_RDONLY, 0, 0);
    if (fd < 0) { buf[0] = 0; return -1; }
    long r = sc(SYS_read, fd, (long)buf, max - 1, 0);
    sc(SYS_close, fd, 0, 0, 0);
    if (r < 0) r = 0;
    buf[r] = 0;
    return (int)r;
}

static int to_int(const char *s) {
    int v = 0;
    while (*s >= '0' && *s <= '9') v = v * 10 + (*s++ - '0');
    return v;
}

static void klog(const char *msg) {
    char b[128]; int n = 0;
    const char *p = "n8-chargeled: ";
    while (*p && n < 100) b[n++] = *p++;
    while (*msg && n < 126) b[n++] = *msg++;
    b[n++] = '\n'; b[n] = 0;
    put("/dev/kmsg", b);
}

/* ---------- Pfade ---------- */
#define BTN      "/sys/class/leds/button-backlight/brightness"
#define RED      "/sys/class/leds/red/brightness"
#define GREEN    "/sys/class/leds/green/brightness"
#define RED_TRG  "/sys/class/leds/red/trigger"
#define GRN_TRG  "/sys/class/leds/green/trigger"
#define BTN_TRG  "/sys/class/leds/button-backlight/trigger"
#define ONLINE   "/sys/class/power_supply/usb/online"
#define STATUS   "/sys/class/power_supply/battery/status"
#define CAPACITY "/sys/class/power_supply/battery/capacity"
#define WL_LOCK  "/sys/power/wake_lock"
#define WL_UNLK  "/sys/power/wake_unlock"
#define OFFFLAG  "/data/local/tmp/n8-chargeled-off"

/* Atemkurve: (1-cos)/2 hoch 2.2 (Gamma), Einschaltdauer in µs pro 10-ms-Periode */
static const short breath[64] = {
    0,0,0,2,8,20,43,83,146,238,366,535,753,1024,1350,1734,2176,2673,3221,3813,4439,
    5090,5753,6414,7058,7672,8239,8747,9182,9532,9790,9947,10000,9947,9790,9532,9182,
    8747,8239,7672,7058,6414,5753,5090,4439,3813,3221,2673,2176,1734,1350,1024,753,535,
    366,238,146,83,43,20,8,2,0,0 };
#define PERIOD_US 10000
#define PERIODS_PER_STEP 5   /* 64 * 5 * 10 ms = 3,2 s pro Atemzug */

#define AID_SYSTEM 1000
static void own(const char *path, int id) { sc(SYS_chown32, (long)path, id, id, 0); }

static void rg_off(void) {
    put(RED_TRG, "none"); put(GRN_TRG, "none");
    put(RED, "0"); put(GREEN, "0");
}

static void take_leds(void) {
    rg_off();
    /* Besitzer root: der Lights-HAL (uid system) kann Rot/Grün nicht mehr setzen.
       (chmod 0444 geht nicht – dann darf auch root nicht mehr schreiben.) */
    own(RED, 0); own(GREEN, 0);
}

static int have_btn = 0, have_wl = 0;
static void grab_button(void) {
    if (have_btn) return;
    put(BTN_TRG, "none");
    own(BTN, 0);   /* PowerManager (uid system) soll das Muster nicht stören */
    have_btn = 1;
}
static void release_button(void) {
    if (!have_btn) return;
    put(BTN, "0");
    own(BTN, AID_SYSTEM);
    have_btn = 0;
}
static void wl(int on) {
    if (on == have_wl) return;
    put(on ? WL_LOCK : WL_UNLK, "n8chargeled");
    have_wl = on;
}

static void restore_all(void) {
    wl(0);
    have_btn = 1; release_button();
    own(RED, AID_SYSTEM); own(GREEN, AID_SYSTEM);
}

static int disabled(void) { return sc(SYS_access, (long)OFFFLAG, 0, 0, 0) == 0; }

/* 0 = kein Netzteil, 1 = lädt, 2 = voll */
static int charge_state(void) {
    char b[32];
    get(ONLINE, b, sizeof b);
    if (b[0] != '1') return 0;
    get(CAPACITY, b, sizeof b);
    int cap = to_int(b);
    get(STATUS, b, sizeof b);
    /* Der Linearlader meldet "Full" manchmal schon bei niedrigem Ladestand
       (gemessen: "Full" bei 28 %). Deshalb zählt "Full" erst ab 95 %. */
    if (cap >= 100 || (b[0] == 'F' && cap >= 95)) return 2;
    return 1;
}

static int run(void) {
    klog("start");
    take_leds();
    int last = -1, step = 0;
    for (;;) {
        if (disabled()) { restore_all(); klog("abgeschaltet (n8-chargeled-off)"); return 0; }
        int st = charge_state();
        if (st != last) {
            klog(st == 0 ? "kein Netzteil" : st == 1 ? "laedt: Tasten atmen" : "voll: Tasten an");
            last = st; step = 0;
        }
        rg_off();
        if (st == 0) {
            release_button();
            wl(0);
            sleep_us(1000000);
            continue;
        }
        wl(1);
        grab_button();
        if (st == 2) {
            put(BTN, "255");
            sleep_us(1000000);
            continue;
        }
        /* ein Atemzug (3,2 s) Software-PWM, danach Zustand neu prüfen */
        for (step = 0; step < 64; step++) {
            int on = breath[step];
            put(RED, "0"); put(GREEN, "0");   /* Offmode-Lader setzt Rot/Grün als root */
            for (int p = 0; p < PERIODS_PER_STEP; p++) {
                if (on <= 150) { put(BTN, "0"); sleep_us(PERIOD_US); }
                else if (on >= PERIOD_US - 150) { put(BTN, "255"); sleep_us(PERIOD_US); }
                else {
                    put(BTN, "255"); sleep_us(on);
                    put(BTN, "0");   sleep_us(PERIOD_US - on);
                }
            }
        }
    }
}

int cmain(int argc, char **argv) {
    if (argc > 1 && argv[1][0] == 'r') { restore_all(); klog("restore"); return 0; }
    return run();
}

__attribute__((naked, noreturn)) void _start(void) {
    __asm__ volatile(
        "ldr r0, [sp]\n"
        "add r1, sp, #4\n"
        "bl cmain\n"
        "mov r7, #1\n"
        "svc #0\n");
}

/* clang darf bei -Os memset/memcpy erzeugen */
void *memset(void *d, int c, ulong n) { char *p = d; while (n--) *p++ = (char)c; return d; }
void *memcpy(void *d, const void *s, ulong n) { char *p = d; const char *q = s; while (n--) *p++ = *q++; return d; }
