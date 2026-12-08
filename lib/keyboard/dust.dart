import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

/// Deleted text crumbling to dust: the letters appear above the keys and, swept from left
/// to right, break into small grains that drift up and to the right and fade away.
class DustController extends ChangeNotifier {
  final _queue = <String>[];

  /// Adds text that was just deleted (a letter, a word, a selection).
  void burst(String text) {
    final t = text.replaceAll(RegExp(r'\s+'), ' ');
    if (t.trim().isEmpty) return;
    _queue.add(t);
    notifyListeners();
  }

  List<String> _take() {
    final out = List.of(_queue);
    _queue.clear();
    return out;
  }
}

class DustLayer extends StatefulWidget {
  final DustController controller;
  final Color color;

  /// Where the letters sit before they crumble: the middle of this line, from the top.
  final double lineY;
  const DustLayer({
    super.key,
    required this.controller,
    required this.color,
    required this.lineY,
  });

  @override
  State<DustLayer> createState() => _DustLayerState();
}

class _Grain {
  double x, y;
  final double vx, vy, delay, life;
  _Grain(this.x, this.y, this.vx, this.vy, this.delay, this.life);
}

class _DustLayerState extends State<DustLayer>
    with SingleTickerProviderStateMixin {
  static const _fontSize = 22.0;
  static const _step = 1.6; // distance between grains, in logical pixels
  static const _maxGrains = 2600;
  static const _maxChars = 28;

  late final Ticker _ticker = createTicker(_tick);
  final _grains = <_Grain>[];
  final _rand = math.Random();
  final _clock = ValueNotifier<double>(0);
  double _now = 0;

  /// Right edge for the next letters: deleting one by one walks leftwards, like the cursor.
  double _nextRight = -1;
  double _lastBurst = -10;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onBurst);
  }

  @override
  void didUpdateWidget(DustLayer old) {
    super.didUpdateWidget(old);
    if (old.controller != widget.controller) {
      old.controller.removeListener(_onBurst);
      widget.controller.addListener(_onBurst);
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onBurst);
    _ticker.dispose();
    _clock.dispose();
    super.dispose();
  }

  void _tick(Duration elapsed) {
    _now = elapsed.inMicroseconds / 1e6;
    _grains.removeWhere((g) => _now - g.delay > g.life);
    _clock.value = _now;
    if (_grains.isEmpty) {
      _ticker.stop();
      _now = 0;
      _lastBurst = -10;
    }
  }

  void _onBurst() {
    for (final text in widget.controller._take()) {
      _spawn(text);
    }
  }

  Future<void> _spawn(String raw) async {
    final box = context.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return;
    final width = box.size.width;
    final text = raw.length > _maxChars
        ? raw.substring(raw.length - _maxChars)
        : raw;
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontSize: _fontSize,
          color: const Color(0xFFFFFFFF),
          height: 1,
        ),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();
    final w = painter.width.ceil() + 2, h = painter.height.ceil() + 2;
    if (w <= 2 || h <= 2) return;
    final rec = ui.PictureRecorder();
    painter.paint(Canvas(rec), const Offset(1, 1));
    final image = await rec.endRecording().toImage(w, h);
    final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    image.dispose();
    if (data == null || !mounted) return;

    final start = _ticker.isActive ? _now : 0.0;
    if (!_ticker.isActive) _ticker.start();
    // A pause starts a fresh line at the right, above ⌫.
    if (start - _lastBurst > 0.6 || _nextRight < w) _nextRight = width - 24;
    _lastBurst = start;
    final left = _nextRight - w;
    _nextRight = left;
    final top = widget.lineY - h / 2;

    final bytes = data.buffer.asUint8List();
    final room = _maxGrains - _grains.length;
    if (room <= 0) return;
    // Grains where the letters have ink; fewer per letter when much is going at once.
    final pixels = <Offset>[];
    for (var y = 0.0; y < h; y += _step) {
      for (var x = 0.0; x < w; x += _step) {
        final i = (y.floor() * w + x.floor()) * 4 + 3;
        if (bytes[i] > 110) pixels.add(Offset(x, y));
      }
    }
    final keep = math.min(1.0, room / math.max(1, pixels.length));
    for (final p in pixels) {
      if (keep < 1 && _rand.nextDouble() > keep) continue;
      // The sweep: left grains go first, the rest of the letter holds for a moment.
      final delay =
          start + 0.03 + (p.dx / w) * 0.22 + _rand.nextDouble() * 0.12;
      final angle = -math.pi / 6 + (_rand.nextDouble() - 0.5) * 0.9;
      final speed = 40 + _rand.nextDouble() * 90;
      _grains.add(
        _Grain(
          left + p.dx,
          top + p.dy,
          math.cos(angle) * speed,
          math.sin(angle) * speed,
          delay,
          0.55 + _rand.nextDouble() * 0.5,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: RepaintBoundary(
      child: CustomPaint(
        size: Size.infinite,
        painter: _DustPainter(_grains, _clock, widget.color),
      ),
    ),
  );
}

class _DustPainter extends CustomPainter {
  final List<_Grain> grains;
  final ValueNotifier<double> clock;
  final Color color;
  _DustPainter(this.grains, this.clock, this.color) : super(repaint: clock);

  static const _buckets = 6;

  @override
  void paint(Canvas canvas, Size size) {
    if (grains.isEmpty) return;
    final now = clock.value;
    // Grains grouped by how faded they are, each group drawn in one call.
    final lists = List.generate(_buckets, (_) => <double>[]);
    for (final g in grains) {
      final t = now - g.delay;
      double x = g.x, y = g.y, fade = 1;
      if (t > 0) {
        final k = t / g.life;
        // Drift picks up speed, and rises a little more as it goes, like ash in the wind.
        x += g.vx * t * (0.6 + k);
        y += g.vy * t * (0.6 + k) - 18 * t * t;
        fade = 1 - k;
      }
      if (fade <= 0) continue;
      final b = math.min(_buckets - 1, (fade * _buckets).floor());
      lists[b]
        ..add(x)
        ..add(y);
    }
    for (var b = 0; b < _buckets; b++) {
      if (lists[b].isEmpty) continue;
      final paint = Paint()
        ..color = color.withValues(alpha: (b + 1) / _buckets)
        ..strokeWidth = 1.7
        ..strokeCap = StrokeCap.square;
      canvas.drawRawPoints(
        ui.PointMode.points,
        Float32List.fromList(lists[b]),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_DustPainter old) =>
      old.grains != grains || old.color != color;
}
