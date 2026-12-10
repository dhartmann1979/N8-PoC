#!/system/bin/sh
# Läuft als root auf dem Gerät. Erwartet n8-chargeled und n8-chargeled.rc in /data/local/tmp/n8stage
set -e
S=/data/local/tmp/n8stage
mount -o rw,remount /system
cp $S/n8-chargeled /system/bin/n8-chargeled
cp $S/n8-chargeled.rc /system/etc/init/n8-chargeled.rc
chown root:shell /system/bin/n8-chargeled; chmod 755 /system/bin/n8-chargeled
chown root:root /system/etc/init/n8-chargeled.rc; chmod 644 /system/etc/init/n8-chargeled.rc
chcon u:object_r:system_file:s0 /system/bin/n8-chargeled /system/etc/init/n8-chargeled.rc
sync
mount -o ro,remount /system 2>/dev/null || true
sha256sum /system/bin/n8-chargeled /system/etc/init/n8-chargeled.rc
echo INSTALL_OK
