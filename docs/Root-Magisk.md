# Root mit Magisk v31.1

## Warum nicht der normale Magisk-Weg?

- `magiskboot` scheitert am Kernel dieses Geräts (zImage mit angehängtem DTB, „invalid gzip header“).
- Die Magisk-App lässt sich wegen der Install-Sperre nicht installieren. Ohne App lehnt MagiskSU jede `su`-Anfrage der ADB-Shell ab.

## Vorgehen

1. **boot sichern** per EDL (`edl.py r boot boot.bin --memory=emmc`, siehe [EDL-Workflow](EDL-Workflow.md)).
2. **Entpacken** auf dem PC mit `unpack_bootimg` → Stock-Kernel + Ramdisk + cmdline.
3. **Nur die Ramdisk patchen**, auf dem Gerät (Arbeitsordner `/data/local/tmp/mpatch`) mit `magiskboot cpio`:
   `init` → `magiskinit`, `overlay.d/sbin/magisk.xz` und `init-ld.xz` hinzufügen, `patch`, `backup`.
4. **su für die ADB-Shell freischalten:** In die Ramdisk kommen [`root/grantsu.sh`](../root/grantsu.sh) (als `/grantsu.sh`)
   und der Dienst aus [`root/init.rc.snippet`](../root/init.rc.snippet) am Ende von `/init.rc`.
   Er setzt nach dem Booten in der Magisk-Datenbank eine dauerhafte Freigabe für UID 2000 (shell).
   Wichtig: `seclabel u:r:magisk:s0` ist auf 8.1 Pflicht, sonst registriert init den Dienst gar nicht. Log: `/data/local/tmp/grantsu.log`.
5. **Neu packen** auf dem PC mit `mkbootimg` und dem **unveränderten Stock-Kernel**:

   ```bash
   mkbootimg --kernel kernel --ramdisk ramdisk.patched.gz --cmdline "<cmdline aus unpack_bootimg>" \
     --base 0x80000000 --kernel_offset 0x00008000 --ramdisk_offset 0x01000000 \
     --second_offset 0x00f00000 --tags_offset 0x00000100 --pagesize 2048 \
     --os_version 8.1.0 --os_patch_level 2018-07 --header_version 0 -o boot-magisk-su.img
   ```

6. **Schreiben** per EDL: `edl.py w boot boot-magisk-su.img --memory=emmc`, danach Ein-Aus ~10 s.
   Der offene Bootloader prüft AVB nicht, das unsignierte Image bootet.

Ergebnis: `adb shell su -c id` → `uid=0(root)`, auch nach jedem Neustart.

Das gerootete Image (`boot-magisk-su.img`) liegt lokal unter `~/ym258-poc/build/` und ist **nicht im Repo**, weil es Kernel und Ramdisk des Herstellers enthält.

## Was nicht ging

- **Magisk-Module (Overlay)** werden auf diesem 3.18-Kernel nicht eingehängt. Änderungen an `/system` erfolgen deshalb direkt (`mount -o rw,remount /system`); rückgängig über Root oder das `system.bin`-Backup.
- `mount -o ro,remount /system` schlägt still fehl, `/system` bleibt bis zum Neustart beschreibbar.
