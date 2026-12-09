#!/bin/bash
# YM-258 Notfall-Helfer (ersetzt das auf 160x128 unbedienbare Stock-Recovery-Menü).
# Erkennt den Zustand des Geräts am USB und holt es aus dem Recovery zurück nach Android,
# ohne Daten zu löschen:
#   Recovery (adb "recovery")  -> adb reboot edl
#   EDL (05c6:9008)            -> Recovery-Auftrag in misc löschen (Sicherung vorher), danach Power ~10 s
#   Android (adb "device")     -> zeigt Boot-Status, RescueParty-Schalter, letzte Abstürze
# Aufruf: scripts/ym258-rescue.sh [--logs]
set -u
EDL="${EDL:-$HOME/ym258-poc/edlvenv/bin/python $HOME/ym258-poc/edl-tool/edl.py}"
OUT="${OUT:-$HOME/ym258-poc/rescue-$(date +%Y%m%d-%H%M%S)}"

state=$(adb get-state 2>/dev/null || true)
if lsusb | grep -q '05c6:9008'; then state=edl; fi
echo "Zustand: ${state:-unbekannt}"

case "$state" in
  recovery)
    echo "Stock-Recovery erkannt. Schicke das Gerät in den EDL-Modus ..."
    adb reboot edl
    for i in $(seq 1 20); do lsusb | grep -q '05c6:9008' && break; sleep 1; done
    lsusb | grep -q '05c6:9008' || { echo "EDL nicht erreicht."; exit 1; }
    exec "$0" "$@"
    ;;
  edl)
    mkdir -p "$OUT"
    $EDL r misc "$OUT/misc.bin" --memory=emmc >"$OUT/edl-read.log" 2>&1 || { echo "misc lesen fehlgeschlagen, siehe $OUT"; exit 1; }
    echo "Recovery-Auftrag (misc):"; head -c 2048 "$OUT/misc.bin" | strings -n 3 | sed 's/^/  /'
    if [ "${1:-}" = "--logs" ]; then
      $EDL r cache "$OUT/cache.bin" --memory=emmc >>"$OUT/edl-read.log" 2>&1 && \
        debugfs -R "dump /recovery/last_log $OUT/last_log" "$OUT/cache.bin" 2>/dev/null && echo "last_log: $OUT/last_log"
    fi
    cp "$OUT/misc.bin" "$OUT/misc-clean.bin"
    dd if=/dev/zero of="$OUT/misc-clean.bin" bs=2048 count=1 conv=notrunc 2>/dev/null
    $EDL w misc "$OUT/misc-clean.bin" --memory=emmc >"$OUT/edl-write.log" 2>&1 || { echo "misc schreiben fehlgeschlagen"; exit 1; }
    echo "Recovery-Auftrag gelöscht (Sicherung: $OUT/misc.bin)."
    echo ">>> Jetzt am Gerät: Ein-Aus-Knopf ca. 10 s halten. Es startet normal in Android."
    ;;
  device)
    adb shell 'echo "boot_completed=$(getprop sys.boot_completed) disable_rescue=$(getprop persist.sys.disable_rescue) install_lock_off=$(getprop ro.build.install)"'
    adb shell 'su -c "logcat -d | grep -A3 \"FATAL EXCEPTION IN SYSTEM\" | tail -8; tail -3 /data/local/tmp/n8-wifiguard.log"' 2>/dev/null
    ;;
  *)
    echo "Kein Gerät gefunden (lsusb):"; lsusb | grep -iE '05c6|18d1' || true
    echo "Fastboot (18d1:d00d) kann nicht neu starten: Ein-Aus-Knopf ca. 10 s halten."
    ;;
esac
