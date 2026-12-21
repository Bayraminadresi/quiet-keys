import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../shared/layouts.dart';
import '../shared/prefs.dart';
import 'clip_panel.dart';
import 'dust.dart';
import 'edit_panel.dart';
import 'emoji_panel.dart';
import 'glide.dart';
import 'keyboard_theme.dart';
import 'keyboard_widgets.dart';
import 'voice_panel.dart';

/// Runs inside the keyboard service (see HarfImeService.kt).
class KeyboardApp extends StatefulWidget {
  const KeyboardApp({super.key});

  @override
  State<KeyboardApp> createState() => _KeyboardAppState();
}

enum _Page { letters, symbols, symbols2, emoji, clips, edit }

enum _Shift { off, once, locked }

/// A key placed on the keyboard.
class _Placed {
  final KeyDef def;
  final Rect rect;
  final int row;
  const _Placed(this.def, this.rect, this.row);
}

/// One finger on the keyboard.
class _Touch {
  _Placed key;
  final Offset start;
  Timer? longTimer;
  Timer? repeatTimer;
  List<String>? popup;
  Rect? popupRect;
  int popupIndex = 0;
  double accumX = 0, accumY = 0;
  bool movedCursor = false;
  bool longFired = false;

  /// This finger is gliding over the letters of a word.
  bool gliding = false;

  /// Backspace swipe: number of words selected for deletion (-1 = not swiping).
  int swipeWords = -1;

  /// Second finger in trackpad mode: toggles selection, types nothing.
  bool trackpadTap = false;

  /// The popup lists layouts (hold ?123), not accents.
  bool layoutPopup = false;
  _Touch(this.key, this.start);

  void cancelTimers() {
    longTimer?.cancel();
    repeatTimer?.cancel();
  }
}

class _KeyboardAppState extends State<KeyboardApp> {
  static const _channel = MethodChannel('harf/ime');

  Prefs _prefs = const Prefs({});
  KbLayout _layout = KbLayout.f;
  _Page _page = _Page.letters;

  /// The middle suggestion is an autocorrection: space will put it in.
  bool _fix = false;
  List<ClipItem> _clips = const [];

  /// What is typed into the clipboard search; null when not searching. The keys then write
  /// here and not into the app.
  String? _query;
  bool get _searching => _query != null;

  /// Text is selected in the app.
  bool _hasSelection = false;

  /// The editing panel's arrows select.
  bool _editSelect = false;
  _Shift _shift = _Shift.off;
  DateTime _lastShiftTap = DateTime(0);
  String _kind = 'text';
  String _enter = 'newline';
  bool _password = false;
  bool _canSwitch = true;
  bool _multiLine = false;
  bool _lastWasSpace = false;
  double _sentHeight = -1;

  /// Hold-to-talk: the finger that opened voice typing and is still down. Lifting it
  /// inserts the words; sliding it up arms cancel, sliding back down disarms it.
  int? _holdPointer;
  double? _holdY;
  DateTime _holdAt = DateTime.now();

  /// Suggestion strip: the words to show (best first).
  List<String> _suggestions = const [];

  /// Text just copied, offered in the strip until something is typed (dots for a password).
  String? _clipOffer;

  /// The phone's autofill service offers chips (saved passwords, SMS codes) for this field.
  /// Android draws them; the strip only leaves room for them at [_autofillKey].
  bool _autofill = false;
  final _autofillKey = GlobalKey();
  List<double>? _sentAutofillArea;
  int? _sentAutofillStyle;

  /// Screen height (dp) when the phone lies sideways, else 0. See [_compact].
  double _screenH = 0;

  /// On a phone lying sideways the keyboard takes about half of the low screen, so that the app
  /// stays visible: shorter keys, and no number row (digits: hold the top letter row).
  bool get _compact => _screenH > 0 && _screenH < 600;

  /// The keys stand in two halves, one for each thumb.
  bool get _split =>
      (_prefs.split == 'always' || (_prefs.split == 'sideways' && _screenH > 0)) &&
      _kind != 'number' &&
      _kind != 'phone';

  bool get _numberRow => _prefs.numberRow && !_compact;
  static const _stripH = 42.0;

  /// Trackpad mode (hold space): labels fade out and the whole keyboard moves the cursor.
  bool _trackpad = false;

  /// Deleted text crumbling to dust above the keys.
  final _dust = DustController();

  /// The line of the finger that is (or may soon be) gliding.
  final _trail = GlideTrail();
  int? _trailPointer;
  bool _selecting = false;
  VoiceState? _voice;

  final Map<int, _Touch> _touches = {};
  List<_Placed> _keys = const [];

  String _t(String en, String tr) => _prefs.lang == 'tr' ? tr : en;

  @override
  void initState() {
    super.initState();
    _channel.setMethodCallHandler(_onNative);
    _channel
        .invokeMethod('prefs')
        .then((p) => _applyPrefs(Prefs.fromDynamic(p)));
  }

  Future<Object?> _onNative(MethodCall call) async {
    switch (call.method) {
      case 'start':
        final m = call.arguments as Map;
        _applyPrefs(Prefs.fromDynamic(m['prefs']));
        setState(() {
          _kind = m['kind'] as String;
          _enter = m['enter'] as String;
          _password = m['password'] as bool;
          _canSwitch = m['canSwitch'] as bool;
          _multiLine = m['multiLine'] as bool;
          _screenH = (m['screen'] as num? ?? 0).toDouble();
          _suggestions = const [];
          _page = _Page.letters;
          _query = null;
          _editSelect = false;
          _lastWasSpace = false;
          _shift = _Shift.off;
          // Otherwise the panel would go while the microphone stays open.
          if (m['keepVoice'] != true) _voice = null;
          _applyCaps(m['caps'] as int);
        });
      case 'finish':
        _cancelAll();
        if (mounted) {
          setState(() {
            _voice = null;
            _query = null;
          });
        }
      case 'selected':
        final on = call.arguments == true;
        if (on != _hasSelection) setState(() => _hasSelection = on);
      case 'caps':
        if (_touches.isEmpty && !_trackpad) {
          setState(() => _applyCaps(call.arguments as int));
        }
      case 'prefs':
        _applyPrefs(Prefs.fromDynamic(call.arguments));
      case 'screen':
        setState(() => _screenH = (call.arguments as num).toDouble());
      case 'autofill':
        final on = call.arguments == true;
        if (on != _autofill) setState(() => _autofill = on);
      case 'clip':
        final text = call.arguments as String?;
        if (text != _clipOffer) setState(() => _clipOffer = text);
      case 'suggestions':
        final m = call.arguments as Map;
        final list = List<String>.from(m['words'] as List);
        final fix = m['fix'] == true;
        if (list.join('\u0000') != _suggestions.join('\u0000') || fix != _fix) {
          setState(() {
            _suggestions = list;
            _fix = fix;
          });
        }
      case 'voiceLevel':
        // Straight to the waveform's notifier: no rebuild of the keyboard 25 times a second.
        _voice?.addLevel((call.arguments as num).toDouble());
      case 'voiceText':
        final m = call.arguments as Map;
        if (_voice != null) {
          setState(() {
            _voice!.finalText = m['final'] as String;
            _voice!.partial = m['partial'] as String;
          });
        }
      case 'voiceDone':
        final m = call.arguments as Map;
        if (_voice?.phase != VoicePhase.error) {
          setState(() {
            _voice = null;
            _applyCaps(m['caps'] as int);
          });
        }
      case 'voiceError':
        _showVoiceError(call.arguments as String);
    }
    return null;
  }

