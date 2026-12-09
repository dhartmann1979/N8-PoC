# Gerätesteckbrief ELINK ym_258

| | |
|---|---|
| Gerät | ELINK **ym_258** PoC-Funkgerät (`ro.build.cust_proj=ym_258`, `ro.build.ptt_type=ANYPTT`) |
| SoC | Qualcomm MSM8909 (Snapdragon 210), ARMv7, **nur 32 Bit** (`armeabi-v7a`) |
| Android | 8.1.0 (SDK 27), Build `qcom/msm8909_512go/…:8.1.0/OPM1.171019.026`, Sicherheitspatch 2018-07-05 |
| Kernel | 3.18.71-perf (zImage mit angehängtem DTB) |
| RAM | 394 MB (`ro.config.low_ram=true`) |
| Display | 160 × 128 px, Dichte 120, **kein Touchscreen** |
| Bootloader | offen (`unlocked:yes`, `secure:no`, verifiedbootstate orange), SELinux permissive |
| Treble | ja, eigene `/vendor`-Partition |
| WLAN | WCN36xx, **nur 2,4 GHz** |

## Partitionen (Auszug)

| Name | Block | Größe |
|---|---|---|
| modem | mmcblk0p1 | 66 MB |
| boot | mmcblk0p5 | 32 MB |
| system | mmcblk0p6 | 900 MB |
| persist | mmcblk0p7 | 32 MB |
| recovery | mmcblk0p9 | 32 MB |
| aboot | mmcblk0p17 | 1 MB |
| vendor | mmcblk0p36 | 250 MB |
| userdata | mmcblk0p37 | 1,9 GB |

Vollständige Liste: [`device/dump/by-name.txt`](../device/dump/by-name.txt) und [`partitions.txt`](../device/dump/partitions.txt).

## Fastboot

Stark abgespeckt: `getvar` und `download` gehen, `boot`, `reboot`, `continue`, `oem *` und `reboot-edl` antworten mit „unknown command“.
Aus Fastboot kommt man nur heraus, indem man den **Ein-Aus-Knopf ~10 s hält**. Darum laufen Backup und Flashen über EDL (siehe [EDL-Workflow](EDL-Workflow.md)).

## Eingabegeräte

| Gerät | Funktion |
|---|---|
| `/dev/input/event0` | qpnp_pon (Power) |
| `/dev/input/event1` | Matrix-Tastenfeld: Ziffern (ohne 7), F2/F3/F7/F8, DOWN, SELECT, `*`, `#` |
| `/dev/input/event2` | Drehregler |
| `/dev/input/event3` | gpio-keys (Seitentasten) |

## Geräte-Dumps

[`device/dump/`](../device/dump/) enthält `fstab.qcom`, `recovery.fstab`, `mounts.txt`, die Partitionsliste, `version.txt`,
die Kernel-Konfiguration (`config.gz`) und `getprop.txt`. Aus `getprop.txt` wurden Seriennummer, Mobilfunk- und Netzwerkdaten entfernt.
