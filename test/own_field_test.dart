import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:harf_keyboard/app/own_field.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('selected text is reported line by line where it is', (tester) async {
    final calls = <MethodCall>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('harf/app'),
      (c) async {
        calls.add(c);
        return null;
      },
    );
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: OwnField(decoration: InputDecoration())),
      ),
    );
    await tester.enterText(find.byType(TextField), 'bir iki\nüç dört');
    final c = tester.widget<TextField>(find.byType(TextField)).controller!;
    expect(calls, isEmpty);
    c.selection = const TextSelection(baseOffset: 4, extentOffset: 15);
    await tester.pump();
    await tester.pump();
    final m = calls.last.arguments as Map;
    expect(m['text'], 'iki\nüç dört');
    final lines = (m['lines'] as List).cast<Map>();
    expect(lines.map((l) => l['text']), ['iki', 'üç dört']);
    expect(lines[1]['top'], greaterThan(lines[0]['top'] as double));
    expect(lines[0]['x'], greaterThan(lines[1]['x'] as double));
  });

  testWidgets('a taller keyboard does not scroll the page back to the box', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(400, 800);
    tester.view.viewInsets = const FakeViewPadding(bottom: 250);
    addTearDown(tester.view.reset);
    final page = ScrollController();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ListView(
            controller: page,
            children: const [
              OwnField(decoration: InputDecoration()),
              SizedBox(height: 3000),
            ],
          ),
        ),
      ),
    );
    await tester.tap(find.byType(TextField));
    await tester.pumpAndSettle();
    page.jumpTo(1200);
    await tester.pump();
    // The time since the tap is real time, not the test's.
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 1100)));
    tester.view.viewInsets = const FakeViewPadding(bottom: 320);
    await tester.pumpAndSettle();
    expect(page.offset, 1200);
    // Typing still brings the box into view.
    tester.testTextInput.enterText('merhaba');
    await tester.pumpAndSettle();
    expect(page.offset, lessThan(100));
  });
}
