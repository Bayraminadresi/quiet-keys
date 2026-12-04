import 'package:material_ui/material_ui.dart';

import 'strings.dart';

/// Text shortcuts: type the short form and its text shows first in the suggestion strip.
class ShortcutsPage extends StatefulWidget {
  final Map<String, String> initial;
  final ValueChanged<Map<String, String>> onChanged;

  const ShortcutsPage({super.key, required this.initial, required this.onChanged});

  @override
  State<ShortcutsPage> createState() => _ShortcutsPageState();
}

class _ShortcutsPageState extends State<ShortcutsPage> {
  late Map<String, String> _map = Map.of(widget.initial);

  void _save(Map<String, String> m) {
    setState(() => _map = m);
    widget.onChanged(m);
  }

  Future<void> _edit([String? key]) async {
    final keyCtl = TextEditingController(text: key ?? '');
    final textCtl = TextEditingController(text: key == null ? '' : _map[key]);
    String? error;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialog) => AlertDialog(
          title: Text(key == null ? S.shortcutAdd : S.shortcutEdit),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: keyCtl,
                autofocus: key == null,
                decoration: InputDecoration(
                  labelText: S.shortcutKey,
                  hintText: S.shortcutKeyHint,
                  errorText: error,
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: textCtl,
                minLines: 1,
                maxLines: 4,
                decoration: InputDecoration(labelText: S.shortcutText, hintText: S.shortcutTextHint),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: Text(S.cancel)),
            TextButton(
              onPressed: () {
                final k = keyCtl.text.trim().toLowerCase();
                if (k.isEmpty || k.contains(RegExp(r'\s'))) {
                  setDialog(() => error = S.shortcutKeyError);
                  return;
                }
                if (textCtl.text.trim().isEmpty) return;
                Navigator.pop(context, true);
              },
              child: Text(S.save),
            ),
          ],
        ),
      ),
    );
    if (ok != true) return;
    final m = Map.of(_map);
    if (key != null) m.remove(key);
    m[keyCtl.text.trim().toLowerCase()] = textCtl.text.trim();
    _save(m);
  }

  @override
  Widget build(BuildContext context) {
    final keys = _map.keys.toList()..sort();
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: Text(S.shortcuts)),
      floatingActionButton: FloatingActionButton(
        onPressed: () => _edit(),
        tooltip: S.shortcutAdd,
        child: const Icon(Icons.add),
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 96),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: Text(S.shortcutsBody, style: TextStyle(color: cs.onSurfaceVariant, height: 1.4)),
          ),
          if (keys.isEmpty)
            Padding(
              padding: const EdgeInsets.all(32),
              child: Text(S.shortcutsEmpty, textAlign: TextAlign.center),
            ),
          for (final k in keys)
            ListTile(
              title: Text(k, style: const TextStyle(fontWeight: FontWeight.w600)),
              subtitle: Text(_map[k]!, maxLines: 2, overflow: TextOverflow.ellipsis),
              onTap: () => _edit(k),
              trailing: IconButton(
                icon: const Icon(Icons.delete_outline),
                tooltip: S.clear,
                onPressed: () => _save(Map.of(_map)..remove(k)),
              ),
            ),
        ],
      ),
    );
  }
}
