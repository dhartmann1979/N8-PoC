import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'adb.dart';
import 'screen_stream.dart';

/// Eine Taste des Funkgeräts. Wenn möglich wird sie über `sendevent` direkt
/// am echten Eingabegerät ausgelöst (verhält sich wie die Hardwaretaste,
/// inkl. Gedrückthalten). Sonst Rückfall auf `input keyevent`.
class HwKey {
  final String label;
  final String? device; // Name des Linux-Eingabegeräts
  final int? code; // Linux-Keycode
  final String? keycode; // Android-KEYCODE für den Rückfall
  final String? tooltip;
  const HwKey(this.label,
      {this.device, this.code, this.keycode, this.tooltip});
}

const kKeypad = 'soc:matrix_keypad@0';
const kRotary = 'soc:rotary';
const kGpio = 'gpio-keys';
const kPower = 'qpnp_pon';

/// Tasten, wie sie das ym_258 meldet (getevent -p).
class Keys {
  static const k1 = HwKey('1', device: kKeypad, code: 2);
  static const k2 = HwKey('2', device: kKeypad, code: 3);
  static const k3 = HwKey('3', device: kKeypad, code: 4);
  static const k4 = HwKey('4', device: kKeypad, code: 5);
  static const k5 = HwKey('5', device: kKeypad, code: 6);
  static const k6 = HwKey('6', device: kKeypad, code: 7);
  static const k7 = HwKey('7', keycode: 'KEYCODE_7');
  static const k8 = HwKey('8', device: kKeypad, code: 9);
  static const k9 = HwKey('9', device: kKeypad, code: 10);
  static const k0 = HwKey('0', device: kKeypad, code: 11);
  static const star = HwKey('*', device: kKeypad, code: 522);
  static const pound = HwKey('#', device: kKeypad, code: 523);
  static const select =
      HwKey('OK', device: kKeypad, code: 353, tooltip: 'KEY_SELECT / DPAD_CENTER');
  static const down =
      HwKey('▼', device: kKeypad, code: 108, tooltip: 'KEY_DOWN');
  static const up = HwKey('▲', keycode: 'KEYCODE_DPAD_UP', tooltip: 'DPAD_UP');
  static const back = HwKey('Zurück', keycode: 'KEYCODE_BACK');
  static const home = HwKey('Home', keycode: 'KEYCODE_HOME');
  static const f2 = HwKey('F2', device: kKeypad, code: 60);
  static const f3 = HwKey('F3', device: kKeypad, code: 61);
  static const f7 = HwKey('F7', device: kKeypad, code: 65);
  static const f8 = HwKey('F8', device: kKeypad, code: 66);
  static const sideF1 =
      HwKey('Seite F1', device: kGpio, code: 59, tooltip: 'gpio-keys KEY_F1');
  static const sideF7 =
      HwKey('Seite F7', device: kGpio, code: 65, tooltip: 'gpio-keys KEY_F7');
  static const chat =
      HwKey('Chat', device: kGpio, code: 216, tooltip: 'gpio-keys KEY_CHAT');
  static const k249 =
      HwKey('Taste 249', device: kGpio, code: 249, tooltip: 'gpio-keys 0x00f9');
  static const power = HwKey('Power', device: kPower, code: 116);
  static const rotUp = HwKey('Dreh ↻', device: kRotary, code: 115);
  static const rotDown = HwKey('Dreh ↺', device: kRotary, code: 114);
}

/// Hält Verbindung, Live-Bild und Eingabe für ein Gerät zusammen.
class DeviceController extends ChangeNotifier {
  final Adb adb = Adb();
  List<AdbDevice> devices = [];
  String? serial;
  String model = '';
  String status = 'Suche Gerät …';
  bool adbMissing = false;
  bool hasRoot = false;
  bool stayAwake = false;
  Map<String, String> inputNodes = {};

  final frame = ValueNotifier<ScreenFrame?>(null);
  final fps = ValueNotifier<double>(0);

  RootShell? _root;
  ScreenStream? _stream;
  Process? _touch;

  /// true, wenn der virtuelle Touchscreen (n8touch) auf dem Gerät läuft.
  bool touchReady = false;

  /// Ob das System das Feature android.hardware.touchscreen meldet.
  /// Ohne verwirft Activity.dispatchTouchEvent (ELINK-Firmware) jeden Touch.
  bool? touchFeature;
  Timer? _poll;
  bool _refreshing = false;

  bool get connected => serial != null;

  void init() {
    _poll = Timer.periodic(const Duration(seconds: 2), (_) => refresh());
    refresh();
  }

  @override
  void dispose() {
    _poll?.cancel();
    _teardown();
    super.dispose();
  }

