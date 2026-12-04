import 'package:material_ui/material_ui.dart';

import 'app/intro_page.dart';
import 'app/settings_page.dart';
import 'app/strings.dart';
import 'keyboard/keyboard_app.dart';
import 'keyboard/keyboard_theme.dart';
import 'shared/prefs.dart';

/// Settings app.
void main() {
  WidgetsFlutterBinding.ensureInitialized();
  AppBridge.init();
  runApp(const HarfApp());
}

/// Keyboard: started by HarfImeService in its own Flutter engine.
@pragma('vm:entry-point')
void keyboardMain() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(
    Builder(
      builder: (context) => MediaQuery.fromView(
        view: View.of(context),
        child: const KeyboardApp(),
      ),
    ),
  );
}

class HarfApp extends StatefulWidget {
  const HarfApp({super.key});

  @override
  State<HarfApp> createState() => _HarfAppState();
}

class _HarfAppState extends State<HarfApp> {
  String _lang = S.lang;

  /// Null until the stored settings are read; then whether the tour was already seen.
  bool? _onboarded;

  @override
  void initState() {
    super.initState();
    S.langChanged.addListener(_onLang);
    AppBridge.prefs().then((p) {
      if (!mounted) return;
      S.setLang(p.lang);
      setState(() => _onboarded = p.onboarded);
    });
  }

  @override
  void dispose() {
    S.langChanged.removeListener(_onLang);
    super.dispose();
  }

  void _onLang() {
    if (S.langChanged.value != _lang) {
      setState(() => _lang = S.langChanged.value);
    }
  }

  void _onPrefs(Prefs p) {
    if (p.lang != S.lang) S.setLang(p.lang);
  }

  Future<void> _finishIntro() async {
    setState(() => _onboarded = true);
    await AppBridge.set(Prefs.keyOnboarded, true);
  }

  @override
  Widget build(BuildContext context) {
    S.lang = _lang;
    ThemeData theme(Brightness b) =>
        ThemeData(colorSchemeSeed: harfAccent, brightness: b);
    return MaterialApp(
      title: S.appName,
      debugShowCheckedModeBanner: false,
      theme: theme(Brightness.light),
      darkTheme: theme(Brightness.dark),
      home: switch (_onboarded) {
        null => const Scaffold(),
        false => IntroPage(onDone: _finishIntro),
        true => SettingsPage(key: ValueKey(_lang), onPrefs: _onPrefs),
      },
    );
  }
}
