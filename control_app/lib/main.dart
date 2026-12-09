import 'package:material_ui/material_ui.dart';

import 'device_controller.dart';
import 'keypad.dart';
import 'panels.dart';
import 'screen_view.dart';

void main() {
  runApp(const ControlApp());
}

class ControlApp extends StatelessWidget {
  const ControlApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'N8-PoC Steuerung',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
            seedColor: const Color(0xFF1E88E5),
            brightness: Brightness.dark),
      ),
      home: const HomePage(),
    );
  }
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final ctl = DeviceController();
  double scale = 4;
  final _text = TextEditingController();

  @override
  void initState() {
    super.initState();
    ctl.init();
  }

  @override
  void dispose() {
    ctl.dispose();
    super.dispose();
  }

  void _snack(String m) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));

  Future<void> _confirmReboot() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Gerät neu starten?'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('Abbrechen')),
          FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('Neu starten')),
        ],
      ),
    );
    if (ok == true) await ctl.reboot();
  }

  Widget _touchBanner(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      width: 160 * scale,
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: cs.tertiaryContainer,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(
            'Das Gerät meldet keinen Touchscreen, deshalb verwirft Android '
            'alle Mausklicks. Ein Eintrag in /system/etc/permissions schaltet '
            'Touch frei (wirksam nach Neustart).',
            style: TextStyle(color: cs.onTertiaryContainer)),
        const SizedBox(height: 8),
        FilledButton.tonal(
          onPressed: () async {
            final ok = await ctl.enableTouchFeature();
            if (!mounted) return;
            if (ok) {
              await ctl.reboot();
            } else {
              _snack('Konnte Touch nicht freischalten');
            }
          },
          child: const Text('Touch freischalten und neu starten'),
        ),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: ctl,
      builder: (context, _) => Scaffold(
        appBar: AppBar(
          title: const Text('N8-PoC Steuerung'),
          actions: [
            if (ctl.devices.where((d) => d.online).length > 1)
              DropdownButton<String>(
                value: ctl.serial,
                items: [
                  for (final d in ctl.devices.where((d) => d.online))
                    DropdownMenuItem(
                        value: d.serial, child: Text('${d.model} ${d.serial}')),
                ],
                onChanged: (s) => s == null ? null : ctl.select(s),
              ),
            IconButton(
                tooltip: 'Bildschirm aufwecken',
                onPressed: ctl.connected ? ctl.wake : null,
                icon: const Icon(Icons.light_mode)),
            IconButton(
                tooltip: 'Wach halten, solange USB steckt',
                isSelected: ctl.stayAwake,
                onPressed: ctl.connected
                    ? () => ctl.setStayAwake(!ctl.stayAwake)
                    : null,
                icon: const Icon(Icons.screen_lock_portrait)),
            IconButton(
                tooltip: 'Screenshot speichern',
                onPressed: ctl.connected
                    ? () async {
                        final p = await ctl.saveScreenshot();
                        _snack(p == null
                            ? 'Kein Bild vorhanden'
                            : 'Gespeichert: $p');
                      }
                    : null,
                icon: const Icon(Icons.photo_camera)),
            IconButton(
                tooltip: 'Gerät neu starten',
                onPressed: ctl.connected ? _confirmReboot : null,
                icon: const Icon(Icons.restart_alt)),
            const SizedBox(width: 8),
          ],
        ),
        body: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Bildschirm
            SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (ctl.connected && ctl.hasRoot && ctl.touchFeature == false)
                    _touchBanner(context),
                  ScreenView(ctl: ctl, scale: scale),
                  const SizedBox(height: 8),
                  Row(children: [
                    SegmentedButton<double>(
                      segments: const [
                        ButtonSegment(value: 2, label: Text('2×')),
                        ButtonSegment(value: 3, label: Text('3×')),
                        ButtonSegment(value: 4, label: Text('4×')),
                        ButtonSegment(value: 5, label: Text('5×')),
                      ],
                      selected: {scale},
                      onSelectionChanged: (s) =>
                          setState(() => scale = s.first),
                    ),
                    const SizedBox(width: 12),
                    ValueListenableBuilder<double>(
                      valueListenable: ctl.fps,
                      builder: (_, v, _) =>
                          Text('${v.toStringAsFixed(1)} fps'),
                    ),
                  ]),
                  const SizedBox(height: 8),
                  SizedBox(
                    width: 160 * scale,
                    child: Text(
                      'Klick = Tippen · Ziehen/Halten = Wischen · Mausrad = '
                      'Drehregler · Tastatur (nach Klick ins Bild): Ziffern, '
                      'Enter = OK, ↑↓, Esc = Zurück, Leertaste/F1 = Seitentaste '
                      'F1, Bild↑↓ = Drehregler',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    width: 160 * scale,
                    child: TextField(
                      controller: _text,
                      decoration: InputDecoration(
                        isDense: true,
                        labelText: 'Text an Gerät senden',
                        border: const OutlineInputBorder(),
                        suffixIcon: IconButton(
                          icon: const Icon(Icons.send),
                          onPressed: () {
                            ctl.sendText(_text.text);
                            _text.clear();
                          },
                        ),
                      ),
                      onSubmitted: (t) {
                        ctl.sendText(t);
                        _text.clear();
                      },
                    ),
                  ),
                ],
              ),
            ),
            // Tastenfeld
            SingleChildScrollView(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Keypad(ctl: ctl),
            ),
            const VerticalDivider(width: 24),
            // Werkzeuge
            Expanded(
              child: DefaultTabController(
                length: 3,
                child: Column(children: [
                  const TabBar(tabs: [
                    Tab(icon: Icon(Icons.install_desktop), text: 'APK installieren'),
                    Tab(icon: Icon(Icons.apps), text: 'Apps'),
                    Tab(icon: Icon(Icons.terminal), text: 'Logcat'),
                  ]),
                  Expanded(
                    child: TabBarView(
                      // Neu aufbauen, wenn ein anderes Gerät verbunden wird.
                      key: ValueKey(ctl.serial),
                      children: [
                        InstallPanel(ctl: ctl),
                        AppsPanel(ctl: ctl),
                        LogcatPanel(ctl: ctl),
                      ],
                    ),
                  ),
                ]),
              ),
            ),
          ],
        ),
        bottomNavigationBar: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          color: Theme.of(context).colorScheme.surfaceContainer,
          child: Text(ctl.status,
              style: Theme.of(context).textTheme.bodySmall),
        ),
      ),
    );
  }
}
