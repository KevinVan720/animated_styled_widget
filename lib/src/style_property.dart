import 'dart:math' show max;
import 'dart:ui' show lerpDouble;

import 'package:animated_box_decoration/animated_box_decoration.dart';
import 'package:animated_styled_widget/src/style.dart';
import 'package:animated_styled_widget/src/style_json.dart';
import 'package:animated_styled_widget/src/style_motion.dart';
import 'package:animated_styled_widget/src/style_painter.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:morphable_shape/morphable_shape.dart';

/// All that a [Style] consists of, except for the styles for its states: what
/// is between two values of a property, and how it is saved.
///
/// So everything that a style can do works for all of its properties, and the
/// compiler notices if a new one is missing somewhere.
enum StyleProperty<T extends Object> {
  width<double>(_width, _lerpSize, json: JsonKind.size, bounces: true),
  height<double>(_height, _lerpSize, json: JsonKind.size, bounces: true),
  minWidth<double>(_minWidth, _lerpSize, json: JsonKind.size),
  maxWidth<double>(_maxWidth, _lerpSize, json: JsonKind.size),
  minHeight<double>(_minHeight, _lerpSize, json: JsonKind.size),
  maxHeight<double>(_maxHeight, _lerpSize, json: JsonKind.size),
  margin<EdgeInsetsGeometry>(_margin, EdgeInsetsGeometry.lerp,
      unset: EdgeInsets.zero, json: JsonKind.insets),
  padding<EdgeInsetsGeometry>(_padding, EdgeInsetsGeometry.lerp,
      unset: EdgeInsets.zero, json: JsonKind.insets),
  selfAlignment<AlignmentGeometry>(_selfAlignment, _lerpAlignment,
      json: JsonKind.alignment, bounces: true),
  childAlignment<AlignmentGeometry>(_childAlignment, _lerpAlignment,
      json: JsonKind.alignment, bounces: true),
  color<Color>(_color, _lerpColor, json: JsonKind.color),
  gradient<Gradient>(_gradient, Gradient.lerp, json: JsonKind.gradient),
  image<DecorationImage>(_image, DecorationImage.lerp, json: JsonKind.image),
  overlayColor<Color>(_overlayColor, _lerpColor, json: JsonKind.color),
  shape<ShapeBorder>(_shape, null, json: JsonKind.shape),
  side<BorderSide>(_side, null, json: JsonKind.side),
  shadows<List<BoxShadow>>(_shadows, _lerpShadows,
      unset: [], json: JsonKind.shadows),
  insetShadows<List<BoxShadow>>(_insetShadows, _lerpShadows,
      unset: [], json: JsonKind.shadows),
  outline<BorderSide>(_outline, _lerpSides,
      unset: BorderSide.none, json: JsonKind.side),
  clipBehavior<Clip>(_clipBehavior, _lerpClip, json: JsonKind.clip),
  opacity<double>(_opacity, lerpDouble, unset: 1.0, json: JsonKind.number),
  backdropBlur<double>(_backdropBlur, lerpDouble,
      unset: 0.0, json: JsonKind.number),
  offset<Offset>(_offset, Offset.lerp,
      unset: Offset.zero, json: JsonKind.offset, bounces: true),
  offsetFraction<Offset>(_offsetFraction, Offset.lerp,
      unset: Offset.zero, json: JsonKind.offset, bounces: true),
  scale<double>(_scale, lerpDouble,
      unset: 1.0, json: JsonKind.number, bounces: true),
  turns<double>(_turns, lerpDouble,
      unset: 0.0, json: JsonKind.number, bounces: true),
  transformAlignment<AlignmentGeometry>(
      _transformAlignment, AlignmentGeometry.lerp,
      unset: Alignment.center, json: JsonKind.alignment),
  textStyle<TextStyle>(_textStyle, _lerpText,
      unset: TextStyle(), json: JsonKind.textStyle),
  textAlign<TextAlign>(_textAlign, _switch, json: JsonKind.textAlign),
  mouseCursor<MouseCursor>(_mouseCursor, _takeNext,
      json: JsonKind.mouseCursor, isVisible: false),
  motion<StyleMotion>(_motion, _takeNext,
      json: JsonKind.motion, isVisible: false),
  painter<StylePainter>(_painter, _lerpPainter,
      unset: StylePainter(), json: JsonKind.painter),

