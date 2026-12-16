import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../keyboard/keyboard_theme.dart';
import '../shared/layouts.dart';
import '../shared/prefs.dart';
import 'intro_page.dart';
import 'learned_page.dart';
import 'shortcuts_page.dart';
import 'strings.dart';

class AppBridge {
  static const _ch = MethodChannel('harf/app');

  static Future<Prefs> prefs() async =>
      Prefs.fromDynamic(await _ch.invokeMethod('getPrefs'));
  static Future<void> set(String key, Object? value) =>
      _ch.invokeMethod('setPref', {'key': key, 'value': value});
  static Future<({bool enabled, bool selected})> status() async {
    final m = await _ch.invokeMethod<Map>('imeStatus') ?? const {};
    return (enabled: m['enabled'] == true, selected: m['selected'] == true);
  }

  static Future<void> openImeSettings() => _ch.invokeMethod('openImeSettings');
  static Future<void> showImePicker() => _ch.invokeMethod('showImePicker');
  static Future<Map> voiceStatus(String lang) async =>
      await _ch.invokeMethod<Map>('voiceStatus', {'lang': lang}) ?? const {};
  static Future<bool> requestMic() async =>
      await _ch.invokeMethod<bool>('requestMic') ?? false;
  static Future<bool> downloadPack(String lang) async =>
      await _ch.invokeMethod<bool>('downloadPack', {'lang': lang}) ?? false;
  static Future<void> previewVibrate(String style, {int? strength, int? length}) =>
      _ch.invokeMethod('previewVibrate', {'style': style, 'strength': strength, 'length': length});
  static Future<void> openAppSettings() => _ch.invokeMethod('openAppSettings');
  static Future<bool> shareText(String text) async => await _ch.invokeMethod<bool>('shareText', {'text': text}) ?? false;
  static Future<bool> shareApk(String name) async => await _ch.invokeMethod<bool>('shareApk', {'name': name}) ?? false;
  /// Who draws the red lines: ours, other, off or unsupported.
  static Future<String> spellStatus() async => await _ch.invokeMethod<String>('spellStatus') ?? 'unsupported';
  static Future<void> openSpellSettings() => _ch.invokeMethod('openSpellSettings');
  static Future<int> learnedCount() async =>
      await _ch.invokeMethod<int>('learnedCount') ?? 0;
  static Future<void> clearLearned() => _ch.invokeMethod('clearLearned');
  /// Learned words and how often each was typed, most used first.
  static Future<List<(String, int)>> learnedList() async => [
        for (final e in await _ch.invokeMethod<List>('learnedList') ?? const [])
          ((e as List)[0] as String, (e[1] as num).toInt()),
      ];
  static Future<void> forgetLearned(List<String> words) => _ch.invokeMethod('forgetLearned', {'words': words});

  /// Opens Android's file screen. `status` is ok, cancelled, failed or invalid.
  static Future<Map> backup(String name) async => await _ch.invokeMethod<Map>('backup', {'name': name}) ?? const {};
  static Future<Map> restore() async => await _ch.invokeMethod<Map>('restore') ?? const {};
  static Future<String?> exportLearned() => _ch.invokeMethod<String>('exportLearned');

  /// Sets the app language (system | en | tr) and returns the settings as they now are.
  static Future<Prefs> setLang(String choice) async =>
      Prefs.fromDynamic(await _ch.invokeMethod('setLang', {'lang': choice}));

  /// Bumped when the keyboard's voice panel sends the person here to set voice typing up.
  static final voiceSetup = ValueNotifier<int>(0);

  static void init() {
    _ch.setMethodCallHandler((call) async {
      if (call.method == 'voiceSetup') voiceSetup.value++;
    });
    _ch.invokeMethod<bool>('takeVoiceSetup').then((v) {
      if (v == true) voiceSetup.value++;
    });
  }
}

class SettingsPage extends StatefulWidget {
  final ValueChanged<Prefs> onPrefs;
  const SettingsPage({super.key, required this.onPrefs});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  Prefs _p = const Prefs({});
  bool _enabled = false, _selected = false;
  Timer? _poll;
  Map _voice = const {};
  bool _micDenied = false;
  late final AppLifecycleListener _life = AppLifecycleListener(
    onResume: () {
      _refreshVoice();
      _refreshLearned();
    },
  );
  int _learned = 0;
  String _spell = 'unsupported';
  double? _heightDrag;

