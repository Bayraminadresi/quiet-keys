import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'keyboard_theme.dart';
import 'panel_tabs.dart';

/// Text editing: arrows, start and end of the line and the text, selecting, copy, cut, paste.
class EditPanel extends StatelessWidget {
  final KeyboardColors colors;

  /// The arrows extend the selection instead of moving the cursor.
  final bool selecting;

  /// Something is selected, so it can be copied or cut.
  final bool hasSelection;
  final String Function(String en, String tr) t;
  final void Function(int dx, int dy) onMove;

  /// selectAll, copy, cut, paste, lineStart, lineEnd, textStart or textEnd.
  final ValueChanged<String> onEdit;
  final VoidCallback onSelecting;
  final VoidCallback onDelete;

  /// Writes the selection in lower case, with first capitals or in capitals, in turn.
  final VoidCallback onCase;
  final VoidCallback onBack;
  final VoidCallback onClips;
  final double bottomInset;

  const EditPanel({
    super.key,
    required this.colors,
    required this.selecting,
    required this.hasSelection,
    required this.t,
    required this.onMove,
    required this.onEdit,
    required this.onSelecting,
    required this.onDelete,
    required this.onCase,
    required this.onBack,
    required this.onClips,
    this.bottomInset = 0,
  });

  @override
  Widget build(BuildContext context) {
    Widget key({
      IconData? icon,
      String? label,
      required String name,
      required VoidCallback onTap,
      bool repeat = false,
      bool on = false,
      bool enabled = true,
      int flex = 1,
    }) =>
        Expanded(
          flex: flex,
          child: _EditKey(
            colors: colors,
            icon: icon,
            label: label,
            name: name,
            onTap: onTap,
            repeat: repeat,
            on: on,
            enabled: enabled,
          ),
        );
    Widget row(List<Widget> children) =>
        Expanded(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: children));
    return Padding(
      padding: EdgeInsets.fromLTRB(6, 4, 6, 6 + bottomInset),
      child: Column(
        children: [
          Row(
            children: [
              PanelTabs(colors: colors, t: t, current: PanelTab.edit, onLetters: onBack, onClips: onClips, onEdit: () {}),
            ],
          ),
          const SizedBox(height: 4),
          row([
            key(icon: Icons.first_page, name: t('Start of line', 'Satır başı'), onTap: () => onEdit('lineStart')),
            key(icon: Icons.keyboard_arrow_up, name: t('Up', 'Yukarı'), repeat: true, onTap: () => onMove(0, -1)),
            key(icon: Icons.last_page, name: t('End of line', 'Satır sonu'), onTap: () => onEdit('lineEnd')),
            key(flex: 3, icon: Icons.select_all, label: t('Select all', 'Tümünü seç'), name: t('Select all', 'Tümünü seç'), onTap: () => onEdit('selectAll')),
          ]),
          row([
            key(icon: Icons.keyboard_arrow_left, name: t('Left', 'Sol'), repeat: true, onTap: () => onMove(-1, 0)),
            key(label: t('Select', 'Seç'), name: t('Select', 'Seç'), on: selecting, onTap: onSelecting),
            key(icon: Icons.keyboard_arrow_right, name: t('Right', 'Sağ'), repeat: true, onTap: () => onMove(1, 0)),
            key(flex: 3, icon: Icons.content_copy, label: t('Copy', 'Kopyala'), name: t('Copy', 'Kopyala'), enabled: hasSelection, onTap: () => onEdit('copy')),
          ]),
          row([
            key(icon: Icons.vertical_align_top, name: t('Start of text', 'Metnin başı'), onTap: () => onEdit('textStart')),
            key(icon: Icons.keyboard_arrow_down, name: t('Down', 'Aşağı'), repeat: true, onTap: () => onMove(0, 1)),
            key(icon: Icons.vertical_align_bottom, name: t('End of text', 'Metnin sonu'), onTap: () => onEdit('textEnd')),
            key(flex: 3, icon: Icons.content_cut, label: t('Cut', 'Kes'), name: t('Cut', 'Kes'), enabled: hasSelection, onTap: () => onEdit('cut')),
          ]),
          row([
            key(flex: 2, icon: Icons.backspace_outlined, label: t('Delete', 'Sil'), name: t('Delete', 'Sil'), repeat: true, onTap: onDelete),
            key(label: 'Aa', name: t('Capitals or small letters', 'Büyük ya da küçük harf'), enabled: hasSelection, onTap: onCase),
            key(flex: 3, icon: Icons.content_paste, label: t('Paste', 'Yapıştır'), name: t('Paste', 'Yapıştır'), onTap: () => onEdit('paste')),
          ]),
        ],
      ),
    );
  }
}

class _EditKey extends StatefulWidget {
  final KeyboardColors colors;
  final IconData? icon;
  final String? label;
  final String name;
  final VoidCallback onTap;
  final bool repeat, on, enabled;
  const _EditKey({
    required this.colors,
    required this.icon,
    required this.label,
    required this.name,
    required this.onTap,
    required this.repeat,
    required this.on,
    required this.enabled,
  });

  @override
  State<_EditKey> createState() => _EditKeyState();
}

class _EditKeyState extends State<_EditKey> {
  Timer? _timer;
  bool _down = false;

  void _press() {
    if (!widget.enabled) return;
    setState(() => _down = true);
    if (!widget.repeat) return;
    // Held down, an arrow keeps going.
    widget.onTap();
    _timer = Timer(const Duration(milliseconds: 400), () {
      _timer = Timer.periodic(const Duration(milliseconds: 60), (_) => widget.onTap());
    });
  }

  void _release({bool tap = false}) {
    _timer?.cancel();
    _timer = null;
    if (!_down) return;
    if (tap && !widget.repeat) widget.onTap();
    if (mounted) setState(() => _down = false);
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.colors;
    final color = widget.on ? c.onAccent : c.text;
    return Semantics(
      button: true,
      enabled: widget.enabled,
      label: widget.name,
      excludeSemantics: true,
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: (_) => _press(),
        onPointerUp: (_) => _release(tap: true),
        onPointerCancel: (_) => _release(),
        child: Padding(
          padding: const EdgeInsets.all(2.5),
          child: Opacity(
            opacity: widget.enabled ? 1 : 0.4,
            child: Container(
              alignment: Alignment.center,
              padding: const EdgeInsets.symmetric(horizontal: 4),
              decoration: BoxDecoration(
                color: widget.on ? c.accent : (_down ? c.special : c.key),
                borderRadius: BorderRadius.circular(8),
                boxShadow: [BoxShadow(color: c.shadow, offset: const Offset(0, 1))],
              ),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (widget.icon != null) Icon(widget.icon, size: widget.label == null ? 24 : 19, color: color),
                    if (widget.icon != null && widget.label != null) const SizedBox(width: 7),
                    if (widget.label != null) Text(widget.label!, style: TextStyle(color: color, fontSize: 15)),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
