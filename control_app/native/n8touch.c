/*
 * n8touch – virtueller Touchscreen für das ym_258 (ARMv7, Android 8.1).
 *
 * Das Gerät hat keinen Touchscreen. Per `input tap` eingespielte Ereignisse
 * werden von den Apps ignoriert. n8touch legt über /dev/uinput ein echtes
 * Touch-Eingabegerät an, das Android wie einen eingebauten Touchscreen
 * behandelt. Befehle kommen zeilenweise über stdin:
 *   d X Y   Finger auf (X,Y) setzen
 *   m X Y   Finger nach (X,Y) bewegen
 *   u       Finger anheben
 *   q       beenden
 * Freistehend gebaut (ohne libc), nur Linux-Systemaufrufe, statisch.
 * Bauen: siehe build_native.sh
 */
typedef unsigned short u16;
typedef unsigned int u32;
typedef int s32;

static long sys3(long n, long a, long b, long c) {
  register long r7 __asm__("r7") = n;
  register long r0 __asm__("r0") = a;
  register long r1 __asm__("r1") = b;
  register long r2 __asm__("r2") = c;
  __asm__ volatile("svc 0" : "+r"(r0) : "r"(r7), "r"(r1), "r"(r2) : "memory");
  return r0;
}
#define SYS_exit 1
#define SYS_read 3
#define SYS_write 4
#define SYS_open 5
#define SYS_ioctl 54

#define UI_SET_EVBIT 0x40045564
#define UI_SET_KEYBIT 0x40045565
#define UI_SET_ABSBIT 0x40045567
#define UI_SET_PROPBIT 0x4004556e
#define UI_DEV_CREATE 0x5501
#define UI_DEV_DESTROY 0x5502

#define EV_SYN 0
#define EV_KEY 1
#define EV_ABS 3
#define BTN_TOUCH 0x14a
#define ABS_X 0
#define ABS_Y 1
#define ABS_MT_SLOT 0x2f
#define ABS_MT_POSITION_X 0x35
#define ABS_MT_POSITION_Y 0x36
#define ABS_MT_TRACKING_ID 0x39
#define ABS_PRESSURE 0x18
#define INPUT_PROP_DIRECT 1

struct uinput_user_dev {
  char name[80];
  u16 bustype, vendor, product, version;
  u32 ff_effects_max;
  s32 absmax[64], absmin[64], absfuzz[64], absflat[64];
};
struct input_event {
  s32 sec, usec;
  u16 type, code;
  s32 value;
};

static int fd;
static void ev(int type, int code, int value) {
  struct input_event e = {0, 0, (u16)type, (u16)code, value};
  sys3(SYS_write, fd, (long)&e, sizeof e);
}
static void out(const char *s) {
  int n = 0;
  while (s[n]) n++;
  sys3(SYS_write, 1, (long)s, n);
}
static void *memzero(void *p, unsigned n) {
  volatile char *c = p;
  while (n--) *c++ = 0;
  return p;
}
void *memset(void *p, int v, unsigned n) {
  volatile char *c = p;
  while (n--) *c++ = (char)v;
  return p;
}

static int W = 160, H = 128;
static int tracking = 0;

static void touch(int down, int x, int y, int first) {
  ev(EV_ABS, ABS_MT_SLOT, 0);
  if (down) {
    if (first) ev(EV_ABS, ABS_MT_TRACKING_ID, ++tracking & 0xffff);
    ev(EV_ABS, ABS_MT_POSITION_X, x);
    ev(EV_ABS, ABS_MT_POSITION_Y, y);
    ev(EV_ABS, ABS_X, x);
    ev(EV_ABS, ABS_Y, y);
    if (first) ev(EV_ABS, ABS_PRESSURE, 50);
    if (first) ev(EV_KEY, BTN_TOUCH, 1);
  } else {
    ev(EV_ABS, ABS_MT_TRACKING_ID, -1);
    ev(EV_ABS, ABS_PRESSURE, 0);
    ev(EV_KEY, BTN_TOUCH, 0);
  }
  ev(EV_SYN, 0, 0);
}

static int parse_int(const char **p) {
  int v = 0, neg = 0;
  while (**p == ' ') (*p)++;
  if (**p == '-') { neg = 1; (*p)++; }
  while (**p >= '0' && **p <= '9') v = v * 10 + (*(*p)++ - '0');
  return neg ? -v : v;
}

