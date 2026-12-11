# N8-Mini-Android für das ELINK YM-258

Schlankes Firmware-Abbild aus dem EDL-Werks-Backup: das Hersteller-Android 8.1, aber mit dem **N8 Client als fest
eingebauter privilegierter System-App und Startbildschirm**, Root (Magisk) und ohne unnötige Hersteller-Apps. Gebaut wird ohne Gerät
und ohne root auf dem Rechner (Venus), geflasht per EDL.

## Was drin ist

Derselbe Stand, den [`scripts/system-setup/install-on-device.sh`](../scripts/system-setup/install-on-device.sh) am
laufenden Gerät einrichtet (siehe [Bootschleife-RescueParty](../docs/Bootschleife-RescueParty.md)) – hier als
fertiges Abbild zum Flashen, z. B. für ein zweites Gerät oder nach einem Totalausfall.

| | |
|---|---|
| **N8 Client** | privilegierte System-App `/system/priv-app/N8Client`, alle armeabi-v7a-Libs in `lib/arm` (sonst Flutter-Absturz), Marker `.n8-poc` |
| **Selbst-Update** | `privapp-permissions-n8-client.xml` (INSTALL_PACKAGES → ab Client 1.51.0 **ohne Rückfrage**), zusätzlich Whitelist `ota_package_list.conf`; `ro.build.install` bleibt 0 (sonst roter Testhinweis der ELINK-Telefon-App) |
| **Startbildschirm** | `ro.n8.firmware=1` – der Client (ab 1.50.0) schaltet seinen Home-Alias selbst ein; `n8-setup.sh` setzt ihn als Standard |
| **Sperrbildschirm** | Android-Sperre aus; gesperrt wird über den Bildschirmschoner des Clients (ab 1.50.0, *Menü → Sperre*) |
| **Rechte** | `default-permissions/n8-client.xml` + `n8-setup.rc`/`n8-setup.sh` bei jedem Start: Mikrofon, Standort (WLAN-Suche), Speicher, PTT-Bedienungshilfe, Über anderen Apps, Akku-Ausnahme |
| **Status-LED + Tastenlicht** | `n8-chargeled.rc` + `/system/bin/n8-chargeled`: Senden rot, Empfang grün, Hinweis gelb (Zustand vom N8 Client über `files/n8-led`); Tastenlicht nach Tastendruck mit Ausfaden, glimmt beim Laden, leuchtet bei vollem Akku. [Details](../docs/Ladeanzeige.md) |
| **Bootschleifen-Schutz** | `n8-wifiguard.rc`/`.sh` (WLAN erst nach Bootende), `persist.sys.disable_rescue=true` (kein Löschmenü) |
| **Touch-Merkmal** | `/system/etc/permissions/n8-touchscreen.xml` (Fernsteuerung mit der Steuer-App) |
| **Root** | gerootetes `boot.img` (Magisk v31.1 + dauerhaftes `su` für die ADB-Shell, siehe [Root-Magisk](../docs/Root-Magisk.md)) |
| **Bootanimation** | N8-PoC, 160×128 |
| **entfernt** | Ordner aus [`remove-apps.txt`](remove-apps.txt) (Standard: Zello „Anyptt“) |

Die Dienstdateien kommen unverändert aus `scripts/system-setup/`, `scripts/wifiguard/` und `scripts/chargeled/` – Änderungen dort gelten
für beide Wege. Protokolle: `/data/local/tmp/n8-setup.log`, `/data/local/tmp/n8-wifiguard.log`.

## Bauen (Venus)

```bash
sudo apt install e2fsprogs            # debugfs, e2fsck, mke2fs
python3 -I firmware/build.py --list   # Apps im Backup ansehen, remove-apps.txt anpassen
python3 -I firmware/build.py          # neueste Client-Version von GitHub, Ergebnis in ~/ym258-poc/firmware/
```

Optionen: `--apk <datei>` (eigene APK), `--backup`, `--boot`, `--out`. `build.py` ändert das Backup nicht, prüft das
Ergebnis (Dateien, SELinux-Kontexte, `e2fsck`, Größe) und schreibt `manifest.txt` mit Prüfsummen.

## Flashen

```bash
adb reboot edl          # oder scripts/ym258-rescue.sh; lsusb muss 05c6:9008 zeigen
firmware/flash.sh       # boot, system, Recovery-Auftrag in misc löschen
# danach Ein-Aus-Knopf ~10 s halten
```

- **/data und /cache bleiben unangetastet** – Einstellungen und FRN-Konto bleiben erhalten.
- **misc:** nur die Bootloader-Nachricht (erste 2 KiB) wird genullt, damit kein hängender „boot-recovery“-Auftrag ins
  Recovery führt.
- **dm-verity:** `/system` wird auf diesem Gerät ohne `verify` eingehängt (`mounts.txt`: direkt `by-name/system`, kein
  `dm-0`). `flash.sh` bricht ab, falls das boot-Abbild doch `verify` verlangt.
- **Verschlüsselung:** `/data` ist nur `encryptable=footer`, nicht `forceencrypt` – es wird nichts zwangsverschlüsselt.
- **Achtung:** Lag der Client vorher als Update in `/data/app` (nicht als System-App), legt Android ihn mit neuer UID
  und leeren Daten an – vorher sichern, siehe [Bootschleife-RescueParty](../docs/Bootschleife-RescueParty.md).

## Zurück zum Werkszustand

`edl.py w system ~/ym258-poc/backup/system.bin` und `edl.py w boot ~/ym258-poc/backup/boot.bin`
(siehe [EDL-Workflow](../docs/EDL-Workflow.md), Abschnitt 5).
