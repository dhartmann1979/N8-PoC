#!/usr/bin/env bash
# N8-Mini-Android per EDL auf das ELINK YM-258 schreiben (Ergebnis von firmware/build.py).
#
#   firmware/flash.sh [Ordner, Standard ~/ym258-poc/firmware]
#
# Schreibt system + boot, setzt /data und /cache frisch auf und löscht den Recovery-Auftrag in misc –
# damit das Gerät nicht wieder im Recovery („data corrupt?“) landet. Gerät vorher in EDL (lsusb: 05c6:9008).
# Alles Geschriebene lässt sich mit dem Werks-Backup zurückspielen (docs/EDL-Workflow.md, Abschnitt 5).
set -euo pipefail
OUT=${1:-$HOME/ym258-poc/firmware}
BACKUP=${BACKUP:-$HOME/ym258-poc/backup}
EDL=(${EDL:-$HOME/ym258-poc/edlvenv/bin/python $HOME/ym258-poc/edl-tool/edl.py})
SYSTEM_KB=921600; BOOT_KB=32768; CACHE_KB=112640

die() { echo "FEHLER: $*" >&2; exit 1; }
edl() { "${EDL[@]}" "$@" --memory=emmc; }

[ -f "$OUT/system.img" ] && [ -f "$OUT/boot.img" ] || die "$OUT/system.img bzw. boot.img fehlt – erst firmware/build.py"
[ "$(stat -c %s "$OUT/system.img")" -eq $((SYSTEM_KB * 1024)) ] || die "system.img hat nicht die Größe der Partition (${SYSTEM_KB} KiB)"
[ "$(stat -c %s "$OUT/boot.img")" -le $((BOOT_KB * 1024)) ] || die "boot.img ist größer als die Partition"
[ -f "$BACKUP/misc.bin" ] || die "$BACKUP/misc.bin fehlt (Werks-Backup)"
grep -q "ro.n8.firmware=1" <(debugfs -R "cat /build.prop" "$OUT/system.img" 2>/dev/null) || die "system.img ist kein N8-Mini-Android"
# dm-verity: das boot-Abbild (Kernel mit angehängtem DTB) darf /system nicht mit „verify“ einhängen
if grep -aq "fsmgr_flags" "$OUT/boot.img" && grep -aoE "wait,verify|,verify" "$OUT/boot.img" >/dev/null; then
  die "boot.img verlangt dm-verity für /system – das veränderte system würde nicht starten"
fi
lsusb | grep -q "05c6:9008" || die "kein Gerät im EDL-Modus (adb reboot edl bzw. Testpunkt)"

TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT
# misc: Bootloader-Nachricht (erste 2 KiB) leeren → kein „boot-recovery“-Auftrag mehr
cp "$BACKUP/misc.bin" "$TMP/misc.bin"
dd if=/dev/zero of="$TMP/misc.bin" bs=2048 count=1 conv=notrunc status=none
# cache: leeres ext4 ohne Funktionen, die Kernel 3.18 nicht kennt
mke2fs -q -t ext4 -b 4096 -O ^metadata_csum,^64bit,^metadata_csum_seed,^orphan_file -L cache "$TMP/cache.img" ${CACHE_KB}K 2>/dev/null \
  || mke2fs -q -t ext4 -b 4096 -O ^metadata_csum,^64bit -L cache "$TMP/cache.img" ${CACHE_KB}K
printf 'u:object_r:cache_file:s0\0' > "$TMP/ctx"
debugfs -w -R "ea_set -f $TMP/ctx / security.selinux" "$TMP/cache.img" >/dev/null 2>&1
# userdata: Anfang nullen → Android formatiert /data beim Start selbst (fstab: formattable, encryptable=footer)
dd if=/dev/zero of="$TMP/zero.img" bs=1M count=8 status=none

echo "== Partitionstabelle"; edl printgpt | grep -E "system|boot|userdata|cache|misc" || true
echo "== boot";     edl w boot "$OUT/boot.img"
echo "== system (900 MB, dauert einige Minuten)"; edl w system "$OUT/system.img"
echo "== misc";     edl w misc "$TMP/misc.bin"
echo "== cache";    edl w cache "$TMP/cache.img"
echo "== userdata"; edl e userdata || true; edl w userdata "$TMP/zero.img"
echo
echo "Fertig. Jetzt den Ein-Aus-Knopf ~10 s halten. Der erste Start dauert 2–4 Minuten (Daten werden neu angelegt),"
echo "danach erscheint direkt der N8 Client. Einrichtungsprotokoll: adb shell cat /data/local/tmp/n8-firstboot.log"
