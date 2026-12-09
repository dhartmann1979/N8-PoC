import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:desktop_drop/desktop_drop.dart';
import 'package:file_selector/file_selector.dart';
import 'package:material_ui/material_ui.dart';

import 'device_controller.dart';
import 'installer.dart';

// ------------------------------------------------------------ APK installieren

class InstallPanel extends StatefulWidget {
  final DeviceController ctl;
  const InstallPanel({super.key, required this.ctl});

  @override
  State<InstallPanel> createState() => _InstallPanelState();
}

class _InstallPanelState extends State<InstallPanel> {
  String? _apk;
  final _name = TextEditingController();
  final _log = <String>[];
  bool _busy = false;
  bool _dragging = false;
  bool _done = false;

  void _setApk(String path) {
    if (!path.toLowerCase().endsWith('.apk')) {
      setState(() => _log.add('Keine APK-Datei: $path'));
      return;
    }
    setState(() {
      _apk = path;
      _name.text = Installer.suggestName(path);
      _log.clear();
      _done = false;
    });
  }

  Future<void> _pick() async {
    final f = await openFile(acceptedTypeGroups: [
      const XTypeGroup(label: 'Android-App', extensions: ['apk'])
    ]);
    if (f != null) _setApk(f.path);
  }

  Future<void> _install() async {
    final apk = _apk;
    if (apk == null || !widget.ctl.connected) return;
    setState(() {
      _busy = true;
      _done = false;
      _log.clear();
    });
    try {
      await Installer(widget.ctl.adb).install(apk, _name.text.trim(),
          (m) => setState(() => _log.add(m)));
      setState(() => _done = true);
    } catch (e) {
      setState(() => _log.add('FEHLER: $e'));
    } finally {
      setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final ctl = widget.ctl;
    return Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DropTarget(
            onDragEntered: (_) => setState(() => _dragging = true),
            onDragExited: (_) => setState(() => _dragging = false),
            onDragDone: (d) {
              setState(() => _dragging = false);
              if (d.files.isNotEmpty) _setApk(d.files.first.path);
            },
            child: InkWell(
              onTap: _busy ? null : _pick,
              child: Container(
                height: 110,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  border: Border.all(
                      color: _dragging ? cs.primary : cs.outlineVariant,
                      width: 2),
                  borderRadius: BorderRadius.circular(10),
                  color: _dragging
                      ? cs.primary.withValues(alpha: 0.1)
                      : cs.surfaceContainerLow,
                ),
                child: Text(
                  _apk == null
                      ? 'APK hierher ziehen oder klicken zum Auswählen'
                      : _apk!.split('/').last,
                  textAlign: TextAlign.center,
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(
              child: TextField(
                controller: _name,
                enabled: !_busy,
                decoration: const InputDecoration(
                  labelText: 'Ordner unter /system/app',
                  helperText: 'Gleicher Name ersetzt eine frühere Version',
                  border: OutlineInputBorder(),
                ),
              ),
            ),
            const SizedBox(width: 12),
            FilledButton.icon(
              onPressed: (_apk != null && !_busy && ctl.connected && ctl.hasRoot)
                  ? _install
                  : null,
              icon: _busy
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.system_update_alt),
              label: const Text('Als System-App installieren'),
            ),
          ]),
          if (ctl.connected && !ctl.hasRoot)
            const Padding(
              padding: EdgeInsets.only(top: 8),
              child: Text('Ohne Root ist keine Installation möglich.'),
            ),
          const SizedBox(height: 12),
          Expanded(
            child: Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: cs.surfaceContainerLowest,
                borderRadius: BorderRadius.circular(6),
              ),
              child: ListView(children: [
                for (final l in _log)
                  SelectableText(l,
                      style: TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 12,
                          color: l.startsWith('FEHLER') ? cs.error : null)),
              ]),
            ),
          ),
          if (_done)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: FilledButton.tonalIcon(
                onPressed: ctl.reboot,
                icon: const Icon(Icons.restart_alt),
                label: const Text('Jetzt neu starten'),
              ),
            ),
        ],
      ),
    );
  }
}

// --------------------------------------------------------------------- Apps

class AppsPanel extends StatefulWidget {
  final DeviceController ctl;
  const AppsPanel({super.key, required this.ctl});

  @override
  State<AppsPanel> createState() => _AppsPanelState();
}

class _AppsPanelState extends State<AppsPanel> {
  List<SystemApp>? _apps;
  String _msg = '';
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Installer get _inst => Installer(widget.ctl.adb);

  Future<void> _load() async {
    if (!widget.ctl.connected) return;
    setState(() => _busy = true);
    try {
      final a = await _inst.list();
      setState(() => _apps = a);
    } catch (e) {
      setState(() => _msg = 'Fehler: $e');
    } finally {
      setState(() => _busy = false);
    }
  }

  Future<void> _run(Future<String> Function() f) async {
    setState(() => _busy = true);
    try {
      final r = await f();
      setState(() => _msg = r.trim());
    } catch (e) {
      setState(() => _msg = 'Fehler: $e');
    } finally {
      setState(() => _busy = false);
    }
  }

