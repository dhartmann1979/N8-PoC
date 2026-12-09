import 'package:material_ui/material_ui.dart';

import 'device_controller.dart';

/// Virtuelles Tastenfeld, das die Hardwaretasten des ym_258 nachbildet.
/// Gedrückthalten der Maustaste hält auch die Gerätetaste gedrückt.
class Keypad extends StatelessWidget {
  final DeviceController ctl;
  const Keypad({super.key, required this.ctl});

  @override
  Widget build(BuildContext context) {
    Widget row(List<HwKey> keys) => Row(
          mainAxisSize: MainAxisSize.min,
          children: [for (final k in keys) _KeyButton(ctl: ctl, k: k)],
        );
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _section(context, 'Seitentasten'),
        row([Keys.sideF1, Keys.sideF7]),
        row([Keys.chat, Keys.k249]),
        _section(context, 'Drehregler'),
        row([Keys.rotDown, Keys.rotUp]),
        _section(context, 'Tastenfeld'),
        row([Keys.f2, Keys.up, Keys.f3]),
        row([Keys.f7, Keys.select, Keys.f8]),
        row([Keys.back, Keys.down, Keys.home]),
        row([Keys.k1, Keys.k2, Keys.k3]),
        row([Keys.k4, Keys.k5, Keys.k6]),
        row([Keys.k7, Keys.k8, Keys.k9]),
        row([Keys.star, Keys.k0, Keys.pound]),
        const SizedBox(height: 6),
        row([Keys.power]),
      ],
    );
  }

  Widget _section(BuildContext context, String t) => Padding(
        padding: const EdgeInsets.only(top: 8, bottom: 2),
        child: Text(t, style: Theme.of(context).textTheme.labelSmall),
      );
}

class _KeyButton extends StatefulWidget {
  final DeviceController ctl;
  final HwKey k;
  const _KeyButton({required this.ctl, required this.k});

  @override
  State<_KeyButton> createState() => _KeyButtonState();
}

class _KeyButtonState extends State<_KeyButton> {
  bool _pressed = false;

  void _down() {
    setState(() => _pressed = true);
    widget.ctl.keyDown(widget.k);
  }

  void _up() {
    if (!_pressed) return;
    setState(() => _pressed = false);
    widget.ctl.keyUp(widget.k);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final wide = widget.k.label.length > 3;
    final btn = Listener(
      onPointerDown: (_) => _down(),
      onPointerUp: (_) => _up(),
      onPointerCancel: (_) => _up(),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 60),
        width: wide ? 84 : 52,
        height: 34,
        margin: const EdgeInsets.all(2),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: _pressed ? cs.primary : cs.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text(widget.k.label,
            style: TextStyle(
                fontSize: 13,
                color: _pressed ? cs.onPrimary : cs.onSurface)),
      ),
    );
    final tip = widget.k.tooltip;
    return tip == null ? btn : Tooltip(message: tip, child: btn);
  }
}
