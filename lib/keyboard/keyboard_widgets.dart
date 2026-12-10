import 'package:material_ui/material_ui.dart';

import 'keyboard_theme.dart';

enum KeyStyle { normal, special, accent, active }

const _fade = Duration(milliseconds: 170);

/// One key. In trackpad mode ([blank]) the label fades out and the key melts into the surface.
class KeyView extends StatelessWidget {
  final String? label;
  final IconData? icon;
  final String? hint;
  final IconData? hintIcon;
  final bool pressed;
  final bool small;
  final bool blank;

  /// Low keys (a phone lying sideways): thinner gaps and smaller letters, so none is cut off.
  final bool compact;
  final KeyStyle style;
  final KeyboardColors colors;

  const KeyView({
    super.key,
    required this.label,
    required this.icon,
    required this.pressed,
    required this.small,
    required this.style,
    required this.colors,
    this.hint,
    this.hintIcon,
    this.blank = false,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = switch (style) {
      KeyStyle.normal => (colors.key, colors.text),
      KeyStyle.special => (colors.special, colors.text),
      KeyStyle.accent => (colors.accent, colors.onAccent),
      KeyStyle.active => (colors.active, colors.onAccent),
    };
    final color = blank
        ? colors.trackpad
        : (pressed ? Color.lerp(bg, colors.pressedTint, 0.35)! : bg);
    final long = (label?.length ?? 0) > 2;
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: 2, vertical: compact ? 2.5 : 4),
      child: AnimatedContainer(
        duration: pressed ? const Duration(milliseconds: 40) : _fade,
        curve: Curves.easeOut,
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(7),
          boxShadow: blank
              ? const []
              : [BoxShadow(color: colors.shadow, offset: const Offset(0, 1))],
        ),
        child: AnimatedOpacity(
          duration: _fade,
          opacity: blank ? 0 : 1,
          child: Stack(
            children: [
              Center(
                child: icon != null
                    ? Icon(icon, size: compact ? 20 : 23, color: fg)
                    : Text(
                        label ?? '',
                        maxLines: 1,
                        overflow: TextOverflow.clip,
                        style: TextStyle(
                          color: style == KeyStyle.normal && long
                              ? colors.subtle
                              : fg,
                          fontSize: small || long ? 15 : (compact ? 21 : 26),
                          height: 1,
                        ),
                      ),
              ),
              if (hint != null)
                Positioned(
                  top: 2,
                  right: 4,
                  child: Text(
                    hint!,
                    style: TextStyle(
                      color: colors.subtle,
                      fontSize: 10,
                      height: 1,
                    ),
                  ),
                ),
              if (hintIcon != null)
                Positioned(
                  top: 3,
                  right: 3,
                  child: Icon(hintIcon, size: 11, color: colors.subtle),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Pops up from below, like a bubble growing out of the key.
class PopIn extends StatelessWidget {
  final Widget child;
  final Alignment alignment;
  const PopIn({
    super.key,
    required this.child,
    this.alignment = Alignment.bottomCenter,
  });

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: 0, end: 1),
    duration: const Duration(milliseconds: 110),
    curve: Curves.easeOutBack,
    builder: (context, t, child) => Opacity(
      opacity: t.clamp(0.0, 1.0),
      child: Transform.scale(
        scale: 0.75 + 0.25 * t,
        alignment: alignment,
        child: child,
      ),
    ),
    child: child,
  );
}

class KeyPreview extends StatelessWidget {
  final String text;
  final KeyboardColors colors;
  const KeyPreview(this.text, this.colors, {super.key});

  @override
  Widget build(BuildContext context) => PopIn(
    child: DecoratedBox(
      decoration: BoxDecoration(
        color: colors.popup,
        borderRadius: BorderRadius.circular(9),
        boxShadow: [
          BoxShadow(
            color: colors.shadow,
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Center(
        child: Text(
          text,
          style: TextStyle(color: colors.text, fontSize: 28, height: 1),
        ),
      ),
    ),
  );
}

class AltPopup extends StatelessWidget {
  final List<String> items;
  final int selected;
  final KeyboardColors colors;
  const AltPopup(this.items, this.selected, this.colors, {super.key});

  @override
  Widget build(BuildContext context) => PopIn(
    child: DecoratedBox(
      decoration: BoxDecoration(
        color: colors.popup,
        borderRadius: BorderRadius.circular(9),
        boxShadow: [
          BoxShadow(
            color: colors.shadow,
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        children: [
          for (var i = 0; i < items.length; i++)
            Expanded(
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 80),
                margin: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  color: i == selected ? colors.accent : colors.popup,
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
    ),
  );
}
