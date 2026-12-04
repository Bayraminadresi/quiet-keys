import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import 'keyboard_theme.dart';

enum VoicePhase { listening, finishing, error, setup }

/// What the voice panel shows; owned by the keyboard state.
class VoiceState {
  VoicePhase phase;
  String finalText = '';
  String partial = '';
  String message = '';

  /// Hold-to-talk: the finger is still down, so lifting it inserts the words.
  bool held = false;

  /// The finger slid up: lifting it now cancels. The glow turns red.
  bool cancelArmed = false;
  final DateTime started = DateTime.now();

  /// Loudness 0..1, about 25 times a second. A notifier, so only the waveform repaints.
  final level = ValueNotifier<double>(0);
  VoiceState(this.phase, {this.message = ''});

  void addLevel(double v) => level.value = v.clamp(0.0, 1.0);
}

/// Recording view: a soft blue glow rises from the bottom of the keyboard and swells as you
/// speak; thin white lines in the middle ripple outwards with each syllable. Live words at
/// the top, cancel on the left and done on the right.
class VoicePanel extends StatefulWidget {
  final VoiceState state;
  final KeyboardColors colors;
  final String Function(String en, String tr) t;
  final VoidCallback onCancel;
  final VoidCallback onDone;
  final VoidCallback onRetry;
  final VoidCallback onOpenSettings;

  const VoicePanel({
    super.key,
    required this.state,
    required this.colors,
    required this.t,
    required this.onCancel,
    required this.onDone,
    required this.onRetry,
    required this.onOpenSettings,
  });

  @override
  State<VoicePanel> createState() => _VoicePanelState();
}

class _VoicePanelState extends State<VoicePanel> with SingleTickerProviderStateMixin {
  Timer? _clock;
  late final Ticker _ticker;
  final _wave = _WaveModel();

  @override
  void initState() {
    super.initState();
    _clock = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
    _ticker = createTicker((elapsed) {
      final phase = widget.state.phase;
      final listening = phase == VoicePhase.listening;
      _wave.step(
        elapsed,
        listening ? widget.state.level.value : 0,
        listening || phase == VoicePhase.finishing,
        widget.state.cancelArmed,
      );
    })
      ..start();
  }

  @override
  void dispose() {
    _clock?.cancel();
    _ticker.dispose();
    _wave.dispose();
    super.dispose();
  }