  Future<void> _refreshLearned() async {
    final n = await AppBridge.learnedCount();
    final spell = await AppBridge.spellStatus();
    if (mounted && (n != _learned || spell != _spell)) {
      setState(() {
        _learned = n;
        _spell = spell;
      });
    }
  }

  Future<void> _shareApp() async {
    final choice = await showModalBottomSheet<int>(
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(leading: const Icon(Icons.link), title: Text(S.shareAppLink), onTap: () => Navigator.pop(c, 0)),
            ListTile(
              leading: const Icon(Icons.android),
              title: Text(S.shareAppApk),
              subtitle: Text(S.shareAppApkSub),
              onTap: () => Navigator.pop(c, 1),
            ),
          ],
        ),
      ),
    );
    if (choice == null) return;
    final ok = choice == 0
        ? await AppBridge.shareText(S.shareAppText)
        : await AppBridge.shareApk('QuietKeys_${S.appVersion}.apk');
    if (!ok && mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(S.shareFailed)));
  }

  void _say(String text) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _backup() async {
    final d = DateTime.now();
    String two(int n) => n.toString().padLeft(2, '0');
    final r = await AppBridge.backup('QuietKeys-backup-${d.year}-${two(d.month)}-${two(d.day)}.json');
    if (r['status'] == 'ok') _say(S.backupDone);
    if (r['status'] == 'failed') _say(S.backupFailed);
  }

  Future<void> _restore() async {
    final r = await AppBridge.restore();
    switch (r['status']) {
      case 'ok':
        final p = await AppBridge.prefs();
        if (!mounted) return;
        setState(() => _p = p);
        widget.onPrefs(p);
        _refreshLearned();
        _say(S.restored(r['words'] as int? ?? 0, r['shortcuts'] as int? ?? 0));
      case 'invalid':
        _say(S.restoreInvalid);
      case 'failed':
        _say(S.restoreFailed);
    }
  }

  int _tick = 0;
  final _voiceKey = GlobalKey();
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    _load();
    // The system picker is a dialog, so lifecycle events miss it; a cheap poll keeps the steps current.
    _poll = Timer.periodic(const Duration(seconds: 1), (_) {
      _refreshStatus();
      // While Android downloads the speech pack, check on it now and then.
      if (_voice['pack'] == 'downloading' && ++_tick % 4 == 0) _refreshVoice();
    });
    _life;
    AppBridge.voiceSetup.addListener(_voiceSetup);
    if (AppBridge.voiceSetup.value > 0) _voiceSetup();
  }

  /// Came from the keyboard's voice panel: hide the keyboard, show the voice section and
  /// take the next step right away (the microphone question, then the speech pack).
  Future<void> _voiceSetup() async {
    AppBridge.voiceSetup.removeListener(_voiceSetup);
    AppBridge.voiceSetup.value = 0;
    AppBridge.voiceSetup.addListener(_voiceSetup);
    FocusManager.instance.primaryFocus?.unfocus();
    while (!_loaded || _voice.isEmpty) {
      await Future<void>.delayed(const Duration(milliseconds: 100));
      if (!mounted) return;
    }
    await Future<void>.delayed(const Duration(milliseconds: 250));
    final ctx = _voiceKey.currentContext;
    if (ctx != null && ctx.mounted) {
      await Scrollable.ensureVisible(
        ctx,
        duration: const Duration(milliseconds: 450),
        curve: Curves.easeOutCubic,
      );
    }
    if (!mounted || _voice['android'] != true || _voice['onDevice'] != true) {
      return;
    }
    if (_voice['permission'] != true) {
      final ok = await AppBridge.requestMic();
      if (!mounted) return;
      _micResult(ok);
      if (!ok) return;
      await _refreshVoice();
    }
    final pack = _voice['pack'];
    if (pack == 'available' || pack == 'unknown') {
      await AppBridge.downloadPack(_p.voiceLang);
      await Future<void>.delayed(const Duration(seconds: 2));
      _refreshVoice();
    }
  }

  void _micResult(bool ok) {
    setState(() => _micDenied = !ok);
    _refreshVoice();
  }

  Future<void> _refreshVoice() async {
    final v = await AppBridge.voiceStatus(_p.voiceLang);
    if (mounted) setState(() => _voice = v);
  }

  @override
  void dispose() {
    _poll?.cancel();
    _life.dispose();
    AppBridge.voiceSetup.removeListener(_voiceSetup);
    super.dispose();
  }

  Future<void> _load() async {
    final p = await AppBridge.prefs();
    if (!mounted) return;
    setState(() {
      _p = p;
      _loaded = true;
    });
    widget.onPrefs(p);
    _refreshStatus();
    _refreshLearned();
    await _refreshVoice();
  }

  Future<void> _refreshStatus() async {
    // The globe key changes the layout from the keyboard; follow it here.
    final p = await AppBridge.prefs();
    if (mounted && p.raw.toString() != _p.raw.toString()) {
      setState(() => _p = p);
      // The language may have been changed in Android's own app settings.
      if (p.lang != S.lang) widget.onPrefs(p);
    }
    final s = await AppBridge.status();
    if (!mounted || (s.enabled == _enabled && s.selected == _selected)) return;
    setState(() {
      _enabled = s.enabled;
      _selected = s.selected;
    });
  }

  /// Moving a vibration slider switches to the custom feel and plays it.
  Future<void> _setVibe({int? strength, int? length}) async {
    if (strength != null) await _set(Prefs.keyVibrateStrength, strength);
    if (length != null) await _set(Prefs.keyVibrateLength, length);
    if (_p.vibrateStyle != 'custom') await _set(Prefs.keyVibrateStyle, 'custom');
    AppBridge.previewVibrate('custom', strength: _p.vibrateStrength, length: _p.vibrateLength);
  }

  Future<void> _set(String key, Object? value) async {
    final raw = Map<String, Object?>.of(_p.raw)..[key] = value;
    final p = Prefs(raw);
    setState(() => _p = p);
    widget.onPrefs(p);
    await AppBridge.set(key, value);
  }

  String _layoutName(KbLayout id) => switch (id) {
    KbLayout.f => S.layoutF,
    KbLayout.trq => S.layoutTrQ,
    KbLayout.q => S.layoutQ,
  };

  String _preview(KbLayout id) =>
      layoutFor(id).letterRows.first
          .where((k) => k.kind == KeyKind.char)
          .map((k) => k.text)
          .join(' ');

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final enabledSet = _p.enabledLayouts.toSet();
    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            Image.asset('assets/icon.png', width: 30, height: 30),
            const SizedBox(width: 12),
            const Text(S.appName),
          ],
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 32),
        children: [
          if (!_enabled || !_selected) ...[
            _Header(S.setup),
            _Step(
              n: 1,
              title: S.step1,
              body: S.step1Body,
              done: _enabled,
              action: S.open,
              onTap: AppBridge.openImeSettings,
            ),
            _Step(
              n: 2,
              title: S.step2,
              body: S.step2Body,
              done: _selected,
              action: S.choose,
              onTap: _enabled ? AppBridge.showImePicker : null,
            ),
          ],
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
            child: TextField(
              decoration: InputDecoration(
                labelText: S.tryHere,
                border: const OutlineInputBorder(),
              ),
              textCapitalization: TextCapitalization.sentences,
              minLines: 1,
              maxLines: 3,
            ),
          ),
          _Header(S.layout),
          RadioGroup<KbLayout>(
            groupValue: _p.layout,
            onChanged: (v) {
              if (v == null) return;
              _set(Prefs.keyLayout, v.name);
              if (!enabledSet.contains(v)) {
                _set(
                  Prefs.keyEnabled,
                  [...enabledSet.map((e) => e.name), v.name].join(','),
                );
              }
            },
            child: Column(
              children: [
                for (final id in KbLayout.values)
                  RadioListTile<KbLayout>(
                    value: id,
                    title: Text(_layoutName(id)),
                    subtitle: Text(
                      _preview(id),
                      style: TextStyle(
                        fontFamily: 'monospace',
                        color: cs.onSurfaceVariant,
                        letterSpacing: 0.5,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
            child: Text(
              S.switchBetween,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Wrap(
              spacing: 8,
              children: [
                for (final id in KbLayout.values)
                  FilterChip(
                    label: Text(_layoutName(id)),
                    selected: enabledSet.contains(id),
                    onSelected: id == _p.layout
                        ? null
                        : (on) {
                            final next = {...enabledSet};
                            on ? next.add(id) : next.remove(id);
                            _set(
                              Prefs.keyEnabled,
                              [
                                for (final l in KbLayout.values)
                                  if (next.contains(l)) l.name,
                              ].join(','),
                            );
                          },
                  ),
              ],
            ),
          ),
          _Header(S.typing),
          SwitchListTile(
            title: Text(S.autoCaps),
            subtitle: Text(S.autoCapsBody),
            value: _p.autoCaps,
            onChanged: (v) => _set(Prefs.keyAutoCaps, v),
          ),
          SwitchListTile(
            title: Text(S.doubleSpace),
            subtitle: Text(S.doubleSpaceBody),
            value: _p.doubleSpace,
            onChanged: (v) => _set(Prefs.keyDoubleSpace, v),
          ),
          SwitchListTile(
            title: Text(S.suggest),
            subtitle: Text(S.suggestBody),
            value: _p.suggest,
            onChanged: (v) => _set(Prefs.keySuggest, v),
          ),
          SwitchListTile(
            title: Text(S.autocorrect),
            subtitle: Text(S.autocorrectBody),
            value: _p.autocorrect,
            onChanged: _p.suggest ? (v) => _set(Prefs.keyAutocorrect, v) : null,
          ),
          SwitchListTile(
            title: Text(S.glide),
            subtitle: Text(S.glideBody),
            value: _p.glide,
            onChanged: (v) => _set(Prefs.keyGlide, v),
          ),
          if (_spell != 'unsupported')
            ListTile(
              title: Text(S.spell),
              subtitle: Text(switch (_spell) { 'ours' => S.spellOurs, 'off' => S.spellOff, _ => S.spellOther }),
              trailing: _spell == 'ours'
                  ? Icon(Icons.check_circle, color: cs.primary)
                  : const Icon(Icons.chevron_right),
              onTap: AppBridge.openSpellSettings,
            ),
          SwitchListTile(
            title: Text(S.filterOffensive),
            subtitle: Text(S.filterOffensiveBody),
            value: _p.filterOffensive,
            onChanged: (v) => _set(Prefs.keyFilterOffensive, v),
          ),
          ListTile(
            title: Text(S.shortcuts),
            subtitle: Text(S.shortcutCount(_p.shortcuts.length)),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => ShortcutsPage(
                  initial: _p.shortcuts,
                  onChanged: (m) => _set(Prefs.keyShortcuts, jsonEncode(m)),
                ),
              ),
            ),
          ),
          SwitchListTile(
            title: Text(S.clipHistory),
            subtitle: Text(S.clipHistoryBody),
            value: _p.clipHistory,
            onChanged: (v) => _set(Prefs.keyClipHistory, v),
          ),
          ListTile(
            title: Text(S.clearLearned),
            subtitle: Text(S.learnedWords(_learned)),
            trailing: const Icon(Icons.chevron_right),
            onTap: () async {
              await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const LearnedPage()));
              _refreshLearned();
            },
          ),
          _Header(S.backup),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text(S.backupBody, style: TextStyle(color: cs.onSurfaceVariant, height: 1.4)),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.tonalIcon(
                  onPressed: _backup,
                  icon: const Icon(Icons.save_alt),
                  label: Text(S.backupMake),
                ),
                OutlinedButton.icon(
                  onPressed: _restore,
                  icon: const Icon(Icons.restore),
                  label: Text(S.backupRestore),
                ),
              ],
            ),
          ),
          _Header(S.voice, key: _voiceKey),
          ..._voiceSection(),
          _Header(S.feedback),
          SwitchListTile(
            title: Text(S.vibrate),
            value: _p.vibrate,
            onChanged: (v) => _set(Prefs.keyVibrate, v),
          ),
          if (_p.vibrate)
            _Segmented(
              title: S.vibrateStyle,
              value: _p.vibrateStyle,
              options: {
                'light': S.vibrateLight,
                'click': S.vibrateClick,
                'rich': S.vibrateRich,
                'crisp': S.vibrateCrisp,
              },
              onChanged: (v) {
                _set(Prefs.keyVibrateStyle, v);
                AppBridge.previewVibrate(v);
              },
            ),
          if (_p.vibrate) ...[
            _VibeSlider(
              label: S.vibrateStrength,
              value: _p.vibrateStrength.toDouble(),
              min: 10,
              max: 100,
              divisions: 18,
              unit: '%',
              custom: _p.vibrateStyle == 'custom',
              onEnd: (v) => _setVibe(strength: v),
            ),
            _VibeSlider(
              label: S.vibrateLength,
              value: _p.vibrateLength.toDouble(),
              min: 5,
              max: 40,
              divisions: 35,
              unit: ' ms',
              custom: _p.vibrateStyle == 'custom',
              onEnd: (v) => _setVibe(length: v),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Text(
                S.vibrateCustomBody,
                style: TextStyle(color: cs.onSurfaceVariant, fontSize: 12.5),
              ),
            ),
          ],
          SwitchListTile(
            title: Text(S.sound),
            value: _p.sound,
            onChanged: (v) => _set(Prefs.keySound, v),
          ),
          SwitchListTile(
            title: Text(S.deleteDust),
            subtitle: Text(S.deleteDustBody),
            value: _p.deleteDust,
            onChanged: (v) => _set(Prefs.keyDeleteDust, v),
          ),
          _Header(S.look),
          _Segmented(
            title: S.theme,
            value: _p.theme,
            options: {
              'system': S.themeSystem,
              'light': S.themeLight,
              'dark': S.themeDark,
            },
            onChanged: (v) => _set(Prefs.keyTheme, v),
          ),
          _ThemePicker(
            value: _p.palette,
            onChanged: (v) => _set(Prefs.keyPalette, v),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    S.keyboardHeight,
                    style: Theme.of(context).textTheme.bodyLarge,
                  ),
                ),
                Text(
                  '${((_heightDrag ?? _p.keyHeightDp) / Prefs.defaultKeyHeight * 100).round()}%',
                  style: TextStyle(
                    color: cs.primary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          Slider(
            min: Prefs.minKeyHeight,
            max: Prefs.maxKeyHeight,
            divisions: (Prefs.maxKeyHeight - Prefs.minKeyHeight).round(),
            value: _heightDrag ?? _p.keyHeightDp,
            onChanged: (v) => setState(() => _heightDrag = v),
            onChangeEnd: (v) async {
              await _set(Prefs.keyKeyHeightDp, v);
              if (mounted) setState(() => _heightDrag = null);
            },
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
            child: Row(
              children: [
                Text(
                  S.lower,
                  style: TextStyle(color: cs.onSurfaceVariant, fontSize: 12),
                ),
                const Spacer(),
                TextButton(
                  onPressed: _p.keyHeightDp == Prefs.defaultKeyHeight
                      ? null
                      : () =>
                            _set(Prefs.keyKeyHeightDp, Prefs.defaultKeyHeight),
                  child: Text(S.reset),
                ),
                const Spacer(),
                Text(
                  S.taller,
                  style: TextStyle(color: cs.onSurfaceVariant, fontSize: 12),
                ),
              ],
            ),
          ),
          SwitchListTile(
            title: Text(S.numberRow),
            subtitle: Text(S.numberRowBody),
            value: _p.numberRow,
            onChanged: (v) => _set(Prefs.keyNumberRow, v),
          ),
          _Segmented(
            title: S.split,
            value: _p.split,
            options: {'off': S.splitOff, 'sideways': S.splitSideways, 'always': S.splitAlways},
            onChanged: (v) => _set(Prefs.keySplit, v),
          ),
          _Segmented(
            title: S.language,
            value: _p.langChoice,
            options: {'system': S.themeSystem, 'en': 'English', 'tr': 'Türkçe'},
            onChanged: (v) async {
              final p = await AppBridge.setLang(v);
              if (!mounted) return;
              setState(() => _p = p);
              widget.onPrefs(p);
            },
          ),
          _Header(S.tips),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text(S.tipsBody, style: const TextStyle(height: 1.6)),
          ),
          ListTile(
            leading: const Icon(Icons.share_outlined),
            title: Text(S.shareApp),
            onTap: _shareApp,
          ),
          ListTile(
            leading: const Icon(Icons.play_circle_outline),
            title: Text(S.showIntro),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (c) => IntroPage(onDone: () => Navigator.of(c).pop()),
              ),
            ),
          ),
          _Header(S.privacy),
          ListTile(
            leading: const Icon(Icons.lock_outline),
            title: Text(S.privacyBody),
          ),
          ListTile(
            leading: const Icon(Icons.info_outline),
            title: Text(S.about),
            subtitle: const Text('${S.appVersion} · ${S.license}'),
          ),
          ListTile(
            leading: const Icon(Icons.menu_book_outlined),
            title: Text(S.wordList),
            subtitle: const Text(S.wordListCredit),
          ),
        ],
      ),
    );
  }
}

