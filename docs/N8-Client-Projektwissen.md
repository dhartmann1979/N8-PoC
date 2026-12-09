# N8 Client – Projektwissen (für das Claude-Projekt „N8-Client“)

## Projekt & Arbeitsweise
- Repo: dhartmann1979/N8-Client – plattformübergreifender FRN-Client (Windows, macOS, Linux, Android, iOS), Flutter/Dart, Die-N8schicht-Design.
- Kommunikation auf Deutsch.
- Bei jedem Push die Doku im Repo (Text und Screenshots) anpassen; Changelog und Release-Texte ausführlich schreiben.
- Bei größeren Arbeiten Zwischenstände committen und pushen. Vollständiges Icon-Set. Installer und Update-Skripte prüfen und korrigieren Berechtigungen.
- Releases: pubspec-Version erhöhen und auf `main` pushen, die CI baut alle Plattformen und legt das Release an. Tag-Push und Release über die API geben 403. GitHub-Secrets setzt der Nutzer selbst, keine Schlüssel ins Repo. Nur REST (`gh api repos/...`), GraphQL ist gesperrt.
- Ausnahme von der N8-weiten Menüregel: Im Client gibt es keine Rubrik „Netz, Ports & Domains“. Server und Netz stehen unter Konto & Server (Profile). Einstellungen kompakt halten.
- N8-weite Vorgabe: SQLite-Datenbank verschlüsseln (Salz über einen Assistenten). Im Client noch offen.

## Ablauf
- Flutter/Dart. `flutter analyze` und `flutter test` müssen sauber sein (aktuell 19 Tests).
- **Release**: pubspec-Version erhöhen und auf `main` pushen. Die CI baut alle Plattformen und legt das Release selbst an,
  wenn die Version neu ist. Release-Assets haben einen SHA-256-`digest`, den das Selbst-Update prüft.
- Zu jeder Version gehören: `CHANGELOG.md` (ausführlich), `packaging/linux/…metainfo.xml` (`<release>`),
  README und Anleitung (`docs/anleitung/de/README.md`), Screenshots.
- **Screenshots**: `flutter build linux --release`, dann `tool/screenshots.sh` (xvfb, Vorführmodus `N8_DEMO=1`) und
  `tool/guide-images.sh` (Anleitungsbilder mit Ziffern).
  Steuer-Variablen: `N8_TAB`, `N8_SETTINGS` (Seite oder Abschnitt), `N8_MODE` (client/crosslink/gateway),
  `N8_GW` (serial/cm108/vox), `N8_GW_STATE` (cos/ptt), `N8_VOX=1`, `N8_DEMO_TX=1`, `N8_EDIT=1`, `SHOT_WAIT`.
- **Optik-Prüfung**: Debug-Build in allen Größen starten (Desktop 1440×900, Tablet 1024×768, Handy 412×892,
  quer, PoC 240×320/320×480/480×320). Danach stderr auf „overflowed“ und „EXCEPTION CAUGHT“ durchsuchen.

## Aufbau
| Bereich | Dateien |
|---|---|
| FRN-Protokoll | `lib/frn/frn_client.dart`. Befehle laufen über `_cmd`/`_c()`, dabei werden Steuerzeichen entfernt. Wiederverbinden mit Backoff; die Wartezeit springt nur nach einer Sitzung über 30 s auf 3 s zurück. |
| Zentrale Steuerung | `lib/core/app_controller.dart`: PTT (`pttDown`/`pttUp`, Quellen: screen, key, ble, poc, gateway, vox), RX, Client-VOX (`_voxTick`), Mikrofon-Abhören (`_gatewayMonitor`), Zurücksetzen (`resetSettings`) |
| Einstellungen | `lib/core/settings.dart` (`AppSettings`, `toJson`/`_fromJson`, `resetKeys`). Zuordnung Abschnitt bzw. Seite → Schlüssel für „⟲ Standard“ in `lib/core/settings_reset.dart`; neue Einstellungen dort eintragen. |
| Gateway | `lib/gateway/` mit COM-Port (FFI ioctl bzw. EscapeCommFunction), CM108 (hidraw, Windows HID, Android USB-Host in Kotlin) und VOX. Bei Interface-Verlust wird alle 5 s neu geöffnet. |
| Updates | `lib/core/updater.dart` (nur `github.com/<repo>/releases/download/`), `lib/core/self_update.dart` (SHA-256, Pfadprüfung) |
| Rechte | `lib/core/permissions.dart` prüft und korrigiert, Pfade nur als Argument an `sh -c`. Dateien werden mit `go-rwx` angelegt. |
| Oberfläche | `lib/ui/pages/settings_page.dart` (Baum, Abschnitte `SettingsSection`, `ResetButton`), `gateway_settings.dart`, `admin_page.dart`, `home_shell.dart` (Statusleiste) |

## Erledigt (Auszug)
- **1.20.0**: Betriebsart (Client/Crosslink/Gateway), Gateway-Modus, Menü passt sich der Betriebsart an, FreeRadioID-Avatare über feste Adresse.
- **1.20.1**: Prüfbericht zu Sicherheit, Stabilität und Optik (siehe CHANGELOG).
- **1.20.2**: Gateway-VOX ein-/abschaltbar (Standard aus).
- **1.20.3**: „⟲ Standard“ in jedem Abschnitt und „Seite auf Standard“ auf jeder Seite.
- **1.20.4**: VOX im Client-Betrieb unter PTT & Tasten (Standard aus).

## Offen / Ideen
- **SQLite-Datenbank verschlüsseln** (N8-weite Vorgabe): Salz über einen Schritt-für-Schritt-Assistenten. Bei Neuinstallation
  Standard, bei Updates aktivierbar mit Hinweisbalken.
- **AUR-Paket** `n8-client-bin` (PKGBUILD, Selbst-Update im Paket abschalten, GitHub-Action mit AUR-SSH-Secret). Das
  Secret muss der Nutzer setzen.
- Zurücksetzen der Audiogeräte (Ein-/Ausgabe) ist bewusst nicht in „⟲ Standard“ enthalten. Auf Wunsch ergänzen.
- Client-VOX ist mit echtem Mikrofon und Server noch nicht praktisch erprobt.

## Vom Nutzer gemeldet / gewünscht (Verlauf)
- Wasserfall nach OpenWebRX+: senkrechte Wellenform, Mitte, Ausschlag nach Lautstärke, ohne Skala; im Leerlauf läuft er ruhig weiter.
- Mikrofon auf Google Pixel startet manchmal nicht → robuster Aufnahmemodus und Watchdog.
- Owner-Konten flogen vom Server → behoben.
- Gateway-Modus mit Betriebsart; das Menü zeigt je nach Betriebsart nur die passenden Punkte.
- Prüfung von Sicherheit, Stabilität und Optik (1.20.1), Reset-Knopf überall (1.20.3), VOX auch im Client unter PTT & Tasten mit Standard aus (1.20.4).
- AUR-Listung angefragt → Paket `n8-client-bin` vorgeschlagen, noch nicht umgesetzt.