  String get _elapsed {
    final s = DateTime.now().difference(widget.state.started).inSeconds;
    return '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final st = widget.state;
    final c = widget.colors;
    final t = widget.t;
    final live = st.phase == VoicePhase.listening || st.phase == VoicePhase.finishing;
    final dark = c.background.computeLuminance() < 0.2;
    return Stack(
      fit: StackFit.expand,
      children: [
        // The glow lives behind everything and fades in and out on its own.
        RepaintBoundary(
          child: ClipRect(child: CustomPaint(painter: _GlowPainter(_wave, dark))),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
          child: Column(
            children: [
              Expanded(
                child: live
                    ? _Transcript(st, c, t('Speak now…', 'Konuşabilirsin…'))
                    : Center(
                        child: Text(
                          st.message,
                          textAlign: TextAlign.center,
                          style: TextStyle(color: c.text, fontSize: 15, height: 1.35),
                        ),
                      ),
              ),
              if (live)
                SizedBox(
                  height: 18,
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 220),
                    child: Text(
                      switch (st) {
                        _ when st.phase == VoicePhase.finishing => t('Recognizing…', 'Tanınıyor…'),
                        _ when st.cancelArmed => t('Release to cancel', 'Bırakınca iptal edilir'),
                        _ when st.held => t('Release to insert, slide up to cancel', 'Bırakınca eklenir, iptal için yukarı kaydır'),
                        _ => t('Tap ✓ to insert, ✕ to cancel', 'Eklemek için ✓, iptal için ✕'),
                      },
                      key: ValueKey('${st.phase}${st.held}${st.cancelArmed}'),
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.85),
                        fontSize: 12.5,
                      ),
                    ),
                  ),
                ),
              if (live)
                SizedBox(
                  height: 46,
                  child: RepaintBoundary(
                    child: CustomPaint(size: Size.infinite, painter: _LinesPainter(_wave)),
                  ),
                ),
              Row(
                children: [
                  live
                      ? _RoundButton(
                          icon: Icons.close,
                          color: Colors.white.withValues(alpha: 0.22),
                          fg: Colors.white,
                          onTap: widget.onCancel,
                        )
                      : _RoundButton(icon: Icons.close, color: c.special, fg: c.text, onTap: widget.onCancel),
                  Expanded(
                    child: Center(
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 180),
                        child: switch (st.phase) {
                          VoicePhase.listening => Text(
                              _elapsed,
                              key: const ValueKey('clock'),
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.9),
                                fontSize: 15,
                                fontFeatures: const [FontFeature.tabularFigures()],
                              ),
                            ),
                          VoicePhase.finishing => const SizedBox(key: ValueKey('fin')),
                          VoicePhase.error => TextButton(
                              key: const ValueKey('retry'),
                              onPressed: widget.onRetry,
                              style: TextButton.styleFrom(foregroundColor: c.accent),
                              child: Text(t('Try again', 'Tekrar dene')),
                            ),
                          VoicePhase.setup => TextButton(
                              key: const ValueKey('setup'),
                              onPressed: widget.onOpenSettings,
                              style: TextButton.styleFrom(foregroundColor: c.accent),
                              child: Text(t('Open Quiet Keys', "Quiet Keys'i aç")),
                            ),
                        },
                      ),
                    ),
                  ),
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 180),
                    transitionBuilder: (child, a) => ScaleTransition(scale: a, child: child),
                    child: switch (st.phase) {
                      VoicePhase.finishing => const SizedBox(
                          key: ValueKey('spin'),
                          width: 52,
                          height: 52,
                          child: Padding(
                            padding: EdgeInsets.all(14),
                            child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white),
                          ),
                        ),
                      VoicePhase.listening => _RoundButton(
                          key: const ValueKey('done'),
                          icon: Icons.check,
                          color: Colors.white,
                          fg: _GlowPainter.deep,
                          onTap: widget.onDone,
                        ),
                      _ => const SizedBox(key: ValueKey('none'), width: 52),
                    },
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Transcript extends StatelessWidget {
  final VoiceState st;
  final KeyboardColors c;
  final String placeholder;
  const _Transcript(this.st, this.c, this.placeholder);

  @override
  Widget build(BuildContext context) {
    final empty = st.finalText.isEmpty && st.partial.trim().isEmpty;
    return Align(
      alignment: Alignment.topLeft,
      child: SingleChildScrollView(
        reverse: true,
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 220),
          child: empty
              ? Text(placeholder, key: const ValueKey('ph'), style: TextStyle(color: c.subtle, fontSize: 18))
              : Text.rich(
                  TextSpan(children: [
                    TextSpan(text: st.finalText, style: TextStyle(color: c.text)),
                    if (st.partial.trim().isNotEmpty)
                      TextSpan(
                        text: '${st.finalText.isEmpty ? '' : ' '}${st.partial.trim()}',
                        style: TextStyle(color: c.subtle),
                      ),
                  ]),
                  key: const ValueKey('tx'),
                  style: const TextStyle(fontSize: 18, height: 1.35),
                ),
        ),
      ),
    );
  }
}

class _RoundButton extends StatelessWidget {
  final IconData icon;
  final Color color, fg;
  final VoidCallback onTap;
  const _RoundButton({super.key, required this.icon, required this.color, required this.fg, required this.onTap});

  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          width: 52,
          height: 52,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          child: Icon(icon, size: 26, color: fg),
        ),
      );
}

/// The motion, stepped every frame.
///
/// [loud] follows the microphone quickly up and slowly down. [history] keeps recent loudness
/// samples: the newest sits in the middle of the lines and older ones drift outwards, so each
/// syllable ripples to both sides. [swell] is a slower copy of [loud] that lifts the glow.
class _WaveModel extends ChangeNotifier {
  static const _sampleEvery = 0.045; // seconds between history samples
  static const historyLength = 40;

  double loud = 0;
  double swell = 0;
  double time = 0;

  /// 0 → 1 as the panel opens (the glow rises), back to 0 when nothing is live.
  double presence = 0;

  /// 0 = blue, 1 = red (cancel armed); blends smoothly both ways.
  double red = 0;

  final history = List<double>.filled(historyLength, 0);

  /// 0..1 between the last history sample and the next: lets the ripple glide, not step.
  double phase = 0;

  final _rand = math.Random(7);
  Duration _last = Duration.zero;
  double _sinceSample = 0;

  void step(Duration elapsed, double target, bool live, bool armed) {
    final dt = ((elapsed - _last).inMicroseconds / 1e6).clamp(0.0, 0.05);
    _last = elapsed;
    time += dt;
    final k = target > loud ? 20.0 : 6.0;
    loud += (target - loud) * (1 - math.exp(-k * dt));
    swell += (loud - swell) * (1 - math.exp(-3.5 * dt));
    presence += ((live ? 1.0 : 0.0) - presence) * (1 - math.exp(-6 * dt));
    red += ((armed ? 1.0 : 0.0) - red) * (1 - math.exp(-10 * dt));
    _sinceSample += dt;
    while (_sinceSample >= _sampleEvery) {
      _sinceSample -= _sampleEvery;
      for (var i = historyLength - 1; i > 0; i--) {
        history[i] = history[i - 1];
      }
      // Speech is uneven: each sample gets its own share of the current loudness.
      history[0] = loud * (0.35 + 0.65 * _rand.nextDouble());
    }
    phase = _sinceSample / _sampleEvery;
    notifyListeners();
  }

