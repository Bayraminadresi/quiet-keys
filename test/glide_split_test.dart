// Glide typing, the split keyboard and changing capitals.
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:harf_keyboard/keyboard/keyboard_app.dart';
import 'package:harf_keyboard/keyboard/keyboard_widgets.dart';
import 'package:material_ui/material_ui.dart';

const _codec = StandardMethodCodec();

void main() {
  late List<MethodCall> calls;
  Future<void> open(WidgetTester tester, Map<String, Object> prefs, {bool password = false, bool sideways = false}) async {
    calls = [];
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(const MethodChannel('harf/ime'), (call) async {
      calls.add(call);
      return switch (call.method) { 'prefs' => prefs, 'commit' || 'glide' => 0, _ => null };
    });
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = sideways ? const Size(914, 247) : const Size(400, 420);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(Builder(
      builder: (context) => MediaQuery.fromView(view: View.of(context), child: const KeyboardApp()),
    ));
    await messenger.handlePlatformMessage(
      'harf/ime',
      _codec.encodeMethodCall(MethodCall('start', {
        'kind': 'text', 'enter': 'send', 'password': password, 'canSwitch': false, 'multiLine': true,
        'caps': 0, 'screen': sideways ? 411 : 0, 'prefs': prefs,
      })),
      (_) {},
    );
    await tester.pump(const Duration(milliseconds: 400));
  }

  Finder key(String s) => find.byWidgetPredicate((w) => w is KeyView && w.label == s);
  List<MethodCall> of(String m) => calls.where((c) => c.method == m).toList();

  Future<void> slide(WidgetTester tester, List<String> letters) async {
    final g = await tester.startGesture(tester.getCenter(key(letters.first)));
    for (var i = 1; i < letters.length; i++) {
      final a = tester.getCenter(key(letters[i - 1])), b = tester.getCenter(key(letters[i]));
      for (var s = 1; s <= 10; s++) {
        await g.moveTo(Offset.lerp(a, b, s / 10)!);
        await tester.pump(const Duration(milliseconds: 8));
      }
    }
    await g.up();
    await tester.pump(const Duration(milliseconds: 400));
    expect(tester.takeException(), isNull);
  }

  testWidgets('a line over the letters is sent as one word', (tester) async {
    await open(tester, {'layout': 'trq', 'lang': 'tr'});
    await slide(tester, ['s', 'e', 'l', 'a', 'm']);
    final m = of('glide').single.arguments as Map;
    expect((m['keys'] as Map).length, 32);
    expect((m['path'] as List).length, greaterThan(40));
    expect(of('commit'), isEmpty);
    // Next door is still a corrected tap, and a tap still a letter.
    await slide(tester, ['d', 'f']);
    await tester.tap(key('a'));
    await tester.pump();
    expect(of('commit').map((c) => c.arguments), ['f', 'a']);
    expect(of('glide').length, 1);
  });

  testWidgets('no gliding in passwords or when turned off', (tester) async {
    await open(tester, {'layout': 'trq', 'lang': 'tr'}, password: true);
    await slide(tester, ['s', 'e', 'l']);
    expect(of('glide'), isEmpty);
    await open(tester, {'layout': 'trq', 'lang': 'tr', 'glide': false});
    await slide(tester, ['s', 'e', 'l']);
    expect(of('glide'), isEmpty);
  });

  for (final layout in ['f', 'trq', 'q']) {
    for (final sideways in [false, true]) {
      testWidgets('split $layout, sideways $sideways', (tester) async {
        await open(tester, {'layout': layout, 'lang': 'tr', 'split': sideways ? 'sideways' : 'always'}, sideways: sideways);
        final w = sideways ? 914.0 : 400.0;
        final rects = [for (final e in find.byType(KeyView).evaluate()) tester.getRect(find.byWidget(e.widget))];
        expect(rects.every((r) => r.left >= -0.5 && r.right <= w + 0.5), isTrue);
        for (var i = 0; i < rects.length; i++) {
          for (var j = 0; j < i; j++) {
            final o = rects[i].intersect(rects[j]);
            expect(o.width > 0.5 && o.height > 0.5, isFalse);
          }
        }
        final name = {'f': 'Türkçe F', 'trq': 'Türkçe Q', 'q': 'English'}[layout]!;
        expect(key(name), findsNWidgets(2));
        await tester.tap(key(name).last);
        await tester.pump();
        expect(of('commit').single.arguments, ' ');
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('selected text brings the capitals button', (tester) async {
    await open(tester, {'layout': 'trq', 'lang': 'tr'});
    expect(find.byIcon(Icons.text_fields), findsNothing);
    await tester.binding.defaultBinaryMessenger
        .handlePlatformMessage('harf/ime', _codec.encodeMethodCall(const MethodCall('selected', true)), (_) {});
    await tester.pump();
    await tester.tap(find.byIcon(Icons.text_fields));
    expect(of('case').length, 1);
    await tester.pump(const Duration(seconds: 1));
  });
}
