// A phone lying sideways: the keyboard must leave room for the app and nothing may overflow.
// Run with --dart-define=LANDSCAPE_OUT=<file.png> to also save a picture of it.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:harf_keyboard/keyboard/keyboard_app.dart';
import 'package:harf_keyboard/keyboard/voice_panel.dart';
import 'package:material_ui/material_ui.dart';

const _out = String.fromEnvironment('LANDSCAPE_OUT');
const _codec = StandardMethodCodec();

void main() {
  for (final kind in ['text', 'url', 'email', 'number', 'phone']) {
    for (final numberRow in [true, false]) {
      testWidgets('sideways: $kind, number row $numberRow', (tester) async {
        final messenger = tester.binding.defaultBinaryMessenger;
        const channel = MethodChannel('harf/ime');
        final prefs = {'numberRow': numberRow};
        num? height;
        messenger.setMockMethodCallHandler(channel, (call) async {
          switch (call.method) {
            case 'setHeight':
              height = call.arguments as num;
            case 'prefs':
              return prefs;
            case 'clips':
              return <Object?>[];
          }
          return null;
        });
        Future<void> native(String method, Object? args) async {
          await messenger.handlePlatformMessage(
              'harf/ime', _codec.encodeMethodCall(MethodCall(method, args)), (_) {});
          await tester.pump(const Duration(milliseconds: 400));
        }

        tester.view.devicePixelRatio = 1;
        // 24 dp of navigation bar under the keys.
        tester.view.viewPadding = const FakeViewPadding(bottom: 24);
        tester.view.physicalSize = const Size(914, 247);
        addTearDown(tester.view.reset);
        final key = GlobalKey();
        await tester.pumpWidget(RepaintBoundary(
          key: key,
          child: Builder(
            builder: (context) => MediaQuery.fromView(view: View.of(context), child: const KeyboardApp()),
          ),
        ));
        final start = {
          'kind': kind, 'enter': 'search', 'password': false, 'canSwitch': false, 'multiLine': false,
          'caps': 0, 'screen': 411, 'prefs': prefs,
        };
        await native('start', start);
        expect(height, isNotNull);
        expect(height!, lessThanOrEqualTo(411 * 0.61));
        expect(tester.takeException(), isNull);

        // An address bar has the same keys as any text: the microphone, and a comma, no slash.
        if (kind == 'text' || kind == 'url') {
          expect(find.byIcon(Icons.mic_none), findsOneWidget);
          expect(find.text('/'), findsNothing);
          // A box the app refreshes keeps the dictation; a new box ends it.
          await tester.tap(find.byIcon(Icons.mic_none));
          await tester.pump(const Duration(milliseconds: 400));
          await native('start', {...start, 'keepVoice': true});
          expect(find.byType(VoicePanel), findsOneWidget);
          await native('start', start);
          await tester.pump(const Duration(milliseconds: 400));
          expect(find.byType(VoicePanel), findsNothing);
        }
        if (kind == 'text') {
          if (_out.isNotEmpty && numberRow) {
            final b = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
            await tester.runAsync(() async {
              final data = await (await b.toImage()).toByteData(format: ui.ImageByteFormat.png);
              File(_out).writeAsBytesSync(data!.buffer.asUint8List());
            });
          }
          for (final icon in [Icons.emoji_emotions_outlined, Icons.content_paste]) {
            await tester.tap(find.byIcon(icon).first);
            await tester.pump(const Duration(milliseconds: 400));
            expect(tester.takeException(), isNull);
          }
        }
        // Upright again: the full-size keyboard comes back.
        tester.view.physicalSize = const Size(411, 400);
        await native('screen', 0);
        tester.takeException();
        if (kind == 'text') expect(height!, greaterThan(300));
        await tester.pumpWidget(const SizedBox());
      });
    }
  }
}
