// Renders the voice panel at several moments to PNG files for a visual check.
// Run on demand: flutter test test/glow_frames_test.dart --dart-define=GLOW_OUT=<folder>
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:harf_keyboard/keyboard/keyboard_theme.dart';
import 'package:harf_keyboard/keyboard/voice_panel.dart';
import 'package:material_ui/material_ui.dart';

const _out = String.fromEnvironment('GLOW_OUT');

void main() {
  testWidgets('glow frames', (tester) async {
    if (_out.isEmpty) return;
    final st = VoiceState(VoicePhase.listening)..held = true;
    final key = GlobalKey();
    tester.view.physicalSize = const Size(1080, 800);
    tester.view.devicePixelRatio = 2.75;
    await tester.pumpWidget(Directionality(
      textDirection: TextDirection.ltr,
      child: RepaintBoundary(
        key: key,
        child: ColoredBox(
          color: KeyboardColors.light.background,
          child: VoicePanel(
            state: st,
            colors: KeyboardColors.light,
            t: (en, tr) => tr,
            onCancel: () {},
            onDone: () {},
            onRetry: () {},
            onOpenSettings: () {},
          ),
        ),
      ),
    ));
    for (var f = 0; f < 18; f++) {
      // Speech-like loudness: bursts and pauses.
      st.cancelArmed = f >= 14;
      st.addLevel(f % 6 < 3 ? 0.5 + 0.4 * ((f * 7) % 5) / 5 : 0.05);
      await tester.pump(const Duration(milliseconds: 160));
      final boundary = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      await tester.runAsync(() async {
        final img = await boundary.toImage(pixelRatio: 1);
        final data = await img.toByteData(format: ui.ImageByteFormat.png);
        File('$_out/g${f.toString().padLeft(2, '0')}.png').writeAsBytesSync(data!.buffer.asUint8List());
      });
    }
  });
}
