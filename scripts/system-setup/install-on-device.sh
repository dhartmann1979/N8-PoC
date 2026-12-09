#!/system/bin/sh
# Läuft als root auf dem Gerät. Erwartet die Dateien in /data/local/tmp/n8stage
set -e
S=/data/local/tmp/n8stage
mount -o rw,remount /system
# 1. Client als priv-app (alte Version sichern)
if [ -d /system/priv-app/N8Client ]; then
  rm -rf /data/local/tmp/N8Client.prev; cp -a /system/priv-app/N8Client /data/local/tmp/N8Client.prev
  rm -rf /system/priv-app/N8Client
fi
rm -rf /system/app/N8Client
cp -a $S/N8Client /system/priv-app/N8Client
chown -R root:root /system/priv-app/N8Client
find /system/priv-app/N8Client -type d -exec chmod 755 {} \;
find /system/priv-app/N8Client -type f -exec chmod 644 {} \;
chcon -R u:object_r:system_file:s0 /system/priv-app/N8Client
touch /system/priv-app/N8Client
# 2. Rechte-XMLs, Touch, Einrichtungs- und WLAN-Schutzdienst
cp $S/n8-client-default-permissions.xml /system/etc/default-permissions/n8-client.xml 2>/dev/null || { mkdir -p /system/etc/default-permissions; chmod 755 /system/etc/default-permissions; cp $S/n8-client-default-permissions.xml /system/etc/default-permissions/n8-client.xml; }
cp $S/privapp-permissions-n8-client.xml /system/etc/permissions/privapp-permissions-n8-client.xml
cp $S/n8-touchscreen.xml /system/etc/permissions/n8-touchscreen.xml
cp $S/n8-setup.sh /system/bin/n8-setup.sh
cp $S/n8-wifiguard.sh /system/bin/n8-wifiguard.sh
cp $S/n8-setup.rc /system/etc/init/n8-setup.rc
cp $S/n8-wifiguard.rc /system/etc/init/n8-wifiguard.rc
for f in /system/etc/default-permissions/n8-client.xml /system/etc/permissions/privapp-permissions-n8-client.xml /system/etc/permissions/n8-touchscreen.xml /system/etc/init/n8-setup.rc /system/etc/init/n8-wifiguard.rc; do
  chown root:root $f; chmod 644 $f; chcon u:object_r:system_file:s0 $f
done
for f in /system/bin/n8-setup.sh /system/bin/n8-wifiguard.sh; do
  chown root:shell $f; chmod 755 $f; chcon u:object_r:system_file:s0 $f
done
# 3. Selbst-Update-Whitelist (bleibt als zweite Absicherung)
grep -qi '^de.dien8schicht.n8_client$' /system/etc/ota_package_list.conf 2>/dev/null || echo de.dien8schicht.n8_client >> /system/etc/ota_package_list.conf
chmod 644 /system/etc/ota_package_list.conf; chcon u:object_r:system_file:s0 /system/etc/ota_package_list.conf
# 4. build.prop: RescueParty aus (gilt auch nach Werksreset).
#    ro.build.install bleibt 0: bei 1 blendet die ELINK-Telefon-App rot "This program is for testing only" ein
#    (VvmSimStateTracker.showSign). Der Client darf trotzdem installieren: Whitelist ota_package_list.conf.
BP=/system/build.prop
cp -n $BP /system/build.prop.n8bak || true
sed -i -e '/^ro.build.install=/d' -e '/^persist.sys.disable_rescue=/d' -e '/^# N8-PoC Geraeteeinstellungen/d' $BP
printf '# N8-PoC Geraeteeinstellungen\nro.build.install=0\npersist.sys.disable_rescue=true\n' >> $BP
chmod 644 $BP; chcon u:object_r:system_file:s0 $BP
# 5. alte /data-Version (1.49.x) entfernen, PMS-Caches leeren
rm -rf /data/app/de.dien8schicht.n8_client-* /data/app/vmdl*.tmp
rm -f /data/system/package_cache/*/N8Client* /data/dalvik-cache/arm/*N8Client*
sync
echo INSTALL_OK
sha256sum /system/priv-app/N8Client/N8Client.apk
tail -4 $BP