static int main_(int argc, char **argv) {
  if (argc > 2) {
    const char *a = argv[1]; W = parse_int(&a);
    a = argv[2]; H = parse_int(&a);
  }
  fd = sys3(SYS_open, (long)"/dev/uinput", 2 /*O_RDWR*/, 0);
  if (fd < 0) { out("error open /dev/uinput\n"); return 1; }
  sys3(SYS_ioctl, fd, UI_SET_EVBIT, EV_KEY);
  sys3(SYS_ioctl, fd, UI_SET_EVBIT, EV_ABS);
  sys3(SYS_ioctl, fd, UI_SET_EVBIT, EV_SYN);
  sys3(SYS_ioctl, fd, UI_SET_KEYBIT, BTN_TOUCH);
  sys3(SYS_ioctl, fd, UI_SET_ABSBIT, ABS_X);
  sys3(SYS_ioctl, fd, UI_SET_ABSBIT, ABS_Y);
  sys3(SYS_ioctl, fd, UI_SET_ABSBIT, ABS_PRESSURE);
  sys3(SYS_ioctl, fd, UI_SET_ABSBIT, ABS_MT_SLOT);
  sys3(SYS_ioctl, fd, UI_SET_ABSBIT, ABS_MT_POSITION_X);
  sys3(SYS_ioctl, fd, UI_SET_ABSBIT, ABS_MT_POSITION_Y);
  sys3(SYS_ioctl, fd, UI_SET_ABSBIT, ABS_MT_TRACKING_ID);
  sys3(SYS_ioctl, fd, UI_SET_PROPBIT, INPUT_PROP_DIRECT);

  struct uinput_user_dev d;
  memzero(&d, sizeof d);
  const char *nm = "n8touch";
  for (int i = 0; nm[i]; i++) d.name[i] = nm[i];
  d.bustype = 6; /* BUS_VIRTUAL */
  d.vendor = 0x4e38; d.product = 0x0001; d.version = 1;
  d.absmax[ABS_X] = W - 1; d.absmax[ABS_Y] = H - 1;
  d.absmax[ABS_PRESSURE] = 255;
  d.absmax[ABS_MT_SLOT] = 0;
  d.absmax[ABS_MT_POSITION_X] = W - 1; d.absmax[ABS_MT_POSITION_Y] = H - 1;
  d.absmax[ABS_MT_TRACKING_ID] = 65535;
  if (sys3(SYS_write, fd, (long)&d, sizeof d) != sizeof d) { out("error setup\n"); return 1; }
  if (sys3(SYS_ioctl, fd, UI_DEV_CREATE, 0) < 0) { out("error create\n"); return 1; }
  out("ready\n");

  char buf[256], line[64];
  int ll = 0, isdown = 0;
  for (;;) {
    long n = sys3(SYS_read, 0, (long)buf, sizeof buf);
    if (n <= 0) break;
    for (long i = 0; i < n; i++) {
      char c = buf[i];
      if (c != '\n') { if (ll < 63) line[ll++] = c; continue; }
      line[ll] = 0; ll = 0;
      const char *p = line + 1;
      if (line[0] == 'd' || line[0] == 'm') {
        int x = parse_int(&p), y = parse_int(&p);
        touch(1, x, y, line[0] == 'd' || !isdown);
        isdown = 1;
      } else if (line[0] == 'u') {
        if (isdown) touch(0, 0, 0, 0);
        isdown = 0;
      } else if (line[0] == 'q') {
        goto done;
      }
    }
  }
done:
  if (isdown) touch(0, 0, 0, 0);
  sys3(SYS_ioctl, fd, UI_DEV_DESTROY, 0);
  return 0;
}

__attribute__((naked, noreturn)) void _start(void) {
  __asm__ volatile(
      "ldr r0, [sp]\n"      /* argc */
      "add r1, sp, #4\n"    /* argv */
      "bl start_c\n");
}
__attribute__((noreturn, used)) void start_c(int argc, char **argv) {
  int r = main_(argc, argv);
  sys3(SYS_exit, r, 0, 0);
  for (;;) {}
}