extension on _SettingsPageState {
  List<Widget> _voiceSection() {
    final cs = Theme.of(context).colorScheme;
    Widget note(String text) => ListTile(
      leading: Icon(Icons.info_outline, color: cs.error),
      title: Text(text),
    );
    final v = _voice;
    final out = <Widget>[
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
        child: Text(S.voiceBody, style: TextStyle(color: cs.onSurfaceVariant)),
      ),
    ];
    if (v.isEmpty) return out;
    if (v['android'] != true) return out..add(note(S.needsAndroid12));
    if (v['onDevice'] != true) return out..add(note(S.noOnDevice));
    final mic = v['permission'] == true;
    out.add(
      _Step(
        n: 1,
        title: S.mic,
        body: S.micBody,
        done: mic,
        action: _micDenied ? S.openSettings : S.allow,
        onTap: () async {
          if (_micDenied) {
            await AppBridge.openAppSettings();
            return;
          }
          final ok = await AppBridge.requestMic();
          if (!mounted) return;
          _micResult(ok);
        },
      ),
    );
    final pack = v['pack'] as String? ?? 'unknown';
    out.add(
      _Step(
        n: 2,
        title:
            '${S.pack} · ${_p.voiceLang.startsWith('en') ? 'English' : 'Türkçe'}',
        body: switch (pack) {
          'installed' => S.packInstalled,
          'downloading' => S.packDownloading,
          'available' => S.packAvailable,
          'unsupported' => S.packUnsupported,
          _ => S.packUnknown,
        },
        done: pack == 'installed',
        action: S.download,
        onTap: pack == 'available' || pack == 'unknown'
            ? () async {
                await AppBridge.downloadPack(_p.voiceLang);
                await Future<void>.delayed(const Duration(seconds: 2));
                _refreshVoice();
              }
            : null,
      ),
    );
    out.add(
      _Segmented(
        title: S.voiceLang,
        value: _p.voiceLang,
        options: const {'tr-TR': 'Türkçe', 'en-US': 'English'},
        onChanged: (v) async {
          await _set(Prefs.keyVoiceLang, v);
          _refreshVoice();
        },
      ),
    );
    return out;
  }
}

