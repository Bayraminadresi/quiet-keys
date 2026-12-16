import 'package:material_ui/material_ui.dart';

import '../keyboard/clip_panel.dart' show ClipItem;
import 'settings_page.dart' show AppBridge;
import 'strings.dart';

/// The words the keyboard learned: search them, tick some and delete those.
class LearnedPage extends StatefulWidget {
  const LearnedPage({super.key});

  @override
  State<LearnedPage> createState() => _LearnedPageState();
}

class _LearnedPageState extends State<LearnedPage> {
  List<(String, int)>? _words;
  List<(String, int)> _shown = const [];
  final _picked = <String>{};
  final _search = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final w = await AppBridge.learnedList();
    if (!mounted) return;
    setState(() {
      _words = w;
      _filter();
    });
  }

  void _filter() {
    final q = ClipItem.fold(_search.text.trim());
    final all = _words ?? const [];
    _shown = q.isEmpty
        ? all
        : [
            for (final w in all)
              if (ClipItem.fold(w.$1).contains(q)) w,
          ];
  }

  Future<bool> _ask(String title, String body) async =>
      await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text(title),
          content: Text(body),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: Text(S.cancel)),
            FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(S.clear)),
          ],
        ),
      ) ??
      false;

  void _say(String text) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _deletePicked() async {
    final gone = _picked.toList();
    if (!await _ask(S.deleteWordsTitle(gone.length), S.deleteWordsBody)) return;
    await AppBridge.forgetLearned(gone);
    _picked.clear();
    await _load();
    _say(S.deletedWords(gone.length));
  }

  Future<void> _deleteAll() async {
    if (!await _ask(S.clearLearnedTitle, S.clearLearnedBody)) return;
    await AppBridge.clearLearned();
    _picked.clear();
    await _load();
  }

  Future<void> _export() async {
    final name = await AppBridge.exportLearned();
    _say(name == null ? S.exportFailed : S.exportedTo(name));
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final none = _words?.isEmpty ?? true;
    return Scaffold(
      appBar: AppBar(
        title: Text(S.clearLearned),
        actions: [
          PopupMenuButton<VoidCallback>(
            enabled: !none,
            onSelected: (f) => f(),
            itemBuilder: (_) => [
              PopupMenuItem(value: _export, child: Text(S.exportLearned)),
              PopupMenuItem(value: _deleteAll, child: Text(S.clearAll)),
            ],
          ),
        ],
      ),
      bottomNavigationBar: _picked.isEmpty
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                child: FilledButton.icon(
                  onPressed: _deletePicked,
                  icon: const Icon(Icons.delete_outline),
                  label: Text(S.deleteWords(_picked.length)),
                ),
              ),
            ),
      body: _words == null
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                  child: Text(S.learnedBody, style: TextStyle(color: cs.onSurfaceVariant, height: 1.4)),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                  child: TextField(
                    controller: _search,
                    onChanged: (_) => setState(_filter),
                    decoration: InputDecoration(
                      prefixIcon: const Icon(Icons.search),
                      hintText: S.learnedSearch,
                      border: const OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
                ),
                Expanded(
                  child: _shown.isEmpty
                      ? Center(child: Text(none ? S.learnedEmpty : S.learnedNoMatch))
                      : ListView.builder(
                          itemCount: _shown.length,
                          itemBuilder: (_, i) {
                            final (word, n) = _shown[i];
                            return CheckboxListTile(
                              value: _picked.contains(word),
                              title: Text(word),
                              subtitle: Text(S.times(n)),
                              onChanged: (on) => setState(() => on == true ? _picked.add(word) : _picked.remove(word)),
                            );
                          },
                        ),
                ),
              ],
            ),
    );
  }
}
