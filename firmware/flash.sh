#!/usr/bin/env bash
# N8-Mini-Android per EDL auf das ELINK YM-258 schreiben (Ergebnis von firmware/build.py).
#
#   firmware/flash.sh [Ordner, Standard ~/ym258-poc/firmware]
#
# Schreibt system + boot und löscht den Recovery-Auftrag in misc. /data und /cache bleiben unangetastet
# (Einstellungen und FRN-Konto bleiben erhalten). Gerät vorher in EDL (lsusb: 05c6:9008).
# system und boot lassen sich mit dem Werks-Backup zurückspielen (docs/EDL-Workflow.md, Abschnitt 5).
set -euo pipefail
OUT=${1:-$HOME/ym258-poc/firmware}
EDL=(${EDL:-$HOME/ym258-poc/edlvenv/bin/python $HOME/ym258-poc/edl-tool/edl.py})
SYSTEM_KB=921600; BOOT_KB=32768

die() { echo "FEHLER: $*" >&2; exit 1; }
edl() { "${EDL[@]}" "$@" --memory=emmc; }

[ -f "$OUT/system.img" ] && [ -f "$OUT/boot.img" ] || die "$OUT/system.img bzw. boot.img fehlt – erst firmware/build.py"
[ "$(stat -c %s "$OUT/system.img")" -eq $((SYSTEM_KB * 1024)) ] || die "system.img hat nicht die Größe der Partition (${SYSTEM_KB} KiB)"
[ "$(stat -c %s "$OUT/boot.img")" -le $((BOOT_KB * 1024)) ] || die "boot.img ist größer als die Partition"
grep -q "ro.n8.firmware=1" <(debugfs -R "cat /build.prop" "$OUT/system.img" 2>/dev/null) || die "system.img ist kein N8-Mini-Android"
# dm-verity: das boot-Abbild (Kernel mit angehängtem DTB) darf /system nicht mit „verify“ einhängen
if grep -aq "fsmgr_flags" "$OUT/boot.img" && grep -aoE "wait,verify|,verify" "$OUT/boot.img" >/dev/null; then
  die "boot.img verlangt dm-verity für /system – das veränderte system würde nicht starten"
fi
lsusb | grep -q "05c6:9008" || die "kein Gerät im EDL-Modus (adb reboot edl bzw. Testpunkt)"

TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT
# misc: nur die Bootloader-Nachricht (erste 2 KiB) nullen → kein „boot-recovery“-Auftrag; der Rest von misc bleibt
dd if=/dev/zero of="$TMP/misc.bin" bs=2048 count=1 status=none

echo "== Partitionstabelle"; edl printgpt | grep -E "system|boot|misc" || true
echo "== boot";     edl w boot "$OUT/boot.img"
echo "== system (900 MB, dauert einige Minuten)"; edl w system "$OUT/system.img"
echo "== misc";     edl w misc "$TMP/misc.bin"
echo
echo "Fertig. Jetzt den Ein-Aus-Knopf ~10 s halten; danach erscheint der N8 Client."
echo "Protokolle: adb shell cat /data/local/tmp/n8-setup.log /data/local/tmp/n8-wifiguard.log"
