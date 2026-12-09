// Rauchtest gegen ein echtes, per USB angeschlossenes ym_258.
// Läuft nur mit:  N8_DEVICE_TEST=1 flutter test test/device_smoke_test.dart
// Optional N8_TEST_APK=/pfad/N8Client.apk installiert diese APK neu als
// /system/app/N8Client (nur sinnvoll mit derselben Version, die schon drauf ist).
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:n8_poc_control/adb.dart';
import 'package:n8_poc_control/installer.dart';
import 'package:n8_poc_control/screen_stream.dart';

void main() {
  final enabled = Platform.environment['N8_DEVICE_TEST'] == '1';

  test('Live-Bild liefert Frames', () async {
    final adb = Adb();
    final devs = (await adb.devices()).where((d) => d.online).toList();
    expect(devs, isNotEmpty);
    adb.serial = devs.first.serial;
    await adb.shell('input keyevent KEYCODE_WAKEUP');
    var frames = 0;
    var w = 0, h = 0;
    final s = ScreenStream(adb, onFrame: (f) {
      frames++;
      w = f.width;
      h = f.height;
      f.image.dispose();
    });
    await s.start();
    await Future<void>.delayed(const Duration(seconds: 6));
    final fps = s.fps;
    s.stop();
    // ignore: avoid_print
    print('Frames: $frames, ${w}x$h, fps=${fps.toStringAsFixed(2)}');
    expect(frames, greaterThan(3));
    expect(w, 160);
    expect(h, 128);
  }, skip: !enabled, timeout: const Timeout(Duration(seconds: 30)));

  test('Installer: Liste und optional Neuinstallation', () async {
    final adb = Adb();
    adb.serial = (await adb.devices()).firstWhere((d) => d.online).serial;
    final inst = Installer(adb);
    final apk = Platform.environment['N8_TEST_APK'];
    if (apk != null) {
      // ignore: avoid_print
      await inst.install(apk, 'N8Client', print);
    }
    final apps = await inst.list();
    for (final a in apps) {
      // ignore: avoid_print
      print('${a.dir} -> ${a.package} (${a.info})');
    }
    expect(apps.map((a) => a.dir), contains('N8Client'));
  }, skip: !enabled, timeout: const Timeout(Duration(minutes: 3)));
}
