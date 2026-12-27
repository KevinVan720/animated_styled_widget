import 'package:animated_styled_widget/src/style.dart';
import 'package:animated_styled_widget/src/style_property.dart' show sideOf;
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

/// Draws what a [Style] can't describe, for example a check mark that draws
/// itself.
///
/// It is never told that a box is selected, only how selected it is right now.
/// So what it draws moves together with everything else:
///
/// ```dart
/// class Underline extends StylePainter {
///   const Underline();
///
///   @override
///   void paintOver(Canvas canvas, StyledBox box) {
///     super.paintOver(canvas, box);
///     final Size(:width, :height) = box.size;
///     final length = width * box.selected;
///     canvas.drawRect(Rect.fromLTWH(0, height - 2, length, 2),
///         Paint()..color = const Color(0xFF3F51B5));
///   }
/// }
/// ```
///
/// If two styles have different painters, one of them fades into the other. So
/// a painter with properties needs an `==`, or a box thinks that it has changed
/// each time that a widget is built.
///
/// This class itself draws what the style says, and nothing else.
@immutable
class StylePainter {
  /// Creates a painter that only draws what the style says.
  const StylePainter();

  /// Draws behind the content.
  ///
  /// Unless it is overridden, this is the background of the style: its shadows,
  /// and what it is filled with.
  void paint(Canvas canvas, StyledBox box) => box.paintBackground(canvas);

  /// Draws in front of the content.
  ///
  /// Unless it is overridden, these are the lines of the style: its border and
  /// its outline. To keep them, call this with `super`, too.
  void paintOver(Canvas canvas, StyledBox box) => box.paintLines(canvas);

  /// The painter on the way from this one to the [next] one, which can be of
  /// any class.
  ///
  /// Return null, like this does, if there is none. Then one fades into the
  /// other.
  ///
  /// ```dart
  /// @override
  /// StylePainter? lerpTo(StylePainter next, double t) =>
  ///     next is Bar ? Bar(lerpDouble(length, next.length, t)!) : null;
  /// ```
  StylePainter? lerpTo(StylePainter next, double t) => null;
}

/// The painter on the way from [a] to [b].
StylePainter lerpPainters(StylePainter a, StylePainter b, double t) {
  if (a is! _PainterMix && b is! _PainterMix) {
    final between = a.lerpTo(b, t);
    if (between != null) return between;
  }
  // The oldest one comes first.
  final shares = <StylePainter, double>{};
  void add(StylePainter painter, double share) {
    if (painter is _PainterMix) {
      painter.shares.forEach((other, part) => add(other, share * part));
    } else {
      shares[painter] = (shares.remove(painter) ?? 0) + share;
    }
  }

  add(a, 1 - t);
  add(b, t);
  final visible = _onlyVisible(shares);
  return visible.length == 1 ? visible.keys.first : _PainterMix(visible);
}

/// The [shares] without those that are hardly visible.
///
/// If a box gets another painter all the time, it never comes to rest, and
/// there would be more and more of them. So the weakest one makes room for the
/// one after it, which looks more like what comes next.
Map<StylePainter, double> _onlyVisible(Map<StylePainter, double> shares) {
  const most = 8, least = 1 / 255;
  final painters = [...shares.keys], parts = [...shares.values];
  while (parts.length > 1) {
    int weakest = 0;
    for (int i = 1; i < parts.length - 1; i++) {
      if (parts[i] < parts[weakest]) weakest = i;
    }
    if (parts.length <= most && parts[weakest] >= least) break;
    painters.removeAt(weakest);
    final part = parts.removeAt(weakest);
    parts[weakest] += part;
  }
  return Map.fromIterables(painters, parts);
}

/// Several painters at once, each of them as visible as its share.
///
/// All shares together are 1. So what is opaque in all of them stays opaque.
class _PainterMix extends StylePainter {
  const _PainterMix(this.shares);

  final Map<StylePainter, double> shares;

  void _paintAll(Canvas canvas, void Function(StylePainter painter) paint) {
    canvas.saveLayer(null, Paint());
    shares.forEach((painter, share) {
      canvas.saveLayer(
          null,
          Paint()
            ..color = Color.fromRGBO(0, 0, 0, share)
            ..blendMode = BlendMode.plus);
      paint(painter);
      canvas.restore();
    });
    canvas.restore();
  }

  @override
  void paint(Canvas canvas, StyledBox box) =>
      _paintAll(canvas, (painter) => painter.paint(canvas, box));

  @override
  void paintOver(Canvas canvas, StyledBox box) =>
      _paintAll(canvas, (painter) => painter.paintOver(canvas, box));

  @override
  bool operator ==(Object other) =>
      other is _PainterMix && mapEquals(other.shares, shares);

  @override
  int get hashCode => Object.hashAllUnordered(
      [for (final MapEntry(:key, :value) in shares.entries) (key, value)]);
}

/// The box that a [StylePainter] draws, as it is at this moment.
///
/// Its top left corner is at [Offset.zero].
abstract interface class StyledBox {
  /// How large the box is.
  Size get size;

  /// The style, also on the way between two of them.
  Style get style;

  /// The outline of the box.
  Path get path;

  /// In which direction texts in the box are read.
  TextDirection? get textDirection;

  /// How much a mouse is over the box, from 0 to 1.
  double get hovered;

  /// How much the box has the focus, from 0 to 1.
  double get focused;

  /// How much the box is held down, from 0 to 1.
  double get pressed;

  /// How much the box is dragged, from 0 to 1.
  double get dragged;

  /// How selected the box is, from 0 to 1.
  double get selected;

  /// How much something scrolls under the box, from 0 to 1.
  double get scrolledUnder;

  /// How wrong it is, from 0 to 1.
  double get error;

  /// How disabled the box is, from 0 to 1.
  double get disabled;

  /// How hidden the box is, from 0 to 1.
  double get hidden;

  /// The `value` of the `StyledContainer`, which moves along with the style.
  ///
  /// If the style bounces, so does the value.
  double get value;

  /// Draws the shadows of the style, and what it is filled with.
  void paintBackground(Canvas canvas);

  /// Draws the border and the outline of the style.
  void paintLines(Canvas canvas);

  // Other packages have boxes of their own, and those don't compile if there is
  // something new in here. So that has to go into an extension.
}

/// Finds the border of a [StyledBox].
extension StyledBoxBorder on StyledBox {
  /// The border of the box, or [BorderSide.none] if it doesn't have one.
  ///
  /// This is the side of the [style] or, if that has none, the one of its
  /// shape.
  BorderSide get side => style.side ?? sideOf(style.shape);
}
