// Renders frames of an intro page (default: word learning) for a visual check.
// Run on demand: flutter test test/learn_frames_test.dart --dart-define=LEARN_OUT=<dir> [--dart-define=PAGE=<n>]
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:harf_keyboard/app/intro_page.dart';
import 'package:harf_keyboard/app/strings.dart';
import 'package:material_ui/material_ui.dart';

const _out = String.fromEnvironment('LEARN_OUT');
const _page = int.fromEnvironment('PAGE', defaultValue: 3);

void main() {
  testWidgets('learn frames', (tester) async {
    if (_out.isEmpty) return;
    tester.view.physicalSize = const Size(392, 760);
    tester.view.devicePixelRatio = 1;
    S.lang = 'tr';
    final key = GlobalKey();
    await tester.pumpWidget(RepaintBoundary(key: key, child: MaterialApp(home: IntroPage(onDone: () {}))));
    for (var i = 0; i < _page; i++) {
      await tester.tap(find.byType(FilledButton));
      await tester.pumpAndSettle(const Duration(milliseconds: 100), EnginePhase.sendSemanticsUpdate, const Duration(seconds: 2)).catchError((_) => 0);
    }
    // Align roughly with the start of a 7 s loop, then step through it.
    var last = 0;
    for (final ms in [1500, 2500, 3400, 4600, 5200, 6000]) {
      await tester.pump(Duration(milliseconds: ms - last));
      last = ms;
      final boundary = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      await tester.runAsync(() async {
        final img = await boundary.toImage();
        final data = await img.toByteData(format: ui.ImageByteFormat.png);
        File('$_out/f$ms.png').writeAsBytesSync(data!.buffer.asUint8List());
      });
    }
  });
}