  /// Loudness at a distance (in samples, may be fractional) from the middle.
  double at(double d) {
    final p = d - phase;
    if (p <= 0) return history[0] * (1 + p).clamp(0.0, 1.0);
    final i = p.floor();
    if (i >= historyLength - 1) return 0;
    final f = p - i;
    return history[i] * (1 - f) + history[i + 1] * f;
  }
}

/// A large blurred dome of blue light rising from below the keyboard. It breathes slowly on
/// its own, drifts a little from side to side, and climbs higher while you speak.
class _GlowPainter extends CustomPainter {
  static const deep = Color(0xFF3D7BFF);
  static const light = Color(0xFF8FB8FF);
  static const redDeep = Color(0xFFFF6B6B);
  static const redLight = Color(0xFFFFB0A8);

  final _WaveModel m;
  final bool dark;
  _GlowPainter(this.m, this.dark) : super(repaint: m);

  @override
  void paint(Canvas canvas, Size size) {
    final p = m.presence;
    if (p < 0.01) return;
    final w = size.width, h = size.height;
    final t = m.time;
    final breathe = math.sin(t * 1.3) * 0.03;
    // How far up the dome reaches, as a share of the height: rises in when opening,
    // then lifts with the voice.
    final reach = (0.62 + 0.22 * m.swell + breathe) * Curves.easeOutCubic.transform(p.clamp(0.0, 1.0));
    final top = h * (1 - reach);
    final rx = w * 0.85;
    final ry = h - top + h * 0.35;
    final cx = w / 2 + math.sin(t * 0.6) * w * 0.04;
    final cy = top + ry;
    final blur = MaskFilter.blur(BlurStyle.normal, h * 0.14);
    final alpha = p.clamp(0.0, 1.0) * (dark ? 0.95 : 1.0);

    // Wide soft outer light.
    canvas.drawOval(
      Rect.fromCenter(center: Offset(cx, cy), width: rx * 2.2, height: ry * 2),
      Paint()
        ..color = Color.lerp(light, redLight, m.red)!.withValues(alpha: 0.75 * alpha)
        ..maskFilter = blur,
    );
    // Deeper core, drifting the other way, swelling with the voice.
    final cx2 = w / 2 - math.sin(t * 0.8 + 1) * w * 0.06;
    final core = 0.78 + 0.12 * m.swell;
    canvas.drawOval(
      Rect.fromCenter(center: Offset(cx2, cy + ry * 0.12), width: rx * 2 * core, height: ry * 1.9 * core),
      Paint()
        ..color = Color.lerp(deep, redDeep, m.red)!.withValues(alpha: 0.9 * alpha)
        ..maskFilter = blur,
    );
  }

  @override
  bool shouldRepaint(_GlowPainter old) => old.m != m || old.dark != dark;
}

/// Thin white lines around the centre: dots at rest, rippling outwards as you speak, fading
/// towards both ends.
class _LinesPainter extends CustomPainter {
  final _WaveModel m;
  _LinesPainter(this.m) : super(repaint: m);

  @override
  void paint(Canvas canvas, Size size) {
    const barW = 2.0, gap = 4.5;
    final half = math.min(_WaveModel.historyLength - 2, ((size.width * 0.62) / (barW + gap) / 2).floor());
    final mid = size.height / 2;
    final cx = size.width / 2;
    final p = Paint()
      ..strokeCap = StrokeCap.round
      ..strokeWidth = barW;
    final presence = m.presence.clamp(0.0, 1.0);
    for (var i = -half; i <= half; i++) {
      final d = i.abs().toDouble();
      final edge = d / (half + 1);
      final fade = 1 - edge * edge;
      final shimmer = 0.75 + 0.25 * math.sin(m.time * 7 + i * 1.3);
      // A gentle curve so quieter speech still shows clearly.
      final v = math.pow(m.at(d), 0.75) * shimmer * (1 - edge * 0.5);
      final hgt = (2.5 + v * (size.height - 4)) * presence;
      if (hgt < 0.5) continue;
      p.color = Colors.white.withValues(alpha: (0.35 + 0.6 * fade) * presence);
      final x = cx + i * (barW + gap);
      canvas.drawLine(Offset(x, mid - hgt / 2), Offset(x, mid + hgt / 2), p);
    }
  }

  @override
  bool shouldRepaint(_LinesPainter old) => old.m != m;
}
