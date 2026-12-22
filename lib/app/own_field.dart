import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// A Flutter text field does not tell the keyboard where its text is on screen, so deleted
/// text could not crumble in place here. This box reports it itself: whenever text is selected,
/// each selected line with its place (physical pixels in the window) goes to the keyboard.
class OwnField extends StatefulWidget {
  final InputDecoration decoration;
  const OwnField({super.key, required this.decoration});

  @override
  State<OwnField> createState() => _OwnFieldState();
}

class _OwnFieldState extends State<OwnField> {
  static const _channel = MethodChannel('harf/app');
  final _text = TextEditingController();
  final _field = GlobalKey();
  final _focus = FocusNode();

  /// When the box was last tapped or typed in.
  final _used = Stopwatch();

  void _use() => _used
    ..reset()
    ..start();

  @override
  void initState() {
    super.initState();
    _focus.addListener(() {
      if (_focus.hasFocus) _use();
    });
    _text.addListener(() {
      _use();
      if (_text.selection.isValid && !_text.selection.isCollapsed) {
        WidgetsBinding.instance.addPostFrameCallback((_) => _report());
      }
    });
  }

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _report() {
    final sel = _text.selection;
    final root = _field.currentContext?.findRenderObject();
    if (!mounted || root == null || !sel.isValid || sel.isCollapsed) return;
    final edit = _find(root);
    if (edit == null) return;
    final lines = selectedLines(edit, _text.text, sel);
    final ratio = View.of(context).devicePixelRatio;
    _channel.invokeMethod<void>('ownSelection', {
      'text': sel.textInside(_text.text),
      'lines': [
        for (final (text, box) in lines)
          {
            'text': text,
            'x': box.left * ratio,
            'top': box.top * ratio,
            'h': box.height * ratio,
          },
      ],
    });
  }

  static RenderEditable? _find(RenderObject o) {
    if (o is RenderEditable) return o;
    RenderEditable? found;
    o.visitChildren((c) => found ??= _find(c));
    return found;
  }

  @override
  Widget build(BuildContext context) => _StayPut(
    // Flutter scrolls the box into view whenever the keyboard grows, so changing the keyboard
    // height further down the page threw it back to the top. Only using the box may scroll.
    allow: () => _used.isRunning && _used.elapsedMilliseconds < 1000,
    child: TextField(
      key: _field,
      controller: _text,
      focusNode: _focus,
      onTap: _use,
      decoration: widget.decoration,
      textCapitalization: TextCapitalization.sentences,
      minLines: 1,
      maxLines: 3,
    ),
  );
}

/// Lets its child scroll the page to itself only while [allow] says so.
class _StayPut extends SingleChildRenderObjectWidget {
  final bool Function() allow;
  const _StayPut({required this.allow, required super.child});

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderStayPut(allow);

  @override
  void updateRenderObject(BuildContext context, _RenderStayPut renderObject) =>
      renderObject.allow = allow;
}

class _RenderStayPut extends RenderProxyBox {
  bool Function() allow;
  _RenderStayPut(this.allow);

  @override
  void showOnScreen({
    RenderObject? descendant,
    Rect? rect,
    Duration duration = Duration.zero,
    Curve curve = Curves.ease,
  }) {
    if (!allow()) return;
    super.showOnScreen(
      descendant: descendant,
      rect: rect,
      duration: duration,
      curve: curve,
    );
  }
}

/// The selected text of [edit] line by line as it is wrapped, with its place in the window;
/// lines scrolled out of the box are left out.
List<(String, Rect)> selectedLines(
  RenderEditable edit,
  String text,
  TextSelection sel,
) {
  final out = <(String, Rect)>[];
  final from = sel.end - sel.start > 2000 ? sel.end - 2000 : sel.start;
  var at = from;
  for (final ch in text.substring(from, sel.end).characters) {
    final next = at + ch.length;
    final boxes = edit.getBoxesForSelection(
      TextSelection(baseOffset: at, extentOffset: next),
    );
    at = next;
    if (boxes.isEmpty || ch == '\n') continue;
    final r = boxes.first.toRect();
    if (r.center.dy < 0 || r.center.dy > edit.size.height) continue;
    final box = r.shift(edit.localToGlobal(Offset.zero));
    if (out.isNotEmpty && (box.center.dy - out.last.$2.center.dy).abs() < box.height / 2) {
      out.last = (out.last.$1 + ch, out.last.$2.expandToInclude(box));
    } else {
      out.add((ch, box));
    }
  }
  return out;
}
