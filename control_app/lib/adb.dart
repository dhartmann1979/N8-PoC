import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// Ein per `adb devices -l` gefundenes Gerät.
class AdbDevice {
  final String serial;
  final String state;
  final String model;
  const AdbDevice(this.serial, this.state, this.model);

  bool get online => state == 'device';
}

/// Dünne Hülle um das `adb`-Kommandozeilenwerkzeug.
class Adb {
  final String adbPath;
  String? serial;

  Adb({this.adbPath = 'adb'});

  List<String> _args(List<String> args) =>
      [if (serial != null) ...['-s', serial!], ...args];

  Future<ProcessResult> run(List<String> args) => Process.run(
        adbPath,
        _args(args),
        stdoutEncoding: utf8,
        stderrEncoding: utf8,
      );

  Future<Process> start(List<String> args) =>
      Process.start(adbPath, _args(args));

  /// Führt einen Shell-Befehl als Shell-Benutzer aus und liefert stdout+stderr.
  Future<String> shell(String cmd) async {
    final r = await run(['shell', cmd]);
    return '${r.stdout}${r.stderr}';
  }

  /// Führt einen Befehl als Root (Magisk-su) aus.
  Future<String> su(String cmd) async {
    final r = await run(['shell', 'su', '-c', _quote(cmd)]);
    return '${r.stdout}${r.stderr}';
  }

  Future<List<AdbDevice>> devices() async {
    final r = await Process.run(adbPath, ['devices', '-l'],
        stdoutEncoding: utf8);
    final out = <AdbDevice>[];
    for (final line in (r.stdout as String).split('\n').skip(1)) {
      final parts = line.trim().split(RegExp(r'\s+'));
      if (parts.length < 2) continue;
      final model = parts
          .firstWhere((p) => p.startsWith('model:'), orElse: () => 'model:?')
          .substring(6);
      out.add(AdbDevice(parts[0], parts[1], model));
    }
    return out;
  }

  /// Quoting für einen String, der durch die Geräte-Shell geht.
  static String _quote(String s) => "'${s.replaceAll("'", "'\\''")}'";
  static String quote(String s) => _quote(s);
}

/// Eine dauerhaft offene Root-Shell (`adb shell su`), in die Befehle
/// geschrieben werden. Spart pro Eingabe den Aufbau einer adb-Verbindung.
class RootShell {
  final Adb adb;
  Process? _p;
  Future<void>? _starting;

  RootShell(this.adb);

  Future<void> _ensure() async {
    if (_p != null) return;
    _starting ??= () async {
      final p = await adb.start(['shell', 'su']);
      p.stdout.drain<void>();
      p.stderr.drain<void>();
      p.exitCode.then((_) {
        if (identical(_p, p)) _p = null;
      });
      _p = p;
    }();
    await _starting;
    _starting = null;
  }

  Future<void> send(String cmd) async {
    await _ensure();
    try {
      _p!.stdin.writeln(cmd);
      await _p!.stdin.flush();
    } catch (_) {
      _p = null;
    }
  }

  void close() {
    _p?.kill();
    _p = null;
  }
}
