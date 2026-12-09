# Apps installieren trotz Install-Sperre (System-App-Methode)

## Das Problem

Die Stock-Firmware lehnt **jede** Fremd-App ab:
`INSTALL_FAILED_INTERNAL_ERROR: Restrict installation applications:<paket>`.
Die Sperre ist in ELINKs `PackageManagerService.installPackageLI` einkompiliert, und auch `pm install` als root bleibt blockiert. Sie hat aber eine **Whitelist**: Paketnamen in `/system/etc/ota_package_list.conf` (eine Zeile pro Paket) dürfen normal installiert und aktualisiert werden. Damit funktioniert das Selbst-Update des N8-Clients, siehe [Selbst-Update](Selbst-Update.md). Für die Erstinstallation bleibt die System-App-Methode der einfachste Weg.

## Der Weg

Die Prüfung sitzt nur im normalen Installationsablauf, **nicht** im Scan der System-Apps beim Booten. Eine APK unter `/system/app/<Name>/` wird beim nächsten Start als System-App registriert.

Automatisiert: [`scripts/install-system-app.sh`](../scripts/install-system-app.sh) oder per Drag & Drop in der [Steuer-App](../control_app/).

Von Hand:

```bash
adb shell su -c 'mount -o rw,remount /system'
# APK nach /system/app/N8Client/N8Client.apk
# ALLE armeabi-v7a-Bibliotheken der APK nach /system/app/N8Client/lib/arm/
adb shell su -c 'chcon -R u:object_r:system_file:s0 /system/app/N8Client'
adb reboot
adb shell pm grant de.dien8schicht.n8_client android.permission.RECORD_AUDIO
```

## Stolperfallen

- **Native Bibliotheken:** Als System-App entpackt Android 8.1 die Libs nicht. Bei Flutter-Apps fehlt dann `libapp.so` („Could not set up VM data to bootstrap the VM“). Lösung: alle 16 Libs selbst nach `lib/arm/` legen.
- **Update auf neue Version:** Werden die Dateien nur überschrieben, behält der PackageManager die alte Version (Parser-Cache, unveränderte mtime des Ordners). Deshalb `touch /system/app/N8Client`, `rm /data/system/package_cache/*/N8Client*` und `rm /data/dalvik-cache/arm/system@app@N8Client@*`, dann Neustart.
- **Berechtigungen:** Laufzeitrechte mit `pm grant` vergeben. Die WLAN-Seite des N8-Clients braucht `ACCESS_FINE_LOCATION`/`ACCESS_COARSE_LOCATION`, sonst blendet 8.1 SSID und Scan aus. `POST_NOTIFICATIONS`, `BLUETOOTH_CONNECT`/`SCAN` gibt es erst ab API 31.
- **Marker:** Die Steuer-App verwaltet nur Ordner mit der Datei `.n8-poc`, damit sie keine Hersteller-Apps anfasst.

## Touch freischalten

Das Gerät hat keinen Touchscreen, und ELINKs `Activity.dispatchTouchEvent` verwirft Touch-Ereignisse, wenn das Feature `android.hardware.touchscreen` fehlt (in `/vendor/etc/permissions/handheld_core_hardware.xml` auskommentiert). Damit `input tap` und der virtuelle Touchscreen der Steuer-App wirken:
[`scripts/n8-touchscreen.xml`](../scripts/n8-touchscreen.xml) nach `/system/etc/permissions/` legen (`system_file`), Neustart. Gefunden mit [`tools/dexrefs.py`](../tools/dexrefs.py).

## Entfernte Hersteller-App

Der vorinstallierte Zello-Client „Anyptt“ (`com.loudtalks`, `/system/priv-app/Anyptt`) wurde entfernt.
Nebenwirkung: Der Hersteller-Launcher `com.elink.simplelock` stürzt bei manchen Tasten auf dem Startbildschirm ab, weil er Zello starten will. Bisher harmlos.
