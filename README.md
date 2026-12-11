# N8-PoC

Proof of Concept: Der **N8-Client** (FRN-Client der N8schicht) läuft auf dem ELINK **ym_258**, einem PoC-Funkgerät mit Snapdragon 210, Android 8.1 und einem 160 × 128 Pixel kleinen Display.
Dieses Repo sammelt alles, was dafür nötig war: Doku, Skripte, Bootanimation und eine Desktop-App, mit der man das Gerät vom PC aus bedient.

<p>
<img src="docs/screens/1.50.0/gross/01-funk-ruhe.png" width="320" alt="N8-Client 1.50.0 – Funk-Seite auf dem ym_258">
<img src="bootanimation/n8-bootanim-preview.gif" width="320" alt="N8-PoC-Bootanimation">
</p>

## Stand

| Bereich | Ergebnis |
|---|---|
| **Gerät** | ELINK ym_258, MSM8909, nur 32 Bit, 394 MB RAM, offener Bootloader. [Steckbrief](docs/Geraet.md) |
| **Backup & Flashen** | Über den Qualcomm-EDL-Modus (9008) mit dem generischen msm8909-Loader, statt TWRP. Voll-Backup aller 37 Partitionen. [EDL-Workflow](docs/EDL-Workflow.md) |
| **Root** | Magisk v31.1, Ramdisk auf dem Gerät gepatcht und mit Stock-Kernel neu gepackt. Die ADB-Shell hat dauerhaft `su`. [Root mit Magisk](docs/Root-Magisk.md) |
| **Install-Sperre** | Die Firmware blockiert alle Fremd-Apps. Umgangen, indem Apps als System-App nach `/system/app/` gelegt werden. [System-App-Methode](docs/System-App.md). Für Updates gibt es eine Whitelist: [Selbst-Update](docs/Selbst-Update.md) |
| **N8-Client** | Version 1.50.0 fest als priv-app in `/system/priv-app/N8Client`, Rechte und Selbst-Update-Freigabe überstehen auch einen Werksreset. [Einrichtung](docs/Bootschleife-RescueParty.md#n8-client-fest-im-system-übersteht-werksreset) · **[Handbuch mit allen Ansichten](docs/Handbuch.md)** |
| **Bootschleife behoben** | ELINK-Fehler beim frühen WLAN-Start ließ system_server abstürzen (RescueParty → „data corrupt?“-Recovery). WLAN-Schutz in `/system`, RescueParty aus, Notfall-Skript `scripts/ym258-rescue.sh` statt unbedienbarem Recovery-Menü. [Details](docs/Bootschleife-RescueParty.md) |
| **Status-LED + Tastenlicht** | Senden rot, Empfang grün, Hinweis gelb (vom N8 Client gemeldet), kein ELINK-Lade-Rot. Tastenlicht nach Tastendruck mit Ausfaden; beim Laden glimmt es, bei vollem Akku leuchtet es. Fest in `/system`, auch beim Laden im ausgeschalteten Zustand. [Details](docs/Ladeanzeige.md) |
| **Touch** | ELINK verwirft Touch-Eingaben ohne das Feature `android.hardware.touchscreen`. Per Berechtigungs-XML freigeschaltet. [Details](docs/System-App.md#touch-freischalten) |
| **Bootanimation** | Eigene N8-PoC-Animation, nahtlos laufend, Original gesichert. [Bootanimation](bootanimation/) |
| **WLAN** | Verbunden (nur 2,4 GHz). Einrichtung per Config-Store oder über den N8-Client. [WLAN](docs/WLAN.md) |
| **Steuer-App** | Flutter-Desktop-App für Linux: Live-Bild, Tasten, Maus als Touch, APK-Installation per Drag & Drop, Logcat. [control_app](control_app/) |
| **Zello** | Der vorinstallierte Zello-Client („Anyptt“) wurde entfernt. |
| **N8-Mini-Android** | Eigenes Firmware-Abbild aus dem Werks-Backup: N8-Client als System-App und Startbildschirm, Sperre über den Schoner, Root, ohne Hersteller-Ballast. Bauen ohne Gerät, flashen per EDL. [firmware](firmware/) |

## Inhalt

| Ordner | Inhalt |
|---|---|
| [`firmware/`](firmware/) | N8-Mini-Android: `build.py` (Abbild aus dem Backup bauen), `flash.sh` (per EDL schreiben), Einrichtung beim Start |
| [`control_app/`](control_app/) | Flutter-Desktop-App zur Steuerung des Geräts über `adb` |
| [`docs/`](docs/) | Doku: Gerät, EDL, Root, System-Apps, WLAN, dazu das [N8-Client-Projektwissen](docs/N8-Client-Projektwissen.md) |
| [`scripts/`](scripts/) | `install-system-app.sh` (APK als System-App installieren), `n8-touchscreen.xml` (Touch freischalten), `chargeled/` (Ladeanzeige über die Tasten) |
| [`root/`](root/) | `grantsu.sh` und das `init.rc`-Stück, das der ADB-Shell dauerhaft `su` gibt |
| [`bootanimation/`](bootanimation/) | Generator, fertige `n8-bootanimation.zip`, Vorschauen |
| [`device/dump/`](device/dump/) | Partitionsliste, fstab, Mounts, Kernel-Konfiguration, bereinigte `getprop` |
| [`tools/`](tools/) | `dexrefs.py`, ein DEX-Scanner ohne Abhängigkeiten |
| [`screenshots/`](screenshots/) | Bildschirmfotos vom Gerät |

## Schnellstart

```bash
# APK als System-App installieren (Root nötig)
scripts/install-system-app.sh N8-Client-1.43.0-android.apk
adb reboot

# Steuer-App bauen und starten
cd control_app && flutter build linux --release
./build/linux/x64/release/bundle/n8_poc_control
```

## Was bewusst nicht im Repo liegt

- **EDL-Voll-Backup** (1,4 GB, 37 Partitionen inkl. `rawprogram0.xml`): gerätespezifisch und zu groß. Liegt lokal unter `~/ym258-poc/backup/` und lässt sich mit dem Befehl aus dem [EDL-Workflow](docs/EDL-Workflow.md#3-voll-backup-nur-lesen-nichts-wird-verändert) neu erzeugen.
- **Gerootetes `boot.img`** und die Original-Bootanimation: enthalten Firmware des Herstellers. Lokal unter `~/ym258-poc/build/` bzw. `~/ym258-poc/stock-bootanimation.zip`.
- **Das EDL-Werkzeug** selbst: [bkerler/edl](https://github.com/bkerler/edl), Einrichtung im EDL-Workflow.
- **N8-Client-APKs**: gibt es in den Releases von [N8-Client](https://github.com/dhartmann1979/N8-Client/releases).
- **Zugangsdaten** (WLAN, Konten): nie.

## Handbuch

Bedienung am Gerät mit Bildern aller Ansichten: **[docs/Handbuch.md](docs/Handbuch.md)** (Tasten, Funk-Seite, Kanalwahl, die fünf Seiten, Mini-Menü, Untermenüs, Schoner und Sperre, Probleme).

| Funk-Seite | Kanalwahl | Menü | Schoner |
|---|---|---|---|
| ![](docs/screens/1.50.0/gross/01-funk-ruhe.png) | ![](docs/screens/1.50.0/gross/03-kanalwahl.png) | ![](docs/screens/1.50.0/gross/10-menue-1.png) | ![](docs/screens/1.50.0/gross/30-schoner.png) |

## Bildschirmfotos älterer Versionen

| Ohne Mini-Layout (1.38.0) | FRN-Konto (1.43.0) | Menü (1.43.0) | WLAN (1.43.0) |
|---|---|---|---|
| ![](screenshots/n8-client-1.38.0-ohne-minilayout.png) | ![](screenshots/n8-client-1.43.0-frn-konto.png) | ![](screenshots/n8-client-1.43.0-menue.png) | ![](screenshots/n8-client-1.43.0-wlan.png) |

Im WLAN-Bild sind die Netznamen unkenntlich gemacht.

## Achtung

Alles hier verändert die Firmware eines Funkgeräts. Vorher ein EDL-Voll-Backup ziehen. Wenn nur noch das abgespeckte Fastboot läuft: Ein-Aus-Knopf ~10 s halten.
