import 'package:material_ui/material_ui.dart';

/// Brand colour shared by the keyboard and the settings app.
const harfAccent = Color(0xFF2F6FDE);

class KeyboardColors {
  final Color background,
      key,
      special,
      text,
      subtle,
      accent,
      onAccent,
      active,
      popup,
      shadow,
      pressedTint,
      trackpad;

  /// Colour of the light that rises behind voice typing.
  final Color glow;

  const KeyboardColors({
    required this.background,
    required this.key,
    required this.special,
    required this.text,
    required this.subtle,
    required this.accent,
    required this.onAccent,
    required this.active,
    required this.popup,
    required this.shadow,
    required this.pressedTint,
    required this.trackpad,
    this.glow = const Color(0xFF3D7BFF),
  });

  /// A full set from a few hand-picked colours; the rest is mixed from them.
  factory KeyboardColors.of({
    required bool dark,
    required Color background,
    required Color key,
    required Color special,
    required Color text,
    required Color accent,
    Color onAccent = const Color(0xFFFFFFFF),
    Color? glow,
  }) {
    final subtle = Color.lerp(text, background, 0.45)!;
    return KeyboardColors(
      background: background,
      key: key,
      special: special,
      text: text,
      subtle: subtle,
      accent: accent,
      onAccent: onAccent,
      active: Color.lerp(accent, dark ? Colors.black : Colors.white, 0.18)!,
      popup: dark ? Color.lerp(key, Colors.white, 0.08)! : key,
      shadow: dark ? const Color(0x66000000) : const Color(0x33000000),
      pressedTint: subtle,
      trackpad: Color.lerp(background, special, 0.5)!,
      glow: glow ?? accent,
    );
  }

  static const light = KeyboardColors(
    background: Color(0xFFE6E8EC),
    key: Color(0xFFFFFFFF),
    special: Color(0xFFCDD2D9),
    text: Color(0xFF1C1E21),
    subtle: Color(0xFF6B7078),
    accent: harfAccent,
    onAccent: Color(0xFFFFFFFF),
    active: Color(0xFF4F86E8),
    popup: Color(0xFFFFFFFF),
    shadow: Color(0x33000000),
    pressedTint: Color(0xFF8A929C),
    trackpad: Color(0xFFD8DBE0),
  );

  static const dark = KeyboardColors(
    background: Color(0xFF17191C),
    key: Color(0xFF34373C),
    special: Color(0xFF26292D),
    text: Color(0xFFECEEF1),
    subtle: Color(0xFF9BA1A9),
    accent: Color(0xFF4F86E8),
    onAccent: Color(0xFFFFFFFF),
    active: Color(0xFF3A6CC4),
    popup: Color(0xFF45494F),
    shadow: Color(0x66000000),
    pressedTint: Color(0xFFB0B6BE),
    trackpad: Color(0xFF222428),
  );
}

/// A colour theme: one look in two versions, for the phone's light and dark mode.
class KeyboardTheme {
  final String id, nameEn, nameTr;
  final KeyboardColors light, dark;
  const KeyboardTheme(this.id, this.nameEn, this.nameTr, this.light, this.dark);

  KeyboardColors colors(bool isDark) => isDark ? dark : light;
}

KeyboardTheme _theme(
  String id,
  String en,
  String tr, {
  required List<Color> light,
  required List<Color> dark,
  Color darkOnAccent = const Color(0xFFFFFFFF),
  Color? glow,
}) =>
    KeyboardTheme(
      id,
      en,
      tr,
      KeyboardColors.of(
        dark: false,
        background: light[0],
        key: light[1],
        special: light[2],
        text: light[3],
        accent: light[4],
        glow: glow,
      ),
      KeyboardColors.of(
        dark: true,
        background: dark[0],
        key: dark[1],
        special: dark[2],
        text: dark[3],
        accent: dark[4],
        onAccent: darkOnAccent,
        glow: glow,
      ),
    );

/// Each theme: background, key, special key, text, accent; for light and for dark.
final keyboardThemes = <KeyboardTheme>[
  const KeyboardTheme('classic', 'Classic', 'Klasik', KeyboardColors.light, KeyboardColors.dark),
  _theme('ocean', 'Ocean', 'Okyanus',
      light: const [Color(0xFFD9EAF1), Color(0xFFFFFFFF), Color(0xFFB4D1DE), Color(0xFF0E2A38), Color(0xFF0E7C9E)],
      dark: const [Color(0xFF0A1C25), Color(0xFF17333F), Color(0xFF10272F), Color(0xFFE2F3F8), Color(0xFF22A9CC)]),
  _theme('forest', 'Forest', 'Orman',
      light: const [Color(0xFFE0EADF), Color(0xFFFFFFFF), Color(0xFFC0D4BE), Color(0xFF1B2A1C), Color(0xFF2E7D46)],
      dark: const [Color(0xFF111914), Color(0xFF233327), Color(0xFF19251C), Color(0xFFE5F0E5), Color(0xFF45A867)]),
  _theme('sunset', 'Sunset', 'Gün batımı',
      light: const [Color(0xFFF6E3D7), Color(0xFFFFFDFB), Color(0xFFEAC6B1), Color(0xFF3A2219), Color(0xFFDD5F33)],
      dark: const [Color(0xFF1F1410), Color(0xFF3B2820), Color(0xFF2B1D17), Color(0xFFF8E9E1), Color(0xFFF07A4B)]),
  _theme('lavender', 'Lavender', 'Lavanta',
      light: const [Color(0xFFEAE6F4), Color(0xFFFFFFFF), Color(0xFFD2C9E9), Color(0xFF261F3A), Color(0xFF6F52C6)],
      dark: const [Color(0xFF16121F), Color(0xFF2E2741), Color(0xFF211B30), Color(0xFFEEEAF8), Color(0xFF8F74E8)]),
  _theme('rose', 'Rose', 'Gül',
      light: const [Color(0xFFF5E2E9), Color(0xFFFFFFFF), Color(0xFFE7C3D0), Color(0xFF3A1C27), Color(0xFFCB4675)],
      dark: const [Color(0xFF1E1217), Color(0xFF3A2430), Color(0xFF2A1A22), Color(0xFFF8E6EC), Color(0xFFE2648F)]),
  _theme('sand', 'Sand', 'Kum',
      light: const [Color(0xFFEFE7D8), Color(0xFFFFFDF7), Color(0xFFDBCDB0), Color(0xFF2F281B), Color(0xFFA87C2C)],
      dark: const [Color(0xFF1A1712), Color(0xFF342E23), Color(0xFF26211A), Color(0xFFF3EDE0), Color(0xFFC99A45)]),
  _theme('graphite', 'Graphite', 'Grafit',
      light: const [Color(0xFFE3E3E3), Color(0xFFFAFAFA), Color(0xFFC6C6C6), Color(0xFF111111), Color(0xFF2B2B2B)],
      dark: const [Color(0xFF0C0C0C), Color(0xFF262626), Color(0xFF1A1A1A), Color(0xFFF2F2F2), Color(0xFFE8E8E8)],
      darkOnAccent: const Color(0xFF111111),
      glow: const Color(0xFF5E6B78)),
];

KeyboardTheme keyboardTheme(String id) =>
    keyboardThemes.firstWhere((t) => t.id == id, orElse: () => keyboardThemes.first);