  void _applyPrefs(Prefs p) {
    setState(() {
      _prefs = p;
      _layout = p.layout;
    });
  }

  void _applyCaps(int caps) {
    if (_shift == _Shift.locked || _searching) return;
    final auto =
        _prefs.autoCaps &&
        _kind == 'text' &&
        !_password &&
        _page == _Page.letters;
    _shift = auto && caps != 0 ? _Shift.once : _Shift.off;
  }

  void _cancelAll() {
    for (final t in _touches.values) {
      t.cancelTimers();
    }
    _touches.clear();
    _trail.clear();
    _trailPointer = null;
    _trackpad = false;
    _selecting = false;
    if (mounted) setState(() {});
  }

  KeyboardLayout get _kl => layoutFor(_layout);

  // ---------------------------------------------------------------- layout

  List<List<KeyDef>> _rows() {
    if (_kind == 'number') return numberPad;
    if (_kind == 'phone') return phonePad;
    final rows = <List<KeyDef>>[];
    switch (_page) {
      case _Page.letters || _Page.emoji || _Page.clips || _Page.edit:
        if (_numberRow) {
          // Digits stretch to the width of the widest letter row: no gaps at the sides.
          final w =
              _kl.letterRows.map(_units).reduce(math.max) / numberRow.length;
          rows.add([
            for (final k in numberRow)
              KeyDef(k.text, alts: k.alts, kind: k.kind, width: w),
          ]);
        }
        rows.addAll(_kl.letterRows);
      case _Page.symbols:
        rows.addAll(symbolRows1);
      case _Page.symbols2:
        rows.addAll(symbolRows2);
    }
    rows.add(_bottomRow(rows));
    return rows;
  }

  double _units(List<KeyDef> row) => row.fold(0.0, (a, k) => a + k.width);

  /// Address bars and browsers' search boxes get the same keys as any other text.
  bool get _plainKeys => _kind == 'text' || _kind == 'url';

  List<KeyDef> _bottomRow(List<List<KeyDef>> above) {
    final total = above.map(_units).reduce(math.max);
    final comma = switch (_kind) {
      'email' => const KeyDef('@'),
      // Hold the comma key for voice typing.
      _ =>
        _password || _searching ? const KeyDef(',') : const KeyDef(',', kind: KeyKind.comma),
    };
    // No globe key: hold ?123 to switch layouts or keyboards.
    final side = [
      _page == _Page.letters
          ? const KeyDef.special(KeyKind.symbols, text: '?123')
          : const KeyDef.special(KeyKind.letters, text: 'ABC'),
      comma,
      // A visible microphone key in ordinary text fields (holding the comma still works too);
      // on the symbol pages the same place opens the emoji.
      // While searching the clipboard, neither: both write into the app.
      if (_searching)
        ...<KeyDef>[]
      else if (_page == _Page.letters && _plainKeys && !_password)
        const KeyDef.special(KeyKind.voice, width: 1)
      else if (_page != _Page.letters && !_password)
        const KeyDef.special(KeyKind.emoji, width: 1),
    ];
    final right = [
      KeyDef(
        '.',
        alts: _kind == 'email' || _kind == 'url'
            ? const ['.com', '.net', '.org', '.com.tr', '-', '_']
            : periodAlts,
      ),
      const KeyDef.special(KeyKind.enter),
    ];
    final used = _units(side) + _units(right);
    return [
      ...side,
      KeyDef.special(KeyKind.space, width: math.max(2, total - used)),
      ...right,
    ];
  }

  List<_Placed> _place(
    List<List<KeyDef>> rows,
    Size size,
    double keyH,
    double topPad,
  ) {
    final maxUnits = rows.map(_units).reduce(math.max);
    final gap = _split ? size.width * (_screenH > 0 ? 0.24 : 0.14) : 0.0;
    final width = size.width - gap;
    final unit = width / maxUnits;
    final out = <_Placed>[];
    for (var r = 0; r < rows.length; r++) {
      final row = rows[r];
      var x = (width - _units(row) * unit) / 2;
      final y = topPad + r * keyH;
      for (final k in row) {
        final w = k.width * unit;
        if (gap > 0 && k.kind == KeyKind.space) {
          // One space for each thumb.
          out.add(_Placed(k, Rect.fromLTRB(x, y, width / 2, y + keyH), r));
          out.add(_Placed(k, Rect.fromLTRB(width / 2 + gap, y, x + w + gap, y + keyH), r));
        } else {
          final right = x + w / 2 > width / 2 - 0.5;
          out.add(_Placed(k, Rect.fromLTWH(right ? x + gap : x, y, w, keyH), r));
        }
        x += w;
      }
    }
    return out;
  }

  _Placed? _hit(Offset p) {
    if (_keys.isEmpty) return null;
    final rowCount = _keys.last.row + 1;
    final top = _keys.first.rect.top;
    final h = _keys.first.rect.height;
    final r = ((p.dy - top) / h).floor().clamp(0, rowCount - 1);
    _Placed? best;
    var bestDist = double.infinity;
    for (final k in _keys) {
      if (k.row != r) continue;
      if (p.dx >= k.rect.left && p.dx < k.rect.right) return k;
      final d = math.min(
        (p.dx - k.rect.left).abs(),
        (p.dx - k.rect.right).abs(),
      );
      if (d < bestDist) {
        bestDist = d;
        best = k;
      }
    }
    return best;
  }

