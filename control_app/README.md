# N8-PoC Steuerung (control_app)

Flutter-Desktop-App für Linux, die das per USB angeschlossene ym_258 über `adb` bedient.

## Funktionen

- **Live-Bild** des Gerätebildschirms, pixelscharf 2–5× vergrößert, Screenshot als PNG nach `~/Bilder/ym258/`.
- **Tasten:** virtuelles Tastenfeld, das die echten Hardwaretasten nachbildet (Tastenfeld, Seitentasten, Drehregler, Power). Die Tasten werden per `sendevent` direkt am jeweiligen Linux-Eingabegerät ausgelöst; Gedrückthalten funktioniert.
- **PC-Tastatur** (nach Klick ins Bild): Ziffern, Enter = OK, ↑/↓, Esc/Backspace = Zurück, Leertaste/F1 = Seitentaste F1, Bild↑/↓ und Mausrad = Drehregler, F2/F3/F7/F8.
- **Maus:** Klicken und Ziehen im Bild gehen an einen virtuellen Touchscreen (`n8touch`, siehe unten).
- **APK installieren** per Drag & Drop als System-App nach `/system/app/<Name>/` inkl. aller `armeabi-v7a`-Bibliotheken nach `lib/arm/`, mit SELinux-Kontext `system_file`. Danach Neustart.
- **Apps:** von hier installierte System-Apps auflisten, starten, beenden, alle Laufzeitberechtigungen erteilen, entfernen.
- **Logcat** mit Filter, Gerät aufwecken, „wach halten solange USB steckt“, Neustart.

## Voraussetzungen

- Linux mit `adb` (Paket `android-tools`), Gerät per USB mit USB-Debugging.
- Root auf dem Gerät (Magisk, ADB-Shell darf `su`). Ohne Root gehen nur Bild und `input`-Befehle.
- Zum Bauen: Flutter (stable), clang, cmake, ninja, gtk3.

```bash
cd control_app
flutter build linux --release
./build/linux/x64/release/bundle/n8_poc_control
```

## Wie es funktioniert

**Warum nicht scrcpy?** Der Hardware-Encoder des Geräts lehnt 160×128 ab (`Encoder failed (err=-38)`, auch mit `--size`). Darum holt die App Rohbilder über eine einzige Verbindung `adb exec-out "while true; do screencap; done"` und zerlegt den Datenstrom selbst (16-Byte-Kopf + RGBA). Das ergibt etwa 2 Bilder pro Sekunde, begrenzt durch `screencap` auf dem Gerät.

**Warum System-App?** Die Hersteller-Firmware blockiert jede normale Installation (`INSTALL_FAILED_INTERNAL_ERROR: Restrict installation applications`), prüft aber beim Systemstart keine System-Apps. Als System-App entpackt Android die nativen Bibliotheken nicht selbst, deshalb legt der Installer sie nach `lib/arm/`. Von der App verwaltete Ordner tragen eine Markierungsdatei `.n8-poc`; fremde Ordner (Hersteller-Apps) werden nie überschrieben oder gelöscht.

**n8touch** (`native/n8touch.c`) ist ein winziges statisches ARMv7-Programm ohne libc, das über `/dev/uinput` einen virtuellen Touchscreen anlegt und Befehle über stdin annimmt (`d X Y`, `m X Y`, `u`). Gebaut wird es ohne NDK mit `native/build_native.sh` (clang + lld), das Ergebnis liegt in `assets/n8touch` und wird beim Verbinden aufs Gerät übertragen.

## Touch freischalten

Die ELINK-Firmware hat in `/vendor/etc/permissions/handheld_core_hardware.xml` das Feature `android.hardware.touchscreen` auskommentiert. Ihr angepasstes `Activity.dispatchTouchEvent` prüft genau dieses Feature (`isDeviceTouch()`) und verwirft ohne es jedes Touch-Ereignis, egal ob von `input tap` oder einem echten Touchgerät. Die App erkennt das beim Verbinden und bietet „Touch freischalten“ an: Sie legt `/system/etc/permissions/n8-touchscreen.xml` mit dem Feature an und startet neu. Rückgängig: Datei löschen und neu starten.

## Bekannte Grenzen

- Live-Bild etwa 2 fps. Ein schnellerer Weg wäre ein `app_process`-Helfer mit `SurfaceControl.screenshot`.

## Test gegen das echte Gerät

```bash
N8_DEVICE_TEST=1 flutter test test/device_smoke_test.dart
```
