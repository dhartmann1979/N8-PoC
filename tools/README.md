# Werkzeuge

**`dexrefs.py`**: kleiner DEX-Scanner ohne Abhängigkeiten. Sucht in `.jar`/`.vdex`/`.dex`-Dateien nach Methoden und deren Referenzen (Strings, Felder, Aufrufe). Damit wurde die Touch-Sperre in ELINKs Framework (`isDeviceTouch()`) gefunden, ohne baksmali/jadx.

```bash
# Welche Methoden referenzieren isDeviceTouch?
python3 dexrefs.py refs isDeviceTouch services.jar boot-framework.vdex
# Methode disassemblieren
python3 dexrefs.py name 'Activity;->dispatchTouchEvent' boot-framework.vdex
```