  double get _unitWidth => _keys
      .where((k) => k.def.width == 1)
      .map((k) => k.rect.width)
      .fold(double.infinity, math.min)
      .clamp(20.0, 80.0);

  // ---------------------------------------------------------------- typing

  bool get _upper => _shift != _Shift.off && _page == _Page.letters;

  String _label(KeyDef k) => _upper ? _kl.upper(k.text) : k.text;

  String _altLabel(String s) => _upper ? _kl.upper(s) : s;

  Future<void> _commit(String text) async {
    if (_searching) {
      setState(() {
        _query = _query! + text;
        if (_shift == _Shift.once) _shift = _Shift.off;
      });
      return;
    }
    final wasShiftOnce = _shift == _Shift.once;
    final caps = await _channel.invokeMethod<int>('commit', text) ?? 0;
    _lastWasSpace = false;
    if (!mounted) return;
    setState(() {
      if (wasShiftOnce && _shift == _Shift.once) _shift = _Shift.off;
      _applyCaps(caps);
    });
  }

  Future<void> _space() async {
    if (_searching) return _commit(' ');
    if (_prefs.doubleSpace && _lastWasSpace && _kind == 'text' && !_password) {
      final done = await _channel.invokeMethod<bool>('doubleSpace') ?? false;
      if (done) {
        _lastWasSpace = false;
        final caps = await _channel.invokeMethod<int>('caps') ?? 0;
        if (mounted) setState(() => _applyCaps(caps));
        return;
      }
    }
    await _commit(' ');
    _lastWasSpace = true;
    if (_page != _Page.letters && mounted) {
      setState(() => _page = _Page.letters);
    }
  }

  bool get _glideOn =>
      _prefs.glide && _plainKeys && !_password && !_searching && _page == _Page.letters;

  bool _isLetter(KeyDef k) => k.kind == KeyKind.char && _letter.hasMatch(k.text);
  static final _letter = RegExp(r'^\p{L}$', unicode: true);

  /// The finger left the keys: the line goes to the native side, which finds the word.
  Future<void> _endGlide() async {
    final w = _unitWidth;
    final h = _keys.first.rect.height;
    List<double> at(Offset o) => [o.dx / w, o.dy / h];
    final path = [for (final p in _trail.points) ...at(p)];
    final caps = switch (_shift) { _Shift.locked => 2, _Shift.once => 1, _ => 0 };
    _trail.clear();
    _trailPointer = null;
    _lastWasSpace = false;
    final next = await _channel.invokeMethod<int>('glide', {
      'path': path,
      'keys': {
        for (final k in _keys)
          if (_isLetter(k.def)) k.def.text: at(k.rect.center),
      },
      'caps': caps,
    });
    if (!mounted) return;
    setState(() {
      if (_shift == _Shift.once) _shift = _Shift.off;
      _applyCaps(next ?? 0);
    });
  }

  void _case() {
    _feedback('key');
    _channel.invokeMethod('case');
  }

  Future<void> _delete() async {
    if (_searching) {
      setState(() => _query = _query!.characters.skipLast(1).string);
      return;
    }
    _lastWasSpace = false;
    _afterDelete(await _channel.invokeMethod('delete'));
  }

  /// The native side answers a delete with the caps mode and the text that went.
  void _afterDelete(Object? r) {
    if (!mounted) return;
    final m = r is Map ? r : const {};
    final gone = m['gone'];
    if (_prefs.deleteDust && gone is String && gone.isNotEmpty) {
      _dust.burst(gone);
    }
    setState(() => _applyCaps(m['caps'] is int ? m['caps'] as int : 0));
  }

  void _feedback(String kind) => _channel.invokeMethod('feedback', kind);

  String _feedbackKind(KeyDef k) => switch (k.kind) {
    KeyKind.delete => 'delete',
    KeyKind.space => 'space',
    KeyKind.enter => 'enter',
    _ => 'key',
  };

  void _cycleLayout() {
    final list = _prefs.enabledLayouts;
    if (list.length < 2) {
      _channel.invokeMethod('nextIme');
      return;
    }
    final next = list[(list.indexOf(_layout) + 1) % list.length];
    setState(() => _layout = next);
    _channel.invokeMethod('setPref', {
      'key': Prefs.keyLayout,
      'value': next.name,
    });
  }

  /// Runs the key's tap action (on finger up, except delete which acts on down).
  void _activate(KeyDef k) {
    switch (k.kind) {
      case KeyKind.char:
      case KeyKind.digit:
      case KeyKind.comma:
        _commit(_label(k));
      case KeyKind.space:
        _space();
      case KeyKind.enter when _searching:
        // With one text left, Enter pastes it.
        final found = ClipItem.search(_clips, _query!);
        if (found.length == 1) _paste(found.first);
      case KeyKind.enter:
        _lastWasSpace = false;
        _channel.invokeMethod<int>('enter').then((caps) {
          if (mounted) setState(() => _applyCaps(caps ?? 0));
        });
      case KeyKind.shift:
        final now = DateTime.now();
        setState(() {
          if (_shift == _Shift.locked) {
            _shift = _Shift.off;
          } else if (_shift == _Shift.once &&
              now.difference(_lastShiftTap).inMilliseconds < 350) {
            _shift = _Shift.locked;
          } else {
            _shift = _shift == _Shift.off ? _Shift.once : _Shift.off;
          }
        });
        _lastShiftTap = now;
      case KeyKind.symbols:
        setState(() => _page = _Page.symbols);
      case KeyKind.symbols2:
        setState(() => _page = _Page.symbols2);
      case KeyKind.letters:
        setState(() => _page = _Page.letters);
      case KeyKind.layout:
        _cycleLayout();
      case KeyKind.voice:
        break;
      case KeyKind.emoji:
        setState(() => _page = _Page.emoji);
      case KeyKind.delete:
        break;
    }
  }

  // ---------------------------------------------------------------- voice

