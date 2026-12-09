# Bootschleife / „data corrupt?“-Recovery (YM-258)

## Was passiert ist (09.12.2026)

Das Gerät landete nach einiger Zeit im Stock-Recovery mit dem Angebot, die Daten zu löschen
(„Can't load Android system. Your data may be corrupt“). Das Menü ist auf 160×128 nicht bedienbar.

Ursache war **kein** kaputtes Dateisystem, sondern Androids *RescueParty*:

1. Die ELINK-Firmware sendet beim Start des WLAN (`WifiStateMachine.setWifiState`) zusätzlich einen
   Broadcast `FOR_WIFI_WIDGET` an die Einstellungen – ohne `FLAG_RECEIVER_REGISTERED_ONLY_BEFORE_BOOT`.
   Startet WLAN (oder „WLAN-Suche immer an“), bevor Android fertig gebootet hat, wirft der ActivityManager
   `IllegalStateException: Cannot broadcast before boot completed` und **system_server stürzt ab**.
2. Normalerweise gewinnt Android dieses Wettrennen knapp. Nach einem einzigen abgebrochenen Start meldet ART
   aber „Incomplete boot detected. Pruning dalvik cache“ – jeder folgende Start kompiliert alles neu, ist langsamer
   und verliert das Rennen immer: Bootschleife.
3. Nach mehreren Abstürzen schreibt RescueParty `boot-recovery --prompt_and_wipe_data --reason=RescueParty` in
   die `misc`-Partition. Der Bootloader startet dann bei jedem Einschalten das Recovery.

Diagnose: `misc` per EDL lesen (zeigt den Auftrag), Live-`logcat` während der Schleife (adb + Magisk-su laufen
dort schon).

## Was jetzt fest im System ist

| Datei | Zweck |
|---|---|
| `/system/etc/init/n8-wifiguard.rc` + `/system/bin/n8-wifiguard.sh` | schaltet WLAN und „WLAN-Suche immer an“ vor dem Start von system_server aus und WLAN nach `sys.boot_completed=1` wieder ein (Abschalten auf Dauer: Datei `/data/local/tmp/n8-wifi-off` anlegen) |
| `build.prop`: `persist.sys.disable_rescue=true` | RescueParty aus – das unbedienbare Löschmenü kommt nicht mehr |
| `build.prop`: `ro.build.install=0` | **nicht** auf 1 setzen: dann blendet die ELINK-Telefon-App (`VvmSimStateTracker.showSign`) ein rotes „This program is for testing only“ ein. Der N8 Client darf trotzdem installieren und sich selbst updaten – er steht in der Whitelist `/system/etc/ota_package_list.conf`. Weitere Apps: Paketname dort eintragen oder als System-App installieren |

Quellen: [`scripts/wifiguard/`](../scripts/wifiguard), [`scripts/system-setup/`](../scripts/system-setup).

## Notfall-Helfer statt Recovery-Menü

```bash
scripts/ym258-rescue.sh          # erkennt Recovery / EDL / Android und handelt
scripts/ym258-rescue.sh --logs   # zusätzlich cache lesen und recovery last_log auswerten
```

Im Recovery schickt es das Gerät per `adb reboot edl` in den EDL-Modus, sichert `misc`, löscht den
Recovery-Auftrag und sagt, wann der Ein-Aus-Knopf (ca. 10 s) zu drücken ist. Es löscht keine Nutzerdaten.

## N8 Client fest im System (übersteht Werksreset)

[`scripts/system-setup/install-on-device.sh`](../scripts/system-setup/install-on-device.sh) (läuft als root auf
dem Gerät, Dateien in `/data/local/tmp/n8stage`):

- Client als **priv-app** `/system/priv-app/N8Client` (APK + alle `lib/arm`-Libs, Marker `.n8-poc`)
- `/system/etc/default-permissions/n8-client.xml` (Mikrofon, Standort, Speicher)
- `/system/etc/permissions/privapp-permissions-n8-client.xml` (INSTALL_PACKAGES/DELETE_PACKAGES – ab N8 Client
  1.51.0 fordert der Client `INSTALL_PACKAGES` an, Updates laufen dann ohne Rückfrage; ältere Versionen fragen einmal nach)
- `/system/etc/init/n8-setup.rc` + `/system/bin/n8-setup.sh`: nach jedem Start Rechte, AppOp „Apps installieren“,
  Overlay, Akku-Ausnahme, PTT-Bedienungshilfe, N8 Client als Startbildschirm, Android-Sperre aus (die Sperre macht
  der Schoner des Clients), Einrichtungsassistent übersprungen
- `ota_package_list.conf`-Eintrag (Selbst-Update trotz ELINK-Sperre), Touch-Merkmal, WLAN-Schutz, `persist.sys.disable_rescue=true`
- entfernt ein Update unter `/data/app`, damit die System-Version gilt

**Achtung Datenverlust:** Liegt der Client vorher als Update in `/data/app` und wird dieses entfernt, legt Android das
Paket mit neuer UID und leerem Datenordner neu an. Daten (FRN-Konto) dann aus einer Sicherung zurückspielen,
Besitzer auf die neue UID setzen und die Keystore-Dateien `/data/misc/keystore/user_0/<alteUID>_*` als
`<neueUID>_*` kopieren (sonst kann FlutterSecureStorage nicht entschlüsseln).
