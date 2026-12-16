import 'package:material_ui/material_ui.dart';

import 'keyboard_theme.dart';

enum PanelTab { clips, edit }

/// ABC, clipboard and editing side by side; the page you are on is the one in the box.
class PanelTabs extends StatelessWidget {
  final KeyboardColors colors;
  final String Function(String en, String tr) t;
  final PanelTab current;
  final VoidCallback onLetters, onClips, onEdit;
  const PanelTabs({
    super.key,
    required this.colors,
    required this.t,
    required this.current,
    required this.onLetters,
    required this.onClips,
    required this.onEdit,
  });

  @override
  Widget build(BuildContext context) {
    final c = colors;
    Widget tab(PanelTab id, IconData icon, String name, VoidCallback onTap) {
      final on = id == current;
      return Semantics(
        button: true,
        selected: on,
        label: name,
        excludeSemantics: true,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: on ? null : onTap,
          child: Container(
            padding: EdgeInsets.symmetric(horizontal: on ? 12 : 14),
            alignment: Alignment.center,
            decoration: on
                ? BoxDecoration(
                    color: c.key,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: c.accent, width: 1.5),
                  )
                : null,
            child: Row(
              children: [
                Icon(icon, size: on ? 16 : 19, color: on ? c.accent : c.subtle),
                if (on) ...[
                  const SizedBox(width: 6),
                  Text(name, style: TextStyle(color: c.text, fontSize: 14, fontWeight: FontWeight.w600)),
                ],
              ],
            ),
          ),
        ),
      );
    }

    return Container(
      height: 36,
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(color: c.special, borderRadius: BorderRadius.circular(10)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onLetters,
            child: Container(
              width: 52,
              alignment: Alignment.center,
              child: Text('ABC', style: TextStyle(color: c.subtle, fontSize: 14, fontWeight: FontWeight.w600)),
            ),
          ),
          tab(PanelTab.clips, Icons.content_paste, t('Clipboard', 'Pano'), onClips),
          tab(PanelTab.edit, Icons.edit_note, t('Edit', 'Düzenle'), onEdit),
        ],
      ),
    );
  }
}
