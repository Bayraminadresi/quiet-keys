import 'package:flutter/widgets.dart';

/// The line a finger draws over the keys in glide typing.
class GlideTrail extends ChangeNotifier {
  static const _maxPoints = 600;
  final points = <Offset>[];

  /// The keys are being glided over, rather than one tapped.
  bool active = false;

  void begin(Offset at) {
    points
      ..clear()
      ..add(at);
    active = false;
  }

  void add(Offset p) {
    if (points.length >= _maxPoints || (p - points.last).distance < 1.5) return;
    points.add(p);
    if (active) notifyListeners();
  }

  void clear() {
    points.clear();
    active = false;
    notifyListeners();
  }
}

/// Draws the last stretch of the line, thinner and fainter towards its tail.
class GlidePainter extends CustomPainter {
  final GlideTrail trail;
  final Color color;
  GlidePainter(this.trail, this.color) : super(repaint: trail);

  static const _shown = 42;

  @override
  void paint(Canvas canvas, Size size) {
    if (!trail.active || trail.points.length < 2) return;
    final p = trail.points;
    final from = p.length > _shown ? p.length - _shown : 0;
    final paint = Paint()..strokeCap = StrokeCap.round;
    for (var i = from + 1; i < p.length; i++) {
      final t = (i - from) / (p.length - from);
      paint
        ..color = color.withValues(alpha: 0.15 + 0.6 * t)
        ..strokeWidth = 2 + 6 * t;
      canvas.drawLine(p[i - 1], p[i], paint);
    }
  }

  @override
  bool shouldRepaint(GlidePainter old) => old.trail != trail || old.color != color;
}
