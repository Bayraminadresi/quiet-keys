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
  });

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