  Future<void> _remove(SystemApp a) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('${a.dir} entfernen?'),
        content: Text('Löscht /system/app/${a.dir}. Die App verschwindet '
            'nach dem nächsten Neustart. Ihre Daten bleiben bis dahin liegen.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('Abbrechen')),
          FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('Entfernen')),
        ],
      ),
    );
    if (ok == true) {
      await _run(() => _inst.remove(a.dir));
      await _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final apps = _apps;
    return Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(children: [
            const Expanded(
                child: Text('Von hier installierte System-Apps')),
            if (_busy)
              const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2)),
            IconButton(
                tooltip: 'Aktualisieren',
                onPressed: _busy ? null : _load,
                icon: const Icon(Icons.refresh)),
          ]),
          if (_msg.isNotEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: SelectableText(_msg),
            ),
          Expanded(
            child: apps == null
                ? const Center(child: Text('Noch nicht geladen'))
                : apps.isEmpty
                    ? const Center(child: Text('Keine'))
                    : ListView(children: [
                        for (final a in apps)
                          Card(
                            child: ListTile(
                              title: Text(a.dir),
                              subtitle: Text(
                                  '${a.package ?? 'noch nicht registriert (Neustart nötig)'}\n${a.info}'),
                              isThreeLine: true,
                              trailing: Wrap(spacing: 4, children: [
                                if (a.package != null) ...[
                                  IconButton(
                                      tooltip: 'Starten',
                                      onPressed: _busy
                                          ? null
                                          : () => _run(
                                              () => _inst.launch(a.package!)),
                                      icon: const Icon(Icons.play_arrow)),
                                  IconButton(
                                      tooltip: 'Beenden',
                                      onPressed: _busy
                                          ? null
                                          : () => _run(
                                              () => _inst.stop(a.package!)),
                                      icon: const Icon(Icons.stop)),
                                  IconButton(
                                      tooltip: 'Alle Berechtigungen erteilen',
                                      onPressed: _busy
                                          ? null
                                          : () => _run(() =>
                                              _inst.grantAll(a.package!)),
                                      icon: const Icon(Icons.verified_user)),
                                ],
                                IconButton(
                                    tooltip: 'Entfernen',
                                    onPressed:
                                        _busy ? null : () => _remove(a),
                                    icon: const Icon(Icons.delete_outline)),
                              ]),
                            ),
                          ),
                      ]),
          ),
        ],
      ),
    );
  }
}

// ------------------------------------------------------------------- Logcat

class LogcatPanel extends StatefulWidget {
  final DeviceController ctl;
  const LogcatPanel({super.key, required this.ctl});

  @override
  State<LogcatPanel> createState() => _LogcatPanelState();
}

class _LogcatPanelState extends State<LogcatPanel> {
  Process? _p;
  final _lines = <String>[];
  final _filter = TextEditingController();
  final _scroll = ScrollController();
  bool _paused = false;
  bool _follow = true;

  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _start() async {
    _p?.kill();
    if (!widget.ctl.connected) return;
    final p =
        await widget.ctl.adb.start(['logcat', '-v', 'time', '-T', '300']);
    _p = p;
    p.stdout
        .transform(const Utf8Decoder(allowMalformed: true))
        .transform(const LineSplitter())
        .listen((l) {
      if (_paused || !mounted) return;
      _lines.add(l);
      if (_lines.length > 3000) _lines.removeRange(0, 500);
      _schedule();
    });
    p.stderr.drain<void>();
  }

  Timer? _t;
  void _schedule() {
    _t ??= Timer(const Duration(milliseconds: 250), () {
      _t = null;
      if (!mounted) return;
      setState(() {});
      if (_follow) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (_scroll.hasClients) {
            _scroll.jumpTo(_scroll.position.maxScrollExtent);
          }
        });
      }
    });
  }

  @override
  void dispose() {
    _p?.kill();
    _t?.cancel();
    super.dispose();
  }

  Color? _color(String l, ColorScheme cs) {
    if (l.length > 19) {
      switch (l[19]) {
        case 'E':
        case 'F':
          return cs.error;
        case 'W':
          return Colors.amber;
        case 'D':
        case 'V':
          return cs.onSurfaceVariant;
      }
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final f = _filter.text.toLowerCase();
    final shown =
        f.isEmpty ? _lines : _lines.where((l) => l.toLowerCase().contains(f)).toList();
    return Padding(
      padding: const EdgeInsets.all(12),
      child: Column(children: [
        Row(children: [
          Expanded(
            child: TextField(
              controller: _filter,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(
                  isDense: true,
                  prefixIcon: Icon(Icons.search),
                  hintText: 'Filter (z. B. flutter, N8, AndroidRuntime)',
                  border: OutlineInputBorder()),
            ),
          ),
          IconButton(
              tooltip: _paused ? 'Fortsetzen' : 'Anhalten',
              onPressed: () => setState(() => _paused = !_paused),
              icon: Icon(_paused ? Icons.play_arrow : Icons.pause)),
          IconButton(
              tooltip: 'Automatisch mitscrollen',
              isSelected: _follow,
              onPressed: () => setState(() => _follow = !_follow),
              icon: const Icon(Icons.vertical_align_bottom)),
          IconButton(
              tooltip: 'Leeren',
              onPressed: () => setState(_lines.clear),
              icon: const Icon(Icons.clear_all)),
          IconButton(
              tooltip: 'Neu verbinden',
              onPressed: _start,
              icon: const Icon(Icons.refresh)),
        ]),
        const SizedBox(height: 8),
        Expanded(
          child: Container(
            color: cs.surfaceContainerLowest,
            child: SelectionArea(
              child: ListView.builder(
                controller: _scroll,
                itemCount: shown.length,
                itemExtent: 16,
                itemBuilder: (c, i) => Text(shown[i],
                    maxLines: 1,
                    overflow: TextOverflow.clip,
                    style: TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 11.5,
                        color: _color(shown[i], cs))),
              ),
            ),
          ),
        ),
      ]),
    );
  }
}
