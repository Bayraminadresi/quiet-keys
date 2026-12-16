// Clipboard search, the editing panel and the learned words page.
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:harf_keyboard/app/learned_page.dart';
import 'package:harf_keyboard/app/strings.dart';
import 'package:harf_keyboard/keyboard/clip_panel.dart';
import 'package:harf_keyboard/keyboard/keyboard_app.dart';
import 'package:material_ui/material_ui.dart';

const _codec = StandardMethodCodec();

void main() {
  test('search ignores Turkish marks and word order', () {
    const clips = [ClipItem(1, 'Atatürk Mah. ŞIRNAK', true), ClipItem(2, 'Toplantı yarın', false)];
    List<int> ids(String q) => ClipItem.search(clips, q).map((c) => c.id).toList();
    expect(ids('sirnak'), [1]);
    expect(ids('şırnak ata'), [1]);
    expect(ids('TOPLANTI'), [2]);
    expect(ids(''), [1, 2]);
    expect(ids('izmir'), isEmpty);
  });

  for (final sideways in [false, true]) {
    testWidgets('keyboard: clipboard search and editing panel, sideways $sideways', (tester) async {
      final calls = <MethodCall>[];
      final messenger = tester.binding.defaultBinaryMessenger;
      num height = 0;
      messenger.setMockMethodCallHandler(const MethodChannel('harf/ime'), (call) async {
        calls.add(call);
        return switch (call.method) {
          'prefs' => {'layout': 'q', 'lang': 'en'},
          'clips' => [
              {'id': 1, 'text': 'first text', 'pinned': false},
              {'id': 2, 'text': 'second one', 'pinned': false},
            ],
          'setHeight' => () {
              height = call.arguments as num;
              return null;
            }(),
          'commit' => 0,
          _ => null,
        };
      });
      Future<void> native(String method, Object? args) async {
        await messenger.handlePlatformMessage('harf/ime', _codec.encodeMethodCall(MethodCall(method, args)), (_) {});
        await tester.pump(const Duration(milliseconds: 400));
      }

      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = sideways ? const Size(914, 247) : const Size(360, 420);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(Builder(
        builder: (context) => MediaQuery.fromView(view: View.of(context), child: const KeyboardApp()),
      ));
      await native('start', {
        'kind': 'text', 'enter': 'send', 'password': false, 'canSwitch': false, 'multiLine': true,
        'caps': 0, 'screen': sideways ? 411 : 0, 'prefs': {'layout': 'q', 'lang': 'en'},
      });
      final normal = height;
      Future<void> tap(Finder f) async {
        await tester.tap(f);
        await tester.pump(const Duration(milliseconds: 400));
        expect(tester.takeException(), isNull);
      }

      // Search: the keys write into the search, not into the app.
      await tap(find.byIcon(Icons.content_paste));
      await tap(find.byIcon(Icons.search));
      expect(find.byType(ClipSearch), findsOneWidget);
      expect(height, sideways ? lessThanOrEqualTo(411 * 0.61) : greaterThan(normal));
      expect(find.byIcon(Icons.mic_none), findsNothing);
      calls.clear();
      await tap(find.text('s').first);
      await tap(find.text('x').first);
      await tap(find.byIcon(Icons.backspace_outlined));
      await tap(find.text('e').first);
      expect(find.text('se'), findsOneWidget);
      expect(find.text('second one'), findsOneWidget);
      expect(find.text('first text'), findsNothing);
      expect(calls.where((c) => c.method == 'commit' || c.method == 'delete'), isEmpty);
      await tap(find.text('second one'));
      expect(calls.lastWhere((c) => c.method == 'commit').arguments, 'second one');
      expect(find.byType(ClipSearch), findsNothing);
      expect(height, normal);

      // Editing: hold the clipboard button.
      await tester.longPress(find.byIcon(Icons.content_paste));
      await tester.pump(const Duration(milliseconds: 400));
      expect(tester.takeException(), isNull);
      calls.clear();
      await tap(find.text('Copy'));
      expect(calls.where((c) => c.method == 'edit'), isEmpty, reason: 'nothing selected');
      await tap(find.text('Select all'));
      await native('selected', true);
      await tap(find.text('Copy'));
      await tap(find.text('Select'));
      await tap(find.byIcon(Icons.keyboard_arrow_right));
      await tap(find.byIcon(Icons.first_page));
      expect(calls.where((c) => c.method == 'edit').map((c) => (c.arguments as Map)['op']), ['selectAll', 'copy', 'lineStart']);
      expect(calls.lastWhere((c) => c.method == 'cursorH').arguments, {'dir': 1, 'select': true});
      await tap(find.text('ABC'));
      expect(find.text('Copy'), findsNothing);
    });
  }

  testWidgets('learned words: search, tick, delete', (tester) async {
    S.lang = 'en';
    final words = [
      ['merhaba', 12],
      ['Şırnak', 3],
      ['yanlıs', 1],
    ];
    List<Object?>? gone;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('harf/app'), (call) async {
      if (call.method == 'learnedList') return words;
      if (call.method == 'forgetLearned') {
        gone = (call.arguments as Map)['words'] as List;
        words.removeWhere((w) => gone!.contains(w[0]));
      }
      return null;
    });
    await tester.pumpWidget(const MaterialApp(home: LearnedPage()));
    await tester.pumpAndSettle();
    expect(find.byType(CheckboxListTile), findsNWidgets(3));
    await tester.enterText(find.byType(TextField), 'yanlis');
    await tester.pumpAndSettle();
    expect(find.byType(CheckboxListTile), findsOneWidget);
    await tester.tap(find.byType(CheckboxListTile));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete 1 word'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, S.clear));
    await tester.pumpAndSettle();
    expect(gone, ['yanlıs']);
    await tester.enterText(find.byType(TextField), '');
    await tester.pumpAndSettle();
    expect(find.byType(CheckboxListTile), findsNWidgets(2));
  });
}
