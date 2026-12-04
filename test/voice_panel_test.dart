import 'package:flutter_test/flutter_test.dart';
import 'package:harf_keyboard/keyboard/keyboard_theme.dart';
import 'package:harf_keyboard/keyboard/voice_panel.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  for (final phase in VoicePhase.values) {
    testWidgets('voice panel: ${phase.name}', (tester) async {
      final st = VoiceState(phase, message: 'Mesaj')
        ..finalText = 'Merhaba nasılsın'
        ..partial = 'bugün';
      for (var i = 0; i < 80; i++) {
        st.addLevel((i % 7) / 7);
      }
      var cancelled = false;
      await tester.pumpWidget(Directionality(
        textDirection: TextDirection.ltr,
        child: Center(
          child: SizedBox(
            width: 400,
            height: 260,
            child: VoicePanel(
              state: st,
              colors: KeyboardColors.dark,
              t: (en, tr) => tr,
              onCancel: () => cancelled = true,
              onDone: () {},
              onRetry: () {},
              onOpenSettings: () {},
            ),
          ),
        ),
      ));
      expect(tester.takeException(), isNull);
      expect(st.level.value, inInclusiveRange(0, 1));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.byIcon(Icons.close));
      expect(cancelled, isTrue);
      if (phase == VoicePhase.listening) expect(find.textContaining('Merhaba nasılsın'), findsOneWidget);
    });
  }
}