  void _startVoice() {
    // Whether voice typing is set up is checked anew by every start, see _showVoiceError.
    setState(
      () =>
          _voice = VoiceState(VoicePhase.listening)
            ..held = _holdPointer != null,
    );
    _channel.invokeMethod('voiceStart', _prefs.voiceLang);
  }

  void _showVoiceError(String code) {
    final msg = switch (code) {
      'permission' => _t(
        'Quiet Keys needs the microphone. Open Quiet Keys to allow it.',
        'Quiet Keys\'in mikrofon izni yok. İzin vermek için Quiet Keys\'i aç.',
      ),
      'android' => _t(
        'Voice typing needs Android 12 or newer.',
        'Sesle yazma için Android 12 veya üstü gerekir.',
      ),
      'unavailable' => _t(
        'This phone has no on-device speech recognition.',
        'Bu telefonda cihaz üstü ses tanıma yok.',
      ),
      'language' || 'languagePack' => _t(
        'The offline speech pack for this language is missing. Open Quiet Keys to download it.',
        'Bu dilin çevrimdışı ses paketi yüklü değil. İndirmek için Quiet Keys\'i aç.',
      ),
      'busy' => _t(
        'The speech recognizer is busy. Try again.',
        'Ses tanıyıcı meşgul. Tekrar dene.',
      ),
      'audio' => _t(
        'The microphone could not be used.',
        'Mikrofon kullanılamadı.',
      ),
      _ => _t('Voice typing stopped ($code).', 'Sesle yazma durdu ($code).'),
    };
    final setup =
        code == 'permission' || code == 'language' || code == 'languagePack';
    setState(
      () => _voice = VoiceState(
        setup ? VoicePhase.setup : VoicePhase.error,
        message: msg,
      ),
    );
  }

  void _voiceCancel() {
    _channel.invokeMethod('voiceCancel');
    setState(() => _voice = null);
  }

  void _beginHold(int pointer, double? y, DateTime at) {
    _holdPointer = pointer;
    _holdY = y;
    _holdAt = at;
  }

  void _holdMove(PointerMoveEvent e) {
    if (e.pointer != _holdPointer) return;
    final v = _voice;
    if (v == null || v.phase != VoicePhase.listening) return;
    _holdY ??= e.position.dy;
    final up = _holdY! - e.position.dy;
    // Arm at 70 dp up, disarm below 50 dp, so the edge does not flicker.
    final armed = v.cancelArmed ? up > 50 : up > 70;
    if (armed != v.cancelArmed || !v.held) {
      if (armed && !v.cancelArmed) _feedback('key');
      setState(() {
        v.held = true;
        v.cancelArmed = armed;
      });
    }
  }

  void _holdEnd(PointerEvent e, {bool cancel = false}) {
    if (e.pointer != _holdPointer) return;
    _holdPointer = null;
    final v = _voice;
    if (v == null || v.phase != VoicePhase.listening) return;
    if (v.cancelArmed) {
      _voiceCancel();
    } else if (cancel ||
        DateTime.now().difference(_holdAt).inMilliseconds < 400) {
      // A quick tap: keep listening hands-free, with ✓ and ✕ on screen.
      setState(() => v.held = false);
    } else {
      _voiceDone();
    }
  }

  void _voiceDone() {
    setState(() => _voice?.phase = VoicePhase.finishing);
    _channel.invokeMethod('voiceStop');
  }

  // ---------------------------------------------------------------- trackpad

  void _enterTrackpad(_Touch t) {
    t.longFired = true;
    _feedback('key');
    setState(() {
      _trackpad = true;
      _selecting = false;
    });
  }

  void _trackpadMove(_Touch t, Offset delta) {
    final hStep = 7.0;
    final vStep = (_keys.isEmpty ? 50.0 : _keys.first.rect.height) * 0.7;
    t.accumX += delta.dx;
    t.accumY += delta.dy;
    while (t.accumX.abs() >= hStep) {
      final dir = t.accumX.sign.toInt();
      _channel.invokeMethod('cursorH', {'dir': dir, 'select': _selecting});
      t.accumX -= dir * hStep;
    }
    if (!_multiLine) {
      t.accumY = 0;
      return;
    }
    while (t.accumY.abs() >= vStep) {
      final dir = t.accumY.sign.toInt();
      _channel.invokeMethod('cursorV', {'dir': dir, 'select': _selecting});
      t.accumY -= dir * vStep;
    }
  }

  // ---------------------------------------------------------------- touch

  void _down(PointerDownEvent e) {
    if (_trackpad) {
      // A second finger while moving the cursor starts or ends a selection.
      final t = _Touch(_keys.first, e.localPosition)..trackpadTap = true;
      _touches[e.pointer] = t;
      _feedback('key');
      setState(() => _selecting = !_selecting);
      return;
    }
    final key = _hit(e.localPosition);
    if (key == null) return;
    if (key.def.kind == KeyKind.voice) {
      _feedback('key');
      _beginHold(e.pointer, e.position.dy, DateTime.now());
      _startVoice();
      return;
    }
    // Fast typing: a new finger finishes the keys still held by other fingers.
    for (final id in _touches.keys.toList()) {
      final t = _touches[id]!;
      if (t.gliding) {
        _touches.remove(id);
        _endGlide();
        continue;
      }
      // A space still held when the next key comes is a typed space, not a trackpad hold.
      final quickSpace = t.key.def.kind == KeyKind.space && !t.movedCursor;
      if (t.popup == null && (t.key.def.isChar || quickSpace) && !t.longFired) {
        t.cancelTimers();
        _touches.remove(id);
        _activate(t.key.def);
      }
    }
    final t = _Touch(key, e.localPosition);
    _touches[e.pointer] = t;
    _feedback(_feedbackKind(key.def));
    if (_glideOn && _isLetter(key.def)) {
      _trailPointer = e.pointer;
      _trail.begin(e.localPosition);
    } else {
      _trailPointer = null;
    }
    _startTimers(t);
    if (key.def.kind == KeyKind.delete) _delete();
    setState(() {});
  }

