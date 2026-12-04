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
  static const keyKeyHeight = 'keyHeight';
  static const keyLang = 'lang';
  static const keyVoiceLang = 'voiceLang';
  static const keyOnboarded = 'onboarded';

  bool _b(String k, bool d) => raw[k] is bool ? raw[k] as bool : d;
  String _s(String k, String d) => raw[k] is String ? raw[k] as String : d;

  KbLayout get layout => layoutFromName(_s(keyLayout, 'f'));

  /// Layouts the switch key cycles through; always contains [layout].
  List<KbLayout> get enabledLayouts {
    final names = _s(keyEnabled, 'f,trq,q').split(',');
    final list = [for (final l in KbLayout.values) if (names.contains(l.name)) l];
    if (!list.contains(layout)) list.add(layout);
    return list;
  }

  bool get numberRow => _b(keyNumberRow, false);
  bool get autoCaps => _b(keyAutoCaps, true);
  bool get doubleSpace => _b(keyDoubleSpace, true);
  bool get vibrate => _b(keyVibrate, true);
  bool get sound => _b(keySound, false);

  /// system | light | dark
  String get theme => _s(keyTheme, 'system');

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

  double get keyHeightDp => switch (keyHeight) { 's' => 44, 'l' => 58, _ => 51 };

  static Prefs fromDynamic(Object? m) =>
      Prefs(m is Map ? m.map((k, v) => MapEntry(k.toString(), v)) : const {});
}
