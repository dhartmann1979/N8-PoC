# Handbuch: N8-Client auf dem ELINK YM-258

Stand: **N8-Client 1.50.0** als fest eingebaute System-App auf dem ELINK YM-258 (Android 8.1, Display 160 × 128 Pixel,
ohne Touch). Alle Bilder sind echte Bildschirmfotos vom Gerät (9. Dezember 2026). Netznamen und E-Mail-Adresse sind
unkenntlich gemacht.

Diese Anleitung erklärt die Bedienung am Gerät. Wie der Client aufs Gerät kommt, steht in [System-App](System-App.md),
[Selbst-Update](Selbst-Update.md) und unter [`firmware/`](../firmware/).

**Inhalt**

1. [Das Wichtigste in Kürze](#1-das-wichtigste-in-kürze)
2. [Tasten](#2-tasten)
3. [Die Funk-Seite](#3-die-funk-seite)
4. [Kanal wechseln](#4-kanal-wechseln)
5. [Die fünf Seiten](#5-die-fünf-seiten)
6. [Das Mini-Menü](#6-das-mini-menü)
7. [Untermenüs](#7-untermenüs)
8. [Bildschirmschoner und Sperre](#8-bildschirmschoner-und-sperre)
9. [Einstellungen am Rechner (CPS)](#9-einstellungen-am-rechner-cps)
10. [Probleme und Lösungen](#10-probleme-und-lösungen)

---

## 1. Das Wichtigste in Kürze

- Das Gerät startet direkt in den **N8-Client**. Er ist der Startbildschirm, es gibt kein Android-Menü dazwischen.
- Der Client läuft im **Vollbild**: Die Android-Statusleiste ist ausgeblendet, oben steht die eigene Statuszeile des Clients.
- **Senden:** PTT-Taste drücken und halten, sprechen, loslassen.
- **OK** öffnet das Menü, **▲ ▼** (oder der Drehknopf) wählen den Kanal, **◀ ▶** blättern durch die Seiten.
- Nach 2 Minuten ohne Taste startet der Bildschirmschoner. Jede Taste, Empfang oder Senden weckt ihn. Die Taste, die
  weckt, löst nichts aus.

## 2. Tasten

Das YM-258 hat keinen Touchscreen. Alles geht über Tasten:

| Taste | Wirkung |
|---|---|
| **PTT** (seitlich) | Senden, solange gedrückt. Auch bei gesperrtem Gerät |
| **OK** (Mitte) | Menü öffnen, im Menü auswählen, Kanalwahl bestätigen |
| **▲ ▼** / **Drehknopf** | Auf der Funk-Seite: Kanal wählen. In Listen und Menüs: Zeile wechseln |
| **◀ ▶** | Seiten wechseln (Funk → Gehört → Kanäle → Stationen → Info) |
| **Ziffern 1–5** | Seite direkt aufrufen |
| **\*** | Status |
| **Zurück** (rechter Softkey) | Menü oder Untermenü verlassen, Kanalwahl abbrechen |

Die Softkey-Zeile unten zeigt immer, was die beiden Tasten gerade tun, zum Beispiel *OK Menü · \* Status* oder
*Wählen · Zurück*.

## 3. Die Funk-Seite

Das ist die Hauptansicht. Hier verbringt das Gerät die meiste Zeit.

<img src="screens/1.50.0/gross/01-funk-ruhe.png" width="480" alt="Funk-Seite in Ruhe">

Von oben nach unten:

| Bereich | Bedeutung |
|---|---|
| **zZz** (Kästchen oben links) | Zustand: **zZz** = Ruhe, **RX** (grün) = Empfang, **TX** (rot) = Senden, **AUS** = nicht verbunden, **···** = verbindet |
| **Balken** | Verbindungsgüte zum Server |
| **FRN QRV** | Protokoll und Betriebsart: **QRV** = bereit, **QRL** = beschäftigt, **QRT** = nicht da |
| **Akku und Uhr** | Ladezustand in Prozent und Uhrzeit, rechts oben |
| **Auf der NachtSchicht · 5/5** | Server bzw. Kanalgruppe und die Position des Kanals in der Liste |
| **5 Test** | Kanalnummer (blau) und Kanalname, groß |
| **3 Stationen im Kanal** | Wie viele Stationen gerade im Kanal sind |
| **QRV · VOL 100** | Betriebsart und Lautstärke als Kästchen |
| **Zuletzt …** | Wer zuletzt gesprochen hat und wann („vor 14 min“, „jetzt“) |
| **VP** | Voice-Pegel: Lautstärke der Sprache von 1 bis 9 und darüber. FRN kennt keine Feldstärke, darum zeigt der Client den Sprachpegel statt eines S-Meters. Der Wert steht groß rechts |
| **OK Menü · \* Status · 1/5** | Softkeys und die Seitennummer |

Bei Empfang erscheint das Rufzeichen des Sprechers groß mit Name und Ort, beim Senden das eigene Rufzeichen, **SPRICHT**
in Rot, die Sendedauer und die Restzeit bis zur Zeitbegrenzung.

### Hinweiszeile

<img src="screens/1.50.0/gross/02-funk-hinweis.png" width="480" alt="Funk-Seite mit gelbem Hinweis">

Fehlt eine Berechtigung oder gibt es ein Update, steht in Ruhe eine **gelbe Zeile** in der Mitte, zum Beispiel
*! Mikrofon · Menü* oder *Update 1.52.0 · Menü › System*. Der Hinweis sagt, wo es weitergeht: hier unter
*Menü → Berechtigungen* (siehe [7.3](#73-berechtigungen)).

## 4. Kanal wechseln

<img src="screens/1.50.0/gross/03-kanalwahl.png" width="480" alt="Kanalwahl mit Rückfrage">

Auf der Funk-Seite **▲ ▼** drücken oder den Drehknopf drehen. Oben steht **KANALWAHL**, darunter der gewählte Kanal
mit der Zahl der Stationen. Unten fragt der Client *Kanal wechseln?*:

- **OK** wechselt in den Kanal.
- **Nein** (rechter Softkey) bricht ab, das Gerät bleibt im alten Kanal.
- Ohne Taste bricht die Kanalwahl nach ein paar Sekunden von selbst ab.

Alternativ geht es über die Seite *Kanäle* (siehe unten) oder *Menü → Kanal wechseln*.

## 5. Die fünf Seiten

Mit **◀ ▶** oder den Ziffern 1–5 blättert man durch die Seiten. Die Funk-Seite ist immer die erste. Welche Seiten es
gibt und in welcher Reihenfolge, lässt sich am Rechner in der CPS einstellen.

| | |
|---|---|
| <img src="screens/1.50.0/gross/04-seite-gehoert.png" width="320" alt="Seite Gehört"> | **2 · Zuletzt gehört.** Die letzten Durchgänge mit Rufzeichen, Dauer und Uhrzeit. ▼ (blau) = empfangen, ▲ (rot) = selbst gesendet. |
| <img src="screens/1.50.0/gross/05-seite-kanaele.png" width="320" alt="Seite Kanäle"> | **3 · Kanäle.** Alle Kanäle des Servers mit der Zahl der Stationen. Der aktuelle Kanal ist markiert. ▲ ▼ wählen, **OK** wechselt. |
| <img src="screens/1.50.0/gross/06-seite-stationen.png" width="320" alt="Seite Stationen"> | **4 · Stationen.** Wer im Kanal ist: Rufzeichen und Ort, Server-Stationen sind gekennzeichnet. |
| <img src="screens/1.50.0/gross/07-seite-info.png" width="320" alt="Seite Info"> | **5 · Info.** Eigene Station, Server, Kanal, Durchgänge und Sendezeit heute, WLAN und weitere Werte. |

Der rechte Softkey **Funk** springt von jeder Seite zurück zur Funk-Seite.

## 6. Das Mini-Menü

**OK** auf der Funk-Seite öffnet das Menü. ▲ ▼ wählen, **OK** (Softkey *Wählen*) führt aus, **Zurück** schließt.
Oben rechts steht die Position (*1/16*). Einträge mit Schalter ändern sich bei jedem **OK** (zum Beispiel
*Vollbild: Auto → Immer → Nie*).

| | |
|---|---|
| <img src="screens/1.50.0/gross/10-menue-1.png" width="320" alt="Menü Seite 1"> | <img src="screens/1.50.0/gross/11-menue-2.png" width="320" alt="Menü Seite 2"> |
| <img src="screens/1.50.0/gross/12-menue-3.png" width="320" alt="Menü Seite 3"> | <img src="screens/1.50.0/gross/13-menue-4.png" width="320" alt="Menü Seite 4"> |

| Nr. | Eintrag | Wirkung |
|---|---|---|
| 1 | **Trennen / Verbinden** | Verbindung zum Server trennen bzw. herstellen |
| 2 | **Kanal wechseln** | Kanalliste öffnen |
| 3 | **Betriebsart: QRV** | Schaltet QRV → QRL → QRT (bereit, beschäftigt, nicht da) |
| 4 | **Lautstärke 100 %** | Wiedergabelautstärke |
| 5 | **Apps** | Andere Apps des Geräts starten, auch die Android-Einstellungen |
| 6 | **Startbildschirm: aktiv** | Ob der N8-Client der Startbildschirm des Geräts ist |
| 7 | **FRN-Konto** | Rufzeichen, Name, E-Mail, Passwort, Ort, Land |
| 8 | **WLAN** | WLAN-Netze suchen, verbinden, WLAN aus- und einschalten |
| 9 | **Berechtigungen** | Prüft alle Rechte; die Zahl in Klammern nennt fehlende |
| 10 | **System & Update** | Version, Update prüfen und installieren, Geräte-Infos |
| 11 | **Vollbild: Auto** | Android-Statusleiste ausblenden: *Auto* (auf PoC-Geräten an), *Immer*, *Nie* |
| 12 | **Schoner: 2 min** | Zeit bis zum Bildschirmschoner: aus, 30 s, 1, 2, 5, 10 min |
| 13 | **Schoner-Stil: Uhr** | *Uhr*, *zZz* oder *Schwarz* |
| 14 | **Sperre: aus** | *aus*, *OK lang* oder *PIN* (siehe [8](#8-bildschirmschoner-und-sperre)) |
| 15 | **Volle Ansicht** | Wechselt in die normale Oberfläche des Clients (gedacht für Geräte mit Touch) |
| 16 | **Schließen** | Menü schließen |

Bei eingeschalteter Sperre kommen *PIN ändern* und *Jetzt sperren* dazu.

## 7. Untermenüs

### 7.1 Apps

<img src="screens/1.50.0/gross/20-apps.png" width="480" alt="Apps">

Liste der installierten Apps. **OK** startet die gewählte App. Ganz oben stehen die **Android-Einstellungen**. Zurück
in den Client geht es mit Zurück bzw. Home, da der Client der Startbildschirm ist.

### 7.2 FRN-Konto und WLAN

| | |
|---|---|
| <img src="screens/1.50.0/gross/21-frn-konto.png" width="320" alt="FRN-Konto"> | <img src="screens/1.50.0/gross/22-wlan.png" width="320" alt="WLAN"> |

**FRN-Konto:** Die Zugangsdaten für den FRN-Server. Ohne Tastatur ist die Eingabe am Gerät mühsam. Einfacher geht es
am Rechner über die CPS (siehe [9](#9-einstellungen-am-rechner-cps)).

**WLAN:** Oben das verbundene Netz mit Signalstärke, darunter *WLAN ausschalten*, *Netze suchen* und die bekannten
Netze. Wichtig: Das YM-258 kann **nur 2,4 GHz**. Netze im 5-GHz-Band tauchen nicht auf (siehe [WLAN](WLAN.md)). Die
Netzsuche braucht unter Android 8.1 die Standort-Berechtigung und den eingeschalteten Standortdienst.

### 7.3 Berechtigungen

<img src="screens/1.50.0/gross/23-berechtigungen.png" width="480" alt="Berechtigungen">

Alle Prüfpunkte mit ✓ (in Ordnung) oder ! (fehlt): Mikrofon, Standort (für die WLAN- und Bluetooth-Suche),
Standortdienst, Bluetooth, Akku-Optimierung, Updates installieren und weitere. **Alles beheben** oben versucht alle
offenen Punkte, **OK** auf einem einzelnen Punkt behebt nur diesen. Ist alles grün, heißt der oberste Eintrag
*Neu prüfen*.

Auf dem YM-258 setzt das Firmware-Skript `n8-setup.sh` die Rechte bei jedem Start. Sollte trotzdem etwas fehlen, geht
es per ADB:

```bash
adb shell pm grant de.dien8schicht.n8_client android.permission.RECORD_AUDIO
adb shell settings put secure location_providers_allowed +gps
```

### 7.4 System & Update

| | |
|---|---|
| <img src="screens/1.50.0/gross/24-system-1.png" width="320" alt="System & Update, oben"> | <img src="screens/1.50.0/gross/25-system-2.png" width="320" alt="System & Update, weiter unten"> |

- **Auf Update prüfen** fragt GitHub nach der neuesten Version. Gibt es eine, folgen *Update laden* und *Installieren*.
- **Version / Neueste:** installierte und neueste Version.
- **Status:** Ergebnis der letzten Prüfung.
- **Auto-Update:** **OK** schaltet um. Ist es an, prüft der Client selbst und meldet ein Update in der Hinweiszeile.
- Darunter: Gerät (*ELINK ym_258*), Android-Version, Display (*160×128 120dpi*), PoC-Erkennung, Akku, Berechtigungen.
  Auf dem N8-Mini-Android steht hier zusätzlich *Firmware: N8-Mini-Android*.

Das Update installiert der Client selbst (Whitelist und priv-app, siehe [Selbst-Update](Selbst-Update.md)).

## 8. Bildschirmschoner und Sperre

<img src="screens/1.50.0/gross/30-schoner.png" width="480" alt="Bildschirmschoner im Stil Uhr">

Nach der eingestellten Zeit ohne Taste (Standard 2 min) zeigt das Gerät den Schoner. Im Stil **Uhr**: große Uhrzeit,
Datum, darunter Zustand, Kanal und Akku. Der Schoner wandert jede Minute ein Stück, damit sich nichts einbrennt.
Stile: *Uhr*, *zZz* oder *Schwarz*.

**Sperre** (*Menü → Sperre*): Der Schoner kann das Gerät zugleich sperren, sobald er startet, wenn das Display ausgeht
oder über *Menü → Jetzt sperren*.

| Art | Entsperren |
|---|---|
| **aus** (Standard) | Keine Sperre, jede Taste weckt |
| **OK lang** | **OK** 1,2 s halten, bis der Balken voll ist |
| **PIN** | 4 Ziffern mit dem Drehknopf bzw. ▲ ▼ und **OK** oder mit den Zifferntasten. Nach 5 Fehlversuchen 30 s Pause |

**PTT und Empfang bleiben auch gesperrt frei.** Gesperrt sind Menü, Kanalwahl, Drehknopf und belegte Tasten. Die PIN
wird beim ersten Umschalten auf *PIN* festgelegt und lässt sich unter *PIN ändern* neu setzen.

## 9. Einstellungen am Rechner (CPS)

Was am Gerät mühsam ist, geht am Rechner: Im N8-Client auf dem PC unter **Programmieren** (CPS) das Gerät per USB
verbinden. Dort lassen sich alle Einstellungen, das FRN-Konto und die **Mini-Ansicht** setzen: welche Seiten es gibt
und in welcher Reihenfolge, welche Bausteine die Funk-Seite zeigt, Bildschirmschoner und Sperre. Eine Live-Vorschau in
160 × 128 zeigt Bereit, Empfang, Senden, Schoner und Sperre. Beim Verbinden meldet das Gerät kurz
*Gerät programmieren: … verbunden (USB)*.

Zur Fernbedienung (Live-Bild, Tasten, APK-Installation) gibt es außerdem die Steuer-App in
[`control_app/`](../control_app/).

## 10. Probleme und Lösungen

| Problem | Lösung |
|---|---|
| Gelber Hinweis *! Mikrofon · Menü* | *Menü → Berechtigungen → Alles beheben*, sonst per ADB freigeben (siehe [7.3](#73-berechtigungen)) |
| Oben **AUS**, *Abgelehnt*, *OFFLINE* | Der Server hat die Anmeldung abgelehnt. Beim Test trat das auf, als der Client zusätzlich über den App-Starter (`monkey`/Launcher) gestartet wurde, während er schon als Startbildschirm lief. Den Client einmal beenden (`adb shell am force-stop de.dien8schicht.n8_client`) und mit der Home-Taste neu starten. Sonst unter *FRN-Konto* die Zugangsdaten prüfen |
| WLAN-Netz fehlt in der Liste | Nur 2,4 GHz wird unterstützt. Standortdienst muss an sein |
| Display bleibt schwarz | Der Schoner im Stil *Schwarz* oder das Display ist aus: eine beliebige Taste drücken |
| Gerät hängt beim Start | Siehe [Bootschleife-RescueParty](Bootschleife-RescueParty.md) und den Notfall-Helfer `scripts/ym258-rescue.sh` |