  /// See [StyleInternals.iconColor].
  iconColor<Color>(_iconColor, _lerpColor),

  /// See [StyleInternals.cut].
  cut<double>(_cut, null),

  /// What the box is filled with on the way between two fills. See
  /// [StyleInternals.fill].
  mix<Decoration>(_mix, null),

  /// See [StyleInternals.amounts].
  amounts<StyleAmounts>(_amounts, StyleAmounts.lerp, unset: StyleAmounts());

  const StyleProperty(
    this.of,
    this._lerp, {
    this.unset,
    this.json,
    this.bounces = false,
    this.isVisible = true,
  });

  /// The value that a style has.
  final T? Function(Style style) of;

  final T? Function(T? a, T? b, double t)? _lerp;

  /// What it is if a style doesn't have it. Without one, it depends on the box.
  final T? unset;

  /// How it is saved. Without one, it isn't.
  final JsonKind? json;

  /// Whether it can go too far. Sizes and positions can. Colors can't, and a
  /// shape would cross itself.
  final bool bounces;

  /// Whether it makes a difference for what a box looks like.
  final bool isVisible;

  /// Whether a box that is on its way to somewhere else takes the speed along
  /// that it has in this.
  bool get hasSpeed =>
      bounces || this == margin || this == padding || this == amounts;

  /// Whether it says how large a box is.
  bool get isSize => index <= maxHeight.index;

  /// Whether it says itself where a box and its content are in the layout.
  bool get isInLayout => index <= childAlignment.index;

  /// Whether it can put a box or its content at another place in the layout.
  bool get isPlace => isInLayout || this == textStyle;

  /// Whether it only moves or fades the box as a whole, together with its
  /// content.
  bool get isOfLayer =>
      this == opacity ||
      index >= offset.index && index <= transformAlignment.index;

  /// Whether only this package gives it to a style, on the way between two
  /// others.
  bool get isInternal => index >= iconColor.index;

  /// The value on the way from [a] to [b].
  T? lerp(Style a, Style b, double t) {
    final share = bounces ? t : clampDouble(t, 0, 1);
    if (this == shape) return _lerpOwnShape(a, b, share) as T?;
    if (this == side) return _lerpOwnSide(a, b, share) as T?;
    if (this == mix) return _lerpFill(a, b, share) as T?;
    if (this == cut) return _lerpCut(a, b, share) as T?;
    final begin = of(a), end = of(b);
    return _isSame(begin, end)
        ? end
        : _lerp!(begin ?? unset, end ?? unset, share);
  }

  /// Whether both styles have the same value.
  bool isSame(Style a, Style b) => _isSame(of(a), of(b));

  /// Whether both come to the same, even if only one of them has a value.
  bool meansSame(Style a, Style b) => _isSame(of(a) ?? unset, of(b) ?? unset);

  /// Whether it is the same on all of the way from [a] to [b]. Some properties
  /// also depend on others.
  bool staysSame(Style a, Style b) =>
      isSame(a, b) &&
      switch (this) {
        shape => !_shapeTakesSide(a, b),
        mix => _haveOnlyColors(a, b) || mix.of(a) == null && a.fill == b.fill,
        cut => _cuts(a.clipBehavior) == _cuts(b.clipBehavior),
        _ => true,
      };

  static bool _isSame(Object? a, Object? b) =>
      a is List && b is List ? listEquals(a, b) : a == b;

  /// The hash code of the value.
  int hash(Style style) => switch (of(style)) {
        final List<Object?> list => Object.hashAll(list),
        final value => value.hashCode,
      };

  /// The value as something that can be encoded as JSON.
  Object? save(Style style) {
    final value = of(style), kind = json;
    return value == null || kind == null ? null : saveJson(kind, value);
  }

