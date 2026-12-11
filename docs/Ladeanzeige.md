# Status-LED und Tastaturbeleuchtung (n8-chargeled)

`n8-chargeled` ist der **einzige** Schreiber für die rote/grüne LED und die Tastaturbeleuchtung. Den Funkstatus
bekommt er vom N8 Client (ab 1.73.0) über eine Datei, den Ladezustand aus dem Kernel.

| Zustand | Rot/Grün | Tastaturbeleuchtung |
|---|---|---|
| Senden (TX) | **rot** | – |
| Empfang (RX) | **grün** | – |
| Hinweis (Benachrichtigung) | **gelb** (rot+grün) blinkt 400 ms an / 1600 ms aus | – |
| Ruhe | aus (auch beim Laden – kein ELINK-Lade-Rot) | – |
| Tastendruck | – | voll an für „Nachleuchten“ (Standard 5 s), dann weich ausfaden (~1,2 s); `style=pulse`: hart aus. Wird das Display dunkler oder geht aus, startet das Ausfaden sofort |
| Netzteil dran, Akku lädt | – | **glimmt** (`style=glow`, Helligkeit `glow`) bzw. blinkt langsam (`style=pulse`, 0,6 s alle 3 s) |
| Netzteil dran, Akku voll | – | **leuchtet dauerhaft** |
| `keylight=0` | – | immer aus |

### Schnittstelle zum N8 Client

Datei `/data/data/de.dien8schicht.n8_client/files/n8-led`, eine Zeile (der Client schreibt atomar per tmp+rename,
bei jeder Änderung und sonst alle 5 s):

```
radio=tx|rx|idle|offline notify=0|1 key=<ms> test=<leer|tx|rx|notify|key> until=<ms> keylight=0|1 style=glow|pulse after=<ms> glow=<0..1> t=<ms>
```

ms = Unix-Zeit in Millisekunden. `key` = letzter Tastendruck im Client, `test`/`until` = LED-Test aus dem
Display-Menü bis `until`. Fehlt die Datei oder ist `t` älter als 15 s, gilt `radio=idle notify=0 test=`
(Darstellung: `keylight=1 style=glow after=5000 glow=0.18`). Der Dienst liest die Datei alle 50 ms.

Tastendrücke kommen zusätzlich direkt aus `/dev/input/event*` (EV_KEY, Wert 1), so geht das Tastenlicht auch, wenn
eine andere App vorne ist. (`input keyevent` aus der Shell geht nicht über evdev und wird dort nicht gesehen.)

Zum Test von Hand (als root):

```sh
F=/data/data/de.dien8schicht.n8_client/files/n8-led
echo "radio=tx notify=0 key=0 test= until=0 keylight=1 style=glow after=5000 glow=0.18 t=$(date +%s)000" > $F
# Achtung: $(( $(date +%s)*1000 )) läuft in der Geräte-Shell über (32 Bit) – „000“ anhängen
rm $F   # danach löschen, der Client legt sie selbst an
```

**Hinweis-LED auf dem ym_258:** Android 8.1 vergibt bei `ro.config.low_ram=true` keinen Benachrichtigungszugriff
(`cmd notification allow_listener` endet ohne Fehler, wirkt aber nicht). `notify=1` muss der Client daher aus eigenen
Hinweisen setzen; der `N8NotifyListener` kommt auf diesem Gerät nicht zum Zug.

## Wie es funktioniert

- Alle LEDs des ym_258 hängen an `soc:gpio-leds`, sie kennen nur **an/aus** (Helligkeit 1–255 ist gleich hell).
  Das Atmen ist deshalb Software-PWM mit 100 Hz und einer gammakorrigierten Kosinuskurve.
- Das macht ein kleines Programm `/system/bin/n8-chargeled` (4 KB, statisch, ohne libc, Quelltext
  [`scripts/chargeled/n8-chargeled.c`](../scripts/chargeled/n8-chargeled.c)). CPU-Last beim Atmen etwa 2–3 %.
- Gestartet wird es von `/system/etc/init/n8-chargeled.rc`:
  - im normalen Betrieb erst bei `sys.boot_completed=1`, also **nach** dem Boot. Es greift nur auf LEDs zu und nie in
    den Bootvorgang ein (Lehre aus der [Bootschleife](Bootschleife-RescueParty.md)).
  - im **Offmode-Charging** (Gerät aus, Kabel dran) über `on charger`.
- Rot, Grün und Tastenlicht: Kernel-Trigger `none`, die `brightness`-Dateien gehören `root` mit Modus `0644`.
  So können der Lights-HAL, die ELINK-Firmware (`android.ptt.*`-Empfänger und Lade-Rot in system_server) und Qmmi
  (Tastenlicht nach Tastendruck) nicht dazwischenschreiben. Besitzer, Modus und Trigger werden **jede Sekunde neu
  durchgesetzt** – auch wenn z. B. „Status-LED freigeben“ die Dateien auf `0666` gestellt hat. Der Offmode-Lader
  schreibt als root; Rot/Grün werden deshalb ebenfalls jede Sekunde neu gesetzt.
  (`chmod 0444` funktioniert hier nicht: bei sysfs darf dann auch root nicht mehr schreiben.)
- Solange das Kabel steckt, TX/RX/Hinweis aktiv ist oder das Tastenlicht läuft, hält das Programm den Wakelock
  `n8chargeled`, sonst bliebe das Muster stehen, sobald das Gerät schläft.

### „Voll“ erkennen

Der Linearlader (`qpnp-linear-charger`) meldet `status=Full` teils schon bei niedrigem Ladestand (gemessen:
„Full“ bei 28–41 % während der Akku lud). Deshalb gilt als voll: `capacity ≥ 100` oder `status=Full` **und**
`capacity ≥ 95`. Angeschlossen heißt `/sys/class/power_supply/usb/online = 1` (deckt Netzteil und PC ab).

## Bedienung

```sh
# Status / Protokoll
adb shell "su -c 'pidof n8-chargeled; dmesg | grep n8-chargeled'"
# vorübergehend abschalten (wirkt sofort, bleibt über Neustarts; nicht über Werksreset)
adb shell "su -c 'touch /data/local/tmp/n8-chargeled-off'"
# wieder einschalten
adb shell "su -c 'rm /data/local/tmp/n8-chargeled-off; start n8chargeled'"
```

Nach dem Abschalten bekommen die LEDs ihre Rechte zurück; die rote/grüne Anzeige kommt mit der nächsten
Akku-Änderung wieder.

## Installieren / Bauen

```sh
cd scripts/chargeled
clang --target=armv7a-linux-eabi -march=armv7-a -marm -Os -static -nostdlib -ffreestanding \
      -fno-stack-protector -fuse-ld=lld -Wl,-e,_start -o n8-chargeled n8-chargeled.c
adb shell mkdir -p /data/local/tmp/n8stage
adb push n8-chargeled n8-chargeled.rc install-on-device.sh /data/local/tmp/n8stage/
adb shell "su -c 'sh /data/local/tmp/n8stage/install-on-device.sh'"
```

Ohne Neustart sofort starten: `adb shell "su -c '/system/bin/n8-chargeled >/dev/null 2>&1 &'"`.
Das [N8-Mini-Android](../firmware/) enthält die Ladeanzeige ebenfalls. Da alles in `/system` liegt, übersteht es
einen Werksreset.

Entfernen: `rm /system/bin/n8-chargeled /system/etc/init/n8-chargeled.rc` (nach `mount -o rw,remount /system`),
vorher `n8-chargeled restore` ausführen.
