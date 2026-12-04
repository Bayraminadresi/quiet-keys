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
  late final Ticker _ticker;
  final _wave = _WaveModel();

  @override
  void initState() {
    super.initState();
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
    _ticker.dispose();
    _wave.dispose();
    super.dispose();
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
          child: ClipRect(child: CustomPaint(painter: _GlowPainter(_wave, dark, c.glow))),
        ),
        if (live)
          // Only the light, the lines and one short line of text, as in hold-to-talk apps.
          // Without a finger on the glass (a quick tap opened it), a tap anywhere finishes.
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: st.held || st.phase != VoicePhase.listening ? null : widget.onDone,
            child: Column(
              children: [
                // What you say, live: settled words in full colour, the guess still forming dimmer.
                Expanded(
                  flex: 5,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(18, 12, 18, 6),
                    child: _LiveText(st, c),
                  ),
                ),
                SizedBox(
                  height: 20,
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 220),
                    child: Text(
                      switch (st) {
                        _ when st.phase == VoicePhase.finishing => t('Recognizing…', 'Tanınıyor…'),
                        _ when st.cancelArmed => t('Release to cancel', 'Bırakınca iptal edilir'),
                        _ when st.held => t('Slide up to cancel', 'İptal için yukarı kaydır'),
                        _ => t('Tap to finish', 'Bitirmek için dokun'),
                      },
                      key: ValueKey('${st.phase}${st.held}${st.cancelArmed}'),
                      style: TextStyle(color: Colors.white.withValues(alpha: 0.9), fontSize: 13.5),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  height: 46,
                  child: RepaintBoundary(
                    child: CustomPaint(size: Size.infinite, painter: _LinesPainter(_wave)),
                  ),
                ),
                const Spacer(flex: 3),
              ],
            ),
          )
        else
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
            child: Column(
              children: [
                Expanded(
                  child: Center(
                    child: Text(
                      st.message,
                      textAlign: TextAlign.center,
                      style: TextStyle(color: c.text, fontSize: 15, height: 1.35),
                    ),
                  ),
                ),
                Row(
                  children: [
                    _RoundButton(icon: Icons.close, color: c.special, fg: c.text, onTap: widget.onCancel),
                    Expanded(
                      child: Center(
                        child: st.phase == VoicePhase.error
                            ? TextButton(
                                onPressed: widget.onRetry,
                                style: TextButton.styleFrom(foregroundColor: c.accent),
                                child: Text(t('Try again', 'Tekrar dene')),
                              )
                            : TextButton(
                                onPressed: widget.onOpenSettings,
                                style: TextButton.styleFrom(foregroundColor: c.accent),
                                child: Text(t('Open Quiet Keys', "Quiet Keys'i aç")),
                              ),
                      ),
                    ),
                    const SizedBox(width: 52),
                  ],
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _LiveText extends StatelessWidget {
  final VoiceState st;
  final KeyboardColors c;
  const _LiveText(this.st, this.c);

  @override
  Widget build(BuildContext context) {
    final partial = st.partial.trim();
    if (st.finalText.isEmpty && partial.isEmpty) return const SizedBox.expand();
    return Align(
      alignment: Alignment.bottomCenter,
      child: SingleChildScrollView(
        reverse: true,
        child: Text.rich(
          TextSpan(children: [
            TextSpan(text: st.finalText, style: TextStyle(color: c.text)),
            if (partial.isNotEmpty)
              TextSpan(
                text: '${st.finalText.isEmpty ? '' : ' '}$partial',
                style: TextStyle(color: c.text.withValues(alpha: 0.55)),
              ),
          ]),
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 18, height: 1.35, fontWeight: FontWeight.w500),
        ),
      ),
    );
  }
}

class _RoundButton extends StatelessWidget {
  final IconData icon;
  final Color color, fg;
  final VoidCallback onTap;
  const _RoundButton({required this.icon, required this.color, required this.fg, required this.onTap});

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
    swell += (loud - swell) * (1 - math.exp(-7 * dt));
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

/// Blurred blue light rising from below the keyboard, made of several soft blobs that each
/// drift sideways and bob up and down at their own pace. Together their tops form a wavy edge
/// that keeps changing, light and deep patches swirl inside, and the whole glow jumps up with
/// each loud syllable.
class _GlowPainter extends CustomPainter {
  static const redDeep = Color(0xFFFF6B6B);
  static const redLight = Color(0xFFFFB0A8);
  static const redPale = Color(0xFFFFD6D0);

  /// Each blob: base x (0..1 of width), sideways range, sideways speed, bob speed, phase,
  /// size, tone (0 = pale, 1 = light, 2 = deep).
  static const _blobs = [
    (0.50, 0.10, 0.35, 0.9, 0.0, 1.25, 1),
    (0.18, 0.16, 0.55, 1.4, 1.7, 0.80, 2),
    (0.82, 0.16, 0.48, 1.2, 3.1, 0.80, 2),
    (0.35, 0.22, 0.80, 1.9, 4.4, 0.62, 1),
    (0.68, 0.22, 0.72, 2.2, 0.9, 0.60, 1),
    (0.50, 0.30, 0.95, 1.6, 2.6, 0.45, 0),
    (0.25, 0.25, 1.10, 2.5, 5.2, 0.40, 0),
  ];

  final _WaveModel m;
  final bool dark;
  /// The theme's glow colour: deep patches use it as is, lighter ones mix in white.
  final Color base;
  _GlowPainter(this.m, this.dark, this.base) : super(repaint: m);

  @override
  void paint(Canvas canvas, Size size) {
    final p = m.presence;
    if (p < 0.01) return;
    final w = size.width, h = size.height;
    final t = m.time;
    final rise = Curves.easeOutCubic.transform(p.clamp(0.0, 1.0));
    final alpha = p.clamp(0.0, 1.0) * (dark ? 0.95 : 1.0);
    final tones = [
      Color.lerp(Color.lerp(base, Colors.white, 0.72)!, redPale, m.red)!,
      Color.lerp(Color.lerp(base, Colors.white, 0.42)!, redLight, m.red)!,
      Color.lerp(base, redDeep, m.red)!,
    ];
    final blur = MaskFilter.blur(BlurStyle.normal, h * 0.10);

    // A wide base so the bottom is always filled, breathing slowly.
    final baseReach = (0.4 + 0.05 * math.sin(t * 1.1) + 0.18 * m.swell) * rise;
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(w / 2, h * (1 - baseReach) + h * 0.9),
        width: w * 1.9,
        height: h * 1.8,
      ),
      Paint()
        ..color = tones[1].withValues(alpha: 0.8 * alpha)
        ..maskFilter = blur,
    );

    for (final (bx, range, sway, bob, ph, sz, tone) in _blobs) {
      final cx = w * (bx + range * math.sin(t * sway + ph));
      // Each blob bobs on its own and also jumps with the voice, the small ones more.
      final lift = 0.07 * math.sin(t * bob + ph * 1.3) + (0.45 / sz) * 0.3 * m.swell + 0.08 * m.loud;
      final reach = (0.28 + 0.14 * sz + lift) * rise;
      final rw = w * 0.55 * sz * (1 + 0.08 * math.sin(t * bob * 0.7 + ph));
      final rh = h * 0.6 * sz;
      final top = h * (1 - reach);
      canvas.drawOval(
        Rect.fromLTWH(cx - rw, top, rw * 2, rh * 2),
        Paint()
          ..color = tones[tone].withValues(alpha: (tone == 0 ? 0.55 : 0.75) * alpha)
          ..maskFilter = blur,
      );
    }
  }

  @override
  bool shouldRepaint(_GlowPainter old) => old.m != m || old.dark != dark || old.base != base;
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