  /// The value that [save] has saved, or null if this isn't one.
  T? read(Object? saved) {
    final kind = json;
    return saved == null || kind == null ? null : readJson(kind, saved) as T?;
  }
}

// What a style has. This is faster than to look for the right property in a
// switch.
double? _width(Style style) => style.width;
double? _height(Style style) => style.height;
double? _minWidth(Style style) => style.minWidth;
double? _maxWidth(Style style) => style.maxWidth;
double? _minHeight(Style style) => style.minHeight;
double? _maxHeight(Style style) => style.maxHeight;
EdgeInsetsGeometry? _margin(Style style) => style.margin;
EdgeInsetsGeometry? _padding(Style style) => style.padding;
AlignmentGeometry? _selfAlignment(Style style) => style.selfAlignment;
AlignmentGeometry? _childAlignment(Style style) => style.childAlignment;
Color? _color(Style style) => style.color;
Gradient? _gradient(Style style) => style.gradient;
DecorationImage? _image(Style style) => style.image;
Color? _overlayColor(Style style) => style.overlayColor;
ShapeBorder? _shape(Style style) => style.shape;
BorderSide? _side(Style style) => style.side;
List<BoxShadow>? _shadows(Style style) => style.shadows;
List<BoxShadow>? _insetShadows(Style style) => style.insetShadows;
BorderSide? _outline(Style style) => style.outline;
Clip? _clipBehavior(Style style) => style.clipBehavior;
double? _opacity(Style style) => style.opacity;
double? _backdropBlur(Style style) => style.backdropBlur;
Offset? _offset(Style style) => style.offset;
Offset? _offsetFraction(Style style) => style.offsetFraction;
double? _scale(Style style) => style.scale;
double? _turns(Style style) => style.turns;
AlignmentGeometry? _transformAlignment(Style style) => style.transformAlignment;
TextStyle? _textStyle(Style style) => style.textStyle;
TextAlign? _textAlign(Style style) => style.textAlign;
MouseCursor? _mouseCursor(Style style) => style.mouseCursor;
StyleMotion? _motion(Style style) => style.motion;
StylePainter? _painter(Style style) => style.painter;
Color? _iconColor(Style style) => style.ownIconColor;
double? _cut(Style style) => style.ownCut;
Decoration? _mix(Style style) => style.mix;
StyleAmounts? _amounts(Style style) => style.ownAmounts;

/// How much a box is in each state, from 0 to 1.
///
/// They move together with the style, so that a [StylePainter] can draw
/// everything in between.
@immutable
class StyleAmounts {
  /// Creates the amounts of a box that is in no state at all.
  const StyleAmounts({
    this.hovered = 0,
    this.focused = 0,
    this.pressed = 0,
    this.dragged = 0,
    this.selected = 0,
    this.scrolledUnder = 0,
    this.error = 0,
    this.disabled = 0,
    this.hidden = 0,
    this.value = 0,
  });

  /// The amounts of a box at rest.
  StyleAmounts.at(Set<WidgetState> states,
      {required bool isHidden, required this.value})
      : hovered = states.contains(WidgetState.hovered) ? 1 : 0,
        focused = states.contains(WidgetState.focused) ? 1 : 0,
        pressed = states.contains(WidgetState.pressed) ? 1 : 0,
        dragged = states.contains(WidgetState.dragged) ? 1 : 0,
        selected = states.contains(WidgetState.selected) ? 1 : 0,
        scrolledUnder = states.contains(WidgetState.scrolledUnder) ? 1 : 0,
        error = states.contains(WidgetState.error) ? 1 : 0,
        disabled = states.contains(WidgetState.disabled) ? 1 : 0,
        hidden = isHidden ? 1 : 0;

  final double hovered, focused, pressed, dragged, selected, scrolledUnder;
  final double error, disabled, hidden;

  /// A number of the app itself, which moves along.
  final double value;

  /// How much the box is in this [state].
  double of(WidgetState state) => switch (state) {
        WidgetState.hovered => hovered,
        WidgetState.focused => focused,
        WidgetState.pressed => pressed,
        WidgetState.dragged => dragged,
        WidgetState.selected => selected,
        WidgetState.scrolledUnder => scrolledUnder,
        WidgetState.error => error,
        WidgetState.disabled => disabled,
      };

