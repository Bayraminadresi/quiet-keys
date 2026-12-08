import 'package:material_ui/material_ui.dart';

import 'keyboard_theme.dart';

class ClipItem {
  final int id;
  final String text;
  final bool pinned;
  const ClipItem(this.id, this.text, this.pinned);

  static List<ClipItem> fromList(Object? raw) => [
        for (final m in (raw as List? ?? const []).cast<Map>())
          ClipItem((m['id'] as num).toInt(), m['text'] as String, m['pinned'] == true),
      ];
}

/// Clipboard history: tap a card to paste it, pin to keep it, × to remove it.
class ClipPanel extends StatelessWidget {
  final KeyboardColors colors;
  final List<ClipItem> clips;
  final bool enabled;
  final String Function(String en, String tr) t;
  final ValueChanged<ClipItem> onPaste;
  final ValueChanged<ClipItem> onPin;
  final ValueChanged<ClipItem> onRemove;
  final VoidCallback onClear;
  final VoidCallback onBack;
  final double bottomInset;

  const ClipPanel({
    super.key,
    required this.colors,
    required this.clips,
    required this.enabled,
    required this.t,
    required this.onPaste,
    required this.onPin,
    required this.onRemove,
    required this.onClear,
    required this.onBack,
    this.bottomInset = 0,
  });

  @override
  Widget build(BuildContext context) {
    final c = colors;
    final empty = !enabled
        ? t('Clipboard history is off. Turn it on in Quiet Keys settings.',
            'Pano geçmişi kapalı. Quiet Keys ayarlarından açabilirsin.')
        : t('Text you copy shows up here for an hour. Pin what you want to keep.',
            'Kopyaladığın metinler bir saat burada kalır. Saklamak istediğini sabitle.');
    return Padding(
      padding: EdgeInsets.fromLTRB(6, 4, 6, 6 + bottomInset),
      child: Column(
        children: [
          Row(
            children: [
              // Two tabs: the page you are on (Clipboard) is the one in the box; ABC goes back.
              Container(
                height: 36,
                padding: const EdgeInsets.all(2),
                decoration: BoxDecoration(color: c.special, borderRadius: BorderRadius.circular(10)),
                child: Row(
                  children: [
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: onBack,
                      child: Container(
                        width: 52,
                        alignment: Alignment.center,
                        child: Text('ABC', style: TextStyle(color: c.subtle, fontSize: 14, fontWeight: FontWeight.w600)),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: c.key,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: c.accent, width: 1.5),
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.content_paste, size: 16, color: c.accent),
                          const SizedBox(width: 6),
                          Text(t('Clipboard', 'Pano'),
                              style: TextStyle(color: c.text, fontSize: 14, fontWeight: FontWeight.w600)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const Spacer(),
              if (clips.any((e) => !e.pinned))
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: onClear,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                    child: Text(t('Clear', 'Temizle'), style: TextStyle(color: c.accent, fontSize: 14)),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Expanded(
            child: clips.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 24),
                      child: Text(empty, textAlign: TextAlign.center, style: TextStyle(color: c.subtle, fontSize: 14, height: 1.35)),
                    ),
                  )
                : GridView.builder(
                    padding: EdgeInsets.zero,
                    gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 2,
                      mainAxisSpacing: 6,
                      crossAxisSpacing: 6,
                      mainAxisExtent: 64,
                    ),
                    itemCount: clips.length,
                    itemBuilder: (context, i) {
                      final clip = clips[i];
                      return GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => onPaste(clip),
                        child: Container(
                          padding: const EdgeInsets.fromLTRB(10, 6, 2, 6),
                          decoration: BoxDecoration(
                            color: c.key,
                            borderRadius: BorderRadius.circular(10),
                            boxShadow: [BoxShadow(color: c.shadow, offset: const Offset(0, 1))],
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  clip.text,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(color: c.text, fontSize: 13.5, height: 1.25),
                                ),
                              ),
                              Column(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  _Mini(
                                    icon: clip.pinned ? Icons.push_pin : Icons.push_pin_outlined,
                                    color: clip.pinned ? c.accent : c.subtle,
                                    onTap: () => onPin(clip),
                                  ),
                                  _Mini(icon: Icons.close, color: c.subtle, onTap: () => onRemove(clip)),
                                ],
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

class _Mini extends StatelessWidget {
  final IconData icon;
  final Color color;
  final VoidCallback onTap;
  const _Mini({required this.icon, required this.color, required this.onTap});

  @override
  Widget build(BuildContext context) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: SizedBox(width: 30, height: 24, child: Icon(icon, size: 16, color: color)),
      );
}
