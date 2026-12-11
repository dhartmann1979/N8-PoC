/*
 * n8-chargeled – Status-LED und Tastaturbeleuchtung des ELINK ym_258 (einziger Schreiber, läuft als root)
 *
 *  Rote/grüne LED (Funkstatus vom N8 Client):
 *    Senden            -> rot
 *    Empfang           -> grün
 *    Hinweis (Benachrichtigung) -> gelb (rot+grün) blinkt 400 ms an / 1600 ms aus
 *    sonst             -> aus (auch beim Laden – kein ELINK-Lade-Rot)
 *  Tastaturbeleuchtung:
 *    Tastendruck       -> voll an für "after" ms, danach weich ausfaden (~1,2 s; style=pulse: hart aus).
 *                         Wird das Display dunkler oder geht es aus, startet das Ausfaden sofort.
 *    Netzteil, Akku lädt -> glimmt (style=glow: Helligkeit "glow"; style=pulse: blinkt langsam)
 *    Netzteil, Akku voll -> dauerhaft an
 *    keylight=0        -> immer aus
 *
 * Zustand vom N8 Client (ab 1.73.0) in /data/data/de.dien8schicht.n8_client/files/n8-led, eine Zeile:
 *   radio=tx|rx|idle|offline notify=0|1 key=<ms> test=<|tx|rx|notify|key> until=<ms>
 *   keylight=0|1 style=glow|pulse after=<ms> glow=<0..1> t=<ms>       (ms = Unix-Zeit in Millisekunden)
 * Der Client schreibt bei jeder Änderung und sonst alle 5 s. Fehlt die Datei oder ist t älter als 15 s:
 *   radio=idle notify=0 test= keylight=1 style=glow after=5000 glow=0.18
 *
 * Tastendrücke kommen zusätzlich direkt aus /dev/input/event* (EV_KEY, Wert 1), damit es auch geht, wenn eine
 * andere App vorne ist.
 *
 * Rechte: red/green/button-backlight gehören root (ELINK-Lights-HAL, BatteryService-Rot und Qmmi-Tastenlicht
 * können nicht mehr dazwischenschreiben). Alle LEDs sind gpio-leds (nur an/aus) – Helligkeit ist Software-PWM
 * mit 100 Hz. Solange etwas leuchtet/blinkt oder das Netzteil steckt, hält der Dienst den Wakelock "n8chargeled".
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
typedef long long i64;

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
#define SYS_access 33
#define SYS_nanosleep 162
#define SYS_poll 168
#define SYS_chown32 212
#define SYS_chmod 15
#define SYS_clock_gettime 263

#define O_RDONLY 0
#define O_WRONLY 1
#define O_NONBLOCK 04000
#define POLLIN 1
#define CLOCK_REALTIME 0
#define CLOCK_MONOTONIC 1

struct ts { long sec, nsec; };
struct pollfd { int fd; short events, revents; };
struct input_event { long sec, usec; unsigned short type, code; int value; };
#define EV_KEY 1

static void sleep_us(long us) {
    struct ts t = { us / 1000000, (us % 1000000) * 1000 };
    sc(SYS_nanosleep, (long)&t, 0, 0, 0);
}

static i64 clock_ms(int clk) {
    struct ts t; sc(SYS_clock_gettime, clk, (long)&t, 0, 0);
    return (i64)t.sec * 1000 + t.nsec / 1000000;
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

static int streq(const char *a, const char *b) { while (*a && *a == *b) { a++; b++; } return *a == *b; }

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
#define LCD      "/sys/class/leds/lcd-backlight/brightness"
#define RED_TRG  "/sys/class/leds/red/trigger"
#define GRN_TRG  "/sys/class/leds/green/trigger"
#define BTN_TRG  "/sys/class/leds/button-backlight/trigger"
#define ONLINE   "/sys/class/power_supply/usb/online"
#define STATUS   "/sys/class/power_supply/battery/status"
#define CAPACITY "/sys/class/power_supply/battery/capacity"
#define WL_LOCK  "/sys/power/wake_lock"
#define WL_UNLK  "/sys/power/wake_unlock"
#define OFFFLAG  "/data/local/tmp/n8-chargeled-off"
#define STATEF   "/data/data/de.dien8schicht.n8_client/files/n8-led"

/* Gamma 2,2: wahrgenommene Helligkeit 0..63 -> Einschaltdauer in µs pro 10-ms-Periode */
static const short gam[64] = {
    0,1,5,12,23,38,57,80,107,138,174,215,260,311,366,425,490,560,635,716,801,892,988,1090,1197,1309,
    1427,1550,1680,1814,1955,2101,2253,2411,2575,2744,2920,3101,3288,3482,3681,3887,4098,4316,4540,4770,
    5006,5249,5498,5753,6014,6282,6556,6837,7124,7417,7717,8024,8337,8656,8982,9315,9654,10000 };