class _Header extends StatelessWidget {
  final String text;
  const _Header(this.text, {super.key});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 24, 16, 6),
    child: Text(
      text,
      style: TextStyle(
        color: Theme.of(context).colorScheme.primary,
        fontWeight: FontWeight.w600,
      ),
    ),
  );
}

class _Step extends StatelessWidget {
  final int n;
  final String title, body, action;
  final bool done;
  final VoidCallback? onTap;
  const _Step({
    required this.n,
    required this.title,
    required this.body,
    required this.done,
    required this.action,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return ListTile(
      leading: CircleAvatar(
        backgroundColor: done ? cs.primary : cs.surfaceContainerHighest,
        foregroundColor: done ? cs.onPrimary : cs.onSurface,
        child: done ? const Icon(Icons.check) : Text('$n'),
      ),
      title: Text(title),
      subtitle: Text(body),
      trailing: done
          ? Text(S.done, style: TextStyle(color: cs.primary))
          : FilledButton(onPressed: onTap, child: Text(action)),
    );
  }
}

/// A slider that shows its value while dragging and reports it when let go.
class _VibeSlider extends StatefulWidget {
  final String label, unit;
  final double value, min, max;
  final int divisions;
  final bool custom;
  final ValueChanged<int> onEnd;
  const _VibeSlider({
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.divisions,
    required this.unit,
    required this.custom,
    required this.onEnd,
  });

