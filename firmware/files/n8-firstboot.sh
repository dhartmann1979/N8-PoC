#!/system/bin/sh
# N8-Mini-Android: Einrichtung nach jedem Start (idempotent). Läuft als root über /system/etc/init/n8-firstboot.rc.
# Stellt alles ein, was nicht im System-Image liegen kann, sondern in /data (geht beim Zurücksetzen verloren).
P=de.dien8schicht.n8_client
LOG=/data/local/tmp/n8-firstboot.log
exec >"$LOG" 2>&1
echo "N8-Firstboot $(date)"
# warten, bis der PackageManager den Client kennt
for i in $(seq 1 60); do pm path $P >/dev/null 2>&1 && break; sleep 2; done

# 1. Startbildschirm = N8 Client
pm enable $P/.HomeAlias
cmd package set-home-activity $P/.HomeAlias || pm set-home-activity $P/.HomeAlias

# 2. Laufzeitrechte (WLAN-Suche braucht Standort, Senden das Mikrofon)
for perm in RECORD_AUDIO ACCESS_FINE_LOCATION ACCESS_COARSE_LOCATION WRITE_EXTERNAL_STORAGE READ_EXTERNAL_STORAGE; do
  pm grant $P android.permission.$perm
done

# 3. Selbst-Update, nach vorne kommen, Hintergrund
appops set $P REQUEST_INSTALL_PACKAGES allow
appops set $P SYSTEM_ALERT_WINDOW allow
appops set $P RUN_IN_BACKGROUND allow
dumpsys deviceidle whitelist +$P

# 4. PTT-Taste systemweit (Bedienungshilfe des Clients)
SVC=$P/.PttAccessibilityService
CUR=$(settings get secure enabled_accessibility_services)
case "$CUR" in
  *PttAccessibilityService*) ;;
  ""|null) settings put secure enabled_accessibility_services "$SVC" ;;
  *) settings put secure enabled_accessibility_services "$CUR:$SVC" ;;
esac
settings put secure accessibility_enabled 1

# 5. Android-Sperre aus – gesperrt wird über den Bildschirmschoner des N8 Clients (ab 1.50.0)
locksettings set-disabled true || cmd lock_settings set-disabled true
settings put secure lockscreen.disabled 1

# 6. Einrichtungsassistent überspringen
settings put global device_provisioned 1
settings put secure user_setup_complete 1

# 7. Client starten, falls er noch nicht vorne ist
am start -a android.intent.action.MAIN -c android.intent.category.HOME >/dev/null
echo "fertig"