#define PERIOD_US 10000
#define FADE_MS 1200

#define AID_SYSTEM 1000
static void own(const char *path, int id) { sc(SYS_chown32, (long)path, id, id, 0); }
static void mode644(const char *path) { sc(SYS_chmod, (long)path, 0644, 0, 0); }

/* Besitzer root, Modus 0644 erzwingen – auch wenn jemand (z. B. „Status-LED freigeben“ im Client oder ein
   Werkzeug) die Dateien inzwischen auf 0666 gestellt oder an system zurückgegeben hat. */
static void lock_leds(void) {
    own(RED, 0); own(GREEN, 0); own(BTN, 0);
    mode644(RED); mode644(GREEN); mode644(BTN);
}

/* ---------- Zustand vom Client ---------- */
struct cfg {
    char radio;        /* 't' tx, 'r' rx, 'i' sonst */
    int notify;
    i64 key;           /* letzter Tastendruck im Client (Unix-ms) */
    char test;         /* 0, 't', 'r', 'n', 'k' */
    i64 until;
    int keylight, pulse, after, glow; /* glow in Promille */
    i64 t;
};

static void defaults(struct cfg *c) {
    c->radio = 'i'; c->notify = 0; c->key = 0; c->test = 0; c->until = 0;
    c->keylight = 1; c->pulse = 0; c->after = 5000; c->glow = 180; c->t = 0;
}

static i64 to_i64(const char *s) {
    i64 v = 0;
    while (*s >= '0' && *s <= '9') v = v * 10 + (*s++ - '0');
    return v;
}

/* "0.18" / "1" / ".5" -> Promille */
static int to_permille(const char *s) {
    int ip = 0, fr = 0, div = 1000;
    while (*s >= '0' && *s <= '9') ip = ip * 10 + (*s++ - '0');
    if (*s == '.' || *s == ',') {
        s++;
        while (*s >= '0' && *s <= '9' && div > 1) { div /= 10; fr += (*s++ - '0') * div; }
    }
    int v = ip * 1000 + fr;
    return v > 1000 ? 1000 : v;
}

static void parse(struct cfg *c, char *b) {
    defaults(c);
    char *p = b;
    while (*p) {
        while (*p == ' ' || *p == '\n' || *p == '\r' || *p == '\t') p++;
        if (!*p) break;
        char *k = p; while (*p && *p != '=' && *p != ' ' && *p != '\n') p++;
        if (*p != '=') { while (*p && *p != ' ' && *p != '\n') p++; continue; }
        *p++ = 0;
        char *v = p; while (*p && *p != ' ' && *p != '\n' && *p != '\r') p++;
        char end = *p; *p = 0;
        if (streq(k, "radio")) c->radio = v[0] == 't' ? 't' : v[0] == 'r' ? 'r' : 'i';
        else if (streq(k, "notify")) c->notify = v[0] == '1';
        else if (streq(k, "key")) c->key = to_i64(v);
        else if (streq(k, "test")) c->test = streq(v, "tx") ? 't' : streq(v, "rx") ? 'r' : streq(v, "notify") ? 'n' : streq(v, "key") ? 'k' : 0;
        else if (streq(k, "until")) c->until = to_i64(v);
        else if (streq(k, "keylight")) c->keylight = v[0] != '0';
        else if (streq(k, "style")) c->pulse = streq(v, "pulse");
        else if (streq(k, "after")) { c->after = to_int(v); if (c->after > 600000) c->after = 600000; }
        else if (streq(k, "glow")) c->glow = to_permille(v);
        else if (streq(k, "t")) c->t = to_i64(v);
        if (end) p++;
    }
}

/* ---------- LEDs ---------- */
static int have_wl = 0;
static void wl(int on) {
    if (on == have_wl) return;
    put(on ? WL_LOCK : WL_UNLK, "n8chargeled");
    have_wl = on;
}

