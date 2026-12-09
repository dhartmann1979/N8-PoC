#!/usr/bin/env bash
# Installiert eine APK als System-App auf dem ELINK ym_258 (umgeht die Install-Sperre).
# Voraussetzungen: adb, Gerät per USB, Root (ADB-Shell darf `su`), unzip, sha256sum.
# Aufruf: scripts/install-system-app.sh <app.apk> [Ordnername, Standard: N8Client]
set -euo pipefail
APK=${1:?Aufruf: $0 <app.apk> [Name]}
NAME=${2:-N8Client}
TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT
STAGE=/data/local/tmp/n8up
D=/system/app/$NAME

# Alle armeabi-v7a-Bibliotheken aus der APK holen. Als System-App extrahiert
# Android 8.1 sie nicht selbst (bei Flutter fehlt sonst libapp.so -> Absturz).
unzip -q -o "$APK" 'lib/armeabi-v7a/*' -d "$TMP" || true
cp "$APK" "$TMP/$NAME.apk"
( cd "$TMP" && sha256sum "$NAME.apk" lib/armeabi-v7a/*.so 2>/dev/null \
    | sed "s#lib/armeabi-v7a/#lib/arm/#" > sums.txt )

adb shell "rm -rf $STAGE && mkdir -p $STAGE/lib"
adb push "$TMP/$NAME.apk" "$STAGE/" >/dev/null
[ -d "$TMP/lib/armeabi-v7a" ] && adb push "$TMP"/lib/armeabi-v7a/. "$STAGE/lib/" >/dev/null
adb push "$TMP/sums.txt" "$STAGE/" >/dev/null

adb shell su -c "sh -s" <<SH
set -e
mount -o rw,remount /system
mkdir -p $D/lib/arm
cp $STAGE/$NAME.apk $D/$NAME.apk
rm -f $D/lib/arm/*.so
cp $STAGE/lib/*.so $D/lib/arm/ 2>/dev/null || true
echo "$NAME.apk \$(date +%Y-%m-%dT%H:%M:%S)" > $D/.n8-poc
chown -R root:root $D
chmod 755 $D $D/lib $D/lib/arm
chmod 644 $D/$NAME.apk $D/.n8-poc
chmod 644 $D/lib/arm/*.so 2>/dev/null || true
chcon -R u:object_r:system_file:s0 $D
# Sonst behält der PackageManager die alte Version (Parser-Cache, mtime):
touch $D
rm -f /data/system/package_cache/*/$NAME*
rm -f /data/dalvik-cache/arm/system@app@$NAME@*
rm -rf $D/oat
sync
cd $D && sha256sum -c $STAGE/sums.txt
SH
echo "Fertig. Jetzt neu starten: adb reboot"
