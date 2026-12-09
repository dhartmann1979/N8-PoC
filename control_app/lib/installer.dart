import 'dart:io';

import 'package:archive/archive.dart';

import 'adb.dart';

const _stage = '/data/local/tmp/n8inst';
const marker = '.n8-poc';

/// Eine von dieser App als System-App installierte Anwendung.
class SystemApp {
  final String dir; // Ordnername unter /system/app bzw. /system/priv-app
  final String base; // /system/app oder /system/priv-app
  final String? package;
  final String info; // Inhalt der Markierungsdatei
  SystemApp(this.dir, this.package, this.info, [this.base = '/system/app']);
}

/// Installiert APKs als System-App unter `/system/app/<Name>/`.
///
/// Der Hersteller-PackageManager blockiert normale Installationen
/// ("Restrict installation applications"), prüft aber beim Systemstart
/// nicht die System-Apps. Darum: APK + alle armeabi-v7a-Libs nach
/// `/system/app/<Name>/` (bzw. lib/arm/), SELinux-Kontext setzen, neu starten.
class Installer {
  final Adb adb;
  Installer(this.adb);

  /// Leitet aus dem Dateinamen einen Ordnernamen ab,
  /// z. B. "N8-Client-1.38.0-android.apk" -> "N8Client".
  static String suggestName(String path) {
    var base = path.split('/').last.replaceAll(RegExp(r'\.apk$'), '');
    base = base.replaceAll(RegExp(r'[-_ ]?v?\d+(\.\d+)+.*$'), '');
    base = base.replaceAll(RegExp(r'[-_ ]?(android|release|debug)$'), '');
    final clean = base.replaceAll(RegExp(r'[^A-Za-z0-9_]'), '');
    return clean.isEmpty ? 'App' : clean;
  }

  static bool validName(String n) => RegExp(r'^[A-Za-z0-9_]{1,40}$').hasMatch(n);

  Future<void> install(String apkPath, String name,
      void Function(String) log) async {
    if (!validName(name)) {
      throw 'Ungültiger Ordnername "$name" (nur Buchstaben, Ziffern, _)';
    }
    final apk = File(apkPath);
    log('Lese ${apk.path} …');
    final bytes = await apk.readAsBytes();
    final zip = ZipDecoder().decodeBytes(bytes);

    // Native Bibliotheken für die 32-Bit-ARM-CPU des Geräts suchen.
    final abis = <String>{};
    for (final f in zip.files) {
      final m = RegExp(r'^lib/([^/]+)/[^/]+\.so$').firstMatch(f.name);
      if (m != null) abis.add(m.group(1)!);
    }
    String? abi;
    if (abis.contains('armeabi-v7a')) {
      abi = 'armeabi-v7a';
    } else if (abis.contains('armeabi')) {
      abi = 'armeabi';
    } else if (abis.isNotEmpty) {
      throw 'Die APK enthält nur Bibliotheken für ${abis.join(', ')}. '
          'Das Gerät braucht armeabi-v7a (32-Bit ARM).';
    }

    final tmp = await Directory.systemTemp.createTemp('n8inst');
    try {
      final libDir = Directory('${tmp.path}/lib')..createSync();
      var libCount = 0;
      if (abi != null) {
        for (final f in zip.files) {
          if (f.isFile &&
              f.name.startsWith('lib/$abi/') &&
              f.name.endsWith('.so')) {
            File('${libDir.path}/${f.name.split('/').last}')
                .writeAsBytesSync(f.content as List<int>);
            libCount++;
          }
        }
      }
      log(abi == null
          ? 'Keine nativen Bibliotheken (reine Java/Kotlin-App).'
          : '$libCount Bibliotheken für $abi gefunden.');

      // Liegt die App schon privilegiert unter /system/priv-app (z. B. N8-Client
      // für Selbst-Updates ohne Rückfrage), dort ersetzen statt doppelt anzulegen.
      final existing = await adb.su(
          'for b in /system/priv-app /system/app; do if [ -d \$b/$name ]; then if [ -f \$b/$name/$marker ]; then echo OWN \$b; else echo FOREIGN \$b; fi; exit 0; fi; done; echo NONE');
      if (existing.contains('FOREIGN')) {
        throw '${existing.trim().split(' ').last}/$name gibt es schon und stammt nicht von dieser App '
            '(vermutlich eine Hersteller-App). Bitte anderen Namen wählen.';
      }
      final base = existing.contains('OWN /system/priv-app') ? '/system/priv-app' : '/system/app';
      if (existing.contains('OWN')) log('Ersetze vorhandene Version in $base/$name.');

      final ts = DateTime.now().toIso8601String();
      final script = '''
set -e
D=$base/$name
mount -o rw,remount /system
rm -rf "\$D"
mkdir -p "\$D/lib/arm"
cp $_stage/app.apk "\$D/$name.apk"
for f in $_stage/lib/*.so; do [ -e "\$f" ] && cp "\$f" "\$D/lib/arm/"; done
echo "${apk.path.split('/').last} $ts" > "\$D/$marker"
chown -R 0:0 "\$D"
find "\$D" -type d -exec chmod 755 {} +
find "\$D" -type f -exec chmod 644 {} +
chcon -R u:object_r:system_file:s0 "\$D"
touch "\$D"
rm -f /data/system/package_cache/*/$name* /data/dalvik-cache/arm/system@*app@$name@* 2>/dev/null || true
sync
mount -o ro,remount /system 2>/dev/null || true
rm -rf $_stage
echo N8INST_OK
''';
      File('${tmp.path}/install.sh').writeAsStringSync(script);

      log('Übertrage auf das Gerät …');
      await (adb.shell('rm -rf $_stage; mkdir -p $_stage/lib'));
      await _push(apk.path, '$_stage/app.apk');
      await _push('${tmp.path}/install.sh', '$_stage/install.sh');
      if (libCount > 0) await _push('${libDir.path}/.', '$_stage/lib/');

      log('Schreibe nach $base/$name (Root) …');
      final out = await adb.su('sh $_stage/install.sh');
      if (!out.contains('N8INST_OK')) {
        throw 'Installation fehlgeschlagen:\n$out';
      }
      log('Fertig. Die App wird nach einem Neustart des Geräts erkannt.');
    } finally {
      tmp.deleteSync(recursive: true);
    }
  }

