# WLAN per Shell einrichten (Android 8.1)

- Der WLAN-Chip (WCN36xx) kann **nur 2,4 GHz**. Bei Dualband-Routern mit getrennten Namen das 2,4-GHz-Netz wählen.
- Auf 8.1 gibt es weder `cmd wifi connect-network` noch `wpa_cli`. Seit N8-Client 1.43.0 geht es bequem über dessen WLAN-Seite (Menüpunkt 6).

## Von Hand über den Config-Store

1. `/data/misc/wifi/WifiConfigStore.xml` als root holen und im Block `NetworkList` ein `<Network>` ergänzen
   (`ConfigKey` im Format `"<SSID>"WPA_PSK`, `SSID` und `PreSharedKey` jeweils mit Anführungszeichen).
2. Zurückschreiben und **zwingend** Rechte und SELinux-Kontext setzen, sonst kann der WLAN-Dienst die Datei beim Booten nicht lesen und überschreibt sie mit einem leeren Store:

   ```bash
   adb shell su -c 'chown system:system /data/misc/wifi/WifiConfigStore.xml'
   adb shell su -c 'chmod 0600 /data/misc/wifi/WifiConfigStore.xml'
   adb shell su -c 'chcon u:object_r:wifi_data_file:s0 /data/misc/wifi/WifiConfigStore.xml'
   adb reboot   # 8.1 liest den Store nur beim Booten
   ```

Zugangsdaten gehören nicht ins Repo.