  @override
  State<_VibeSlider> createState() => _VibeSliderState();
}

class _VibeSliderState extends State<_VibeSlider> {
  double? _drag;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final v = (_drag ?? widget.value).clamp(widget.min, widget.max);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(child: Text(widget.label, style: Theme.of(context).textTheme.bodyLarge)),
              Text(
                '${v.round()}${widget.unit}',
                style: TextStyle(
                  color: widget.custom || _drag != null ? cs.primary : cs.onSurfaceVariant,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          Slider(
            min: widget.min,
            max: widget.max,
            divisions: widget.divisions,
            value: v,
            onChanged: (x) => setState(() => _drag = x),
            onChangeEnd: (x) {
              setState(() => _drag = null);
              widget.onEnd(x.round());
            },
          ),
        ],
      ),
    );
  }
}

class _Segmented extends StatelessWidget {
  final String title, value;
  final Map<String, String> options;
  final ValueChanged<String> onChanged;
  const _Segmented({
    required this.title,
    required this.value,
    required this.options,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: Theme.of(context).textTheme.bodyLarge),
        const SizedBox(height: 8),
        SizedBox(
          width: double.infinity,
          child: SegmentedButton<String>(
            showSelectedIcon: false,
            segments: [
              for (final e in options.entries)
                ButtonSegment(value: e.key, label: Text(e.value)),
            ],
            selected: options.containsKey(value) ? {value} : const {},
            emptySelectionAllowed: true,
            onSelectionChanged: (s) {
              if (s.isNotEmpty) onChanged(s.first);
            },
          ),
        ),
      ],
    ),
  );
}

