# Selbst-Update des N8-Clients

Der N8-Client lädt neue Versionen selbst aus dem GitHub-Release und übergibt die APK per `PackageInstaller`-Session an Android. Auf dem ym_258 braucht das drei Dinge.

## 1. Install-Sperre: Whitelist

ELINKs `PackageManagerService.installPackageLI` prüft vor jeder normalen Installation:

```
if SystemProperties.get("ro.build.install", "0") == "0":
    erlaubt = Paketname steht in /system/etc/ota_package_list.conf (Groß/Klein egal)
    sonst Fehler "Restrict installation applications:<paket>"
```

Die Datei fehlt in der Stock-Firmware, darum war alles gesperrt. Gesetzt (Root):

```bash
adb shell su -c 'mount -o rw,remount /system'
adb shell su -c 'echo de.dien8schicht.n8_client > /system/etc/ota_package_list.conf'
adb shell su -c 'chmod 644 /system/etc/ota_package_list.conf; chcon u:object_r:system_file:s0 /system/etc/ota_package_list.conf'
```

Die Datei wird bei jeder Installation neu gelesen, ein Neustart ist nicht nötig. Nur der N8-Client ist freigeschaltet, alle anderen Apps bleiben gesperrt. (`ro.build.install=1` würde die Sperre ganz abschalten, das ist bewusst **nicht** gesetzt.)

Geprüft: `pm install -r` der Client-APK geht jetzt durch (vorher `Restrict installation applications`), und der Client hat sich danach selbst von 1.43.0 auf 1.45.0 aktualisiert (`installerPackageName=de.dien8schicht.n8_client`).

## 2. „Apps aus dieser Quelle zulassen"

AppOp `REQUEST_INSTALL_PACKAGES`, ohne Tippen auf dem Display:

```bash
adb shell appops set de.dien8schicht.n8_client REQUEST_INSTALL_PACKAGES allow
```

Achtung: Nach einem Update kann der Eintrag zurückgesetzt sein (`appops get` zeigt „No operations"), dann erneut setzen.

## 3. Bestätigungsdialog

Android 8.1 zeigt bei jeder Session-Installation einen Bestätigungsdialog (`STATUS_PENDING_USER_ACTION`), **außer** die installierende App hat die Berechtigung `android.permission.INSTALL_PACKAGES`. Die bekommt nur eine privilegierte System-App, die sie im Manifest anfordert.

- Der Client liegt deshalb jetzt unter **`/system/priv-app/N8Client`** (statt `/system/app`). `ro.control_privapp_permissions` ist leer, also braucht es keine privapp-permissions-Whitelist.
- **Offen:** Das Manifest des N8-Clients fordert `INSTALL_PACKAGES` noch nicht an. Bis das drin ist, erscheint der Dialog weiter. Er lässt sich per Touch in der [Steuer-App](../control_app/) (Live-Bild, Maus) bestätigen.

Manifest-Zeile für den N8-Client:

```xml
<uses-permission android:name="android.permission.INSTALL_PACKAGES"
    tools:ignore="ProtectedPermissions" />
```

Auf normalen Handys wird sie ignoriert (nicht gewährt), dort bleibt alles wie bisher.

## Wechselwirkung mit der System-App-Methode

Ein Selbst-Update landet unter `/data/app/` und überdeckt die Version in `/system/priv-app/N8Client`. Legt man später per Steuer-App eine **höhere** Version nach `/system/priv-app`, verwirft Android beim Booten das ältere `/data`-Update (Daten bleiben). Eine **niedrigere** oder gleiche Version in `/system` bleibt dagegen verdeckt. Zurück auf die System-Version: `adb shell pm uninstall -k de.dien8schicht.n8_client`.

Die Steuer-App findet ihre Apps jetzt in `/system/app` und `/system/priv-app` und ersetzt den Client am vorhandenen Ort.
