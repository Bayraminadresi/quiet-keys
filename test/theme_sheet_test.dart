// Renders every colour theme, light and dark, to one PNG for a visual check.
// Run on demand: flutter test test/theme_sheet_test.dart --dart-define=SHEET_OUT=<file.png>
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:harf_keyboard/keyboard/keyboard_theme.dart';
import 'package:material_ui/material_ui.dart';

const _out = String.fromEnvironment('SHEET_OUT');

Widget _board(KeyboardColors c) {
  Widget key(String s, Color bg, Color fg, {int flex = 2}) => Expanded(
        flex: flex,
        child: Container(
          margin: const EdgeInsets.all(2),
          height: 30,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(5),
            boxShadow: [BoxShadow(color: c.shadow, offset: const Offset(0, 1))],
          ),
          child: Container(width: 8, height: 8, color: fg),
        ),
      );
  return Container(
    width: 200,
    padding: const EdgeInsets.all(4),
    color: c.background,
    child: Column(children: [
      Row(children: [for (var i = 0; i < 6; i++) key('a', c.key, c.text)]),
      Row(children: [key('', c.active, c.onAccent, flex: 3), for (var i = 0; i < 4; i++) key('a', c.key, c.text), key('', c.special, c.text, flex: 3)]),
      Row(children: [key('', c.special, c.subtle, flex: 3), key('', c.key, c.subtle, flex: 6), key('', c.accent, c.onAccent, flex: 3)]),
      Container(height: 14, margin: const EdgeInsets.only(top: 3), color: c.glow),
    ]),
  );
}

void main() {
  testWidgets('theme sheet', (tester) async {
    if (_out.isEmpty) return;
    final key = GlobalKey();
    tester.view.physicalSize = const Size(420, 1200);
    tester.view.devicePixelRatio = 1;
    await tester.pumpWidget(Directionality(
      textDirection: TextDirection.ltr,
      child: RepaintBoundary(
        key: key,
        child: ColoredBox(
          color: const Color(0xFF808080),
          child: Column(children: [
            for (final t in keyboardThemes)
              Padding(
                padding: const EdgeInsets.all(3),
                child: Row(mainAxisSize: MainAxisSize.min, children: [_board(t.light), const SizedBox(width: 6), _board(t.dark)]),
              ),
          ]),
        ),
      ),
    ));
    final boundary = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    await tester.runAsync(() async {
      final img = await boundary.toImage();
      final data = await img.toByteData(format: ui.ImageByteFormat.png);
      File(_out).writeAsBytesSync(data!.buffer.asUint8List());
    });
  });
}
