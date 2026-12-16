import 'package:material_ui/material_ui.dart';

import 'keyboard_theme.dart';
import 'panel_tabs.dart';

class ClipItem {
  final int id;
  final String text;
  final bool pinned;
  const ClipItem(this.id, this.text, this.pinned);

  static List<ClipItem> fromList(Object? raw) => [
        for (final m in (raw as List? ?? const []).cast<Map>())
          ClipItem((m['id'] as num).toInt(), m['text'] as String, m['pinned'] == true),
      ];

  /// Lower case without Turkish marks, so "sirnak" finds "Şırnak" and "ISPARTA" "Isparta".
  static String fold(String s) {
    const marks = {
      'İ': 'i', 'I': 'i', 'ı': 'i', 'ç': 'c', 'ğ': 'g', 'ö': 'o', 'ş': 's', 'ü': 'u', 'â': 'a', 'î': 'i', 'û': 'u',
      'Ç': 'c', 'Ğ': 'g', 'Ö': 'o', 'Ş': 's', 'Ü': 'u',
    };
    return s.split('').map((c) => marks[c] ?? c).join().toLowerCase();
  }

  /// The clips that hold every word of [query], in any order.
  static List<ClipItem> search(List<ClipItem> clips, String query) {
    final words = fold(query).split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
    return [
      for (final c in clips)
        if (words.every(fold(c.text).contains)) c,
    ];
  }
}

/// Clipboard search, above the keys: what is typed, and the copied texts that hold it.
class ClipSearch extends StatelessWidget {
  final KeyboardColors colors;
  final String query;
  final List<ClipItem> clips;
  final String Function(String en, String tr) t;
  final double barHeight;
  final ValueChanged<ClipItem> onPaste;
  final VoidCallback onClose;
  const ClipSearch({
    super.key,
    required this.colors,
    required this.query,
    required this.clips,
    required this.t,
    required this.barHeight,
    required this.onPaste,
    required this.onClose,
  });

  @override
  Widget build(BuildContext context) {
    final c = colors;
    final found = ClipItem.search(clips, query);
    return Padding(
      padding: const EdgeInsets.fromLTRB(6, 4, 6, 0),
      child: Column(
        children: [
          SizedBox(
            height: barHeight - 4,
            child: Container(
              padding: const EdgeInsets.only(left: 10),
              decoration: BoxDecoration(
                color: c.key,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: c.accent, width: 1.5),
              ),
              child: Row(
                children: [
                  Icon(Icons.search, size: 19, color: c.accent),
                  const SizedBox(width: 8),
                  Expanded(
                    child: query.isEmpty
                        ? Text(t('Search the clipboard', 'Panoda ara'),
                            maxLines: 1, style: TextStyle(color: c.subtle, fontSize: 15))
                        // The end is what is being typed: keep it in view.
                        : Align(
                            alignment: Alignment.centerLeft,
                            child: SingleChildScrollView(
                              scrollDirection: Axis.horizontal,
                              reverse: true,
                              child: Text(query, style: TextStyle(color: c.text, fontSize: 15)),
                            ),
                          ),
                  ),
                  Semantics(
                    button: true,
                    label: t('Close search', 'Aramayı kapat'),
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: onClose,
                      child: SizedBox(width: 44, height: double.infinity, child: Icon(Icons.close, size: 19, color: c.subtle)),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 6),
          Expanded(
            child: found.isEmpty
                ? Center(child: Text(t('Nothing found', 'Eşleşen metin yok'), style: TextStyle(color: c.subtle, fontSize: 14)))
                : ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: found.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 6),
                    itemBuilder: (_, i) => GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => onPaste(found[i]),
                      child: Container(
                        width: 170,
                        alignment: Alignment.centerLeft,
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        decoration: BoxDecoration(
                          color: c.key,
                          borderRadius: BorderRadius.circular(10),
                          boxShadow: [BoxShadow(color: c.shadow, offset: const Offset(0, 1))],
                        ),
                        child: LayoutBuilder(
                          builder: (_, box) => Text(
                            found[i].text.replaceAll(RegExp(r'\s+'), ' '),
                            maxLines: box.maxHeight < 36 ? 1 : 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(color: c.text, fontSize: 13.5, height: 1.25),
                          ),
                        ),
                      ),
                    ),
                  ),
          ),
        ],
      ),
    );
  }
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
  final VoidCallback onEdit;
  final VoidCallback onSearch;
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
    required this.onEdit,
    required this.onSearch,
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
              Expanded(
                // Shrinks rather than overflows with a large system font.
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: PanelTabs(colors: c, t: t, current: PanelTab.clips, onLetters: onBack, onClips: () {}, onEdit: onEdit),
                ),
              ),
              if (clips.length > 1)
                Semantics(
                  button: true,
                  label: t('Search', 'Ara'),
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: onSearch,
                    child: SizedBox(width: 42, height: 36, child: Icon(Icons.search, size: 22, color: c.accent)),
                  ),
                ),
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