  /// The amounts on the way from [a] to [b].
  static StyleAmounts lerp(StyleAmounts? a, StyleAmounts? b, double t) {
    double at(double Function(StyleAmounts amounts) amount) =>
        lerpDouble(amount(a!), amount(b!), t)!;
    return StyleAmounts(
      hovered: at((amounts) => amounts.hovered),
      focused: at((amounts) => amounts.focused),
      pressed: at((amounts) => amounts.pressed),
      dragged: at((amounts) => amounts.dragged),
      selected: at((amounts) => amounts.selected),
      scrolledUnder: at((amounts) => amounts.scrolledUnder),
      error: at((amounts) => amounts.error),
      disabled: at((amounts) => amounts.disabled),
      hidden: at((amounts) => amounts.hidden),
      value: at((amounts) => amounts.value),
    );
  }

  List<double> get _all => [
        hovered, focused, pressed, dragged, selected, scrolledUnder, error, //
        disabled, hidden, value,
      ];

  /// The sum of each of the amounts.
  StyleAmounts operator +(StyleAmounts other) => StyleAmounts(
        hovered: hovered + other.hovered,
        focused: focused + other.focused,
        pressed: pressed + other.pressed,
        dragged: dragged + other.dragged,
        selected: selected + other.selected,
        scrolledUnder: scrolledUnder + other.scrolledUnder,
        error: error + other.error,
        disabled: disabled + other.disabled,
        hidden: hidden + other.hidden,
        value: value + other.value,
      );

  /// The same amounts with this [value].
  StyleAmounts withValue(double value) => StyleAmounts(
        hovered: hovered,
        focused: focused,
        pressed: pressed,
        dragged: dragged,
        selected: selected,
        scrolledUnder: scrolledUnder,
        error: error,
        disabled: disabled,
        hidden: hidden,
        value: value,
      );

  /// So many [times] each of the amounts.
  StyleAmounts operator *(double times) =>
      lerp(const StyleAmounts(), this, times);

  @override
  bool operator ==(Object other) =>
      other is StyleAmounts && listEquals(other._all, _all);

  @override
  int get hashCode => Object.hashAll(_all);
}

/// Nothing is in between if one of them depends on the content or on the
/// parent. Then the box itself has to find out how it gets there.
double? _lerpSize(double? a, double? b, double t) =>
    a == null || b == null || a.isInfinite || b.isInfinite
        ? b
        : max(0, lerpDouble(a, b, t)!);

AlignmentGeometry? _lerpAlignment(
        AlignmentGeometry? a, AlignmentGeometry? b, double t) =>
    a == null || b == null ? b : AlignmentGeometry.lerp(a, b, t);

/// Two shapes of the same kind stay one of that kind, if Flutter can do that.
/// It draws them faster than others.
ShapeBorder _lerpShapes(ShapeBorder a, ShapeBorder b, double t) {
  if (a is! MorphableShapeBorder && a.runtimeType == b.runtimeType) {
    final between = ShapeBorder.lerp(a, b, t)!;
    if (between.runtimeType == a.runtimeType) {
      return _withColorsBetween(between, a, b, t);
    }
  }
  return MorphShapeBorder.lerp(a, b, t);
}

/// One of Flutter's shapes, with the right colors for its lines, see
/// [_lerpColor].
ShapeBorder _withColorsBetween(
    ShapeBorder shape, ShapeBorder a, ShapeBorder b, double t) {
  BorderSide fix(BorderSide side, BorderSide a, BorderSide b) =>
      a.style != b.style || a.color.a == b.color.a
          ? side
          : side.copyWith(color: _lerpColor(a.color, b.color, t));
  return switch ((shape, a, b)) {
    (
      final OutlinedBorder shape,
      final OutlinedBorder a,
      final OutlinedBorder b
    ) =>
      shape.copyWith(side: fix(shape.side, a.side, b.side)),
    (final Border shape, final Border a, final Border b) => Border(
        top: fix(shape.top, a.top, b.top),
        right: fix(shape.right, a.right, b.right),
        bottom: fix(shape.bottom, a.bottom, b.bottom),
        left: fix(shape.left, a.left, b.left)),
    _ => shape,
  };
}

