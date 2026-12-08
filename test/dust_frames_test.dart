// Renders the delete dust at several moments to PNG files for a visual check, and checks
// that the grains appear and then all go. Frames only with --dart-define=DUST_OUT=<folder>.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:harf_keyboard/keyboard/dust.dart';
import 'package:harf_keyboard/keyboard/keyboard_theme.dart';
import 'package:material_ui/material_ui.dart';

const _out = String.fromEnvironment('DUST_OUT');

void main() {
  testWidgets('deleted text crumbles and is gone', (tester) async {
    final dust = DustController();
    final key = GlobalKey();
    tester.view.physicalSize = const Size(1080, 300);
    tester.view.devicePixelRatio = 2.625;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: RepaintBoundary(
          key: key,
          child: ColoredBox(
            color: KeyboardColors.light.background,
            child: DustLayer(
              controller: dust,
              color: KeyboardColors.light.text,
              lineY: 40,
            ),
          ),
        ),
      ),
    );
    // The letters are turned into grains from a picture, which needs real async work.
    await tester.runAsync(() async {
      dust.burst('merhaba');
      await Future<void>.delayed(const Duration(milliseconds: 400));
    });
    var drawn = 0, base = 0;
    for (var f = 0; f < 28; f++) {
      await tester.pump(const Duration(milliseconds: 60));
      final boundary =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      await tester.runAsync(() async {
        final img = await boundary.toImage(pixelRatio: 1);
        final raw = await img.toByteData(format: ui.ImageByteFormat.rawRgba);
        // Count dark pixels: the text and its grains.
        final b = raw!.buffer.asUint8List();
        var dark = 0;
        for (var i = 0; i < b.length; i += 4) {
          if (b[i] < 120) dark++;
        }
        // The empty layer's own dark pixels, then the word, then back to empty.
        if (f == 0) base = dark;
        if (f == 1) drawn = dark;
        if (f == 27) expect(dark, base, reason: 'all grains gone after 1.7 s');
        if (_out.isNotEmpty) {
          final png = await img.toByteData(format: ui.ImageByteFormat.png);
          File('$_out/d${f.toString().padLeft(2, '0')}.png')
              .writeAsBytesSync(png!.buffer.asUint8List());
        }
      });
    }
    expect(
      drawn - base,
      greaterThan(500),
      reason: 'the word shows before it crumbles',
    );
  });
}
