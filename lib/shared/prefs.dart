import 'dart:convert';

import 'layouts.dart';

/// Keyboard settings as stored by the native side (`KeyboardPrefs.kt`).
class Prefs {
  final Map<String, Object?> raw;
  const Prefs(this.raw);

  static const keyLayout = 'layout';
  static const keyEnabled = 'enabledLayouts';
  static const keyNumberRow = 'numberRow';
  static const keyAutoCaps = 'autoCaps';
  static const keyDoubleSpace = 'doubleSpace';
  static const keyVibrate = 'vibrate';
  static const keySound = 'sound';
  static const keyTheme = 'theme';
  static const keyPalette = 'palette';
  static const keyAutocorrect = 'autocorrect';
  static const keyVibrateStyle = 'vibrateStyle';
  static const keyVibrateStrength = 'vibrateStrength';
  static const keyVibrateLength = 'vibrateLength';
  static const keyFilterOffensive = 'filterOffensive';
  static const keyDeleteDust = 'deleteDust';
  static const keyClipHistory = 'clipHistory';
  static const keyShortcuts = 'shortcuts';
  static const keyEmojiRecent = 'emojiRecent';
  static const keyKeyHeight = 'keyHeight';
  static const keyLang = 'lang';
  static const keyVoiceLang = 'voiceLang';
  static const keyOnboarded = 'onboarded';
  static const keySuggest = 'suggest';
  static const keyKeyHeightDp = 'keyHeightDp';
  static const keyGlide = 'glide';
  static const keySplit = 'split';

  bool _b(String k, bool d) => raw[k] is bool ? raw[k] as bool : d;
  String _s(String k, String d) => raw[k] is String ? raw[k] as String : d;

  KbLayout get layout => layoutFromName(_s(keyLayout, 'f'));

  /// Layouts the switch key cycles through; always contains [layout].
  List<KbLayout> get enabledLayouts {
    final names = _s(keyEnabled, 'f,trq,q').split(',');
    final list = [
      for (final l in KbLayout.values)
        if (names.contains(l.name)) l,
    ];
    if (!list.contains(layout)) list.add(layout);
    return list;
  }

  bool get numberRow => _b(keyNumberRow, false);
  bool get autoCaps => _b(keyAutoCaps, true);
  bool get doubleSpace => _b(keyDoubleSpace, false);
  bool get vibrate => _b(keyVibrate, true);
  bool get sound => _b(keySound, true);

  /// Write a word by sliding over its letters.
  bool get glide => _b(keyGlide, true);

  /// The keys in two halves with a gap between: off | sideways | always.
  String get split => _s(keySplit, 'off');

  /// system | light | dark
  String get theme => _s(keyTheme, 'system');

  /// Colour theme id (see keyboardThemes); each has a light and a dark version.
  String get palette => _s(keyPalette, 'classic');

  /// Fix unknown words before a space: Turkish marks and one-letter slips.
  bool get autocorrect => _b(keyAutocorrect, true);

  /// How a key press feels: light, click, rich or crisp.
  String get vibrateStyle => _s(keyVibrateStyle, 'rich');

  /// Custom vibration: strength in percent (1–100) and length in ms (5–40).
  int get vibrateStrength => raw[keyVibrateStrength] is num ? (raw[keyVibrateStrength] as num).round().clamp(1, 100) : 100;
  int get vibrateLength => raw[keyVibrateLength] is num ? (raw[keyVibrateLength] as num).round().clamp(5, 40) : 15;

  /// Deleted letters crumble to dust where they were in the app.
  bool get deleteDust => _b(keyDeleteDust, true);

  /// Keep offensive words out of suggestions and voice typing.
  bool get filterOffensive => _b(keyFilterOffensive, true);

  /// Keep copied texts for an hour (pinned ones longer), on the phone only.
  bool get clipHistory => _b(keyClipHistory, true);

  /// Shortcut → text, stored as JSON.
  Map<String, String> get shortcuts {
    try {
      final m = jsonDecode(_s(keyShortcuts, '{}'));
      return {for (final e in (m as Map).entries) e.key.toString(): e.value.toString()};
    } catch (_) {
      return {};
    }
  }

  /// Recently used emoji, newest first.
  List<String> get emojiRecent => _s(keyEmojiRecent, '').split(' ').where((e) => e.isNotEmpty).toList();

  /// s | m | l
  String get keyHeight => _s(keyKeyHeight, 'm');

  /// The language the app and keyboard speak: en | tr, resolved on the Android side
  /// from the per-app language or, when that is "System", the phone's language.
  String get lang => _s('uiLang', _s(keyLang, 'en'));

  /// What the person picked: system | en | tr.
  String get langChoice => _s('langChoice', 'system');

  /// tr-TR | en-US
  String get voiceLang => _s(keyVoiceLang, 'tr-TR');

  /// The first-run tour has been seen.
  bool get onboarded => _b(keyOnboarded, false);

  /// Word suggestions above the keys, learned from what the person types (on the phone only).
  bool get suggest => _b(keySuggest, true);

  /// The default matches the key size Bayram found just right on his phone (56 dp a row);
  /// before 1.18.0 it was 51.
  static const minKeyHeight = 38.0,
      maxKeyHeight = 70.0,
      defaultKeyHeight = 56.0,
      _oldDefaultKeyHeight = 51.0;

  /// Key height in dp: set with the slider; older versions stored s / m / l.
  double get keyHeightDp {
    final v = raw[keyKeyHeightDp];
    // The old default, which "Reset" stored, follows the new one.
    if (v is num && v.toDouble() != _oldDefaultKeyHeight) {
      return v.toDouble().clamp(minKeyHeight, maxKeyHeight);
    }
    if (v is num) return defaultKeyHeight;
    return switch (keyHeight) {
      's' => 44,
      'l' => 58,
      _ => defaultKeyHeight,
    };
  }

  static Prefs fromDynamic(Object? m) =>
      Prefs(m is Map ? m.map((k, v) => MapEntry(k.toString(), v)) : const {});
}