ShapeBorder? _lerpOwnShape(Style a, Style b, double t) {
  ShapeBorder? begin = a.shape, end = b.shape;
  if (_shapeTakesSide(a, b)) {
    begin = _withSide(begin, a.side);
    end = _withSide(end, b.side);
  }
  const unset = RoundedRectangleBorder();
  return begin == end ? end : _lerpShapes(begin ?? unset, end ?? unset, t);
}

ShapeBorder? _withSide(ShapeBorder? shape, BorderSide? side) {
  if (side == null) return shape;
  final plain = shape ?? const RoundedRectangleBorder();
  return MorphShapeBorder(begin: plain, end: plain, t: 0).copyWith(side: side);
}

/// The border of a shape, if it is the same all along its outline.
BorderSide sideOf(ShapeBorder? shape) => switch (shape) {
      OutlinedBorder(:final side) => side,
      BoxBorder(isUniform: true, :final top) => top,
      _ => BorderSide.none,
    };

/// Whether a shape draws lines of its own.
bool hasLines(ShapeBorder? shape) =>
    sideOf(shape).style != BorderStyle.none ||
    shape is BoxBorder && !shape.isUniform ||
    shape is RoundedRectangleShapeBorder && shape.borderSides != null;

/// Whether there is more to the border of a shape than [sideOf], for example
/// only a line on the left. It is also true if nobody knows.
bool _isSpecial(ShapeBorder? shape) => switch (shape) {
      MorphShapeBorder(:final begin, :final end) =>
        _isSpecial(begin) || _isSpecial(end),
      RoundedRectangleShapeBorder(:final borderSides) => borderSides != null,
      BoxBorder(:final isUniform) => !isUniform,
      null || MorphableShapeBorder() => false,
      OutlinedBorder() => !const [
          RoundedRectangleBorder, StadiumBorder, CircleBorder, //
          StarBorder, BeveledRectangleBorder, ContinuousRectangleBorder,
        ].contains(shape.runtimeType),
      _ => !_canChangeSide(shape),
    };

/// Whether a morph from this [shape] can get another border on the way.
///
/// If a shape changes with every frame, only a picture is left of where its
/// morph comes from. That one doesn't say anything about its border. But if
/// there is more to it, both borders have to fade, so the morph starts anew.
bool _canChangeSide(ShapeBorder shape) {
  final morph = MorphShapeBorder(begin: shape, end: shape, t: 0);
  final between = MorphShapeBorder.lerp(
      morph, morph.copyWith(side: const BorderSide()), 0.5);
  return between is MorphShapeBorder && between.begin == shape;
}

/// Whether one of the styles has a side, and the shape of the other one draws
/// something that isn't one. On the way, the side belongs to its shape then, so
/// that both can fade.
bool _shapeTakesSide(Style a, Style b) =>
    (a.side == null) != (b.side == null) &&
    _isSpecial(a.side == null ? a.shape : b.shape);

/// If neither of the styles replaces the border of its shape, the shape does
/// it.
BorderSide? _lerpOwnSide(Style a, Style b, double t) =>
    a.side == null && b.side == null || _shapeTakesSide(a, b)
        ? null
        : _lerpSides(a.side ?? sideOf(a.shape), b.side ?? sideOf(b.shape), t);

BorderSide? _lerpSides(BorderSide? a, BorderSide? b, double t) {
  if (a == b) return b;
  final side = DynamicBorderSide.lerp(a!, b!, t);
  // One that isn't drawn has the color of the other one here.
  return a.style == b.style
      ? side.copyWith(color: _lerpColor(a.color, b.color, t))
      : side;
}