  void _startTimers(_Touch t) {
    t.cancelTimers();
    final k = t.key.def;
    if (k.kind == KeyKind.delete) {
      t.longTimer = Timer(const Duration(milliseconds: 400), () {
        if (t.swipeWords >= 0) return;
        t.longFired = true;
        t.repeatTimer = Timer.periodic(
          const Duration(milliseconds: 55),
          (_) => _delete(),
        );
      });
    } else if (k.kind == KeyKind.comma) {
      t.longTimer = Timer(const Duration(milliseconds: 380), () {
        t.longFired = true;
        _feedback('key');
        final id = _touches.entries
            .where((en) => identical(en.value, t))
            .map((en) => en.key)
            .firstOrNull;
        setState(() => _touches.removeWhere((_, v) => identical(v, t)));
        // Already held for a moment: lifting the finger always inserts.
        if (id != null) {
          _beginHold(
            id,
            null,
            DateTime.now().subtract(const Duration(seconds: 1)),
          );
        }
        _startVoice();
      });
    } else if (k.isChar && k.alts.isNotEmpty) {
      t.longTimer = Timer(
        const Duration(milliseconds: 320),
        () => _openPopup(t),
      );
    } else if (k.kind == KeyKind.shift) {
      t.longTimer = Timer(const Duration(milliseconds: 450), () {
        t.longFired = true;
        setState(() => _shift = _Shift.locked);
      });
    } else if (k.kind == KeyKind.space) {
      t.longTimer = Timer(const Duration(milliseconds: 220), () {
        if (!t.movedCursor && !_searching) _enterTrackpad(t);
      });
    } else if (k.kind == KeyKind.symbols &&
        (_prefs.enabledLayouts.length > 1 || _canSwitch)) {
      t.longTimer = Timer(
        const Duration(milliseconds: 380),
        () => _openLayoutPopup(t),
      );
    }
  }

  void _openPopup(_Touch t) {
    final alts = t.key.def.alts.map(_altLabel).toList();
    final size = context.size ?? Size.zero;
    final cellW = math.min(
      math.max(_unitWidth, 34.0),
      size.width / alts.length,
    );
    final w = cellW * alts.length;
    final left = (t.key.rect.center.dx - cellW / 2)
        .clamp(0.0, math.max(0.0, size.width - w))
        .toDouble();
    final top = math.max(0.0, t.key.rect.top - t.key.rect.height * 1.05);
    setState(() {
      t.longFired = true;
      t.popup = alts;
      t.popupRect = Rect.fromLTWH(left, top, w, t.key.rect.height);
      t.popupIndex = 0;
    });
    _feedback('key');
  }

  /// Hold ?123: the enabled layouts, and ⌨ for another keyboard; slide to one and let go.
  void _openLayoutPopup(_Touch t) {
    final layouts = _prefs.enabledLayouts;
    final items = [
      for (final l in layouts) layoutFor(l).name,
      if (_canSwitch) '⌨',
    ];
    final size = context.size ?? Size.zero;
    final cellW = math.min(size.width / items.length, 104.0);
    final w = cellW * items.length;
    final left = t.key.rect.left
        .clamp(0.0, math.max(0.0, size.width - w))
        .toDouble();
    final top = math.max(0.0, t.key.rect.top - t.key.rect.height * 1.05);
    setState(() {
      t.longFired = true;
      t.layoutPopup = true;
      t.popup = items;
      t.popupRect = Rect.fromLTWH(left, top, w, t.key.rect.height);
      t.popupIndex = math.max(0, layouts.indexOf(_layout));
    });
    _feedback('key');
  }

  void _setLayout(KbLayout l) {
    setState(() => _layout = l);
    _channel.invokeMethod('setPref', {'key': Prefs.keyLayout, 'value': l.name});
  }

  void _typeEmoji(String e) {
    _feedback('key');
    _channel.invokeMethod('commit', e);
    final recent = [
      e,
      ..._prefs.emojiRecent.where((x) => x != e),
    ].take(32).join(' ');
    _channel.invokeMethod('setPref', {
      'key': Prefs.keyEmojiRecent,
      'value': recent,
    });
  }

  Future<void> _openClips() async {
    _feedback('key');
    final raw = await _channel.invokeMethod('clips');
    if (!mounted) return;
    setState(() {
      _clips = ClipItem.fromList(raw);
      _page = _Page.clips;
    });
  }

  void _openEdit() {
    _feedback('key');
    setState(() {
      _page = _Page.edit;
      _editSelect = false;
    });
  }

  void _edit(String op) {
    _feedback('key');
    _channel.invokeMethod('edit', {'op': op, 'select': _editSelect});
    // Copying, cutting and pasting end the selection.
    if (op == 'copy' || op == 'cut' || op == 'paste') setState(() => _editSelect = false);
  }

  void _paste(ClipItem c) {
    _feedback('key');
    _channel.invokeMethod('commit', c.text);
    setState(() {
      _query = null;
      _page = _Page.letters;
    });
  }

  void _openSearch() {
    _feedback('key');
    setState(() {
      _query = '';
      _page = _Page.letters;
      _shift = _Shift.off;
    });
  }

  void _closeSearch() {
    _feedback('key');
    _cancelAll();
    setState(() {
      _query = null;
      _page = _Page.clips;
    });
  }

  Future<void> _clipCall(String method, Object? arg) async {
    _feedback('key');
    final raw = await _channel.invokeMethod(method, arg);
    if (mounted) setState(() => _clips = ClipItem.fromList(raw));
  }

  void _pick(String word) {
    _feedback('key');
    _channel.invokeMethod<int>('pick', word).then((caps) {
      _lastWasSpace = true;
      if (mounted) setState(() => _applyCaps(caps ?? 0));
    });
  }

