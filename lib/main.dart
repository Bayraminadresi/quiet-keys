import 'package:material_ui/material_ui.dart';

import 'app/settings_page.dart';
import 'app/strings.dart';
import 'keyboard/keyboard_app.dart';
import 'keyboard/keyboard_theme.dart';
import 'shared/prefs.dart';

/// Settings app.
void main() => runApp(const HarfApp());

/// Keyboard: started by HarfImeService in its own Flutter engine.
@pragma('vm:entry-point')
void keyboardMain() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(Builder(builder: (context) => MediaQuery.fromView(view: View.of(context), child: const KeyboardApp())));
}

class HarfApp extends StatefulWidget {
  const HarfApp({super.key});

  @override
  State<HarfApp> createState() => _HarfAppState();
}

class _HarfAppState extends State<HarfApp> {
  String _lang = 'en';

  void _onPrefs(Prefs p) {
    if (p.lang != _lang) setState(() => _lang = S.lang = p.lang);
  }

  @override
  Widget build(BuildContext context) {
    S.lang = _lang;
    ThemeData theme(Brightness b) => ThemeData(colorSchemeSeed: harfAccent, brightness: b);
    return MaterialApp(
      title: S.appName,
      debugShowCheckedModeBanner: false,
      theme: theme(Brightness.light),
      darkTheme: theme(Brightness.dark),
      home: SettingsPage(key: ValueKey(_lang), onPrefs: _onPrefs),
    );
  }
}