/// The color between two others, where the more opaque one counts more, as in
/// CSS.
///
/// [Color.lerp] also mixes in what nobody can see. So a white box that appears
/// from `Colors.transparent`, which is black, would be gray on the way. And if
/// one animation lets a color fade away below another one, the last bit of it
/// would make a difference until it is gone.
///
/// It also changes the last digits of a color that stays the same. Then a box
/// that takes its color from this one would get a new style in every frame.
Color? _lerpColor(Color? a, Color? b, double t) {
  if (a == b) return b;
  final color = Color.lerp(a, b, t);
  if (a == null || b == null || a.a == b.a) return color;
  final opacity = a.a * (1 - t) + b.a * t;
  return opacity <= 0
      ? color
      : Color.lerp(a, b, b.a * t / opacity)!.withValues(alpha: color!.a);
}

Decoration? _lerpFill(Style a, Style b, double t) {
  if (_haveOnlyColors(a, b)) return null;
  final begin = a.fill, end = b.fill;
  // Both can already be the same mix.
  if (begin == end) return StyleProperty.mix.of(a) ?? StyleProperty.mix.of(b);
  return SmoothDecorationTween(
          begin: begin ?? const BoxDecoration(),
          end: end ?? const BoxDecoration())
      .transform(t);
}

/// Whether the boxes are only filled with colors. Then the color says it all,
/// also on the way.
bool _haveOnlyColors(Style a, Style b) {
  bool hasOnlyColor(Style style) =>
      style.color != null &&
      style.gradient == null &&
      style.image == null &&
      style.mix == null;
  return hasOnlyColor(a) && hasOnlyColor(b);
}

/// A shadow that appears or disappears fades. In [BoxShadow.lerpList] it only
/// grows, so that all of it is suddenly there under a translucent box.
List<BoxShadow> _lerpShadows(List<BoxShadow>? a, List<BoxShadow>? b, double t) {
  BoxShadow none(BoxShadow shadow) => ShapeShadow(
      color: shadow.color.withValues(alpha: 0),
      gradient: shadow is ShapeShadow ? shadow.gradient?.scale(0) : null,
      blurStyle: shadow.blurStyle);
  BoxShadow lerp(BoxShadow a, BoxShadow b) => ShapeShadow.lerp(a, b, t)!
      .copyWith(color: _lerpColor(a.color, b.color, t));
  return [
    for (int i = 0; i < max(a!.length, b!.length); i++)
      lerp(i < a.length ? a[i] : none(b[i]), i < b.length ? b[i] : none(a[i])),
  ];
}

bool _cuts(Clip? clip) => clip != null && clip != Clip.none;

/// On the way, the content is cut off if it is at one of the ends. The [Style]
/// also says how much.
Clip? _lerpClip(Clip? a, Clip? b, double t) =>
    _cuts(a) && _cuts(b) ? _switch(a, b, t) : (_cuts(a) ? a : b);

double? _lerpCut(Style a, Style b, double t) =>
    StyleProperty.cut.isSame(a, b) &&
            _cuts(a.clipBehavior) == _cuts(b.clipBehavior)
        ? StyleProperty.cut.of(a)
        : lerpDouble(a.cut, b.cut, t);

/// The styles are complete if they come from a box. See `completeTextStyle`.
///
/// Flutter throws if one of them inherits and the other one doesn't.
TextStyle? _lerpText(TextStyle? a, TextStyle? b, double t) {
  final text = TextStyle.lerp(a!.copyWith(inherit: b!.inherit), b, t)!;
  // With a foreground or a background, a text has no color for that.
  Color? fix(Color? color, Color? a, Color? b) =>
      color == null ? null : _lerpColor(a, b, t);
  return text.copyWith(
      color: fix(text.color, a.color, b.color),
      backgroundColor:
          fix(text.backgroundColor, a.backgroundColor, b.backgroundColor),
      decorationColor:
          fix(text.decorationColor, a.decorationColor, b.decorationColor),
      shadows: listEquals(a.shadows, b.shadows) ? b.shadows : null);
}

StylePainter? _lerpPainter(StylePainter? a, StylePainter? b, double t) =>
    lerpPainters(a!, b!, t);

T? _switch<T>(T? a, T? b, double t) => t < 0.5 ? a : b;

T? _takeNext<T>(T? a, T? b, double t) => b;