  void _move(PointerMoveEvent e) {
    final t = _touches[e.pointer];
    if (t == null || t.trackpadTap) return;
    if (_trackpad) {
      _trackpadMove(t, e.delta);
      return;
    }
    if (t.popup != null) {
      final r = t.popupRect!;
      final i = ((e.localPosition.dx - r.left) / (r.width / t.popup!.length))
          .floor()
          .clamp(0, t.popup!.length - 1);
      if (i != t.popupIndex) setState(() => t.popupIndex = i);
      return;
    }
    if (e.pointer == _trailPointer && !t.longFired) {
      _trail.add(e.localPosition);
      if (t.gliding) return;
      // Nudging to the key next door still corrects a tap; going further is a glide.
      if ((e.localPosition - t.start).distance > _unitWidth * 1.25) {
        t.cancelTimers();
        _trail.active = true;
        setState(() => t.gliding = true);
        return;
      }
    }
    final k = t.key.def.kind;
    if (_searching && (k == KeyKind.space || k == KeyKind.delete)) return;
    if (k == KeyKind.space) {
      // Sliding on space before the hold time is up goes straight to the trackpad, so
      // the letters always fade out and the cursor follows from the first move.
      final dx = e.localPosition.dx - t.start.dx;
      if (dx.abs() < 12) return;
      t.cancelTimers();
      t.movedCursor = true;
      _enterTrackpad(t);
      _trackpadMove(t, Offset(dx, 0));
      return;
    }
    if (k == KeyKind.delete) {
      // Slide left from ⌫ to select whole words; they are deleted on release.
      final dx = t.start.dx - e.localPosition.dx;
      final step = _unitWidth * 1.2;
      if (t.swipeWords < 0 && dx < step * 0.6) return;
      if (t.swipeWords < 0) {
        t.cancelTimers();
        t.longFired = true;
      }
      final words = math.max(0, (dx / step).ceil());
      if (words != t.swipeWords) {
        t.swipeWords = words;
        _channel.invokeMethod('swipeDelete', words);
        if (words > 0) _feedback('key');
      }
      return;
    }
    if (t.longFired) return;
    final hit = _hit(e.localPosition);
    if (hit != null &&
        hit.def.isChar &&
        t.key.def.isChar &&
        hit.rect != t.key.rect) {
      setState(() => t.key = hit);
      _startTimers(t);
    }
  }

  void _up(PointerEvent e, {bool cancel = false}) {
    final t = _touches.remove(e.pointer);
    if (t == null) return;
    t.cancelTimers();
    if (t.gliding) {
      if (cancel) {
        _trail.clear();
        _trailPointer = null;
      } else {
        _endGlide();
      }
      setState(() {});
      return;
    }
    if (t.trackpadTap) {
      setState(() {});
      return;
    }
    if (_trackpad) {
      setState(() {
        _trackpad = false;
        _selecting = false;
        for (final o in _touches.values) {
          o.cancelTimers();
        }
        _touches.clear();
      });
      _channel.invokeMethod<int>('caps').then((c) {
        if (mounted) setState(() => _applyCaps(c ?? 0));
      });
      return;
    }
    if (t.swipeWords >= 0) {
      _channel
          .invokeMethod('swipeDeleteEnd', !cancel && t.swipeWords > 0)
          .then(_afterDelete);
    } else if (!cancel) {
      if (t.popup != null && t.layoutPopup) {
        final layouts = _prefs.enabledLayouts;
        if (t.popupIndex < layouts.length) {
          _setLayout(layouts[t.popupIndex]);
        } else {
          _channel.invokeMethod('imePicker');
        }
      } else if (t.popup != null) {
        _commit(t.popup![t.popupIndex]);
      } else if (!t.longFired && !t.movedCursor) {
        _activate(t.key.def);
      }
    }
    setState(() {});
  }

  // ---------------------------------------------------------------- view