  Future<void> refresh() async {
    if (_refreshing) return;
    _refreshing = true;
    try {
      try {
        devices = await adb.devices();
        adbMissing = false;
      } on ProcessException {
        adbMissing = true;
        status = 'adb nicht gefunden – bitte android-tools installieren';
        notifyListeners();
        return;
      }
      final online = devices.where((d) => d.online).toList();
      if (serial != null && !online.any((d) => d.serial == serial)) {
        _teardown();
        serial = null;
        status = 'Gerät getrennt – warte auf Neuverbindung …';
      }
      if (serial == null && online.isNotEmpty) {
        await select(online.first.serial);
      } else if (serial == null && online.isEmpty) {
        final other = devices.isNotEmpty ? ' (${devices.first.state})' : '';
        status = 'Kein Gerät per USB gefunden$other';
      }
      if (serial != null) {
        fps.value = _stream?.fps ?? 0;
        if (_stream != null && !_stream!.running) {
          await _stream!.start(); // Bildschleife nach Abbruch neu starten
        }
      }
      notifyListeners();
    } finally {
      _refreshing = false;
    }
  }

  Future<void> select(String s) async {
    _teardown();
    serial = s;
    adb.serial = s;
    model = devices
        .firstWhere((d) => d.serial == s,
            orElse: () => AdbDevice(s, 'device', '?'))
        .model;
    status = 'Verbinde mit $model …';
    notifyListeners();

    final sdk = int.tryParse(
            (await adb.shell('getprop ro.build.version.sdk')).trim()) ??
        27;
    final id = await adb.su('id');
    hasRoot = id.contains('uid=0');
    inputNodes = await _readInputNodes();
    touchFeature = (await adb.shell('pm list features'))
        .contains('feature:android.hardware.touchscreen');
    _root = RootShell(adb);
    _stream = ScreenStream(adb,
        headerSize: sdk >= 26 ? 16 : 12, onFrame: _onFrame);
    await _stream!.start();
    if (hasRoot) await _startTouch();
    status = hasRoot
        ? 'Verbunden: $model ($s)'
        : 'Verbunden: $model ($s) – ohne Root, Tasten nur eingeschränkt';
    notifyListeners();
  }

  void _onFrame(ScreenFrame f) {
    final old = frame.value;
    frame.value = f;
    old?.image.dispose();
  }

  void _teardown() {
    _touch?.stdin.writeln('q');
    _touch?.kill();
    _touch = null;
    touchReady = false;
    _stream?.stop();
    _stream = null;
    _root?.close();
    _root = null;
    final old = frame.value;
    frame.value = null;
    old?.image.dispose();
    fps.value = 0;
  }

  Future<Map<String, String>> _readInputNodes() async {
    final out = await adb.shell('getevent -p');
    final map = <String, String>{};
    String? node;
    for (final line in out.split('\n')) {
      final m = RegExp(r'add device \d+: (\S+)').firstMatch(line);
      if (m != null) node = m.group(1);
      final n = RegExp(r'name:\s+"(.*)"').firstMatch(line);
      if (n != null && node != null) map[n.group(1)!] = node;
    }
    return map;
  }

  /// Überträgt n8touch und startet es als Root. Es legt per uinput einen
  /// virtuellen Touchscreen an und nimmt Befehle über stdin entgegen.
  Future<void> _startTouch() async {
    try {
      final data = await rootBundle.load('assets/n8touch');
      final tmp = File('${Directory.systemTemp.path}/n8touch-$pid');
      await tmp.writeAsBytes(data.buffer.asUint8List());
      await adb.run(['push', tmp.path, '/data/local/tmp/n8touch']);
      await tmp.delete();
      await adb.shell('chmod 755 /data/local/tmp/n8touch');
      final size = RegExp(r'(\d+)x(\d+)').firstMatch(await adb.shell('wm size'));
      final w = size?.group(1) ?? '160', h = size?.group(2) ?? '128';
      final p = await adb
          .start(['shell', 'su', '-c', '/data/local/tmp/n8touch $w $h']);
      _touch = p;
      p.stderr.drain<void>();
      p.stdout.transform(utf8.decoder).listen((s) {
        if (s.contains('ready')) {
          touchReady = true;
          notifyListeners();
        }
      });
      p.exitCode.then((_) {
        if (identical(_touch, p)) {
          _touch = null;
          touchReady = false;
          notifyListeners();
        }
      });
    } catch (_) {
      touchReady = false;
    }
  }

  static const touchXml = '/system/etc/permissions/n8-touchscreen.xml';

