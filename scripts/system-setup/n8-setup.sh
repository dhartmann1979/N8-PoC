#!/system/bin/sh
# N8-PoC: Einrichtung des N8 Clients nach jedem Start (idempotent, läuft als root über /system/etc/init/n8-setup.rc).
# Stellt wieder her, was in /data liegt und bei einem Werksreset verloren geht.
P=de.dien8schicht.n8_client
LOG=/data/local/tmp/n8-setup.log
exec >"$LOG" 2>&1
echo "N8-Setup $(date)"
for i in $(seq 1 60); do pm path $P >/dev/null 2>&1 && break; sleep 2; done
# Laufzeitrechte
for perm in RECORD_AUDIO ACCESS_FINE_LOCATION ACCESS_COARSE_LOCATION WRITE_EXTERNAL_STORAGE READ_EXTERNAL_STORAGE; do
  pm grant $P android.permission.$perm
done
# Selbst-Update erlauben, Overlay, Hintergrund, Akku-Ausnahme
appops set $P REQUEST_INSTALL_PACKAGES allow
appops set $P SYSTEM_ALERT_WINDOW allow
appops set $P RUN_IN_BACKGROUND allow
dumpsys deviceidle whitelist +$P
# PTT-Taste systemweit (Bedienungshilfe des Clients)
SVC=$P/.PttAccessibilityService
CUR=$(settings get secure enabled_accessibility_services)
case "$CUR" in
  *PttAccessibilityService*) ;;
  ""|null) settings put secure enabled_accessibility_services "$SVC" ;;
  *) settings put secure enabled_accessibility_services "$CUR:$SVC" ;;
esac
settings put secure accessibility_enabled 1
# Benachrichtigungszugriff für die gelbe Hinweis-LED (N8NotifyListener meldet Hinweise an n8-chargeled).
# Achtung: Android 8.1 ignoriert das bei ro.config.low_ram=true (ym_258) – der Befehl endet ohne Fehler, der Zugriff
# bleibt aus. Steht hier für Geräte bzw. Firmware ohne low_ram.
cmd notification allow_listener $P/$P.N8NotifyListener
# Startbildschirm = N8 Client; die Android-Sperre aus – gesperrt wird über den Bildschirmschoner des Clients (ab 1.50.0)
pm enable $P/.HomeAlias
cmd package set-home-activity $P/.HomeAlias || pm set-home-activity $P/.HomeAlias
locksettings set-disabled true || cmd lock_settings set-disabled true
settings put secure lockscreen.disabled 1
# Einrichtungsassistent nach Werksreset überspringen
settings put global device_provisioned 1
settings put secure user_setup_complete 1
echo fertig
