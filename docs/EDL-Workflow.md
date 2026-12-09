# ELINK ym_258 (MSM8909) – EDL-Workflow

Ersetzt TWRP: Voll-Backup, Wiederherstellung und Flashen über den Qualcomm-EDL-Modus (9008).
Das Gerät ist „unfused" (Secure Boot aus), daher akzeptiert es den generischen msm8909-Loader.

Werkzeug: [`edl` von bkerler](https://github.com/bkerler/edl) (nicht im Repo enthalten, wird lokal eingerichtet).
Dauerhaft eingerichtet wird es so (einmalig):

```bash
git clone --depth 1 https://github.com/bkerler/edl.git ~/ym258-poc/edl-tool
cd ~/ym258-poc/edl-tool && git submodule update --init --recursive
python3 -m venv ~/ym258-poc/edlvenv
~/ym258-poc/edlvenv/bin/pip install -r requirements.txt
```

Aufruf immer als: `~/ym258-poc/edlvenv/bin/python ~/ym258-poc/edl-tool/edl.py <befehl> --memory=emmc`

## 1. In den EDL-Modus

Aus laufendem Android (USB-Debugging an):

```bash
adb reboot edl
```

Prüfen (muss `05c6:9008` zeigen):

```bash
lsusb | grep 9008
```

**Zurück nach Android:** Ein-Aus-Knopf ~10 s halten. (Der Bootloader kann nicht per PC neu gestartet werden.)

## 2. Partitionstabelle anzeigen (Verbindungstest, nur lesen)

```bash
~/ym258-poc/edlvenv/bin/python ~/ym258-poc/edl-tool/edl.py printgpt --memory=emmc
```

## 3. Voll-Backup (nur lesen, nichts wird verändert)

Alle Partitionen außer den großen Nutzdaten:

```bash
~/ym258-poc/edlvenv/bin/python ~/ym258-poc/edl-tool/edl.py rl ~/ym258-poc/backup \
  --memory=emmc --skip=userdata,cache --genxml
```

Einzelne Partition lesen (z. B. boot):

```bash
~/ym258-poc/edlvenv/bin/python ~/ym258-poc/edl-tool/edl.py r boot ~/ym258-poc/backup/boot.bin --memory=emmc
```

Das Werks-Backup des PoC-Geräts liegt **nicht im Repo** (1,4 GB, 37 Partitionen inkl. `rawprogram0.xml`, gerätespezifische Images), sondern lokal unter `~/ym258-poc/backup/`. Mit dem Befehl oben lässt es sich jederzeit neu erzeugen.

## 4. Flashen / Schreiben

Einzelne Partition schreiben (Beispiel: boot zurückspielen):

```bash
~/ym258-poc/edlvenv/bin/python ~/ym258-poc/edl-tool/edl.py w boot ~/ym258-poc/backup/boot.bin --memory=emmc
```

Allgemein: `w <partitionsname> <datei> --memory=emmc`
Gängige Namen: `boot`, `recovery`, `system`, `vendor`, `modem`, `persist`, `aboot`.

## 5. Notfall – Gerät wiederherstellen

Startet das Gerät nach einem Flash nicht mehr: einfach in EDL (bei diesem Gerät meist per Werks-/Testpunkt oder weil es von selbst in 9008 landet) und die Originale zurückschreiben:

```bash
# Original-boot zurück
~/ym258-poc/edlvenv/bin/python ~/ym258-poc/edl-tool/edl.py w boot ~/ym258-poc/backup/boot.bin --memory=emmc
# Original-system zurück
~/ym258-poc/edlvenv/bin/python ~/ym258-poc/edl-tool/edl.py w system ~/ym258-poc/backup/system.bin --memory=emmc
```

Danach Ein-Aus-Knopf ~10 s halten, um nach Android zu starten.

## 6. Was auf diesem Gerät bereits eingerichtet ist

- **Root:** Magisk v31.1. Gerootetes boot: `~/ym258-poc/build/boot-magisk-su.img`. Die ADB-Shell hat dauerhaft `su` (ein Boot-Dienst setzt die Freigabe).
- **N8-Client:** als System-App in `/system/app/N8Client` (umgeht die Install-Sperre). Alle 16 nativen Libs liegen in `/system/app/N8Client/lib/arm/`.
- **Bootanimation:** `/system/media/bootanimation.zip` (N8-PoC, 160×128). Original: `/system/etc/bootanimation.stock.zip`.
- **Zello (com.loudtalks / „Anyptt"):** entfernt.

## Wichtige Gerätedaten

- SoC MSM8909 (Snapdragon 210), 32-bit, Android 8.1, 160×128, 394 MB RAM.
- Bootloader offen, Fastboot stark abgespeckt (nur `getvar`/`download`, kein `boot`/`reboot`/`flash`-Test).
- boot = mmcblk0p5, recovery = p9, system = p6, vendor = p36, userdata = p37.