  Future<void> _push(String from, String to) async {
    final r = await adb.run(['push', from, to]);
    if (r.exitCode != 0) throw 'adb push fehlgeschlagen: ${r.stderr}${r.stdout}';
  }


  /// Alle von dieser App installierten System-Apps.
  Future<List<SystemApp>> list() async {
    final out = await adb.su(
        'for d in /system/app/*/ /system/priv-app/*/; do [ -f "\$d$marker" ] && echo "\$d|\$(cat "\$d$marker")"; done; true');
    final pkgs = await adb.shell('pm list packages -f');
    final apps = <SystemApp>[];
    for (final line in out.split('\n')) {
      final i = line.indexOf('|');
      if (i < 0) continue;
      final path = line.substring(0, i).replaceAll(RegExp(r'/$'), '');
      final dir = path.split('/').last;
      final base = path.substring(0, path.length - dir.length - 1);
      String? pkg;
      for (final p in pkgs.split('\n')) {
        if (p.contains('$base/$dir/')) {
          pkg = p.substring(p.lastIndexOf('=') + 1).trim();
        }
      }
      apps.add(SystemApp(dir, pkg, line.substring(i + 1).trim(), base));
    }
    return apps;
  }

  Future<String> remove(String dir) async {
    if (!validName(dir)) throw 'Ungültiger Name';
    final out = await adb.su(
        'D=/system/app/$dir; [ -d "\$D" ] || D=/system/priv-app/$dir; [ -f "\$D/$marker" ] || { echo NOT_OWN; exit 1; }; '
        'mount -o rw,remount /system && rm -rf "\$D" && sync; '
        'mount -o ro,remount /system 2>/dev/null; echo REMOVED');
    if (!out.contains('REMOVED')) throw 'Entfernen fehlgeschlagen: $out';
    return 'Entfernt. Wirksam nach Neustart.';
  }

  /// Erteilt alle angeforderten Laufzeitberechtigungen, die Android 8.1 kennt.
  Future<String> grantAll(String pkg) async {
    final dump = await adb.shell('dumpsys package $pkg');
    final perms = <String>{};
    var inReq = false;
    for (final raw in dump.split('\n')) {
      final line = raw.trimRight();
      if (line.trim() == 'requested permissions:') {
        inReq = true;
        continue;
      }
      if (inReq) {
        final t = line.trim();
        if (t.isEmpty || t.endsWith(':') || !t.contains('.')) {
          inReq = false;
          continue;
        }
        perms.add(t.split(RegExp(r'[,\s]')).first);
      }
    }
    final ok = <String>[];
    for (final p in perms) {
      final r = await adb.shell('pm grant $pkg $p');
      if (r.trim().isEmpty) ok.add(p.split('.').last);
    }
    return ok.isEmpty
        ? 'Keine zusätzlichen Berechtigungen erteilt.'
        : 'Erteilt: ${ok.join(', ')}';
  }

  Future<String> launch(String pkg) => adb.shell(
      'monkey -p $pkg -c android.intent.category.LAUNCHER 1 2>&1 | tail -1');

  Future<String> stop(String pkg) => adb.shell('am force-stop $pkg');
}
