// Renders the emoji and clipboard panels, light and dark, to one PNG for a layout check.
// Run on demand: flutter test test/panels_sheet_test.dart --dart-define=PANELS_OUT=<file.png>
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:harf_keyboard/keyboard/clip_panel.dart';
import 'package:harf_keyboard/keyboard/edit_panel.dart';
import 'package:harf_keyboard/keyboard/emoji_panel.dart';
import 'package:harf_keyboard/keyboard/keyboard_theme.dart';
import 'package:material_ui/material_ui.dart';

const _out = String.fromEnvironment('PANELS_OUT');

String _tr(String en, String tr) => tr;

void main() {
  testWidgets('panels sheet', (tester) async {
    if (_out.isEmpty) return;
    final key = GlobalKey();
    tester.view.physicalSize = const Size(1240, 1400);
    tester.view.devicePixelRatio = 1;
    const clips = [
      ClipItem(1, 'Atatürk Mah. 12. Sokak No: 5 Daire 3, Şırnak', true),
      ClipItem(2, 'https://github.com/Bayraminadresi/quiet-keys', false),
      ClipItem(3, 'Toplantı yarın saat 14:00’te', false),
    ];
    Widget box(KeyboardColors c, Widget child) =>
        Container(width: 400, height: 260, margin: const EdgeInsets.all(5), color: c.background, child: child);
    final t = keyboardThemes.first;
    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      home: RepaintBoundary(
        key: key,
        child: ColoredBox(
          color: const Color(0xFF808080),
          child: Wrap(children: [
            for (final c in [t.light, t.dark]) ...[
              box(c, EmojiPanel(colors: c, recent: const ['😀', '👍'], t: _tr, onEmoji: (_) {}, onDelete: () {}, onBack: () {})),
              box(c, ClipPanel(colors: c, clips: clips, enabled: true, t: _tr, onPaste: (_) {}, onPin: (_) {}, onRemove: (_) {}, onClear: () {}, onBack: () {}, onEdit: () {}, onSearch: () {})),
              box(c, ClipPanel(colors: c, clips: const [], enabled: true, t: _tr, onPaste: (_) {}, onPin: (_) {}, onRemove: (_) {}, onClear: () {}, onBack: () {}, onEdit: () {}, onSearch: () {})),
              box(c, EditPanel(colors: c, selecting: true, hasSelection: false, t: _tr, onMove: (_, _) {}, onEdit: (_) {}, onSelecting: () {}, onDelete: () {}, onCase: () {}, onBack: () {}, onClips: () {})),
              Container(width: 400, height: 110, margin: const EdgeInsets.all(5), color: c.background,
                  child: ClipSearch(colors: c, query: 'sirnak', clips: clips, t: _tr, barHeight: 42, onPaste: (_) {}, onClose: () {})),
            ],
          ]),
        ),
      ),
    ));
    await tester.pump();
    final boundary = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    await tester.runAsync(() async {
      final img = await boundary.toImage();
      final data = await img.toByteData(format: ui.ImageByteFormat.png);
      File(_out).writeAsBytesSync(data!.buffer.asUint8List());
    });
  });
}
