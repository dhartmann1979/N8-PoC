# Ladeanzeige über die Tastaturbeleuchtung

Statt der roten/grünen LED zeigt die Tastaturbeleuchtung den Ladezustand:

| Zustand | Anzeige |
|---|---|
| Netzteil/USB dran, Akku lädt | Tastaturbeleuchtung **atmet** (weich an und aus, ein Atemzug ≈ 3,2 s) |
| Netzteil/USB dran, Akku voll | Tastaturbeleuchtung **leuchtet dauerhaft** |
| kein Netzteil | keine Anzeige, Android steuert die Tastenbeleuchtung wieder wie gewohnt |
| rote/grüne LED | bleiben immer aus |

## Wie es funktioniert

- Alle LEDs des ym_258 hängen an `soc:gpio-leds`, sie kennen nur **an/aus** (Helligkeit 1–255 ist gleich hell).
  Das Atmen ist deshalb Software-PWM mit 100 Hz und einer gammakorrigierten Kosinuskurve.
- Das macht ein kleines Programm `/system/bin/n8-chargeled` (4 KB, statisch, ohne libc, Quelltext
  [`scripts/chargeled/n8-chargeled.c`](../scripts/chargeled/n8-chargeled.c)). CPU-Last beim Atmen etwa 2–3 %.
- Gestartet wird es von `/system/etc/init/n8-chargeled.rc`:
  - im normalen Betrieb erst bei `sys.boot_completed=1`, also **nach** dem Boot. Es greift nur auf LEDs zu und nie in
    den Bootvorgang ein (Lehre aus der [Bootschleife](Bootschleife-RescueParty.md)).
  - im **Offmode-Charging** (Gerät aus, Kabel dran) über `on charger`.
- Rot/Grün: Kernel-Trigger auf `none`, Helligkeit 0, und die `brightness`-Dateien gehören `root` statt `system`.
  So kann der Lights-HAL (ELINK-BatteryService, Benachrichtigungen) sie nicht mehr einschalten. Der Offmode-Lader
  schreibt als root, deshalb setzt das Programm Rot/Grün alle 50 ms wieder auf aus.
  (`chmod 0444` funktioniert hier nicht: bei sysfs darf dann auch root nicht mehr schreiben.)
- Solange das Kabel steckt, hält das Programm den Wakelock `n8chargeled`, sonst bliebe das Muster stehen, sobald
  das Gerät schläft. Ohne Kabel wird er freigegeben, das Programm prüft dann nur einmal pro Sekunde den Zustand.
- Während des Ladens gehört die Tastenbeleuchtung ebenfalls root, damit der PowerManager das Muster nicht stört.
  Ohne Kabel bekommt `system` sie zurück.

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
