#!/system/bin/sh
# N8-PoC WLAN-Schutz für ELINK ym_258 (Android 8.1)
# Problem: Die ELINK-Firmware sendet beim Start des WLAN (wpa_supplicant) einen
# Broadcast ohne FLAG_RECEIVER_REGISTERED_ONLY_BEFORE_BOOT. Startet WLAN, bevor
# Android fertig gebootet hat, stürzt system_server ab ("Cannot broadcast before
# boot completed") -> Bootschleife -> RescueParty -> Recovery "data corrupt".
# Lösung: WLAN (und WLAN-Scan-immer-an) vor dem Start von system_server aus-
# schalten und erst nach sys.boot_completed=1 wieder einschalten.
F=/data/system/users/0/settings_global.xml
M=/data/local/tmp/n8-wifiguard.restore
L=/data/local/tmp/n8-wifiguard.log
case "$1" in
  pre)
    echo "$(date) pre" >> $L
    if [ -f $F ]; then
      if grep -q 'name="wifi_on" value="1"' $F || grep -q 'name="wifi_on" value="2"' $F; then
        touch $M
      fi
      sed -i -e 's/name="wifi_on" value="[12]"/name="wifi_on" value="0"/' \
             -e 's/name="wifi_scan_always_enabled" value="1"/name="wifi_scan_always_enabled" value="0"/' $F
      chown system:system $F; chmod 600 $F; chcon u:object_r:system_data_file:s0 $F
      grep -E 'wifi_on|wifi_scan_always' $F >> $L
    fi
    ;;
  post)
    echo "$(date) post" >> $L
    # WLAN immer einschalten, außer es wurde bewusst abgewählt (Datei /data/local/tmp/n8-wifi-off)
    if [ ! -f /data/local/tmp/n8-wifi-off ]; then
      sleep 5
      svc wifi enable
      echo "wifi enabled" >> $L
    fi
    rm -f $M
    ;;
esac
