import 'package:flutter_test/flutter_test.dart';
import 'package:harf_keyboard/app/intro_page.dart';
import 'package:harf_keyboard/app/strings.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  for (final lang in ['en', 'tr']) {
    for (final dark in [false, true]) {
      testWidgets('intro walks through every page ($lang, dark: $dark)', (tester) async {
        tester.view.physicalSize = const Size(1080, 2340);
        tester.view.devicePixelRatio = 2.75;
        addTearDown(tester.view.reset);
        S.lang = lang;
        var done = false;
        await tester.pumpWidget(MaterialApp(
          theme: ThemeData(brightness: dark ? Brightness.dark : Brightness.light),
          home: IntroPage(onDone: () => done = true),
        ));
        for (var page = 0; page < 10; page++) {
          // Let each drawing run through its whole loop to catch layout errors mid-animation.
          for (var f = 0; f < 14; f++) {
            await tester.pump(const Duration(milliseconds: 500));
          }
          final e = tester.takeException();
          if (e != null) fail("page $page: $e");
          await tester.tap(find.byType(FilledButton));
          await tester.pump(const Duration(milliseconds: 400));
        }
        expect(done, isTrue);
      });
    }
  }
}
