import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'keyboard_theme.dart';

enum VoicePhase { listening, finishing, error, setup }

/// What the voice panel shows; owned by the keyboard state.
class VoiceState {
  VoicePhase phase;
  String finalText = '';
  String partial = '';
  String message = '';
  final List<double> levels = [];
  final DateTime started = DateTime.now();
  VoiceState(this.phase, {this.message = ''});

  void addLevel(double v) {
    // Ease toward the new value so the bars breathe instead of flickering.
    final last = levels.isEmpty ? 0.0 : levels.last;
    levels.add(last * 0.35 + v * 0.65);
    if (levels.length > 64) levels.removeAt(0);
  }
}

/// Recording view in the style of chat apps' voice input: live words, a moving waveform,
/// cancel on the left and done on the right. Takes the whole keyboard area.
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

class _VoicePanelState extends State<VoicePanel> {
  Timer? _clock;

  @override
  void initState() {
    super.initState();
    _clock = Timer.periodic(const Duration(milliseconds: 500), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _clock?.cancel();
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
    final listening =
        st.phase == VoicePhase.listening || st.phase == VoicePhase.finishing;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
      child: Column(
        children: [
          Expanded(
            child: listening
                ? _Transcript(st, c, t('Speak now…', 'Konuşabilirsin…'))
                : Center(
                    child: Text(
                      st.message,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: c.text,
                        fontSize: 15,
                        height: 1.35,
                      ),
                    ),
                  ),
          ),
          if (listening)
            SizedBox(
              height: 56,
              child: CustomPaint(
                size: Size.infinite,
                painter: _WavePainter(
                  List.of(st.levels),
                  c.accent,
                  c.subtle.withValues(alpha: 0.35),
                ),
              ),
            ),
          const SizedBox(height: 8),
          Row(
            children: [
              _RoundButton(
                icon: Icons.close,
                color: c.special,
                fg: c.text,
                onTap: widget.onCancel,
              ),
              Expanded(
                child: Center(
                  child: switch (st.phase) {
                    VoicePhase.listening => Text(
                      _elapsed,
                      style: TextStyle(
                        color: c.subtle,
                        fontSize: 15,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    VoicePhase.finishing => Text(
                      t('Finishing…', 'Bitiriliyor…'),
                      style: TextStyle(color: c.subtle, fontSize: 15),
                    ),
                    VoicePhase.error => TextButton(
                      onPressed: widget.onRetry,
                      style: TextButton.styleFrom(foregroundColor: c.accent),
                      child: Text(t('Try again', 'Tekrar dene')),
                    ),
                    VoicePhase.setup => TextButton(
                      onPressed: widget.onOpenSettings,
                      child: Text(t('Open Quiet Keys', 'Quiet Keys\'i aç')),
                    ),
                  },
                ),
              ),
              switch (st.phase) {
                VoicePhase.finishing => SizedBox(
                  width: 52,
                  height: 52,
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: CircularProgressIndicator(
                      strokeWidth: 2.5,
                      color: c.accent,
                    ),
                  ),
                ),
                VoicePhase.listening => _RoundButton(
                  icon: Icons.check,
                  color: c.accent,
                  fg: c.onAccent,
                  onTap: widget.onDone,
                ),
                _ => const SizedBox(width: 52),
              },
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
    final empty = st.finalText.isEmpty && st.partial.isEmpty;
    return Align(
      alignment: Alignment.bottomLeft,
      child: SingleChildScrollView(
        reverse: true,
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 200),
          child: empty
              ? Text(
                  placeholder,
                  key: const ValueKey('ph'),
                  style: TextStyle(color: c.subtle, fontSize: 18),
                )
              : Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: st.finalText,
                        style: TextStyle(color: c.text),
                      ),
                      if (st.partial.isNotEmpty)
                        TextSpan(
                          text:
                              '${st.finalText.isEmpty ? '' : ' '}${st.partial}',
                          style: TextStyle(color: c.subtle),
                        ),
                    ],
                  ),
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
  const _RoundButton({
    required this.icon,
    required this.color,
    required this.fg,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: onTap,
    child: Container(
      width: 52,
      height: 52,
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      child: Icon(icon, color: fg, size: 26),
    ),
  );
}

/// Rounded bars, newest on the right; quiet moments stay as small dots.
class _WavePainter extends CustomPainter {
  final List<double> levels;
  final Color color, idle;
  _WavePainter(this.levels, this.color, this.idle);

  @override
  void paint(Canvas canvas, Size size) {
    const barW = 4.0, gap = 3.5;
    final count = (size.width / (barW + gap)).floor();
    final mid = size.height / 2;
    final paint = Paint()
      ..strokeCap = StrokeCap.round
      ..strokeWidth = barW;
    for (var i = 0; i < count; i++) {
      final li = levels.length - count + i;
      final v = li >= 0 ? levels[li] : 0.0;
      final h = 3 + v * (size.height - 6);
      final x = size.width - (count - i) * (barW + gap) + barW / 2;
      paint.color = li >= 0 && v > 0.04 ? color : idle;
      canvas.drawLine(Offset(x, mid - h / 2), Offset(x, mid + h / 2), paint);
    }
  }

  @override
  bool shouldRepaint(_WavePainter old) => true;
}
