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
  final DateTime started = DateTime.now();

  /// Loudness 0..1, about 25 times a second. A notifier, so only the waveform repaints.
  final level = ValueNotifier<double>(0);
  VoiceState(this.phase, {this.message = ''});

  void addLevel(double v) => level.value = v.clamp(0.0, 1.0);
}

/// Recording view: live words at the top, a waveform in the middle that follows how loud
/// you speak, cancel on the left and done on the right. Takes the whole keyboard area.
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
      _wave.step(elapsed, listening ? widget.state.level.value : 0, listening || phase == VoicePhase.finishing);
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
    return Padding(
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
              height: 72,
              child: RepaintBoundary(
                child: CustomPaint(size: Size.infinite, painter: _WavePainter(_wave, c.accent)),
              ),
            ),
          const SizedBox(height: 6),
          Row(
            children: [
              _RoundButton(icon: Icons.close, color: c.special, fg: c.text, onTap: widget.onCancel),
              Expanded(
                child: Center(
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 180),
                    child: switch (st.phase) {
                      VoicePhase.listening => Text(
                          _elapsed,
                          key: const ValueKey('clock'),
                          style: TextStyle(color: c.subtle, fontSize: 15, fontFeatures: const [FontFeature.tabularFigures()]),
                        ),
                      VoicePhase.finishing => Text(
                          t('Finishing…', 'Bitiriliyor…'),
                          key: const ValueKey('fin'),
                          style: TextStyle(color: c.subtle, fontSize: 15),
                        ),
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
                          child: Text(t('Open Quiet Keys', 'Quiet Keys\'i aç')),
                        ),
                    },
                  ),
                ),
              ),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 180),
                transitionBuilder: (child, a) => ScaleTransition(scale: a, child: child),
                child: switch (st.phase) {
                  VoicePhase.finishing => SizedBox(
                      key: const ValueKey('spin'),
                      width: 52,
                      height: 52,
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: CircularProgressIndicator(strokeWidth: 2.5, color: c.accent),
                      ),
                    ),
                  VoicePhase.listening => _RoundButton(
                      key: const ValueKey('done'),
                      icon: Icons.check,
                      color: c.accent,
                      fg: c.onAccent,
                      onTap: widget.onDone,
                    ),
                  _ => const SizedBox(key: ValueKey('none'), width: 52),
                },
              ),
            ],
          ),
        ],
      ),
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
      alignment: Alignment.bottomLeft,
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
        child: Container(
          width: 52,
          height: 52,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          child: Icon(icon, size: 26, color: fg),
        ),
      );
}

/// The waveform's motion, stepped every frame: follows loudness quickly when it rises and
/// slowly when it falls, so it reacts to each syllable without flickering.
class _WaveModel extends ChangeNotifier {
  double loud = 0;
  double time = 0;

  /// 0 → 1 as the panel opens (bars grow out of the line), back to 0 when nothing is live.
  double presence = 0;
  Duration _last = Duration.zero;

  void step(Duration elapsed, double target, bool live) {
    final dt = ((elapsed - _last).inMicroseconds / 1e6).clamp(0.0, 0.05);
    _last = elapsed;
    time += dt;
    final k = target > loud ? 18.0 : 5.0;
    loud += (target - loud) * (1 - math.exp(-k * dt));
    presence += ((live ? 1.0 : 0.0) - presence) * (1 - math.exp(-9 * dt));
    notifyListeners();
  }
}

/// Bars mirrored around the centre: the middle ones reach highest, each wobbles a little on
/// its own phase, and in silence they settle into small breathing dots.
class _WavePainter extends CustomPainter {
  final _WaveModel m;
  final Color color;
  _WavePainter(this.m, this.color) : super(repaint: m);

  @override
  void paint(Canvas canvas, Size size) {
    const barW = 4.0, gap = 4.0;
    final count = math.min(41, ((size.width * 0.8) / (barW + gap)).floor() | 1);
    final mid = size.height / 2;
    final center = (count - 1) / 2;
    final left = size.width / 2 - center * (barW + gap);
    final p = Paint()
      ..strokeCap = StrokeCap.round
      ..strokeWidth = barW;
    final t = m.time;
    for (var i = 0; i < count; i++) {
      final d = (i - center) / (center + 1);
      final envelope = math.exp(-d * d * 3.2);
      final wobble = 0.55 + 0.45 * math.sin(t * 9 + i * 1.7) * math.cos(t * 4.3 + i * 0.6);
      final breathe = 0.5 + 0.5 * math.sin(t * 2.4 - i * 0.35);
      final idle = 4 + 3 * breathe * envelope;
      final voice = m.loud * envelope * wobble * (size.height - 8);
      final h = (idle + voice) * m.presence;
      if (h < 0.5) continue;
      p.color = color.withValues(alpha: (0.35 + 0.65 * envelope) * m.presence.clamp(0.0, 1.0));
      final x = left + i * (barW + gap);
      canvas.drawLine(Offset(x, mid - h / 2), Offset(x, mid + h / 2), p);
    }
  }

  @override
  bool shouldRepaint(_WavePainter old) => old.color != color || old.m != m;
}
