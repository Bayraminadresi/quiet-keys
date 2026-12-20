import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../keyboard/keyboard_theme.dart';
import '../keyboard/voice_panel.dart';
import '../shared/layouts.dart';
import '../shared/prefs.dart';
import 'settings_page.dart' show AppBridge;
import 'strings.dart';
import 'tour_kit.dart';

/// First-run tour: welcome and language, then each gesture played as a small looping
/// animation on a drawn keyboard, then privacy. Shown again from Settings.
class IntroPage extends StatefulWidget {
  final VoidCallback onDone;
  const IntroPage({super.key, required this.onDone});

  @override
  State<IntroPage> createState() => _IntroPageState();
}

class _IntroPageState extends State<IntroPage> {
  KbLayout _layout = KbLayout.f;
  List<KbLayout> _enabled = KbLayout.values;

  @override
  void initState() {
    super.initState();
    AppBridge.prefs().then((p) {
      if (mounted) {
        setState(() {
          _layout = p.layout;
          _enabled = p.enabledLayouts;
        });
      }
    }).catchError((_) {});
  }

  /// The layout picked in the tour becomes the keyboard's layout (and stays offered on ?123).
  Future<void> _setLayout(KbLayout l) async {
    setState(() => _layout = l);
    await AppBridge.set(Prefs.keyLayout, l.name);
    if (!_enabled.contains(l)) {
      _enabled = [..._enabled, l];
      await AppBridge.set(
        Prefs.keyEnabled,
        [for (final x in KbLayout.values) if (_enabled.contains(x)) x.name].join(','),
      );
    }
  }

