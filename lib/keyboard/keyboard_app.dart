import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../shared/layouts.dart';
import '../shared/prefs.dart';
import 'keyboard_theme.dart';

/// Runs inside the keyboard service (see HarfImeService.kt).
class KeyboardApp extends StatefulWidget {
  const KeyboardApp({super.key});

  @override
  State<KeyboardApp> createState() => _KeyboardAppState();
}

enum _Page { letters, symbols, symbols2 }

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
  double cursorAccum = 0;
  bool movedCursor = false;
  bool longFired = false;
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
  _Shift _shift = _Shift.off;
  DateTime _lastShiftTap = DateTime(0);
  String _kind = 'text';
  String _enter = 'newline';
  bool _password = false;
  bool _canSwitch = true;
  bool _lastWasSpace = false;
  double _sentHeight = -1;

  final Map<int, _Touch> _touches = {};
  List<_Placed> _keys = const [];

  @override
  void initState() {
    super.initState();
    _channel.setMethodCallHandler(_onNative);
    _channel.invokeMethod('prefs').then((p) => _applyPrefs(Prefs.fromDynamic(p)));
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
          _page = _Page.letters;
          _lastWasSpace = false;
          _shift = _Shift.off;
          _applyCaps(m['caps'] as int);
        });
      case 'finish':
        _cancelAll();
      case 'caps':
        if (_touches.isEmpty) setState(() => _applyCaps(call.arguments as int));
      case 'prefs':
        _applyPrefs(Prefs.fromDynamic(call.arguments));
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
    if (_shift == _Shift.locked) return;
    final auto = _prefs.autoCaps && _kind == 'text' && !_password && _page == _Page.letters;
    _shift = auto && caps != 0 ? _Shift.once : _Shift.off;
  }

  void _cancelAll() {
    for (final t in _touches.values) {
      t.cancelTimers();
    }
    _touches.clear();
    if (mounted) setState(() {});
  }

  KeyboardLayout get _kl => layoutFor(_layout);

  // ---------------------------------------------------------------- layout

  List<List<KeyDef>> _rows() {
    if (_kind == 'number') return numberPad;
    if (_kind == 'phone') return phonePad;
    final rows = <List<KeyDef>>[];
    switch (_page) {
      case _Page.letters:
        if (_prefs.numberRow) rows.add(numberRow);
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

  List<KeyDef> _bottomRow(List<List<KeyDef>> above) {
    final total = above.map(_units).reduce(math.max);
    final comma = switch (_kind) {
      'email' => const KeyDef('@'),
      'url' => const KeyDef('/'),
      _ => const KeyDef(',', alts: [';', ':', '-']),
    };
    final showLayout = _page == _Page.letters && (_prefs.enabledLayouts.length > 1 || _canSwitch);
    final side = [
      _page == _Page.letters
          ? const KeyDef.special(KeyKind.symbols, text: '?123')
          : const KeyDef.special(KeyKind.letters, text: 'ABC'),
      comma,
      if (showLayout) const KeyDef.special(KeyKind.layout, width: 1),
    ];
    final right = [
      KeyDef('.', alts: _kind == 'email' || _kind == 'url' ? const ['.com', '.net', '.org', '.com.tr', '-', '_'] : periodAlts),
      const KeyDef.special(KeyKind.enter),
    ];
    final used = _units(side) + _units(right);
    return [...side, KeyDef.special(KeyKind.space, width: math.max(2, total - used)), ...right];
  }

  List<_Placed> _place(List<List<KeyDef>> rows, Size size, double keyH, double topPad) {
    final maxUnits = rows.map(_units).reduce(math.max);
    final unit = size.width / maxUnits;
    final out = <_Placed>[];
    for (var r = 0; r < rows.length; r++) {
      final row = rows[r];
      var x = (size.width - _units(row) * unit) / 2;
      final y = topPad + r * keyH;
      for (final k in row) {
        final w = k.width * unit;
        out.add(_Placed(k, Rect.fromLTWH(x, y, w, keyH), r));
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
      final d = math.min((p.dx - k.rect.left).abs(), (p.dx - k.rect.right).abs());
      if (d < bestDist) {
        bestDist = d;
        best = k;
      }
    }
    return best;
  }

  // ---------------------------------------------------------------- typing

  String _label(KeyDef k) => _shift != _Shift.off && _page == _Page.letters ? _kl.upper(k.text) : k.text;

  String _altLabel(String s) => _shift != _Shift.off && _page == _Page.letters ? _kl.upper(s) : s;

  Future<void> _commit(String text) async {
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
    if (_page != _Page.letters && mounted) setState(() => _page = _Page.letters);
  }

  Future<void> _delete() async {
    _lastWasSpace = false;
    final caps = await _channel.invokeMethod<int>('delete') ?? 0;
    if (mounted) setState(() => _applyCaps(caps));
  }

  void _feedback(KeyDef k) {
    final kind = switch (k.kind) {
      KeyKind.delete => 'delete',
      KeyKind.space => 'space',
      KeyKind.enter => 'enter',
      _ => 'key',
    };
    _channel.invokeMethod('feedback', kind);
  }

  void _cycleLayout() {
    final list = _prefs.enabledLayouts;
    if (list.length < 2) {
      _channel.invokeMethod('nextIme');
      return;
    }
    final next = list[(list.indexOf(_layout) + 1) % list.length];
    setState(() => _layout = next);
    _channel.invokeMethod('setPref', {'key': Prefs.keyLayout, 'value': next.name});
  }

  /// Runs the key's tap action (on finger up, except delete which acts on down).
  void _activate(KeyDef k) {
    switch (k.kind) {
      case KeyKind.char:
      case KeyKind.digit:
        _commit(_label(k));
      case KeyKind.space:
        _space();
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
          } else if (_shift == _Shift.once && now.difference(_lastShiftTap).inMilliseconds < 350) {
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
      case KeyKind.delete:
        break;
    }
  }

  List<String> _altsFor(KeyDef k) => k.alts;

  // ---------------------------------------------------------------- touch

  void _down(PointerDownEvent e) {
    final key = _hit(e.localPosition);
    if (key == null) return;
    // Fast typing: a new finger finishes the keys still held by other fingers.
    for (final id in _touches.keys.toList()) {
      final t = _touches[id]!;
      if (t.popup == null && t.key.def.isChar && !t.longFired) {
        t.cancelTimers();
        _touches.remove(id);
        _activate(t.key.def);
      }
    }
    final t = _Touch(key, e.localPosition);
    _touches[e.pointer] = t;
    _feedback(key.def);
    _startTimers(t);
    if (key.def.kind == KeyKind.delete) _delete();
    setState(() {});
  }

  void _startTimers(_Touch t) {
    t.cancelTimers();
    final k = t.key.def;
    if (k.kind == KeyKind.delete) {
      t.longTimer = Timer(const Duration(milliseconds: 400), () {
        t.longFired = true;
        t.repeatTimer = Timer.periodic(const Duration(milliseconds: 55), (_) => _delete());
      });
    } else if (k.isChar && _altsFor(k).isNotEmpty) {
      t.longTimer = Timer(const Duration(milliseconds: 320), () => _openPopup(t));
    } else if (k.kind == KeyKind.shift) {
      t.longTimer = Timer(const Duration(milliseconds: 450), () {
        t.longFired = true;
        setState(() => _shift = _Shift.locked);
      });
    } else if (k.kind == KeyKind.space || k.kind == KeyKind.layout) {
      t.longTimer = Timer(const Duration(milliseconds: 500), () {
        if (t.movedCursor) return;
        t.longFired = true;
        _channel.invokeMethod('imePicker');
      });
    }
  }

  void _openPopup(_Touch t) {
    final alts = _altsFor(t.key.def).map(_altLabel).toList();
    final unit = _keys.where((k) => k.def.width == 1).map((k) => k.rect.width).fold(t.key.rect.width, math.min);
    final size = context.size ?? Size.zero;
    final cellW = math.min(math.max(unit, 34.0), size.width / alts.length);
    final w = cellW * alts.length;
    final left = (t.key.rect.center.dx - cellW / 2).clamp(0.0, math.max(0.0, size.width - w)).toDouble();
    final top = math.max(0.0, t.key.rect.top - t.key.rect.height * 1.05);
    setState(() {
      t.longFired = true;
      t.popup = alts;
      t.popupRect = Rect.fromLTWH(left, top, w, t.key.rect.height);
      t.popupIndex = 0;
    });
    _channel.invokeMethod('feedback', 'key');
  }

  void _move(PointerMoveEvent e) {
    final t = _touches[e.pointer];
    if (t == null) return;
    if (t.popup != null) {
      final r = t.popupRect!;
      final i = ((e.localPosition.dx - r.left) / (r.width / t.popup!.length)).floor().clamp(0, t.popup!.length - 1);
      if (i != t.popupIndex) setState(() => t.popupIndex = i);
      return;
    }
    if (t.key.def.kind == KeyKind.space) {
      // Slide on space moves the cursor.
      final step = t.key.rect.height * 0.35;
      final dx = e.delta.dx;
      t.cursorAccum += dx;
      if (!t.movedCursor && (e.localPosition.dx - t.start.dx).abs() < step) return;
      t.movedCursor = true;
      t.longTimer?.cancel();
      while (t.cursorAccum.abs() >= step) {
        final dir = t.cursorAccum.sign.toInt();
        _channel.invokeMethod('moveCursor', dir);
        t.cursorAccum -= dir * step;
      }
      return;
    }
    if (t.longFired || t.key.def.kind == KeyKind.delete) return;
    final k = _hit(e.localPosition);
    if (k != null && k.def.isChar && t.key.def.isChar && k.rect != t.key.rect) {
      setState(() => t.key = k);
      _startTimers(t);
    }
  }

  void _up(PointerEvent e, {bool cancel = false}) {
    final t = _touches.remove(e.pointer);
    if (t == null) return;
    t.cancelTimers();
    if (!cancel) {
      if (t.popup != null) {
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
    final th = dark ? KeyboardColors.dark : KeyboardColors.light;
    final rows = _rows();
    final keyH = _prefs.keyHeightDp;
    // The keyboard window reaches under the navigation bar; keep the keys above it.
    final navInset = MediaQuery.viewPaddingOf(context).bottom;
    const topPad = 6.0;
    final bottomPad = 6.0 + navInset;
    final height = rows.length * keyH + topPad + bottomPad;
    if (height != _sentHeight) {
      _sentHeight = height;
      _channel.invokeMethod('setHeight', height.round());
    }
    return Directionality(
      textDirection: TextDirection.ltr,
      child: ColoredBox(
        color: th.background,
        child: LayoutBuilder(builder: (context, c) {
          final size = Size(c.maxWidth, height);
          _keys = _place(rows, size, keyH, topPad);
          final pressed = {for (final t in _touches.values) t.key.rect};
          final hintDigits = _page == _Page.letters && !_prefs.numberRow;
          final children = <Widget>[
            for (final k in _keys)
              Positioned.fromRect(
                rect: k.rect,
                child: _KeyView(
                  label: _keyLabel(k.def),
                  icon: _keyIcon(k.def),
                  hint: hintDigits && k.row == 0 && k.def.alts.isNotEmpty && k.def.kind == KeyKind.char ? k.def.alts.first : null,
                  pressed: pressed.contains(k.rect),
                  style: _styleOf(k.def),
                  colors: th,
                  small: !k.def.isChar && k.def.kind != KeyKind.space,
                ),
              ),
          ];
          for (final t in _touches.values) {
            if (t.popup != null) {
              children.add(Positioned.fromRect(rect: t.popupRect!, child: _Popup(t.popup!, t.popupIndex, th)));
            } else if (t.key.def.isChar && !_password) {
              final r = t.key.rect;
              final pr = Rect.fromLTWH(r.left - r.width * 0.1, math.max(0, r.top - r.height * 1.1), r.width * 1.2, r.height);
              children.add(Positioned.fromRect(rect: pr, child: IgnorePointer(child: _Preview(_label(t.key.def), th))));
            }
          }
          return SizedBox(
            height: height,
            child: Listener(
              behavior: HitTestBehavior.opaque,
              onPointerDown: _down,
              onPointerMove: _move,
              onPointerUp: _up,
              onPointerCancel: (e) => _up(e, cancel: true),
              child: Stack(clipBehavior: Clip.none, children: children),
            ),
          );
        }),
      ),
    );
  }

  _KeyStyle _styleOf(KeyDef k) => switch (k.kind) {
        KeyKind.char || KeyKind.digit || KeyKind.space => _KeyStyle.normal,
        KeyKind.enter => _KeyStyle.accent,
        KeyKind.shift => _shift == _Shift.off ? _KeyStyle.special : _KeyStyle.active,
        _ => _KeyStyle.special,
      };

  String? _keyLabel(KeyDef k) => switch (k.kind) {
        KeyKind.char || KeyKind.digit => _label(k),
        KeyKind.space => _page == _Page.letters && _kind == 'text' ? _kl.name : '',
        KeyKind.symbols || KeyKind.letters || KeyKind.symbols2 => k.text,
        _ => null,
      };

  IconData? _keyIcon(KeyDef k) => switch (k.kind) {
        KeyKind.shift => _shift == _Shift.locked ? Icons.keyboard_capslock : (_shift == _Shift.once ? Icons.arrow_upward : Icons.arrow_upward_outlined),
        KeyKind.delete => Icons.backspace_outlined,
        KeyKind.layout => _prefs.enabledLayouts.length > 1 ? Icons.language : Icons.keyboard_alt_outlined,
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

enum _KeyStyle { normal, special, accent, active }

class _KeyView extends StatelessWidget {
  final String? label;
  final IconData? icon;
  final String? hint;
  final bool pressed;
  final bool small;
  final _KeyStyle style;
  final KeyboardColors colors;

  const _KeyView({
    required this.label,
    required this.icon,
    required this.hint,
    required this.pressed,
    required this.small,
    required this.style,
    required this.colors,
  });

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = switch (style) {
      _KeyStyle.normal => (colors.key, colors.text),
      _KeyStyle.special => (colors.special, colors.text),
      _KeyStyle.accent => (colors.accent, colors.onAccent),
      _KeyStyle.active => (colors.active, colors.onAccent),
    };
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2.5, vertical: 4),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: pressed ? Color.lerp(bg, colors.pressedTint, 0.35) : bg,
          borderRadius: BorderRadius.circular(7),
          boxShadow: [BoxShadow(color: colors.shadow, offset: const Offset(0, 1))],
        ),
        child: Stack(
          children: [
            Center(
              child: icon != null
                  ? Icon(icon, size: 21, color: fg)
                  : Text(
                      label ?? '',
                      maxLines: 1,
                      overflow: TextOverflow.clip,
                      style: TextStyle(
                        color: style == _KeyStyle.normal && label != null && label!.length > 2 ? colors.subtle : fg,
                        fontSize: small || (label?.length ?? 0) > 2 ? 14 : 22,
                        height: 1,
                      ),
                    ),
            ),
            if (hint != null)
              Positioned(
                top: 2,
                right: 4,
                child: Text(hint!, style: TextStyle(color: colors.subtle, fontSize: 10, height: 1)),
              ),
          ],
        ),
      ),
    );
  }
}

class _Preview extends StatelessWidget {
  final String text;
  final KeyboardColors colors;
  const _Preview(this.text, this.colors);

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.popup,
        borderRadius: BorderRadius.circular(8),
        boxShadow: [BoxShadow(color: colors.shadow, blurRadius: 6, offset: const Offset(0, 2))],
      ),
      child: Center(child: Text(text, style: TextStyle(color: colors.text, fontSize: 28, height: 1))),
    );
  }
}

class _Popup extends StatelessWidget {
  final List<String> items;
  final int selected;
  final KeyboardColors colors;
  const _Popup(this.items, this.selected, this.colors);

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.popup,
        borderRadius: BorderRadius.circular(8),
        boxShadow: [BoxShadow(color: colors.shadow, blurRadius: 8, offset: const Offset(0, 2))],
      ),
      child: Row(
        children: [
          for (var i = 0; i < items.length; i++)
            Expanded(
              child: Container(
                margin: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  color: i == selected ? colors.accent : null,
                  borderRadius: BorderRadius.circular(6),
                ),
                alignment: Alignment.center,
                child: Text(
                  items[i],
                  maxLines: 1,
                  style: TextStyle(
                    color: i == selected ? colors.onAccent : colors.text,
                    fontSize: items[i].length > 2 ? 13 : 20,
                    height: 1,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
