# N8-Mini-Android für das ELINK YM-258

Schlankes Firmware-Abbild aus dem EDL-Werks-Backup: das Hersteller-Android 8.1, aber mit dem **N8 Client als fest
eingebauter System-App und Startbildschirm**, Root (Magisk) und ohne unnötige Hersteller-Apps. Gebaut wird ohne Gerät
und ohne root auf dem Rechner (Venus), geflasht per EDL.

## Was drin ist

| | |
|---|---|
| **N8 Client** | System-App `/system/app/N8Client`, alle armeabi-v7a-Libs in `lib/arm` (sonst Flutter-Absturz), Marker `.n8-poc` |
| **Startbildschirm** | `ro.n8.firmware=1` in `build.prop` – der Client (ab 1.50.0) schaltet seinen Home-Alias selbst ein; die Einrichtung setzt ihn als Standard |
| **Sperrbildschirm** | Android-Sperre aus; gesperrt wird über den Bildschirmschoner des Clients (ab 1.50.0, *Menü → Sperre*) |
| **Selbst-Update** | Paket in `/system/etc/ota_package_list.conf` (Whitelist der ELINK-Installsperre), AppOp „Apps installieren“ |
| **Rechte** | `default-permissions/n8-client.xml` + Einrichtung beim Start: Mikrofon, Standort (WLAN-Suche), Speicher, PTT-Bedienungshilfe, Über anderen Apps, Akku-Ausnahme |
| **Touch-Merkmal** | `/system/etc/permissions/n8-touchscreen.xml` (Fernsteuerung mit der Steuer-App) |
| **Root** | gerootetes `boot.img` (Magisk v31.1 + dauerhaftes `su` für die ADB-Shell, siehe [Root-Magisk](../docs/Root-Magisk.md)) |
| **Bootanimation** | N8-PoC, 160×128 |
| **entfernt** | Ordner aus [`remove-apps.txt`](remove-apps.txt) (Standard: Zello „Anyptt“) |

Einstellungen, die nicht ins System-Abbild passen (sie liegen in `/data`), setzt
[`files/n8-firstboot.sh`](files/n8-firstboot.sh) bei jedem Start erneut (idempotent, Protokoll
`/data/local/tmp/n8-firstboot.log`). Gestartet wird es von `/system/etc/init/n8-firstboot.rc`.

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
adb reboot edl          # oder Testpunkt; lsusb muss 05c6:9008 zeigen
firmware/flash.sh       # boot, system, misc, cache, userdata
# danach Ein-Aus-Knopf ~10 s halten
```

`flash.sh` sorgt dafür, dass das Gerät **nicht ins Recovery fällt** („Can't load Android system – data corrupt?“):

- **misc:** Die Bootloader-Nachricht wird geleert – kein hängender „boot-recovery“-Auftrag.
- **userdata:** wird gelöscht und der Anfang genullt; Android legt `/data` beim ersten Start selbst neu an
  (`formattable`). **Alle Daten auf dem Gerät gehen dabei verloren** (FRN-Konto neu eintragen oder per CPS übertragen).
- **cache:** frisches, leeres ext4 (ohne Funktionen, die Kernel 3.18 nicht kennt).
- **dm-verity:** `/system` wird auf diesem Gerät ohne `verify` eingehängt (`mounts.txt`: direkt `by-name/system`, kein
  `dm-0`). `flash.sh` bricht ab, falls das boot-Abbild doch `verify` verlangt.
- **Verschlüsselung:** `/data` ist nur `encryptable=footer`, nicht `forceencrypt` – es wird nichts zwangsverschlüsselt.

Der erste Start dauert 2–4 Minuten, danach erscheint direkt der N8 Client.

## Zurück zum Werkszustand

`edl.py w system ~/ym258-poc/backup/system.bin` und `edl.py w boot ~/ym258-poc/backup/boot.bin`
(siehe [EDL-Workflow](../docs/EDL-Workflow.md), Abschnitt 5).
