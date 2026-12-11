#!/usr/bin/env python3
"""N8-Mini-Android für das ELINK YM-258 aus dem EDL-Werks-Backup bauen.

Arbeitet ohne root und ohne Gerät: Das system-Abbild aus dem Backup wird kopiert und mit `debugfs` (e2fsprogs ≥ 1.43)
direkt im ext4 verändert – Dateien, Rechte und SELinux-Kontexte wie auf dem Gerät. Ergebnis in --out:

  system.img     verändertes system (gleiche Größe wie die Partition, roh – für `edl.py w system`)
  boot.img       gerootetes boot (Magisk + su für die ADB-Shell), Kopie von --boot
  manifest.txt   was eingebaut/entfernt wurde, Prüfsummen

Was ins Abbild kommt – derselbe Stand, den scripts/system-setup/install-on-device.sh am laufenden Gerät einrichtet:
  - N8 Client als privilegierte System-App /system/priv-app/N8Client (APK + alle armeabi-v7a-Libs in lib/arm,
    Marker .n8-poc); privapp-permissions-n8-client.xml gibt INSTALL_PACKAGES → Selbst-Update ohne Rückfrage (Client ≥ 1.51.0)
  - Selbst-Update zusätzlich über die Whitelist /system/etc/ota_package_list.conf (ELINK-Installsperre)
  - Rechte: default-permissions/n8-client.xml + Einrichtung bei jedem Start (n8-setup.rc / n8-setup.sh)
  - WLAN-Schutz gegen die Bootschleife (n8-wifiguard.rc / n8-wifiguard.sh), RescueParty aus
  - Status-LED + Tastenlicht (n8-chargeled): TX rot, RX grün, Hinweis gelb; Tasten glimmen beim Laden, an bei voll
  - Startbildschirm: ro.n8.firmware=1 (Client ≥ 1.50.0 schaltet seinen Home-Alias selbst ein), n8-setup.sh setzt ihn
    als Standard; Android-Sperre aus (gesperrt wird über den Schoner des Clients)
  - Touchscreen-Merkmal /system/etc/permissions/n8-touchscreen.xml (Fernsteuerung per Steuer-App)
  - N8-Bootanimation
  - entfernte Hersteller-Apps laut remove-apps.txt

Aufruf (auf Venus):
  python3 -I firmware/build.py --list                 # Apps im Backup anzeigen
  python3 -I firmware/build.py                        # neueste Client-Version von GitHub laden und bauen
  python3 -I firmware/build.py --apk N8-Client-1.50.0-android.apk
"""
import argparse
import hashlib
import json
import os
import shutil
import subprocess
import sys
import tempfile
import time
import urllib.request
import zipfile
from pathlib import Path

PKG = 'de.dien8schicht.n8_client'
CTX = 'u:object_r:system_file:s0'
HERE = Path(__file__).resolve().parent
REPO = HERE.parent
HOME = Path.home()


def die(msg):
    print(f'FEHLER: {msg}', file=sys.stderr)
    sys.exit(1)


