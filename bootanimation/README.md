# N8-PoC-Bootanimation

![Vorschau](n8-bootanim-preview.gif) ![Schleife](n8-loop-preview.gif)

160 × 128 px, 15 fps, dunkles N8-Design: blaues N8-Abzeichen, türkise Sendewellen, Schriftzug „N8-PoC“ / „Die N8schicht“.
`part0` läuft einmal als Intro und endet genau dort, wo `part1` beginnt. `part1` ist eine nahtlose Schleife (24 + 36 Bilder).

## Neu erzeugen

```bash
cd bootanimation
python3 generate.py            # braucht Pillow und DejaVuSans-Bold.ttf, schreibt frames/
cd frames && zip -0 -r ../n8-bootanimation.zip desc.txt part0 part1
```

Die ZIP **muss unkomprimiert** sein (`zip -0`), sonst zeigt Android nichts an.

## Installieren

```bash
adb push n8-bootanimation.zip /data/local/tmp/
adb shell su -c 'mount -o rw,remount /system'
adb shell su -c 'cp /system/media/bootanimation.zip /system/etc/bootanimation.stock.zip'   # Original sichern (einmalig)
adb shell su -c 'cp /data/local/tmp/n8-bootanimation.zip /system/media/bootanimation.zip'
adb shell su -c 'chmod 644 /system/media/bootanimation.zip; chcon u:object_r:system_file:s0 /system/media/bootanimation.zip'
```

Zurück zum Original: `/system/etc/bootanimation.stock.zip` wieder nach `/system/media/bootanimation.zip` kopieren.
Die Original-Animation des Herstellers liegt bewusst nicht im Repo; eine Kopie liegt auf dem Gerät und lokal unter `~/ym258-poc/stock-bootanimation.zip`.
