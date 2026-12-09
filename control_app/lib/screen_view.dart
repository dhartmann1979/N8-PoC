import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'device_controller.dart';
import 'screen_stream.dart';

/// Zeigt das Live-Bild vergrößert und übersetzt Maus und Tastatur in
/// Eingaben am Gerät.
class ScreenView extends StatefulWidget {
  final DeviceController ctl;
  final double scale;
  const ScreenView({super.key, required this.ctl, required this.scale});

  @override
  State<ScreenView> createState() => _ScreenViewState();
}

class _ScreenViewState extends State<ScreenView> {
  final _focus = FocusNode(debugLabel: 'screen');
  Offset? _down;
  DateTime? _downAt;
  final Set<LogicalKeyboardKey> _held = {};

  DeviceController get ctl => widget.ctl;

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  (int, int) _toDevice(Offset p, ScreenFrame f) {
    final x = (p.dx / widget.scale).floor().clamp(0, f.width - 1);
    final y = (p.dy / widget.scale).floor().clamp(0, f.height - 1);
    return (x, y);
  }

  (int, int)? _last;

  void _pointerDown(PointerDownEvent e, ScreenFrame f) {
    _focus.requestFocus();
    _down = e.localPosition;
    _downAt = DateTime.now();
    if (ctl.touchReady) {
      final p = _toDevice(e.localPosition, f);
      _last = p;
      ctl.touchDown(p.$1, p.$2);
    }
  }

  void _pointerMove(PointerMoveEvent e, ScreenFrame f) {
    if (!ctl.touchReady || _down == null) return;
    final p = _toDevice(e.localPosition, f);
    if (p == _last) return;
    _last = p;
    ctl.touchMove(p.$1, p.$2);
  }

  void _pointerUp(PointerUpEvent e, ScreenFrame f) {
    if (ctl.touchReady) {
      _down = null;
      ctl.touchUp();
      return;
    }
    final start = _down, at = _downAt;
    _down = null;
    if (start == null || at == null) return;
    final ms = DateTime.now().difference(at).inMilliseconds;
    final (x1, y1) = _toDevice(start, f);
    final (x2, y2) = _toDevice(e.localPosition, f);
    final moved = (x2 - x1).abs() + (y2 - y1).abs() > 3;
    if (!moved && ms < 450) {
      ctl.tap(x1, y1);
    } else {
      // Langer Druck = Wischgeste auf der Stelle.
      ctl.swipe(x1, y1, x2, y2, ms.clamp(80, 3000));
    }
  }

  static final Map<LogicalKeyboardKey, HwKey> _keymap = {
    LogicalKeyboardKey.digit1: Keys.k1,
    LogicalKeyboardKey.digit2: Keys.k2,
    LogicalKeyboardKey.digit3: Keys.k3,
    LogicalKeyboardKey.digit4: Keys.k4,
    LogicalKeyboardKey.digit5: Keys.k5,
    LogicalKeyboardKey.digit6: Keys.k6,
    LogicalKeyboardKey.digit7: Keys.k7,
    LogicalKeyboardKey.digit8: Keys.k8,
    LogicalKeyboardKey.digit9: Keys.k9,
    LogicalKeyboardKey.digit0: Keys.k0,
    LogicalKeyboardKey.numpad1: Keys.k1,
    LogicalKeyboardKey.numpad2: Keys.k2,
    LogicalKeyboardKey.numpad3: Keys.k3,
    LogicalKeyboardKey.numpad4: Keys.k4,
    LogicalKeyboardKey.numpad5: Keys.k5,
    LogicalKeyboardKey.numpad6: Keys.k6,
    LogicalKeyboardKey.numpad7: Keys.k7,
    LogicalKeyboardKey.numpad8: Keys.k8,
    LogicalKeyboardKey.numpad9: Keys.k9,
    LogicalKeyboardKey.numpad0: Keys.k0,
    LogicalKeyboardKey.numpadMultiply: Keys.star,
    LogicalKeyboardKey.asterisk: Keys.star,
    LogicalKeyboardKey.numberSign: Keys.pound,
    LogicalKeyboardKey.enter: Keys.select,
    LogicalKeyboardKey.numpadEnter: Keys.select,
    LogicalKeyboardKey.arrowDown: Keys.down,
    LogicalKeyboardKey.arrowUp: Keys.up,
    LogicalKeyboardKey.escape: Keys.back,
    LogicalKeyboardKey.backspace: Keys.back,
    LogicalKeyboardKey.pageUp: Keys.rotUp,
    LogicalKeyboardKey.pageDown: Keys.rotDown,
    LogicalKeyboardKey.space: Keys.sideF1,
    LogicalKeyboardKey.f1: Keys.sideF1,
    LogicalKeyboardKey.f2: Keys.f2,
    LogicalKeyboardKey.f3: Keys.f3,
    LogicalKeyboardKey.f7: Keys.f7,
    LogicalKeyboardKey.f8: Keys.f8,
    LogicalKeyboardKey.home: Keys.home,
  };

  KeyEventResult _onKey(FocusNode node, KeyEvent e) {
    final k = _keymap[e.logicalKey];
    if (k == null) return KeyEventResult.ignored;
    if (e is KeyDownEvent) {
      if (_held.add(e.logicalKey)) ctl.keyDown(k);
    } else if (e is KeyUpEvent) {
      _held.remove(e.logicalKey);
      ctl.keyUp(k);
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return ValueListenableBuilder<ScreenFrame?>(
      valueListenable: ctl.frame,
      builder: (context, f, _) {
        final w = (f?.width ?? 160) * widget.scale;
        final h = (f?.height ?? 128) * widget.scale;
        return Focus(
          focusNode: _focus,
          onKeyEvent: _onKey,
          child: ListenableBuilder(
            listenable: _focus,
            builder: (context, _) => Container(
              decoration: BoxDecoration(
                border: Border.all(
                    color: _focus.hasFocus ? cs.primary : cs.outlineVariant,
                    width: 3),
                borderRadius: BorderRadius.circular(6),
                color: Colors.black,
              ),
              child: SizedBox(
                width: w,
                height: h,
                child: f == null
                    ? Center(
                        child: Text(
                            ctl.connected ? 'Warte auf Bild …' : 'Kein Gerät',
                            style: const TextStyle(color: Colors.white54)))
                    : Listener(
                        onPointerDown: (e) => _pointerDown(e, f),
                        onPointerMove: (e) => _pointerMove(e, f),
                        onPointerUp: (e) => _pointerUp(e, f),
                        onPointerSignal: (e) {
                          if (e is PointerScrollEvent) {
                            ctl.press(e.scrollDelta.dy < 0
                                ? Keys.rotUp
                                : Keys.rotDown);
                          }
                        },
                        child: MouseRegion(
                          cursor: SystemMouseCursors.precise,
                          child: RawImage(
                            image: f.image,
                            width: w,
                            height: h,
                            fit: BoxFit.fill,
                            filterQuality: FilterQuality.none,
                          ),
                        ),
                      ),
              ),
            ),
          ),
        );
      },
    );
  }
}