  /// Legt eine Berechtigungsdatei an, die android.hardware.touchscreen
  /// meldet. ELINK hat das Feature in handheld_core_hardware.xml
  /// auskommentiert, wodurch alle Touch-Ereignisse verworfen werden.
  /// Wirksam nach Neustart; rückgängig durch Löschen der Datei.
  Future<bool> enableTouchFeature() async {
    const xml = '<?xml version="1.0" encoding="utf-8"?>\n'
        '<!-- N8-PoC: Touch-Eingaben zulassen (ELINK hat das Feature '
        'auskommentiert). Entfernen = Datei loeschen + Neustart. -->\n'
        '<permissions>\n'
        '    <feature name="android.hardware.touchscreen" />\n'
        '</permissions>\n';
    final tmp = File('${Directory.systemTemp.path}/n8-touchscreen-$pid.xml');
    await tmp.writeAsString(xml);
    await adb.run(['push', tmp.path, '/data/local/tmp/n8-touchscreen.xml']);
    await tmp.delete();
    final out = await adb.su('mount -o rw,remount /system && '
        'cp /data/local/tmp/n8-touchscreen.xml $touchXml && '
        'chmod 644 $touchXml && chcon u:object_r:system_file:s0 $touchXml && '
        'rm /data/local/tmp/n8-touchscreen.xml && sync && echo TOUCH_OK');
    return out.contains('TOUCH_OK');
  }

  void _touchCmd(String c) {
    try {
      _touch?.stdin.writeln(c);
    } catch (_) {}
  }

  void touchDown(int x, int y) => _touchCmd('d $x $y');
  void touchMove(int x, int y) => _touchCmd('m $x $y');
  void touchUp() => _touchCmd('u');

  // ---------------------------------------------------------------- Eingabe

  Future<void> _cmd(String c) async {
    if (serial == null) return;
    if (hasRoot && _root != null) {
      await _root!.send(c);
    } else {
      await adb.shell(c);
    }
  }

  Future<void> tap(int x, int y) => _cmd('input tap $x $y');

  Future<void> swipe(int x1, int y1, int x2, int y2, int ms) =>
      _cmd('input swipe $x1 $y1 $x2 $y2 $ms');

  String? _node(HwKey k) =>
      (k.device != null && hasRoot) ? inputNodes[k.device] : null;

  Future<void> keyDown(HwKey k) async {
    final n = _node(k);
    if (n != null && k.code != null) {
      await _cmd('sendevent $n 1 ${k.code} 1; sendevent $n 0 0 0');
    } else if (k.keycode != null) {
      await _cmd('input keyevent ${k.keycode}');
    }
  }

  Future<void> keyUp(HwKey k) async {
    final n = _node(k);
    if (n != null && k.code != null) {
      await _cmd('sendevent $n 1 ${k.code} 0; sendevent $n 0 0 0');
    }
  }

  Future<void> press(HwKey k) async {
    final n = _node(k);
    if (n != null && k.code != null) {
      await _cmd('sendevent $n 1 ${k.code} 1; sendevent $n 0 0 0; '
          'sendevent $n 1 ${k.code} 0; sendevent $n 0 0 0');
    } else if (k.keycode != null) {
      await _cmd('input keyevent ${k.keycode}');
    }
  }

  Future<void> sendText(String text) {
    final t = text.replaceAll(' ', '%s');
    return _cmd('input text ${Adb.quote(t)}');
  }

  Future<void> wake() => _cmd('input keyevent KEYCODE_WAKEUP');

  Future<void> setStayAwake(bool on) async {
    stayAwake = on;
    notifyListeners();
    await _cmd('svc power stayon ${on ? 'usb' : 'false'}');
    if (on) await wake();
  }

  Future<void> reboot() async {
    status = 'Starte Gerät neu …';
    _teardown();
    final s = serial;
    serial = null;
    notifyListeners();
    await Process.run(adb.adbPath, [if (s != null) ...['-s', s], 'reboot']);
  }

  /// Speichert das aktuelle Bild als PNG und liefert den Pfad.
  Future<String?> saveScreenshot() async {
    final f = frame.value;
    if (f == null) return null;
    final data = await f.image.toByteData(format: ui.ImageByteFormat.png);
    if (data == null) return null;
    final home = Platform.environment['HOME'] ?? '.';
    final dir = Directory('$home/Bilder/ym258');
    await dir.create(recursive: true);
    final ts = DateTime.now()
        .toIso8601String()
        .replaceAll(':', '-')
        .split('.')
        .first;
    final file = File('${dir.path}/ym258-$ts.png');
    await file.writeAsBytes(data.buffer.asUint8List());
    return file.path;
  }
}
