import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'adb.dart';

/// Ein dekodiertes Bild vom Gerät.
class ScreenFrame {
  final ui.Image image;
  final int width;
  final int height;
  ScreenFrame(this.image, this.width, this.height);
}

/// Holt fortlaufend Bilder über eine einzige
/// `adb exec-out "while true; do screencap; done"`-Verbindung.
///
/// screencap liefert pro Bild einen Kopf (Breite, Höhe, Format, ab Android 8
/// zusätzlich Dataspace = 16 Byte) gefolgt von den Rohpixeln.
class ScreenStream {
  final Adb adb;
  final int headerSize;
  final void Function(ScreenFrame frame) onFrame;

  Process? _proc;
  Uint8List _buf = Uint8List(256 * 1024);
  int _len = 0;
  bool _decoding = false;
  bool _running = false;

  final _times = <DateTime>[];
  double fps = 0;

  ScreenStream(this.adb, {required this.onFrame, this.headerSize = 16});

  bool get running => _running;

  Future<void> start() async {
    if (_running) return;
    _running = true;
    _len = 0;
    final p = await adb.start(
        ['exec-out', 'while true; do screencap 2>/dev/null; done']);
    _proc = p;
    p.stderr.drain<void>();
    p.stdout.listen(_onData, onDone: () {
      if (identical(_proc, p)) {
        _proc = null;
        _running = false;
      }
    });
  }

  void stop() {
    _running = false;
    _proc?.kill();
    _proc = null;
  }

  void _onData(List<int> chunk) {
    if (_len + chunk.length > _buf.length) {
      final nb = Uint8List((_len + chunk.length) * 2);
      nb.setRange(0, _len, _buf);
      _buf = nb;
    }
    _buf.setRange(_len, _len + chunk.length, chunk);
    _len += chunk.length;

    while (_len >= headerSize) {
      final bd = ByteData.sublistView(_buf, 0, headerSize);
      final w = bd.getUint32(0, Endian.little);
      final h = bd.getUint32(4, Endian.little);
      final f = bd.getUint32(8, Endian.little);
      final bpp = (f == 4) ? 2 : 4; // 4 = RGB_565, sonst RGBA/RGBX 8888
      if (w == 0 || h == 0 || w > 4096 || h > 4096) {
        // Unbrauchbarer Kopf: Puffer verwerfen und neu synchronisieren.
        _len = 0;
        return;
      }
      final frameLen = headerSize + w * h * bpp;
      if (_len < frameLen) return;
      final pixels = Uint8List.fromList(
          Uint8List.sublistView(_buf, headerSize, frameLen));
      _buf.setRange(0, _len - frameLen, _buf, frameLen);
      _len -= frameLen;
      _emit(pixels, w, h, bpp);
    }
  }

  void _emit(Uint8List pixels, int w, int h, int bpp) {
    final now = DateTime.now();
    _times.add(now);
    _times.removeWhere((t) => now.difference(t).inMilliseconds > 3000);
    fps = _times.length / 3.0;

    if (_decoding) return; // Bild verwerfen, wenn die Anzeige nicht nachkommt
    _decoding = true;
    final rgba = bpp == 4 ? pixels : _rgb565ToRgba(pixels, w * h);
    ui.decodeImageFromPixels(rgba, w, h, ui.PixelFormat.rgba8888, (img) {
      _decoding = false;
      if (_running) {
        onFrame(ScreenFrame(img, w, h));
      } else {
        img.dispose();
      }
    });
  }

  static Uint8List _rgb565ToRgba(Uint8List src, int n) {
    final out = Uint8List(n * 4);
    for (var i = 0; i < n; i++) {
      final v = src[i * 2] | (src[i * 2 + 1] << 8);
      final r = (v >> 11) & 0x1f, g = (v >> 5) & 0x3f, b = v & 0x1f;
      out[i * 4] = (r << 3) | (r >> 2);
      out[i * 4 + 1] = (g << 2) | (g >> 4);
      out[i * 4 + 2] = (b << 3) | (b >> 2);
      out[i * 4 + 3] = 255;
    }
    return out;
  }
}