  Future<void> _setLang(String l) async {
    S.setLang(l);
    setState(() {});
    await AppBridge.setLang(l);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return TourScaffold(
      skipLabel: S.skip,
      nextLabel: S.next,
      startLabel: S.start,
      startIcon: Icons.keyboard_alt_outlined,
      onDone: widget.onDone,
      pages: [
        TourPageData(
          panel: scheme.primaryContainer,
          art: const _WelcomeArt(),
          title: S.welcomeTitle,
          text: S.welcomeText,
          extra: TourLanguageChoice<String>(
            value: S.lang,
            options: const [('en', 'English'), ('tr', 'Türkçe')],
            onChanged: _setLang,
          ),
        ),
        TourPageData(
          panel: scheme.secondaryContainer,
          art: const _LayoutsArt(),
          title: S.tourLayoutsTitle,
          text: S.tourLayoutsText,
          extra: TourLanguageChoice<KbLayout>(
            value: _layout,
            options: [
              (KbLayout.f, 'Türkçe F'),
              (KbLayout.trq, 'Türkçe Q'),
              (KbLayout.q, S.lang == 'tr' ? 'İngilizce Q' : 'English Q'),
            ],
            onChanged: _setLayout,
          ),
        ),
        TourPageData(
          panel: scheme.tertiaryContainer,
          art: TourPrivacyArt(
            icon: Icons.lock_outline,
            chips: [
              (Icons.wifi_off, S.chipNoInternet),
              (Icons.visibility_off_outlined, S.chipNothingSaved),
              (Icons.mic_none, S.chipVoiceOnPhone),
              (Icons.code, S.chipOpenSource),
            ],
          ),
          title: S.tourPrivacyTitle,
          text: S.tourPrivacyText,
        ),
        TourPageData(
          panel: scheme.primaryContainer,
          art: _GlideArt(layout: _layout),
          title: S.tourGlideTitle,
          text: S.tourGlideText,
        ),
        TourPageData(
          panel: scheme.secondaryContainer,
          art: const _LearnArt(),
          title: S.tourLearnTitle,
          text: S.tourLearnText,
        ),
        TourPageData(
          panel: scheme.primaryContainer,
          art: const _TrackpadArt(),
          title: S.tourTrackpadTitle,
          text: S.tourTrackpadText,
        ),
        TourPageData(
          panel: scheme.secondaryContainer,
          art: const _DeleteArt(),
          title: S.tourDeleteTitle,
          text: S.tourDeleteText,
        ),
        TourPageData(
          panel: scheme.tertiaryContainer,
          art: const _HoldArt(),
          title: S.tourHoldTitle,
          text: S.tourHoldText,
        ),
        TourPageData(
          panel: scheme.primaryContainer,
          art: const _CaseArt(),
          title: S.tourCaseTitle,
          text: S.tourCaseText,
        ),
        TourPageData(
          panel: scheme.tertiaryContainer,
          art: const _VoiceArt(),
          title: S.tourVoiceTitle,
          text: S.tourVoiceText,
        ),
        TourPageData(
          panel: scheme.secondaryContainer,
          art: TourPrivacyArt(
            icon: Icons.auto_awesome_outlined,
            chips: [
              (Icons.emoji_emotions_outlined, S.chipEmoji),
              (Icons.spellcheck, S.chipSpell),
              (Icons.calculate_outlined, S.chipSums),
              (Icons.content_paste, S.chipClipboard),
              (Icons.vertical_split_outlined, S.chipSplit),
              (Icons.palette_outlined, S.chipThemes),
              (Icons.save_alt, S.chipBackup),
            ],
          ),
          title: S.tourMoreTitle,
          text: S.tourMoreText,
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Drawing helpers. Every drawing sits on a 280 x 230 canvas.

/// Eased progress of [t] through the window [a, b].
double _seg(double t, double a, double b) =>
    Curves.easeInOut.transform(((t - a) / (b - a)).clamp(0.0, 1.0));

/// Rebuilds its child every frame with the loop position 0..1.
class _Loop extends StatefulWidget {
  final Duration period;
  final Widget Function(BuildContext context, double t) builder;
  const _Loop({required this.period, required this.builder});

  @override
  State<_Loop> createState() => _LoopState();
}

class _LoopState extends State<_Loop> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: widget.period,
  )..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _c,
    builder: (context, _) => widget.builder(context, _c.value),
  );
}

KeyboardColors _kbColors(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark
    ? KeyboardColors.dark
    : KeyboardColors.light;

const _fRows = [
  'f g ğ ı o d r n h p q w',
  'u i e a ü t k m l y ş x',
  'j ö v c ç z s b',
];
const _trqRows = [
  'q w e r t y u ı o p ğ ü',
  'a s d f g h j k l ş i',
  'z x c v b n m ö ç',
];
const _qRows = ['q w e r t y u i o p', 'a s d f g h j k l', 'z x c v b n m'];

const _kbW = 264.0, _rowH = 31.0, _kbPad = 4.0;
const _kbH = _rowH * 4 + _kbPad * 2;

/// Horizontal centre (0..1) of the bottom-row keys: ?123, comma, mic, space, full stop, enter.
const _bottomFlex = [3, 2, 2, 10, 2, 3];
double _bottomX(int i) {
  final total = _bottomFlex.reduce((a, b) => a + b);
  final before = _bottomFlex.take(i).fold(0, (a, b) => a + b);
  return (before + _bottomFlex[i] / 2) / total;
}

/// Point on the drawn keyboard: [fx] across 0..1, [row] counted from the top, .5 = middle of row 0.
Offset _kbPoint(double fx, double row) =>
    Offset(_kbPad + fx * (_kbW - _kbPad * 2), _kbPad + row * _rowH);

/// A small keyboard. [blank] 0..1 fades the labels out and melts the keys into the
/// trackpad surface, as the real keyboard does while you hold space.
class _MiniKeyboard extends StatelessWidget {
  final List<String> rows;
  final double blank;
  final String? pressed;
  final Widget? overlay;
  const _MiniKeyboard({
    super.key,
    this.rows = _fRows,
    this.blank = 0,
    this.pressed,
    this.overlay,
  });

  @override
  Widget build(BuildContext context) {
    final c = _kbColors(context);
    Color tint(Color base, String id) {
      final b = id == pressed ? Color.lerp(base, c.pressedTint, 0.45)! : base;
      return Color.lerp(b, c.trackpad, blank)!;
    }

    Widget key(
      String id, {
      String? label,
      IconData? icon,
      bool special = false,
      bool accent = false,
      int flex = 2,
      IconData? hint,
    }) {
      final base = accent ? c.accent : (special ? c.special : c.key);
      final fg = accent ? c.onAccent : c.text;
      return Expanded(
        flex: flex,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 1.5, vertical: 2.5),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: tint(base, id),
              borderRadius: BorderRadius.circular(4.5),
              boxShadow: blank > 0.5
                  ? null
                  : [BoxShadow(color: c.shadow, offset: const Offset(0, 0.8))],
            ),
            child: Opacity(
              opacity: 1 - blank,
              child: Stack(
                children: [
                  Center(
                    child: icon != null
                        ? Icon(icon, size: 13, color: fg)
                        : Text(
                            label ?? id,
                            style: TextStyle(
                              fontSize: (label ?? id).length > 2 ? 8.5 : 12.5,
                              color: fg,
                              height: 1,
                            ),
                          ),
                  ),
                  if (hint != null)
                    Positioned(
                      top: 1.5,
                      right: 1.5,
                      child: Icon(hint, size: 7, color: c.subtle),
                    ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    Widget letterRow(String r, {bool edges = false}) {
      final letters = r.split(' ');
      final spare = 12 - letters.length - (edges ? 3 : 0);
      return SizedBox(
        height: _rowH,
        child: Row(
          children: [
            if (edges)
              key('shift', icon: Icons.arrow_upward, special: true, flex: 3),
            if (spare > 0) Spacer(flex: spare),
            for (final l in letters) key(l),
            if (spare > 0) Spacer(flex: spare),
            if (edges)
              key(
                'del',
                icon: Icons.backspace_outlined,
                special: true,
                flex: 3,
              ),
          ],
        ),
      );
    }

    final board = Container(
      width: _kbW,
      height: _kbH,
      padding: const EdgeInsets.all(_kbPad),
      decoration: BoxDecoration(
        color: c.background,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: [
          letterRow(rows[0]),
          letterRow(rows[1]),
          letterRow(rows[2], edges: true),
          SizedBox(
            height: _rowH,
            child: Row(
              children: [
                key('123', label: '?123', special: true, flex: _bottomFlex[0]),
                key(',', flex: _bottomFlex[1]),
                key('mic', icon: Icons.mic_none, special: true, flex: _bottomFlex[2]),
                key('space', label: '', flex: _bottomFlex[3]),
                key('.', flex: _bottomFlex[4]),
                key(
                  'enter',
                  icon: Icons.keyboard_return,
                  accent: true,
                  flex: _bottomFlex[5],
                ),
              ],
            ),
          ),
        ],
      ),
    );
    if (overlay == null) return board;
    return SizedBox(
      width: _kbW,
      height: _kbH,
      child: Stack(clipBehavior: Clip.none, children: [board, overlay!]),
    );
  }
}

/// A fingertip; [press] 0..1 shrinks it a little as it touches down.
class _Finger extends StatelessWidget {
  final Offset at;
  final double opacity;
  final double press;
  const _Finger(this.at, {this.opacity = 1, this.press = 1});

  @override
  Widget build(BuildContext context) {
    final d = 30 - 6 * press;
    return Positioned(
      left: at.dx - d / 2,
      top: at.dy - d / 2,
      child: IgnorePointer(
        child: Opacity(
          opacity: opacity.clamp(0.0, 1.0),
          child: Container(
            width: d,
            height: d,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: const Color(0x55000000),
              border: Border.all(color: const Color(0xCCFFFFFF), width: 2),
            ),
          ),
        ),
      ),
    );
  }
}

/// A text field above the keyboard.
class _Field extends StatelessWidget {
  final Widget child;
  const _Field(this.child);

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: _kbW,
      height: 52,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      alignment: Alignment.centerLeft,
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(12),
        boxShadow: const [
          BoxShadow(
            color: Color(0x1A000000),
            blurRadius: 6,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: DefaultTextStyle(
        style: TextStyle(fontSize: 15, color: scheme.onSurface, height: 1.2),
        child: child,
      ),
    );
  }
}

/// Blinking text cursor.
Widget _caret(BuildContext context, double t, {double blinkHz = 2}) {
  final on = (t * blinkHz * 4) % 1 < 0.6;
  return Container(
    width: 2,
    height: 18,
    color: on ? harfAccent : Colors.transparent,
  );
}

Widget _fieldAndKeyboard(Widget field, Widget keyboard) => Column(
  mainAxisAlignment: MainAxisAlignment.center,
  children: [field, const SizedBox(height: 14), keyboard],
);

// ---------------------------------------------------------------------------
// Pages.

/// The finger slides over the letters of a word without lifting; a line follows it, and
/// when it lifts the whole word is written.
class _GlideArt extends StatelessWidget {
  final KbLayout layout;
  const _GlideArt({required this.layout});

  @override
  Widget build(BuildContext context) {
    final rows = switch (layout) { KbLayout.f => _fRows, KbLayout.trq => _trqRows, KbLayout.q => _qRows };
    final word = layout == KbLayout.q ? 'hello' : 'merhaba';
    // Middle of each letter's key, as the mini keyboard lays them out (24 units a row).
    Offset centre(String ch) {
      for (var r = 0; r < 3; r++) {
        final letters = rows[r].split(' ');
        final i = letters.indexOf(ch);
        if (i < 0) continue;
        final edges = r == 2;
        final spare = math.max(0, 12 - letters.length - (edges ? 3 : 0));
        final before = (edges ? 3 : 0) + spare + 2 * i + 1;
        return _kbPoint(before / 24, r + 0.5);
      }
      return Offset.zero;
    }
    final points = [for (final ch in word.split('')) centre(ch)];
    Offset along(double f) {
      final x = f * (points.length - 1);
      final i = x.floor().clamp(0, points.length - 2);
      return Offset.lerp(points[i], points[i + 1], Curves.easeInOut.transform((x - i).clamp(0.0, 1.0)))!;
    }
    return _Loop(
      period: const Duration(milliseconds: 5200),
      builder: (context, t) {
        final c = _kbColors(context);
        final f = _seg(t, 0.14, 0.62);
        final down = t > 0.12 && t < 0.64;
        final written = t > 0.66;
        final trail = [for (var k = 0; k <= 60; k++) along(f * k / 60)];
        final shown = word[0].toUpperCase() + word.substring(1);
        return _fieldAndKeyboard(
          _Field(Row(children: [Text(written ? '$shown ' : ''), _caret(context, t)])),
          _MiniKeyboard(
            rows: rows,
            overlay: Stack(
              children: [
                if (down || t < 0.72)
                  Positioned.fill(
                    child: Opacity(
                      opacity: 1 - _seg(t, 0.64, 0.72),
                      child: CustomPaint(painter: _TrailPainter(f > 0 ? trail : const [], c.accent)),
                    ),
                  ),
                _Finger(along(f), opacity: _seg(t, 0.06, 0.12) - _seg(t, 0.64, 0.7), press: down ? 1 : 0),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _TrailPainter extends CustomPainter {
  final List<Offset> points;
  final Color color;
  _TrailPainter(this.points, this.color);

  @override
  void paint(Canvas canvas, Size size) {
    if (points.length < 2) return;
    final paint = Paint()
      ..color = color.withValues(alpha: 0.75)
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;
    canvas.drawPath(Path()..addPolygon(points, false), paint);
  }

  @override
  bool shouldRepaint(_TrailPainter old) => true;
}

/// Selected words and the TT button in the strip: small letters, First Letters, CAPITALS.
class _CaseArt extends StatelessWidget {
  const _CaseArt();

  @override
  Widget build(BuildContext context) {
    final tr = S.lang == 'tr';
    final forms = tr
        ? const ['iyi akşamlar', 'İyi Akşamlar', 'İYİ AKŞAMLAR']
        : const ['good evening', 'Good Evening', 'GOOD EVENING'];
    return _Loop(
      period: const Duration(milliseconds: 6000),
      builder: (context, t) {
        final c = _kbColors(context);
        final taps = [0.3, 0.55, 0.8];
        final n = taps.where((x) => t > x).length;
        final text = forms[n % 3];
        final tapping = taps.any((x) => t > x - 0.05 && t < x);
        // The strip as the keyboard draws it: emoji, undo, TT, redo and the clipboard.
        Widget icon(IconData i, {bool on = false}) => Container(
          width: 26,
          height: 22,
          decoration: BoxDecoration(
            color: on ? c.pressedTint.withValues(alpha: 0.35) : null,
            borderRadius: BorderRadius.circular(6),
          ),
          child: Icon(i, size: 15, color: c.subtle),
        );
        final ttAt = Offset(_kbW - 6 - 26 * 2.5, 15);
        return Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            _Field(Text(text, style: TextStyle(backgroundColor: harfAccent.withValues(alpha: 0.28)))),
            const SizedBox(height: 14),
            SizedBox(
              width: _kbW,
              height: 30 + _kbH,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Column(
                    children: [
                      Container(
                        width: _kbW,
                        height: 30,
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                        decoration: BoxDecoration(
                          color: c.background,
                          borderRadius: const BorderRadius.vertical(top: Radius.circular(12)),
                        ),
                        child: Row(
                          children: [
                            icon(Icons.emoji_emotions_outlined),
                            icon(Icons.undo),
                            const Spacer(),
                            icon(Icons.text_fields, on: tapping),
                            icon(Icons.redo),
                            icon(Icons.content_paste),
                          ],
                        ),
                      ),
                      Transform.translate(offset: const Offset(0, -6), child: const _MiniKeyboard()),
                    ],
                  ),
                  _Finger(ttAt, opacity: _seg(t, 0.16, 0.22) - _seg(t, 0.86, 0.92), press: tapping ? 1 : 0),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

/// Holding a top-row key brings its digit and accent up above it; lifting types the digit.
/// Then a double tap on shift locks the capitals.
class _HoldArt extends StatelessWidget {
  const _HoldArt();

  @override
  Widget build(BuildContext context) {
    // 'o' is the fifth key of the F top row, so its digit is 5 and its accent ô.
    final key = _kbPoint(9 / 24, 0.5);
    final shift = _kbPoint(1.5 / 24, 2.5);
    final tr = S.lang == 'tr';
    final before = tr ? 'Saat ' : 'At ';
    return _Loop(
      period: const Duration(milliseconds: 6400),
      builder: (context, t) {
        final c = _kbColors(context);
        final holding = t > 0.12 && t < 0.46;
        final popup = t > 0.24 && t < 0.46;
        final typed = t > 0.46;
        final taps = [0.62, 0.7];
        final tapping = taps.any((x) => t > x - 0.03 && t < x + 0.02);
        final locked = t > 0.72;
        final fingerAt = t < 0.54 ? key : Offset.lerp(key, shift, _seg(t, 0.5, 0.58))!;
        final fingerOn = _seg(t, 0.06, 0.12) - _seg(t, 0.9, 0.96);
        final rows = locked ? [for (final r in _fRows) _upper(r)] : _fRows;
        Widget cell(String ch, bool on) => Container(
          width: 24,
          height: 30,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: on ? c.accent : null,
            borderRadius: BorderRadius.circular(6),
          ),
          child: Text(ch, style: TextStyle(fontSize: 15, color: on ? c.onAccent : c.text, height: 1)),
        );
        return Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            _Field(Row(children: [Text(typed ? '${before}5' : before), _caret(context, t)])),
            const SizedBox(height: 40),
            _MiniKeyboard(
              rows: rows,
              pressed: holding ? 'o' : (tapping || locked ? 'shift' : null),
              overlay: Stack(
                clipBehavior: Clip.none,
                children: [
                  if (popup)
                    Positioned(
                      left: key.dx - 14,
                      top: key.dy - 54,
                      child: Container(
                        padding: const EdgeInsets.all(3),
                        decoration: BoxDecoration(
                          color: c.key,
                          borderRadius: BorderRadius.circular(9),
                          boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 6, offset: Offset(0, 2))],
                        ),
                        child: Row(children: [cell('5', true), cell(locked ? 'Ô' : 'ô', false)]),
                      ),
                    ),
                  _Finger(fingerAt, opacity: fingerOn, press: holding || tapping ? 1 : 0),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  static String _upper(String row) => row.replaceAll('i', 'İ').replaceAll('ı', 'I').toUpperCase();
}

class _WelcomeArt extends StatelessWidget {
  const _WelcomeArt();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(32),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x33000000),
                  blurRadius: 18,
                  offset: Offset(0, 8),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(32),
              child: Image.asset(
                'assets/icon.png',
                width: 132,
                height: 132,
                filterQuality: FilterQuality.medium,
              ),
            ),
          ),
          const SizedBox(height: 22),
          Text(
            S.appName,
            maxLines: 1,
            softWrap: false,
            style: TextStyle(
              fontSize: 30,
              fontWeight: FontWeight.w700,
              color: scheme.onPrimaryContainer,
              letterSpacing: 0.3,
            ),
          ),
        ],
      ),
    );
  }
}

/// ?123 is held, a popup lists the layouts, the finger slides to the next one and the keyboard flips.
class _LayoutsArt extends StatelessWidget {
  const _LayoutsArt();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    const layouts = [
      ('Türkçe F', _fRows),
      ('Türkçe Q', _trqRows),
      ('English Q', _qRows),
    ];
    return _Loop(
      period: const Duration(milliseconds: 7500),
      builder: (context, t) {
        final c = _kbColors(context);
        final i = (t * 3).floor() % 3;
        final local = (t * 3) % 1;
        final (name, rows) = layouts[i];
        final holding = local > 0.3 && local < 0.9;
        final popup = _seg(local, 0.42, 0.5) - _seg(local, 0.86, 0.9);
        final slide = _seg(local, 0.56, 0.74);
        final selected = slide > 0.5 ? (i + 1) % 3 : i;
        const cellW = 62.0;
        final start = _kbPoint(_bottomX(0), 3.5);
        final popupTop = _kbPad + 2.0 * _rowH + 4;
        final target = Offset(
          _kbPad + 4 + cellW * ((i + 1) % 3) + cellW / 2,
          popupTop + _rowH / 2,
        );
        final from = Offset(
          _kbPad + 4 + cellW * i + cellW / 2,
          popupTop + _rowH / 2,
        );
        final finger = popup <= 0
            ? start
            : Offset.lerp(
                Offset.lerp(start, from, _seg(local, 0.48, 0.55))!,
                target,
                slide,
              )!;
        return Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 250),
              child: Container(
                key: ValueKey(name),
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  color: scheme.surface,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  name,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: scheme.primary,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 16),
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 220),
              child: _MiniKeyboard(
                key: ValueKey(name),
                rows: rows,
                pressed: holding ? '123' : null,
                overlay: Stack(
                  children: [
                    if (popup > 0)
                      Positioned(
                        left: _kbPad + 4,
                        top: popupTop,
                        child: Opacity(
                          opacity: popup,
                          child: Transform.scale(
                            scale: 0.85 + 0.15 * popup,
                            alignment: Alignment.bottomLeft,
                            child: Container(
                              width: cellW * 3,
                              height: _rowH,
                              padding: const EdgeInsets.all(2),
                              decoration: BoxDecoration(
                                color: c.popup,
                                borderRadius: BorderRadius.circular(6),
                                boxShadow: [
                                  BoxShadow(
                                    color: c.shadow,
                                    blurRadius: 6,
                                    offset: const Offset(0, 1),
                                  ),
                                ],
                              ),
                              child: Row(
                                children: [
                                  for (var k = 0; k < 3; k++)
                                    Expanded(
                                      child: Container(
                                        alignment: Alignment.center,
                                        decoration: BoxDecoration(
                                          color: k == selected
                                              ? c.accent
                                              : Colors.transparent,
                                          borderRadius: BorderRadius.circular(
                                            4,
                                          ),
                                        ),
                                        child: Text(
                                          layouts[k].$1,
                                          style: TextStyle(
                                            fontSize: 8.5,
                                            color: k == selected
                                                ? c.onAccent
                                                : c.text,
                                          ),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    _Finger(
                      finger,
                      opacity: _seg(local, 0.22, 0.3) - _seg(local, 0.88, 0.94),
                      press: holding ? 1 : 0,
                    ),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

/// Hold space: the labels fade, the whole keyboard becomes a trackpad and the cursor follows the finger.
class _TrackpadArt extends StatelessWidget {
  const _TrackpadArt();

  static const _text = 'Yarın sabah görüşürüz';

  @override
  Widget build(BuildContext context) => _Loop(
    period: const Duration(milliseconds: 5200),
    builder: (context, t) {
      final blank = _seg(t, 0.2, 0.3) - _seg(t, 0.8, 0.9);
      final move = _seg(t, 0.32, 0.7);
      final cut = (_text.length - move * (_text.length - 5)).round();
      final start = _kbPoint(_bottomX(3), 3.5);
      final end = _kbPoint(0.16, 1.6);
      final finger = Offset.lerp(start, end, move)!;
      final c = _kbColors(context);
      return _fieldAndKeyboard(
        _Field(
          Row(
            children: [
              Flexible(
                child: Text(
                  _text.substring(0, cut),
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.clip,
                ),
              ),
              _caret(context, t),
              Flexible(
                child: Text(
                  _text.substring(cut),
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.clip,
                ),
              ),
            ],
          ),
        ),
        _MiniKeyboard(
          blank: blank,
          pressed: t > 0.08 && t < 0.78 ? 'space' : null,
          overlay: Stack(
            children: [
              Positioned(
                left: 0,
                right: 0,
                bottom: 8,
                child: Opacity(
                  opacity: blank,
                  child: Center(
                    child: Icon(Icons.open_with, size: 16, color: c.subtle),
                  ),
                ),
              ),
              _Finger(
                finger,
                opacity: _seg(t, 0.04, 0.1) - _seg(t, 0.74, 0.8),
                press: t > 0.08 ? 1 : 0,
              ),
            ],
          ),
        ),
      );
    },
  );
}

/// Slide left from backspace: whole words light up one by one and go when the finger lifts.
/// A new word is typed once; the next time its first letters bring it up in the strip.
class _LearnArt extends StatelessWidget {
  const _LearnArt();

  @override
  Widget build(BuildContext context) {
    final tr = S.lang == 'tr';
    final word = tr ? 'Kapadokya' : 'Kotlin';
    final prefix = word.substring(0, 2);
    final usual = tr ? const ['kadar', 'kapı', 'karar'] : const ['know', 'kind', 'keep'];
    return _Loop(
      period: const Duration(milliseconds: 7000),
      builder: (context, t) {
        final c = _kbColors(context);
        // Round one: the word is typed letter by letter and learned on space.
        // Round two: two letters bring it up; a tap puts it in.
        final second = t >= 0.5;
        final String typed;
        if (!second) {
          final n = (_seg(t, 0.04, 0.3) * word.length).round();
          typed = word.substring(0, n) + (t > 0.33 ? ' ' : '');
        } else if (t < 0.76) {
          typed = prefix.substring(0, (_seg(t, 0.53, 0.62) * 2).round());
        } else {
          typed = '$word ';
        }
        final offered = second && t > 0.6 && t < 0.78;
        final strip = offered ? [usual[0], word, usual[2]] : usual;
        final tapping = t > 0.71 && t < 0.76;
        final learned = _seg(t, 0.33, 0.38) - _seg(t, 0.46, 0.5);
        Widget slot(String w, bool middle) => Expanded(
          child: Container(
            height: 26,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: middle && tapping ? c.pressedTint.withValues(alpha: 0.35) : null,
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              w,
              maxLines: 1,
              style: TextStyle(
                fontSize: 11.5,
                color: middle && offered ? harfAccent : c.text,
                fontWeight: middle ? FontWeight.w600 : FontWeight.w400,
              ),
            ),
          ),
        );
        final slotCentre = Offset(_kbW / 2, 15);
        return Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            _Field(Row(children: [Text(typed), _caret(context, t)])),
            const SizedBox(height: 14),
            SizedBox(
              width: _kbW,
              height: 30 + _kbH,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Column(
                    children: [
                      Container(
                        width: _kbW,
                        height: 30,
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: c.background,
                          borderRadius: const BorderRadius.vertical(top: Radius.circular(12)),
                        ),
                        child: Row(
                          children: [
                            slot(strip[0], false),
                            Container(width: 1, height: 14, color: c.subtle.withValues(alpha: 0.4)),
                            slot(strip[1], true),
                            Container(width: 1, height: 14, color: c.subtle.withValues(alpha: 0.4)),
                            slot(strip[2], false),
                          ],
                        ),
                      ),
                      Transform.translate(offset: const Offset(0, -6), child: const _MiniKeyboard()),
                    ],
                  ),
                  if (learned > 0)
                    Positioned(
                      left: 0,
                      right: 0,
                      top: -12 - 8 * learned,
                      child: Opacity(
                        opacity: learned.clamp(0.0, 1.0),
                        child: Center(
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(color: harfAccent, borderRadius: BorderRadius.circular(20)),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.check, size: 13, color: Colors.white),
                                const SizedBox(width: 4),
                                Text(S.tourLearnBadge, style: const TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w600)),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  _Finger(slotCentre, opacity: _seg(t, 0.64, 0.69) - _seg(t, 0.78, 0.83), press: tapping ? 1 : 0),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

class _DeleteArt extends StatelessWidget {
  const _DeleteArt();

  static const _words = ['Bu', 'akşam', 'sinemaya', 'gidelim', 'mi'];

  @override
  Widget build(BuildContext context) => _Loop(
    period: const Duration(milliseconds: 5000),
    builder: (context, t) {
      final slide = _seg(t, 0.18, 0.6);
      final selected = t < 0.18 ? 0 : (slide * 3).ceil().clamp(0, 3);
      final gone = t > 0.66 && t < 0.94;
      final start = _kbPoint(0.93, 2.5);
      final end = _kbPoint(0.45, 2.3);
      final keep = _words.length - (gone ? 3 : 0);
      return _fieldAndKeyboard(
        _Field(
          Row(
            children: [
              Flexible(
                child: Text.rich(
                  TextSpan(
                    children: [
                      for (var i = 0; i < keep; i++)
                        TextSpan(
                          text: i == 0 ? _words[i] : ' ${_words[i]}',
                          style: i >= _words.length - selected && !gone
                              ? TextStyle(
                                  backgroundColor: harfAccent.withValues(
                                    alpha: 0.28,
                                  ),
                                )
                              : null,
                        ),
                      if (gone) const TextSpan(text: ' '),
                    ],
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.clip,
                ),
              ),
              _caret(context, t),
            ],
          ),
        ),
        _MiniKeyboard(
          pressed: t > 0.1 && t < 0.64 ? 'del' : null,
          overlay: Stack(
            children: [
              _Finger(
                Offset.lerp(start, end, slide)!,
                opacity: _seg(t, 0.04, 0.1) - _seg(t, 0.62, 0.68),
                press: t > 0.1 ? 1 : 0,
              ),
            ],
          ),
        ),
      );
    },
  );
}

/// Tap the mic: the keyboard turns into the listening panel, words appear, ✓ puts them in.
/// Hold the mic and speak: the keyboard's real voice panel (glow, lines, live words and
/// "Slide up to cancel") plays with made-up loudness; lifting the finger puts the words in.
class _VoiceArt extends StatefulWidget {
  const _VoiceArt();

  @override
  State<_VoiceArt> createState() => _VoiceArtState();
}

class _VoiceArtState extends State<_VoiceArt> {
  VoiceState? _state;

  @override
  void dispose() {
    _state?.level.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final said = S.lang == 'tr'
        ? const ['Akşam', 'yedide', 'kafede', 'buluşalım']
        : const ['See', 'you', 'at', 'seven'];
    return _Loop(
      period: const Duration(milliseconds: 7000),
      builder: (context, t) {
        final c = _kbColors(context);
        final down = t > 0.08 && t < 0.8;
        final panel = _seg(t, 0.12, 0.18) - _seg(t, 0.8, 0.86);
        final heard = (_seg(t, 0.24, 0.72) * said.length).ceil();
        final inserted = t > 0.84;
        if (panel > 0) {
          final st = _state ??= VoiceState(VoicePhase.listening)..held = true;
          st.held = down;
          st.finalText = said.take(heard > 0 ? heard - 1 : 0).join(' ');
          st.partial = heard > 0 && t < 0.74 ? said[heard - 1] : '';
          if (t >= 0.74) st.finalText = said.take(heard).join(' ');
          final speaking = t > 0.22 && t < 0.74;
          st.addLevel(speaking ? 0.35 + 0.4 * (math.sin(t * 90).abs()) : 0.02);
        } else if (_state != null && t < 0.1) {
          _state!.level.dispose();
          _state = null;
        }
        final keyboard = _MiniKeyboard(pressed: down && panel < 1 ? 'mic' : null);
        // The real panel is drawn at keyboard size and scaled down to the drawing.
        final listening = ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: ColoredBox(
            color: c.background,
            child: FittedBox(
              child: SizedBox(
                width: 360,
                height: 180,
                child: _state == null
                    ? const SizedBox()
                    : VoicePanel(
                        state: _state!,
                        colors: c,
                        t: (en, tr) => S.lang == 'tr' ? tr : en,
                        onCancel: () {},
                        onDone: () {},
                        onRetry: () {},
                        onOpenSettings: () {},
                      ),
              ),
            ),
          ),
        );
        return _fieldAndKeyboard(
          _Field(
            Row(
              children: [
                Flexible(
                  child: Text(
                    inserted ? said.join(' ') : '',
                    maxLines: 1,
                    overflow: TextOverflow.clip,
                  ),
                ),
                _caret(context, t),
              ],
            ),
          ),
          SizedBox(
            width: _kbW,
            height: _kbH,
            child: Stack(
              children: [
                Opacity(opacity: (1 - panel).clamp(0.0, 1.0), child: keyboard),
                if (panel > 0)
                  Opacity(opacity: panel.clamp(0.0, 1.0), child: SizedBox(width: _kbW, height: _kbH, child: listening)),
                _Finger(
                  _kbPoint(_bottomX(2), 3.5),
                  opacity: _seg(t, 0.03, 0.08) - _seg(t, 0.8, 0.85),
                  press: down ? 1 : 0,
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