  @override
  Widget build(BuildContext context) {
    final dark = switch (_prefs.theme) {
      'light' => false,
      'dark' => true,
      _ => MediaQuery.platformBrightnessOf(context) == Brightness.dark,
    };
    final th = keyboardTheme(_prefs.palette).colors(dark);
    final rows = _rows();
    // Symbol pages have fewer rows than the letters (with the number row on): they take the
    // same total height with slightly taller keys, so the keyboard never changes size.
    final letterRowCount =
        _kl.letterRows.length + (_numberRow ? 1 : 0) + 1; // + bottom row
    var keyH = _plainKeys && rows.length < letterRowCount
        ? _prefs.keyHeightDp * letterRowCount / rows.length
        : _prefs.keyHeightDp;
    // The keyboard window reaches under the navigation bar; keep the keys above it.
    final navInset = MediaQuery.viewPaddingOf(context).bottom;
    const topPad = 6.0;
    final bottomPad = 6.0 + navInset;
    // The strip also holds the emoji and clipboard buttons, so it stays in every typing field;
    // without suggestions its word slots are simply empty.
    final wordStrip =
        !_password && (_kind == 'text' || _kind == 'email' || _kind == 'url');
    // Autofill chips (a code from an SMS, a saved password) also come in number and password
    // fields, which otherwise have no strip.
    final strip = wordStrip || _autofill ? (_compact ? 36.0 : _stripH) : 0.0;
    _autofillColors(th);
    WidgetsBinding.instance.addPostFrameCallback((_) => _reportAutofillArea());
    // The search adds a row with the texts found.
    final found = _searching ? (_compact ? 42.0 : 66.0) : 0.0;
    if (_compact) {
      final room = _screenH * 0.6 - strip - found - topPad - bottomPad;
      keyH = math.min(keyH, math.max(30.0, room / rows.length));
    }
    final keysHeight = rows.length * keyH + topPad + bottomPad;
    final height = keysHeight + strip + found;
    if (height != _sentHeight) {
      _sentHeight = height;
      _channel.invokeMethod('setHeight', height.round());
    }
    return Directionality(
      textDirection: TextDirection.ltr,
      // Follows the hold-to-talk finger even after the keys have turned into the voice panel.
      child: Listener(
        behavior: HitTestBehavior.translucent,
        onPointerMove: _holdMove,
        onPointerUp: _holdEnd,
        onPointerCancel: (e) => _holdEnd(e, cancel: true),
        child: ColoredBox(
          color: th.background,
          child: SizedBox(
            height: height,
            // Keys and voice panel cross-fade with a slight zoom: the incoming one settles from
            // 96 % while the outgoing one fades, so the keyboard never jumps or slides.
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 280),
              reverseDuration: const Duration(milliseconds: 200),
              switchInCurve: Curves.easeOutCubic,
              switchOutCurve: Curves.easeInCubic,
              transitionBuilder: (child, a) => FadeTransition(
                opacity: a,
                child: ScaleTransition(
                  scale: Tween(begin: 0.96, end: 1.0).animate(a),
                  child: child,
                ),
              ),
              child: _voice != null
                  ? Padding(
                      key: const ValueKey('voice'),
                      padding: EdgeInsets.only(bottom: navInset),
                      child: VoicePanel(
                        state: _voice!,
                        colors: th,
                        t: _t,
                        onCancel: _voiceCancel,
                        onDone: _voiceDone,
                        onRetry: _startVoice,
                        onOpenSettings: () {
                          _channel.invokeMethod('voiceCancel');
                          setState(() => _voice = null);
                          _channel.invokeMethod('openSettings');
                        },
                      ),
                    )
                  : KeyedSubtree(
                      key: const ValueKey('keys'),
                      child: Stack(
                        children: [
                          Positioned.fill(
                            child: Column(
                              children: [
                                if (_searching)
                                  SizedBox(
                                    height: strip + found,
                                    child: ClipSearch(
                                      colors: th,
                                      query: _query!,
                                      clips: _clips,
                                      t: _t,
                                      barHeight: strip,
                                      onPaste: _paste,
                                      onClose: _closeSearch,
                                    ),
                                  )
                                else if (strip > 0)
                                  SizedBox(
                                    height: strip,
                                    child: _strip(th, tools: wordStrip),
                                  ),
                                Expanded(
                                  child: switch (_page) {
                                    _Page.emoji => EmojiPanel(
                                      colors: th,
                                      recent: _prefs.emojiRecent,
                                      t: _t,
                                      bottomInset: navInset,
                                      onEmoji: _typeEmoji,
                                      onDelete: () {
                                        _feedback('delete');
                                        _delete();
                                      },
                                      onBack: () =>
                                          setState(() => _page = _Page.letters),
                                    ),
                                    _Page.clips => ClipPanel(
                                      colors: th,
                                      clips: _clips,
                                      enabled: _prefs.clipHistory,
                                      t: _t,
                                      bottomInset: navInset,
                                      onPaste: _paste,
                                      onPin: (c) => _clipCall('pinClip', c.id),
                                      onRemove: (c) =>
                                          _clipCall('deleteClip', c.id),
                                      onClear: () =>
                                          _clipCall('clearClips', null),
                                      onBack: () =>
                                          setState(() => _page = _Page.letters),
                                      onEdit: _openEdit,
                                      onSearch: _openSearch,
                                    ),
                                    _Page.edit => EditPanel(
                                      colors: th,
                                      selecting: _editSelect,
                                      hasSelection: _hasSelection,
                                      t: _t,
                                      bottomInset: navInset,
                                      onMove: (dx, dy) {
                                        _feedback('key');
                                        _channel.invokeMethod(
                                          dx != 0 ? 'cursorH' : 'cursorV',
                                          {'dir': dx + dy, 'select': _editSelect},
                                        );
                                      },
                                      onEdit: _edit,
                                      onSelecting: () {
                                        _feedback('key');
                                        setState(() => _editSelect = !_editSelect);
                                      },
                                      onDelete: () {
                                        _feedback('delete');
                                        _delete();
                                      },
                                      onBack: () =>
                                          setState(() => _page = _Page.letters),
                                      onClips: _openClips,
                                      onCase: _case,
                                    ),
                                    _ => _keyboard(
                                      th,
                                      rows,
                                      keyH,
                                      topPad,
                                      keysHeight,
                                    ),
                                  },
                                ),
                              ],
                            ),
                          ),
                          Positioned.fill(
                            child: DustLayer(
                              controller: _dust,
                              color: th.text,
                              lineY: strip > 0 ? strip / 2 : 22,
                            ),
                          ),
                        ],
                      ),
                    ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _keyboard(
    KeyboardColors th,
    List<List<KeyDef>> rows,
    double keyH,
    double topPad,
    double height,
  ) {
    return LayoutBuilder(
      builder: (context, c) {
        final size = Size(c.maxWidth, height);
        _keys = _place(rows, size, keyH, topPad);
        final pressed = {
          for (final t in _touches.values)
            if (!t.trackpadTap && !t.gliding) t.key.rect,
        };
        final hintDigits = _page == _Page.letters && !_numberRow;
        final children = <Widget>[
          for (final k in _keys)
            Positioned.fromRect(
              rect: k.rect,
              child: KeyView(
                    compact: _compact,
                label: _keyLabel(k.def),
                icon: _keyIcon(k.def),
                hint:
                    hintDigits &&
                        k.row == 0 &&
                        k.def.alts.isNotEmpty &&
                        k.def.kind == KeyKind.char
                    ? k.def.alts.first
                    : null,
                pressed: pressed.contains(k.rect) && !_trackpad,
                style: _styleOf(k.def),
                colors: th,
                small: !k.def.isChar && k.def.kind != KeyKind.space,
                blank: _trackpad,
              ),
            ),
        ];
        if (_trackpad && _selecting) {
          children.add(
            Positioned(
              top: topPad + 6,
              left: 0,
              right: 0,
              child: Center(
                child: PopIn(
                  alignment: Alignment.center,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: th.accent,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      _t('Selecting', 'Seçiliyor'),
                      style: TextStyle(color: th.onAccent, fontSize: 13),
                    ),
                  ),
                ),
              ),
            ),
          );
        }
        if (!_trackpad) {
          for (final t in _touches.values) {
            if (t.popup != null) {
              children.add(
                Positioned.fromRect(
                  rect: t.popupRect!,
                  child: AltPopup(t.popup!, t.popupIndex, th),
                ),
              );
            } else if (t.key.def.isChar && !_password && !t.longFired && !t.gliding) {
              final r = t.key.rect;
              final pr = Rect.fromLTWH(
                r.left - r.width * 0.1,
                math.max(0, r.top - r.height * 1.1),
                r.width * 1.2,
                r.height,
              );
              children.add(
                Positioned.fromRect(
                  rect: pr,
                  child: IgnorePointer(
                    child: KeyPreview(_label(t.key.def), th),
                  ),
                ),
              );
            }
          }
        }
        return Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: _down,
          onPointerMove: _move,
          onPointerUp: _up,
          onPointerCancel: (e) => _up(e, cancel: true),
          child: CustomPaint(
            foregroundPainter: GlidePainter(_trail, th.accent),
            child: Stack(clipBehavior: Clip.none, children: children),
          ),
        );
      },
    );
  }

  /// Three suggestions, the best in the middle. Tap to use one, hold to forget the word.
  /// Tells Android the theme's colours for the autofill chips (used for the next field).
  void _autofillColors(KeyboardColors th) {
    final style = Object.hash(th.special.toARGB32(), th.text.toARGB32());
    if (style == _sentAutofillStyle) return;
    _sentAutofillStyle = style;
    _channel.invokeMethod('autofillStyle', {
      'chip': th.special.toARGB32(),
      'text': th.text.toARGB32(),
    });
  }

  /// Tells Android where the chips go (logical pixels in the keyboard), or null to hide them.
  void _reportAutofillArea() {
    if (!mounted) return;
    List<double>? area;
    final box = _autofillKey.currentContext?.findRenderObject() as RenderBox?;
    if (_autofill &&
        _voice == null &&
        !_searching &&
        !_trackpad &&
        box != null &&
        box.attached &&
        box.hasSize) {
      final o = box.localToGlobal(Offset.zero);
      area = [o.dx, o.dy, box.size.width, box.size.height]
          .map((v) => v.roundToDouble())
          .toList();
    }
    final same = area == null
        ? _sentAutofillArea == null
        : _sentAutofillArea != null &&
              List.generate(4, (i) => area![i] == _sentAutofillArea![i])
                  .every((e) => e);
    if (same) return;
    _sentAutofillArea = area;
    _channel.invokeMethod('autofillArea', area);
  }

  Widget _strip(KeyboardColors th, {bool tools = true}) {
    // Autofill chips take the middle of the strip; Android draws them over this empty slot.
    if (_autofill) {
      final slot = Expanded(child: SizedBox.expand(key: _autofillKey));
      if (!tools) {
        return Padding(
          padding: const EdgeInsets.fromLTRB(4, 4, 4, 0),
          child: Row(children: [slot]),
        );
      }
    }
    final s = _suggestions;
    final order = [
      if (s.length > 1) s[1] else null,
      if (s.isNotEmpty) s[0] else null,
      if (s.length > 2) s[2] else null,
    ];
    Widget slot(String? w, bool best) => Expanded(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: w == null ? null : () => _pick(w),
        onLongPress: w == null
            ? null
            : () {
                _feedback('key');
                _channel.invokeMethod('forget', w);
              },
        child: Center(
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 120),
            child: Text(
              w ?? '',
              key: ValueKey(w),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: best && _fix ? th.accent : th.text,
                fontSize: 16,
                fontWeight: best ? FontWeight.w600 : FontWeight.w400,
              ),
            ),
          ),
        ),
      ),
    );
    // A tool whose page is open is shown pressed, like a selected tab.
    Widget tool(IconData icon, VoidCallback onTap, {bool on = false, VoidCallback? onHold}) => GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      onLongPress: onHold,
      child: SizedBox(
        width: 38,
        height: double.infinity,
        child: Center(
          child: Container(
            width: 34,
            height: 30,
            decoration: BoxDecoration(
              color: on ? th.special : null,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(icon, size: 21, color: on ? th.text : th.subtle),
          ),
        ),
      ),
    );
    final offer = _clipOffer;
    Widget clipOffer(String text) => Expanded(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          _feedback('key');
          _channel.invokeMethod('pasteClip').then((caps) {
            if (mounted && caps is int) setState(() => _applyCaps(caps));
          });
        },
        child: Center(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: th.special,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.content_paste, size: 16, color: th.subtle),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    text,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: th.text, fontSize: 15),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    Widget divider() => Container(
      width: 1,
      height: 18,
      color: th.subtle.withValues(alpha: s.length > 1 ? 0.3 : 0),
    );
    return AnimatedOpacity(
      duration: const Duration(milliseconds: 110),
      opacity: _trackpad ? 0 : 1,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(4, 4, 4, 0),
        child: Row(
          children: [
            tool(Icons.emoji_emotions_outlined, on: _page == _Page.emoji, () {
              _feedback('key');
              setState(
                () =>
                    _page = _page == _Page.emoji ? _Page.letters : _Page.emoji,
              );
            }),
            tool(Icons.undo, () {
              _feedback('key');
              _channel.invokeMethod('undo');
            }),
            if (_autofill)
              Expanded(child: SizedBox.expand(key: _autofillKey))
            else if (offer != null)
              clipOffer(offer)
            else ...[
              slot(order[0], false),
              divider(),
              slot(order[1], true),
              divider(),
              slot(order[2], false),
            ],
            // Selected text: small letters, First Letters, CAPITALS in turn.
            if (_hasSelection) tool(Icons.text_fields, _case),
            tool(Icons.redo, () {
              _feedback('key');
              _channel.invokeMethod('redo');
            }),
            tool(
              Icons.content_paste,
              on: _page == _Page.clips || _page == _Page.edit,
              // Held, it opens the editing panel straight away.
              onHold: _openEdit,
              () => _page == _Page.clips || _page == _Page.edit
                  ? setState(() => _page = _Page.letters)
                  : _openClips(),
            ),
          ],
        ),
      ),
    );
  }

  KeyStyle _styleOf(KeyDef k) => switch (k.kind) {
    KeyKind.char ||
    KeyKind.digit ||
    KeyKind.space ||
    KeyKind.comma => KeyStyle.normal,
    KeyKind.enter => KeyStyle.accent,
    KeyKind.shift => _shift == _Shift.off ? KeyStyle.special : KeyStyle.active,
    _ => KeyStyle.special,
  };

  String? _keyLabel(KeyDef k) => switch (k.kind) {
    KeyKind.char || KeyKind.digit || KeyKind.comma => _label(k),
    KeyKind.space => _page == _Page.letters && _plainKeys ? _kl.name : '',
    KeyKind.symbols || KeyKind.letters || KeyKind.symbols2 => k.text,
    _ => null,
  };

  IconData? _keyIcon(KeyDef k) => switch (k.kind) {
    KeyKind.shift =>
      _shift == _Shift.locked ? Icons.keyboard_capslock : Icons.arrow_upward,
    KeyKind.delete => Icons.backspace_outlined,
    KeyKind.voice => Icons.mic_none,
    KeyKind.emoji => Icons.emoji_emotions_outlined,
    KeyKind.layout =>
      _prefs.enabledLayouts.length > 1
          ? Icons.language
          : Icons.keyboard_alt_outlined,
    KeyKind.enter when _searching => Icons.content_paste_go,
    KeyKind.enter => switch (_enter) {
      'search' => Icons.search,
      'send' => Icons.send,
      'go' => Icons.arrow_forward,
      'next' => Icons.keyboard_tab,
      'previous' => Icons.keyboard_tab_rounded,
      'done' => Icons.check,
      _ => Icons.keyboard_return,
    },
    _ => null,
  };
}