class Img:
    """ext4-Abbild über debugfs bearbeiten. `root` = Präfix, unter dem /system im Abbild liegt ('' oder '/system')."""

    def __init__(self, path: Path, tmp: Path):
        self.path = path
        self.tmp = tmp
        self.cmds: list[str] = []
        self._made: set[str] = set()
        self.root = '/system' if self.exists('/system/build.prop') else ''
        if not self.exists(self.p('/build.prop')):
            die(f'{path}: keine build.prop gefunden – ist das wirklich das system-Abbild?')

    def p(self, sys_path: str) -> str:
        """/system/... → Pfad im Abbild."""
        rel = sys_path[len('/system'):] if sys_path.startswith('/system') else sys_path
        return (self.root + rel) or '/'

    def run(self, *req: str, write=False) -> str:
        args = ['debugfs'] + (['-w'] if write else [])
        for r in req:
            args += ['-R', r]
        out = subprocess.run(args + [str(self.path)], capture_output=True, text=True)
        return out.stdout + out.stderr

    def exists(self, path: str) -> bool:
        return 'Inode:' in self.run(f'stat "{path}"')

    def ls(self, path: str) -> list[tuple[str, bool]]:
        """Einträge (Name, ist Ordner) ohne . und .."""
        res = []
        for line in self.run(f'ls -p "{path}"').splitlines():
            parts = line.strip().split('/')
            if len(parts) < 7 or parts[5] in ('.', '..', ''):
                continue
            res.append((parts[5], int(parts[2], 8) & 0o170000 == 0o040000))
        return res

    def cat(self, path: str) -> str:
        out = self.tmp / 'cat.out'
        self.run(f'dump "{path}" "{out}"')
        return out.read_text(errors='replace') if out.exists() else ''

    # ---------------------------------------------------------------- Schreibbefehle sammeln, dann in einem Lauf
    def _ctx(self, ctx: str) -> str:
        f = self.tmp / f'ctx-{hashlib.md5(ctx.encode()).hexdigest()}'
        f.write_bytes(ctx.encode() + b'\0')
        return str(f)

    def _meta(self, path: str, mode: int, ctx: str):
        self.cmds += [
            f'sif "{path}" mode 0{mode:o}',
            f'sif "{path}" uid 0',
            f'sif "{path}" gid 0',
            f'ea_set -f "{self._ctx(ctx)}" "{path}" security.selinux',
        ]

    def mkdirs(self, sys_path: str, ctx=CTX):
        parts = self.p(sys_path).strip('/').split('/')
        cur = ''
        for part in parts:
            cur += '/' + part
            if cur not in self._made and not self.exists(cur):
                self.cmds.append(f'mkdir "{cur}"')
                self._meta(cur, 0o40755, ctx)
                self._made.add(cur)

    def put(self, local: Path, sys_path: str, mode=0o644, ctx=CTX):
        dst = self.p(sys_path)
        if self.exists(dst):
            self.cmds.append(f'rm "{dst}"')
        d, name = dst.rsplit('/', 1)
        self.cmds += [f'cd "{d or "/"}"', f'write "{local}" "{name}"', 'cd /']
        self._meta(dst, 0o100000 | mode, ctx)

    def rm_tree(self, sys_path: str):
        path = self.p(sys_path)

        def walk(p):
            for name, is_dir in self.ls(p):
                if is_dir:
                    walk(f'{p}/{name}')
                else:
                    self.cmds.append(f'rm "{p}/{name}"')
            self.cmds.append(f'rmdir "{p}"')

        walk(path)

    def commit(self):
        if not self.cmds:
            return
        f = self.tmp / 'debugfs.cmds'
        f.write_text('\n'.join(self.cmds) + '\n')
        out = subprocess.run(['debugfs', '-w', '-f', str(f), str(self.path)], capture_output=True, text=True)
        bad = [l for l in (out.stdout + out.stderr).splitlines()
               if any(w in l for w in ('No such', 'not found', 'Could not', 'error', 'Error', 'No free space', 'not empty', 'already exists'))]
        self.cmds = []
        if bad:
            die('debugfs meldet:\n  ' + '\n  '.join(bad[:20]))


def sha(p: Path) -> str:
    h = hashlib.sha256()
    with open(p, 'rb') as f:
        for b in iter(lambda: f.read(1 << 20), b''):
            h.update(b)
    return h.hexdigest()


def latest_apk(dest: Path) -> Path:
    req = urllib.request.Request('https://api.github.com/repos/dhartmann1979/N8-Client/releases/latest',
                                 headers={'Accept': 'application/vnd.github+json', 'User-Agent': 'n8-firmware-build'})
    rel = json.load(urllib.request.urlopen(req, timeout=30))
    asset = next((a for a in rel['assets'] if a['name'].endswith('-android.apk')), None)
    if not asset:
        die(f'Release {rel.get("tag_name")}: keine Android-APK gefunden')
    out = dest / asset['name']
    print(f'Lade {asset["name"]} ({asset["size"] // 1048576} MB) …')
    with urllib.request.urlopen(asset['browser_download_url'], timeout=300) as r, open(out, 'wb') as f:
        shutil.copyfileobj(r, f)
    return out