static int cur_btn = -1;          /* zuletzt geschrieben: 0 / 255 / -1 unbekannt */
static void btn(int on) {
    int v = on ? 255 : 0;
    if (v == cur_btn) return;
    put(BTN, on ? "255" : "0");
    cur_btn = v;
}

static int cur_r = -1, cur_g = -1;
static void rg(int r, int g, int force) {
    if (force || r != cur_r) { put(RED, r ? "1" : "0"); cur_r = r; }
    if (force || g != cur_g) { put(GREEN, g ? "1" : "0"); cur_g = g; }
}

static void take_leds(void) {
    put(RED_TRG, "none"); put(GRN_TRG, "none"); put(BTN_TRG, "none");
    /* Besitzer root: der Lights-HAL (uid system) kann die LEDs nicht mehr setzen.
       (chmod 0444 geht nicht – dann darf auch root nicht mehr schreiben.) */
    lock_leds();
    rg(0, 0, 1);
    cur_btn = -1; btn(0);
}

static void restore_all(void) {
    wl(0);
    put(BTN, "0"); put(RED, "0"); put(GREEN, "0");
    own(BTN, AID_SYSTEM); own(RED, AID_SYSTEM); own(GREEN, AID_SYSTEM);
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
       (gemessen: "Full" bei 28 % und 49 %). Deshalb zählt "Full" erst ab 95 %. */
    if (cap >= 100 || (b[0] == 'F' && cap >= 95)) return 2;
    return 1;
}

/* ---------- Tasten aus /dev/input ---------- */
#define MAXIN 12
static struct pollfd pfd[MAXIN];
static int nin = 0;

static void open_inputs(void) {
    char path[] = "/dev/input/eventXX";
    for (int i = 0; i < 16 && nin < MAXIN; i++) {
        if (i < 10) { path[16] = '0' + i; path[17] = 0; }
        else { path[16] = '1'; path[17] = '0' + (i - 10); }
        long fd = sc(SYS_open, (long)path, O_RDONLY | O_NONBLOCK, 0, 0);
        if (fd < 0) continue;
        pfd[nin].fd = (int)fd; pfd[nin].events = POLLIN; pfd[nin].revents = 0; nin++;
    }
}

/* 1, wenn seit dem letzten Aufruf eine Taste gedrückt wurde (EV_KEY, Wert 1) */
static int key_pressed(void) {
    if (!nin) return 0;
    int hit = 0;
    if (sc(SYS_poll, (long)pfd, nin, 0, 0) <= 0) return 0;
    for (int i = 0; i < nin; i++) {
        if (!(pfd[i].revents & POLLIN)) continue;
        struct input_event ev[16];
        for (;;) {
            long r = sc(SYS_read, pfd[i].fd, (long)ev, sizeof ev, 0);
            if (r <= 0) break;
            for (int j = 0; j < (int)(r / (long)sizeof(struct input_event)); j++)
                if (ev[j].type == EV_KEY && ev[j].value == 1) hit = 1;
            if (r < (long)sizeof ev) break;
        }
    }
    return hit;
}