/// Colour themes as small cards: each card is a tiny keyboard, light version on the left
/// half and dark version on the right, so both looks of a theme can be compared at once.
class _ThemePicker extends StatelessWidget {
  final String value;
  final ValueChanged<String> onChanged;
  const _ThemePicker({required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(S.colorTheme, style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 2),
          Text(S.colorThemeBody, style: Theme.of(context).textTheme.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
          const SizedBox(height: 12),
          GridView.count(
            crossAxisCount: 4,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 12,
            crossAxisSpacing: 10,
            childAspectRatio: 0.78,
            children: [
              for (final t in keyboardThemes)
                _ThemeCard(theme: t, selected: t.id == value, onTap: () => onChanged(t.id)),
            ],
          ),
        ],
      ),
    );
  }
}

class _ThemeCard extends StatelessWidget {
  final KeyboardTheme theme;
  final bool selected;
  final VoidCallback onTap;
  const _ThemeCard({required this.theme, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return GestureDetector(
      onTap: onTap,
      child: Column(
        children: [
          Expanded(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              padding: const EdgeInsets.all(2.5),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: selected ? cs.primary : cs.outlineVariant, width: selected ? 2.5 : 1),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: Row(
                  children: [
                    Expanded(child: _MiniBoard(theme.light)),
                    Expanded(child: _MiniBoard(theme.dark)),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            S.lang == 'tr' ? theme.nameTr : theme.nameEn,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 12.5, fontWeight: selected ? FontWeight.w600 : FontWeight.w400),
          ),
        ],
      ),
    );
  }
}

/// Three rows of keys and an accent enter key, in one colour set.
class _MiniBoard extends StatelessWidget {
  final KeyboardColors c;
  const _MiniBoard(this.c);

  @override
  Widget build(BuildContext context) {
    Widget key(Color color, {int flex = 1}) => Expanded(
          flex: flex,
          child: Container(
            margin: const EdgeInsets.all(1.2),
            decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(2.5)),
          ),
        );
    Widget row(List<Widget> keys) => Expanded(child: Row(children: keys));
    return ColoredBox(
      color: c.background,
      child: Padding(
        padding: const EdgeInsets.all(3),
        child: Column(
          children: [
            row([key(c.key), key(c.key), key(c.key)]),
            row([key(c.key), key(c.key), key(c.key)]),
            row([key(c.special), key(c.key), key(c.special)]),
            row([key(c.special), key(c.key, flex: 2), key(c.accent)]),
          ],
        ),
      ),
    );
  }
}