def apk_version(apk: Path) -> str:
    n = apk.name
    for part in n.split('-'):
        if part[:1].isdigit() and part.count('.') == 2:
            return part
    return '?'


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument('--backup', type=Path, default=HOME / 'ym258-poc/backup', help='EDL-Werks-Backup (system.bin)')
    ap.add_argument('--boot', type=Path, default=HOME / 'ym258-poc/build/boot-magisk-su.img', help='gerootetes boot.img')
    ap.add_argument('--apk', type=Path, help='N8-Client-APK (Standard: neueste Version von GitHub)')
    ap.add_argument('--out', type=Path, default=HOME / 'ym258-poc/firmware', help='Ausgabeordner')
    ap.add_argument('--remove', type=Path, default=HERE / 'remove-apps.txt', help='Liste der zu entfernenden Ordner')
    ap.add_argument('--list', action='store_true', help='nur die Apps im Backup auflisten')
    a = ap.parse_args()

    if not shutil.which('debugfs'):
        die('debugfs fehlt – sudo apt install e2fsprogs')
    src = a.backup / 'system.bin'
    if not src.exists():
        die(f'{src} fehlt (EDL-Backup, siehe docs/EDL-Workflow.md)')

    tmp = Path(tempfile.mkdtemp(prefix='n8fw-'))
    try:
        if a.list:
            img = Img(src, tmp)  # nur lesen
            for d in ('/system/app', '/system/priv-app'):
                print(f'{d}:')
                for name, is_dir in sorted(img.ls(img.p(d))):
                    if is_dir:
                        print(f'  {d}/{name}')
            return

        a.out.mkdir(parents=True, exist_ok=True)
        if not a.boot.exists():
            die(f'{a.boot} fehlt (gerootetes boot, siehe docs/Root-Magisk.md)')
        apk = a.apk or latest_apk(tmp)
        ver = apk_version(apk)

        out_img = a.out / 'system.img'
        print(f'Kopiere {src} → {out_img} …')
        shutil.copyfile(src, out_img)
        chk = subprocess.run(['e2fsck', '-fn', str(out_img)], capture_output=True, text=True)
        if chk.returncode not in (0, 1):
            die('Das system-Abbild im Backup ist nicht sauber (e2fsck):\n' + chk.stdout[-800:])
        img = Img(out_img, tmp)
        log = [f'N8-Mini-Android {time.strftime("%Y-%m-%d %H:%M")}', f'Quelle: {src} ({sha(src)[:16]})',
               f'Abbild: /system liegt im Abbild unter "{img.root or "/"}"', f'N8 Client: {apk.name} ({sha(apk)[:16]})']

        # 1. Hersteller-Apps entfernen
        for line in a.remove.read_text().splitlines():
            line = line.split('#', 1)[0].strip()
            if not line:
                continue
            if img.exists(img.p(line)):
                img.rm_tree(line)
                log.append(f'entfernt: {line}')
            else:
                log.append(f'nicht vorhanden: {line}')
        img.commit()

        # 2. N8 Client als System-App mit allen nativen Libs
        libs = tmp / 'libs'
        libs.mkdir()
        with zipfile.ZipFile(apk) as z:
            sos = [n for n in z.namelist() if n.startswith('lib/armeabi-v7a/') and n.endswith('.so')]
            for n in sos:
                (libs / Path(n).name).write_bytes(z.read(n))
        if not any(Path(n).name == 'libapp.so' for n in sos):
            die('APK ohne lib/armeabi-v7a/libapp.so – falsche APK?')
        for old in ('/system/app/N8Client', '/system/priv-app/N8Client'):
            if img.exists(img.p(old)):
                img.rm_tree(old)
        img.commit()
        D = '/system/priv-app/N8Client'
        img.mkdirs(f'{D}/lib/arm')
        img.put(apk, f'{D}/N8Client.apk')
        for so in sorted(libs.iterdir()):
            img.put(so, f'{D}/lib/arm/{so.name}')
        marker = tmp / 'marker'
        marker.write_text(f'N8Client.apk {time.strftime("%Y-%m-%dT%H:%M:%S")} firmware\n')
        img.put(marker, f'{D}/.n8-poc')
        log.append(f'N8 Client {ver} mit {len(sos)} Libs nach {D}')

        # 3. Selbst-Update: Whitelist der Installsperre
        wl = img.cat(img.p('/system/etc/ota_package_list.conf')) if img.exists(img.p('/system/etc/ota_package_list.conf')) else ''
        if PKG not in wl.lower():
            wl = (wl.rstrip('\n') + '\n' if wl.strip() else '') + PKG + '\n'
        f = tmp / 'ota_package_list.conf'
        f.write_text(wl)
        img.put(f, '/system/etc/ota_package_list.conf')

        # 4. Rechte, Einrichtung und WLAN-Schutz beim Start, Touch-Merkmal, Bootanimation (Dateien aus scripts/)
        SS, WG = REPO / 'scripts/system-setup', REPO / 'scripts/wifiguard'
        img.mkdirs('/system/etc/default-permissions')
        img.put(SS / 'n8-client-default-permissions.xml', '/system/etc/default-permissions/n8-client.xml')
        img.put(SS / 'privapp-permissions-n8-client.xml', '/system/etc/permissions/privapp-permissions-n8-client.xml')
        img.put(SS / 'n8-setup.sh', '/system/bin/n8-setup.sh', mode=0o755)
        img.put(WG / 'n8-wifiguard.sh', '/system/bin/n8-wifiguard.sh', mode=0o755)
        img.mkdirs('/system/etc/init')
        img.put(SS / 'n8-setup.rc', '/system/etc/init/n8-setup.rc')
        img.put(WG / 'n8-wifiguard.rc', '/system/etc/init/n8-wifiguard.rc')
        CL = REPO / 'scripts/chargeled'   # Ladeanzeige über die Tastaturbeleuchtung (docs/Ladeanzeige.md)
        img.put(CL / 'n8-chargeled', '/system/bin/n8-chargeled', mode=0o755)
        img.put(CL / 'n8-chargeled.rc', '/system/etc/init/n8-chargeled.rc')
        img.put(REPO / 'scripts/n8-touchscreen.xml', '/system/etc/permissions/n8-touchscreen.xml')
        anim = REPO / 'bootanimation/n8-bootanimation.zip'
        if anim.exists():
            img.mkdirs('/system/media')
            img.put(anim, '/system/media/bootanimation.zip')
            log.append('Bootanimation: N8-PoC')

        # 5. build.prop: als N8-Firmware kennzeichnen
        bp = img.cat(img.p('/build.prop'))
        drop = ('ro.n8.', 'ro.build.install=', 'persist.sys.disable_rescue=', '# N8-')
        lines = [l for l in bp.splitlines() if not l.startswith(drop)]
        # ro.build.install bleibt 0 (bei 1 blendet die ELINK-Telefon-App „This program is for testing only“ ein);
        # RescueParty aus, damit das unbedienbare Löschmenü nie kommt (docs/Bootschleife-RescueParty.md)
        lines += ['', '# N8-Mini-Android', 'ro.build.install=0', 'persist.sys.disable_rescue=true', 'ro.n8.firmware=1',
                  f'ro.n8.firmware.version={time.strftime("%Y%m%d")}', f'ro.n8.firmware.client={ver}']
        f = tmp / 'build.prop'
        f.write_text('\n'.join(lines) + '\n')
        img.put(f, '/system/build.prop')
        img.commit()

        # 6. prüfen
        for pth in (f'{D}/N8Client.apk', f'{D}/lib/arm/libapp.so', '/system/bin/n8-setup.sh', '/system/bin/n8-wifiguard.sh',
                    '/system/etc/init/n8-setup.rc', '/system/etc/init/n8-wifiguard.rc',
                    '/system/bin/n8-chargeled', '/system/etc/init/n8-chargeled.rc',
                    '/system/etc/permissions/privapp-permissions-n8-client.xml', '/system/etc/permissions/n8-touchscreen.xml'):
            st = img.run(f'stat "{img.p(pth)}"')
            if 'Inode:' not in st:
                die(f'{pth} fehlt im Abbild')
            if 'security.selinux' not in img.run(f'ea_list "{img.p(pth)}"'):
                die(f'{pth}: SELinux-Kontext fehlt')
        if 'ro.n8.firmware=1' not in img.cat(img.p('/build.prop')):
            die('build.prop ohne ro.n8.firmware=1')
        chk = subprocess.run(['e2fsck', '-fn', str(out_img)], capture_output=True, text=True)
        if chk.returncode != 0:
            die('e2fsck meldet Fehler im neuen Abbild:\n' + chk.stdout[-1200:])
        if out_img.stat().st_size != src.stat().st_size:
            die('Größe des Abbilds hat sich geändert')
        free = [l for l in img.run('stats').splitlines() if 'Free blocks' in l]

        shutil.copyfile(a.boot, a.out / 'boot.img')
        log += [f'boot: {a.boot} ({sha(a.boot)[:16]})', *(f'  {l.strip()}' for l in free[:1]),
                f'system.img sha256 {sha(out_img)}', f'boot.img   sha256 {sha(a.out / "boot.img")}']
        (a.out / 'manifest.txt').write_text('\n'.join(log) + '\n')
        print('\n'.join(log))
        print(f'\nFertig: {a.out}. Flashen mit firmware/flash.sh (siehe firmware/README.md).')
    finally:
        shutil.rmtree(tmp, ignore_errors=True)


if __name__ == '__main__':
    main()