/* ---------- Hauptschleife ---------- */
static int run(void) {
    klog("start");
    take_leds();
    open_inputs();

    struct cfg c; defaults(&c);
    char buf[512], last[512]; last[0] = 0;
    i64 seen_key = -1, seen_test_until = -1;
    int charge = -1;
    /* Tastenlicht nach Tastendruck: Phase 0 = keine, 1 = voll an, 2 = Ausfaden */
    int kphase = 0; i64 kstart = 0, fstart = 0; int lcd_ref = 0;
    i64 last_charge = -100000, last_force = 0;
    unsigned tick = 0;

    for (;;) {
        i64 now = clock_ms(CLOCK_MONOTONIC);

        /* --- alle 50 ms: Zustand, Tasten, Display --- */
        if ((tick % 5) == 0) {
            if (disabled()) { restore_all(); klog("abgeschaltet (n8-chargeled-off)"); return 0; }

            if (get(STATEF, buf, sizeof buf) > 0) {
                int same = 1;
                for (int i = 0; i < (int)sizeof buf; i++) { if (buf[i] != last[i]) { same = 0; break; } if (!buf[i]) break; }
                if (!same) {
                    for (int i = 0; i < (int)sizeof buf; i++) { last[i] = buf[i]; if (!buf[i]) break; }
                    parse(&c, buf);
                }
            } else if (last[0]) { last[0] = 0; defaults(&c); }

            i64 wall = clock_ms(CLOCK_REALTIME);
            struct cfg e = c;
            if (!last[0] || c.t == 0 || wall - c.t > 15000 || c.t - wall > 15000) {
                /* veraltet: Standard, aber Darstellung (keylight/style/after/glow) behalten */
                e.radio = 'i'; e.notify = 0; e.test = 0;
            }
            int testing = e.test && wall < e.until;

            if (now - last_charge >= 1000) {
                int st = charge_state();
                if (st != charge) klog(st == 0 ? "kein Netzteil" : st == 1 ? "laedt" : "voll");
                charge = st; last_charge = now;
            }

            /* Tastendruck: Hardware oder Client (key) oder Test „key“ */
            int press = key_pressed();
            if (e.key != seen_key) { if (seen_key >= 0 && e.key > seen_key) press = 1; seen_key = e.key; }
            if (testing && e.test == 'k' && e.until != seen_test_until) { press = 1; seen_test_until = e.until; }
            if (press) {
                kphase = 1; kstart = now; lcd_ref = -1;
            }
            if (kphase == 1) {
                char lb[16]; get(LCD, lb, sizeof lb);
                int lcd = to_int(lb);
                /* Bezugshelligkeit erst 0,5 s nach dem Tastendruck nehmen: beim Aufwachen springt die Helligkeit kurz
                   (PowerManager hebt die Abdunklung auf, der Client setzt danach seine eigene Helligkeit). */
                if (now - kstart < 500) lcd_ref = -1;
                else if (lcd_ref < 0) lcd_ref = lcd;
                int dim = lcd_ref >= 0 && (lcd == 0 || lcd < lcd_ref);
                if (dim || now - kstart >= e.after) { kphase = 2; fstart = now; }
            }
            if (kphase == 2 && (e.pulse || now - fstart >= FADE_MS)) kphase = 0;

            /* Rot/Grün */
            int r = 0, g = 0;
            int blink = ((unsigned)now % 2000) < 400;
            char mode = testing && e.test != 'k' ? e.test : (e.radio == 't' ? 't' : e.radio == 'r' ? 'r' : (e.notify ? 'n' : 0));
            if (mode == 't') r = 1;
            else if (mode == 'r') g = 1;
            else if (mode == 'n') { r = blink; g = blink; }
            int force = now - last_force >= 1000;   /* alle 1 s durchsetzen (Offmode-Lader schreibt als root) */
            if (force) {
                last_force = now;
                lock_leds();
                put(RED_TRG, "none"); put(GRN_TRG, "none"); put(BTN_TRG, "none");
                cur_btn = -1;   /* Tastenlicht in der nächsten Periode neu schreiben */
            }
            rg(r, g, force);

            /* Wakelock: Netzteil, Funk/Hinweis aktiv oder Tastenlicht läuft */
            wl(charge > 0 || mode || kphase);

            c.keylight = e.keylight; c.pulse = e.pulse; c.after = e.after; c.glow = e.glow;
        }

        /* --- Tastenlicht: Einschaltdauer dieser 10-ms-Periode --- */
        int duty;   /* µs */
        if (!c.keylight) duty = 0;
        else if (kphase == 1) duty = PERIOD_US;
        else if (kphase == 2) {
            int el = (int)(now - fstart);
            int lvl = 63 - el * 63 / FADE_MS; if (lvl < 0) lvl = 0;
            duty = gam[lvl];
            /* nicht unter die Lade-Anzeige ausfaden */
            if (charge == 2) duty = PERIOD_US;
        }
        else if (charge == 2) duty = PERIOD_US;
        else if (charge == 1) {
            if (c.pulse) duty = ((unsigned)now % 3000) < 600 ? PERIOD_US : 0;
            else duty = gam[c.glow * 63 / 1000];
        }
        else duty = 0;
        if (kphase == 2 && charge == 1 && !c.pulse) {
            int floor = gam[c.glow * 63 / 1000];
            if (duty < floor) duty = floor;
        }

        if (duty <= 150) { btn(0); sleep_us(PERIOD_US); }
        else if (duty >= PERIOD_US - 150) { btn(1); sleep_us(PERIOD_US); }
        else { btn(1); sleep_us(duty); btn(0); sleep_us(PERIOD_US - duty); }
        tick++;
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
