import 'package:animated_styled_widget/src/style_json.dart';
import 'package:animated_styled_widget/src/style_motion.dart';
import 'package:animated_styled_widget/src/style_painter.dart';
import 'package:animated_styled_widget/src/style_property.dart';
import 'package:animated_styled_widget/src/style_speed.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

/// How a box looks, also while it is hovered, pressed, selected and so on.
///
/// ```dart
/// const button = Style(
///   padding: EdgeInsets.symmetric(horizontal: 24, vertical: 12),
///   color: Colors.indigo,
///   shape: StadiumBorder(),
///   textStyle: TextStyle(color: Colors.white),
///   hovered: Style(color: Colors.indigoAccent),
///   pressed: Style(scale: 0.95),
/// );
/// ```
///
/// A `StyledContainer` shows it, and moves smoothly from any style to any
/// other.
///
/// All sizes are in pixels. What is left out has no effect.
///
/// The styles for the states only need what is different. A box that is in
/// several of them at once gets all of their styles, one on top of the other:
/// [hovered], [focused], [pressed], [dragged], [selected], [scrolledUnder],
/// [error], [disabled], [hidden]. So if two of them have the same property, the
/// later one wins.
///
/// A state can have styles for states itself, for when both are true. Put it
/// into the later one of them:
///
/// ```dart
/// selected: Style(color: Colors.green, hovered: Style(color: Colors.lime)),
/// ```
@immutable
class Style with Diagnosticable {
  /// Creates a style. All of it is optional.
  const Style({
    this.width,
    this.height,
    this.minWidth,
    this.maxWidth,
    this.minHeight,
    this.maxHeight,
    this.margin,
    this.padding,
    this.selfAlignment,
    this.childAlignment,
    this.color,
    this.gradient,
    this.image,
    this.overlayColor,
    this.shape,
    this.side,
    this.shadows,
    this.insetShadows,
    this.outline,
    this.clipBehavior,
    this.opacity,
    this.backdropBlur,
    this.offset,
    this.offsetFraction,
    this.scale,
    this.turns,
    this.transformAlignment,
    this.textStyle,
    this.textAlign,
    this.mouseCursor,
    this.motion,
    this.painter,
    this.hovered,
    this.focused,
    this.pressed,
    this.dragged,
    this.selected,
    this.scrolledUnder,
    this.error,
    this.disabled,
    this.hidden,
  })  : _iconColor = null,
        _cut = null,
        _mix = null,
        _amounts = null;

  /// A style that takes each property from [value].
  Style._(
    T? Function<T extends Object>(StyleProperty<T> property) value, {
    this.hovered,
    this.focused,
    this.pressed,
    this.dragged,
    this.selected,
    this.scrolledUnder,
    this.error,
    this.disabled,
    this.hidden,
  })  : width = value(StyleProperty.width),
        height = value(StyleProperty.height),
        minWidth = value(StyleProperty.minWidth),
        maxWidth = value(StyleProperty.maxWidth),
        minHeight = value(StyleProperty.minHeight),
        maxHeight = value(StyleProperty.maxHeight),
        margin = value(StyleProperty.margin),
        padding = value(StyleProperty.padding),
        selfAlignment = value(StyleProperty.selfAlignment),
        childAlignment = value(StyleProperty.childAlignment),
        color = value(StyleProperty.color),
        gradient = value(StyleProperty.gradient),
        image = value(StyleProperty.image),
        overlayColor = value(StyleProperty.overlayColor),
        shape = value(StyleProperty.shape),
        side = value(StyleProperty.side),
        shadows = value(StyleProperty.shadows),
        insetShadows = value(StyleProperty.insetShadows),
        outline = value(StyleProperty.outline),
        clipBehavior = value(StyleProperty.clipBehavior),
        opacity = value(StyleProperty.opacity),
        backdropBlur = value(StyleProperty.backdropBlur),
        offset = value(StyleProperty.offset),
        offsetFraction = value(StyleProperty.offsetFraction),
        scale = value(StyleProperty.scale),
        turns = value(StyleProperty.turns),
        transformAlignment = value(StyleProperty.transformAlignment),
        textStyle = value(StyleProperty.textStyle),
        textAlign = value(StyleProperty.textAlign),
        mouseCursor = value(StyleProperty.mouseCursor),
        motion = value(StyleProperty.motion),
        painter = value(StyleProperty.painter),
        _iconColor = value(StyleProperty.iconColor),
        _cut = value(StyleProperty.cut),
        _mix = value(StyleProperty.mix),
        _amounts = value(StyleProperty.amounts);

  /// The [style] with everything on top that [over] has.
  ///
  /// Each new value replaces what can't be seen together with it. So a color
  /// also replaces a gradient, and the lines of a new shape replace a side.
  ///
  /// This is called for each box that is built, so all properties are written
  /// out here. A loop over them would take several times as long.
  Style._over(
    Style style,
    Style over, {
    required this.textStyle,
    this.hovered,
    this.focused,
    this.pressed,
    this.dragged,
    this.selected,
    this.scrolledUnder,
    this.error,
    this.disabled,
    this.hidden,
  })  : width = over.width ?? style.width,
        height = over.height ?? style.height,
        minWidth = over.minWidth ?? style.minWidth,
        maxWidth = over.maxWidth ?? style.maxWidth,
        minHeight = over.minHeight ?? style.minHeight,
        maxHeight = over.maxHeight ?? style.maxHeight,
        margin = over.margin ?? style.margin,
        padding = over.padding ?? style.padding,
        selfAlignment = over.selfAlignment ?? style.selfAlignment,
        childAlignment = over.childAlignment ?? style.childAlignment,
        color = over.color ?? style.color,
        gradient =
            over.gradient ?? (over.color == null ? style.gradient : null),
        image = over.image ?? style.image,
        overlayColor = over.overlayColor ?? style.overlayColor,
        shape = over.shape ?? style.shape,
        side = over.side ?? (hasLines(over.shape) ? null : style.side),
        shadows = over.shadows ?? style.shadows,
        insetShadows = over.insetShadows ?? style.insetShadows,
        outline = over.outline ?? style.outline,
        clipBehavior = over.clipBehavior ?? style.clipBehavior,
        opacity = over.opacity ?? style.opacity,
        backdropBlur = over.backdropBlur ?? style.backdropBlur,
        offset = over.offset ?? style.offset,
        offsetFraction = over.offsetFraction ?? style.offsetFraction,
        scale = over.scale ?? style.scale,
        turns = over.turns ?? style.turns,
        transformAlignment =
            over.transformAlignment ?? style.transformAlignment,
        textAlign = over.textAlign ?? style.textAlign,
        mouseCursor = over.mouseCursor ?? style.mouseCursor,
        motion = over.motion ?? style.motion,
        painter = over.painter ?? style.painter,
        _iconColor = over._iconColor ??
            (over.textStyle?.color == null ? style._iconColor : null),
        _cut = over._cut ?? (over.clipBehavior == null ? style._cut : null),
        _mix = over._mix ??
            (over.color == null && over.gradient == null && over.image == null
                ? style._mix
                : null),
        _amounts = over._amounts ?? style._amounts;

  /// Reads a style that was saved with [toJson], also with version 0.5 of this
  /// package.
  ///
  /// Version 0.5 could save sizes in percent, or as a part of the screen. This
  /// throws a [FormatException] for them, because a style only knows pixels.
  /// Only a width or a height of 100% becomes [double.infinity].
  factory Style.fromJson(Map<dynamic, dynamic> json) {
    final map = upgradeStyleJson(json);
    Style? state(String name) {
      final value = map[name];
      return value is Map ? Style.fromJson(value) : null;
    }

    return Style._(
      <T extends Object>(StyleProperty<T> property) =>
          property.read(map[property.name]),
      hovered: state('hovered'),
      focused: state('focused'),
      pressed: state('pressed'),
      dragged: state('dragged'),
      selected: state('selected'),
      scrolledUnder: state('scrolledUnder'),
      error: state('error'),
      disabled: state('disabled'),
      hidden: state('hidden'),
    );
  }

  /// How wide the box is.
  ///
  /// Without one, it is as wide as its content, or as its parent wants it. If
  /// it has no content, or a [childAlignment], it is as wide as it can be, like
  /// a [Container].
  ///
  /// With [double.infinity], it is also as wide as it can be, or as its content
  /// if there is no limit, such as in a [Row].
  ///
  /// With 0, nothing of it can be seen: the content is cut off instead of
  /// squeezed. So a box can close and open again.
  final double? width;

  /// How high the box is. See [width].
  final double? height;

  /// How wide the box is at least, also with a [width] of 0.
  final double? minWidth;

  /// How wide the box is at most.
  final double? maxWidth;

  /// How high the box is at least, also with a [height] of 0.
  final double? minHeight;

  /// How high the box is at most.
  final double? maxHeight;

  /// The empty space around the box.
  final EdgeInsetsGeometry? margin;

  /// The empty space between the edge of the box and its content.
  ///
  /// A border doesn't add to it. So if the border is wider than the padding, it
  /// covers a part of the content.
  final EdgeInsetsGeometry? padding;

  /// Where the box is in the space that its parent has for it. Without one, it
  /// is as large as its parent wants it, like a [Container].
  final AlignmentGeometry? selfAlignment;

  /// Where the content is in the box.
  ///
  /// This is the `alignment` of a [Container]: with one, the box fills all the
  /// space that there is, unless it has a [width] and a [height].
  final AlignmentGeometry? childAlignment;

  /// What the box is filled with.
  final Color? color;

  /// What the box is filled with, instead of the [color].
  ///
  /// In a style for a state, a [color] alone replaces the gradient.
  final Gradient? gradient;

  /// A picture on top of the [color] or the [gradient].
  final DecorationImage? image;

  /// A color on top of all of these, below the content.
  ///
  /// With a translucent black or white, a hovered or pressed box gets a little
  /// darker or lighter, whatever it is filled with.
  final Color? overlayColor;

  /// The outline of the box, which can be any shape of Flutter and of the
  /// package morphable_shape. Without one, it is a rectangle.
  ///
  /// It draws its own lines, if it has some and the style has no [side]. In a
  /// style for a state, a shape with lines replaces the [side].
  ///
  /// Taps outside of it go to what is behind the box, unless there is a part of
  /// the content that isn't cut off. See [clipBehavior].
  final ShapeBorder? shape;

  /// The border of the box, instead of the lines that the [shape] has.
  ///
  /// With a `DynamicBorderSide`, it can have a gradient, or be drawn only
  /// partly. It doesn't take any space, see [padding].
  final BorderSide? side;

  /// The shadows behind the box. A `ShapeShadow` can have a gradient.
  final List<BoxShadow>? shadows;

  /// The shadows on the inside of the box, below the content.
  final List<BoxShadow>? insetShadows;

  /// A line around the box, for example to show that it has the focus. It
  /// doesn't take any space.
  ///
  /// It is 2 pixels away from the [shape]. If the [side] is drawn on the
  /// outside, the outline is on top of it.
  final BorderSide? outline;

  /// Whether the content is cut off at the [shape] of the box.
  ///
  /// Without one, it isn't. Only while the box is still too small for its
  /// content, on the way to another size, it is cut off at the edges of a
  /// rectangle.
  final Clip? clipBehavior;

  /// How opaque the box and its content are, from 0 to 1.
  final double? opacity;

  /// How much of a blur there is on everything behind the box. This is the
  /// `sigma` of an `ImageFilter.blur`.
  ///
  /// It can only be seen if the box itself is translucent.
  final double? backdropBlur;

  /// How far the box is moved from its place, in pixels. Nothing around it
  /// moves.
  ///
  /// Not even the place where a [GestureDetector] around it gets taps. So put
  /// that into the box.
  final Offset? offset;

  /// How far the box is moved from its place, in addition to the [offset], as a
  /// part of its own size.
  ///
  /// With an `Offset(0, 1)`, it is as far below its place as it is high. So it
  /// can come in from the edge of the screen, no matter how large it is.
  final Offset? offsetFraction;

  /// How much larger the box is drawn. Nothing around it moves.
  final double? scale;

  /// How far the box is rotated clockwise. One turn is all the way around.
  final double? turns;

  /// Which point of the box stays at its place when it has a [scale] or
  /// [turns]. Without one, it is the center.
  final AlignmentGeometry? transformAlignment;

  /// What texts in the box look like. What it leaves out is taken from around
  /// the box, as usual.
  ///
  /// Icons get the color, too.
  final TextStyle? textStyle;

  /// How the lines of texts in the box are aligned.
  final TextAlign? textAlign;

  /// What a mouse looks like over the box.
  final MouseCursor? mouseCursor;

  /// How the box moves to this style. Without one, it is a
  /// [StyleMotion.spring].
  ///
  /// A style for a state has the one of the style around it, unless it has its
  /// own.
  final StyleMotion? motion;

  /// Draws what a style can't describe.
  final StylePainter? painter;

  /// What is different while a mouse is over the box.
  final Style? hovered;

  /// What is different while something in the box has the focus.
  final Style? focused;

  /// What is different while the box is held down.
  final Style? pressed;

  /// What is different while a finger drags the box.
  ///
  /// As long as it does, each change of the [offset] and the [offsetFraction]
  /// is there at once, and also that of the value for a [painter]. When the
  /// finger lets go of the box, that goes on with its speed, if it has to go
  /// somewhere else then.
  final Style? dragged;

  /// What is different while the box is selected.
  final Style? selected;

  /// What is different while something scrolls under the box, such as a page
  /// under an app bar.
  final Style? scrolledUnder;

  /// What is different while something is wrong.
  final Style? error;

  /// What is different while the box can't be used.
  final Style? disabled;

  /// What is different while the box is hidden.
  ///
  /// This is also what it looks like before it appears for the first time. So a
  /// box with a `hidden: Style(opacity: 0)` fades in, unless it has a
  /// `startsHidden: false`.
  final Style? hidden;

  /// The color of icons on the way between two styles. Without a text color,
  /// they have another one than the texts.
  final Color? _iconColor;

  /// How much of the content around the box is cut off, on the way between a
  /// style that does that and one that doesn't.
  final double? _cut;

  /// What the box is filled with on the way between two fills that need to be
  /// cross-faded.
  final Decoration? _mix;

  /// How hovered, pressed and so on it is. Only a [painter] needs it.
  final StyleAmounts? _amounts;

  /// This style with everything on top that [over] has.
  ///
  /// A [textStyle] and the styles for the states are merged, too.
  Style merge(Style? over) {
    if (over == null || identical(over, this)) return this;
    Style? state(Style? style, Style? over) =>
        style == null ? over : style.merge(over);
    return Style._over(
      this,
      over,
      textStyle: textStyle?.merge(over.textStyle) ?? over.textStyle,
      hovered: state(hovered, over.hovered),
      focused: state(focused, over.focused),
      pressed: state(pressed, over.pressed),
      dragged: state(dragged, over.dragged),
      selected: state(selected, over.selected),
      scrolledUnder: state(scrolledUnder, over.scrolledUnder),
      error: state(error, over.error),
      disabled: state(disabled, over.disabled),
      hidden: state(hidden, over.hidden),
    );
  }

  /// This style with these properties instead of its own.
  ///
  /// Unlike in [merge], a [textStyle] or a style for a state replaces all of
  /// the one that was there.
  Style copyWith({
    double? width,
    double? height,
    double? minWidth,
    double? maxWidth,
    double? minHeight,
    double? maxHeight,
    EdgeInsetsGeometry? margin,
    EdgeInsetsGeometry? padding,
    AlignmentGeometry? selfAlignment,
    AlignmentGeometry? childAlignment,
    Color? color,
    Gradient? gradient,
    DecorationImage? image,
    Color? overlayColor,
    ShapeBorder? shape,
    BorderSide? side,
    List<BoxShadow>? shadows,
    List<BoxShadow>? insetShadows,
    BorderSide? outline,
    Clip? clipBehavior,
    double? opacity,
    double? backdropBlur,
    Offset? offset,
    Offset? offsetFraction,
    double? scale,
    double? turns,
    AlignmentGeometry? transformAlignment,
    TextStyle? textStyle,
    TextAlign? textAlign,
    MouseCursor? mouseCursor,
    StyleMotion? motion,
    StylePainter? painter,
    Style? hovered,
    Style? focused,
    Style? pressed,
    Style? dragged,
    Style? selected,
    Style? scrolledUnder,
    Style? error,
    Style? disabled,
    Style? hidden,
  }) {
    final over = Style(
      width: width,
      height: height,
      minWidth: minWidth,
      maxWidth: maxWidth,
      minHeight: minHeight,
      maxHeight: maxHeight,
      margin: margin,
      padding: padding,
      selfAlignment: selfAlignment,
      childAlignment: childAlignment,
      color: color,
      gradient: gradient,
      image: image,
      overlayColor: overlayColor,
      shape: shape,
      side: side,
      shadows: shadows,
      insetShadows: insetShadows,
      outline: outline,
      clipBehavior: clipBehavior,
      opacity: opacity,
      backdropBlur: backdropBlur,
      offset: offset,
      offsetFraction: offsetFraction,
      scale: scale,
      turns: turns,
      transformAlignment: transformAlignment,
      textStyle: textStyle,
      textAlign: textAlign,
      mouseCursor: mouseCursor,
      motion: motion,
      painter: painter,
    );
    return Style._over(
      this,
      over,
      textStyle: textStyle ?? this.textStyle,
      hovered: hovered ?? this.hovered,
      focused: focused ?? this.focused,
      pressed: pressed ?? this.pressed,
      dragged: dragged ?? this.dragged,
      selected: selected ?? this.selected,
      scrolledUnder: scrolledUnder ?? this.scrolledUnder,
      error: error ?? this.error,
      disabled: disabled ?? this.disabled,
      hidden: hidden ?? this.hidden,
    );
  }

  /// What the box looks like in these [states].
  ///
  /// The result has no styles for states any more.
  Style resolve(Set<WidgetState> states, {bool hidden = false}) =>
      _merged(states, hidden)._withoutStates();

  Style _merged(Set<WidgetState> states, bool isHidden) {
    Style style = this;
    void add(WidgetState state, Style? over) {
      if (over != null && states.contains(state)) {
        style = style.merge(over._merged(states, isHidden));
      }
    }

    add(WidgetState.hovered, hovered);
    add(WidgetState.focused, focused);
    add(WidgetState.pressed, pressed);
    add(WidgetState.dragged, dragged);
    add(WidgetState.selected, selected);
    add(WidgetState.scrolledUnder, scrolledUnder);
    add(WidgetState.error, error);
    add(WidgetState.disabled, disabled);
    if (isHidden && hidden != null) {
      style = style.merge(hidden!._merged(states, isHidden));
    }
    return style;
  }

  Style _withoutStates() => _hasStates
      ? Style._over(this, const Style(), textStyle: textStyle)
      : this;

  bool get _hasStates =>
      hovered != null ||
      focused != null ||
      pressed != null ||
      dragged != null ||
      selected != null ||
      scrolledUnder != null ||
      error != null ||
      disabled != null ||
      hidden != null;

  List<Style?> get _states => [
        hovered, focused, pressed, dragged, selected, scrolledUnder, error, //
        disabled, hidden,
      ];

  /// The style on the way from [a] to [b].
  ///
  /// With a [t] of less than 0 or more than 1, the [width], the [height], the
  /// alignments, the [offset], the [offsetFraction], the [scale] and the
  /// [turns] go too far. Everything else stays between both styles.
  ///
  /// What only one of them has starts from what it is without it: an [opacity]
  /// from 1, and a [color] from a transparent one. If there is no such value,
  /// such as for a [width] or the size of a text, the result has the one of
  /// [b].
  ///
  /// The result has no styles for states. If they matter, [resolve] both styles
  /// first.
  static Style lerp(Style a, Style b, double t) {
    if (t == 0 || identical(a, b)) return a._withoutStates();
    if (t == 1) return b._withoutStates();
    return Style._(<T extends Object>(StyleProperty<T> property) =>
        property.lerp(a, b, t));
  }

  /// The style as a map that can be encoded as JSON. To read it, use
  /// [Style.fromJson].
  ///
  /// These can't be saved: a [painter], a [shape] or a [gradient] of your own,
  /// a shape for a text field, an [image] that is neither a [NetworkImage] nor
  /// an [AssetImage], the `foreground`, the `background` and the `locale` of a
  /// [textStyle], and a curve that is neither one of [Curves] nor a [Cubic].
  /// They are left out, and in debug mode, a message says so.
  ///
  /// Colors are saved as sRGB, and the headers of a [NetworkImage] never are,
  /// because they can contain a password.
  Map<String, dynamic> toJson() => {
        for (final property in StyleProperty.values)
          if (property.save(this) case final value?) property.name: value,
        if (hovered case final style?) 'hovered': style.toJson(),
        if (focused case final style?) 'focused': style.toJson(),
        if (pressed case final style?) 'pressed': style.toJson(),
        if (dragged case final style?) 'dragged': style.toJson(),
        if (selected case final style?) 'selected': style.toJson(),
        if (scrolledUnder case final style?) 'scrolledUnder': style.toJson(),
        if (error case final style?) 'error': style.toJson(),
        if (disabled case final style?) 'disabled': style.toJson(),
        if (hidden case final style?) 'hidden': style.toJson(),
      };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Style && _isSame(other) && listEquals(other._states, _states);

  @override
  int get hashCode => Object.hashAll([
        for (final property in StyleProperty.values) property.hash(this),
        ..._states,
      ]);

  @override
  void debugFillProperties(DiagnosticPropertiesBuilder properties) {
    super.debugFillProperties(properties);
    for (final property in StyleProperty.values) {
      if (property.isInternal) continue;
      properties.add(DiagnosticsProperty<Object>(
          property.name, property.of(this),
          defaultValue: null));
    }
    final names = [
      'hovered', 'focused', 'pressed', 'dragged', 'selected', //
      'scrolledUnder', 'error', 'disabled', 'hidden',
    ];
    for (final (index, state) in _states.indexed) {
      properties.add(
          DiagnosticsProperty<Style>(names[index], state, defaultValue: null));
    }
  }
}

/// The styles between two of them, for Flutter's own animation classes.
///
/// A `StyledContainer` doesn't need this. It moves to a new style by itself,
/// and follows an animation with `Keyframes`. It also knows how large its
/// content is, so it can move between a style with a width and one without.
/// This can't, see [Style.lerp].
class StyleTween extends Tween<Style> {
  /// Creates a tween. Both styles have to be there before it is used.
  StyleTween({super.begin, super.end});

  @override
  Style lerp(double t) => Style.lerp(begin!, end!, t);
}

/// What only the rest of this package needs to know about a [Style].
extension StyleInternals on Style {
  /// A style without any for states, that has this [value] for each property.
  static Style of(
          T? Function<T extends Object>(StyleProperty<T> property) value) =>
      Style._(value);

  // These are not a part of the API.
  Color? get ownIconColor => _iconColor;
  double? get ownCut => _cut;
  Decoration? get mix => _mix;
  StyleAmounts? get ownAmounts => _amounts;

  /// What the box is filled with, without the [Style.overlayColor].
  Decoration? get fill =>
      _mix ??
      (color == null && gradient == null && image == null
          ? null
          : BoxDecoration(
              color: gradient == null ? color : null,
              gradient: gradient,
              image: image));

  /// How much of the content around the box is cut off.
  ///
  /// This is 0 or 1, as [Style.clipBehavior] says, or something between on the
  /// way from one to the other.
  double get cut =>
      _cut ?? (clipBehavior == null || clipBehavior == Clip.none ? 0 : 1);

  /// How hovered, pressed and so on the box is.
  StyleAmounts get amounts => _amounts ?? const StyleAmounts();

  /// The same style for a box that is this much hovered, pressed and so on.
  Style withAmounts(StyleAmounts amounts) =>
      _with(StyleProperty.amounts, amounts);

  /// The same style with this [textStyle] instead of its own.
  Style withText(TextStyle? textStyle) =>
      _with(StyleProperty.textStyle, textStyle);

  /// The color of icons in the box, if it isn't the one that they have around
  /// it.
  Color? get iconColor => _iconColor ?? textStyle?.color;

  /// The same style with this [color] for icons.
  Style withIconColor(Color? color) => _with(StyleProperty.iconColor, color);

  /// The same style, but where the finger is in the [other] one. See
  /// [StyleSpeed.ofFinger].
  Style withFingerOf(Style other) {
    final style = _with(StyleProperty.offset, other.offset)
        ._with(StyleProperty.offsetFraction, other.offsetFraction);
    final value = other._amounts?.value;
    return value == null ? style : style.withAmounts(amounts.withValue(value));
  }

  Style _with(StyleProperty<Object> changed, Object? value) =>
      identical(changed.of(this), value)
          ? this
          : Style._(<T extends Object>(StyleProperty<T> property) =>
              property == changed ? value as T? : property.of(this));

  /// The same style, but with these [properties] of the [other] one, whether it
  /// has them or not. Everything that belongs to them comes along.
  Style replacing(Set<StyleProperty> properties, Style other) {
    const groups = [
      {
        StyleProperty.color, StyleProperty.gradient, //
        StyleProperty.image, StyleProperty.mix,
      },
      {StyleProperty.shape, StyleProperty.side},
      {StyleProperty.clipBehavior, StyleProperty.cut},
      {StyleProperty.textStyle, StyleProperty.iconColor},
    ];
    final all = {
      ...properties,
      for (final group in groups)
        if (group.any(properties.contains)) ...group,
    };
    return Style._(<T extends Object>(StyleProperty<T> property) =>
        property.of(all.contains(property) ? other : this));
  }

  /// The same style, but as far as it says where a box is, it is on the way to
  /// the [other] one.
  Style placedOnTheWayTo(Style other, double t) => t == 0
      ? this
      : Style._(<T extends Object>(StyleProperty<T> property) =>
          property.isInLayout
              ? property.lerp(this, other, t)
              : property.of(this));

  /// Only these [properties] of the style, together with everything that
  /// belongs to them.
  Style only(Set<StyleProperty> properties) =>
      const Style().replacing(properties, this);

  /// Whether a box looks the same with the [other] style.
  bool looksLike(Style other) =>
      identical(this, other) || _isSame(other, _visible);
  static final _visible = [
    for (final property in StyleProperty.values)
      if (property.isVisible) property,
  ];

  /// Whether the drawing of a box is the same with the [other] style, even if
  /// that moves or fades the box as a whole.
  bool isDrawnLike(Style other) =>
      identical(this, other) ||
      // A painter can make something out of everything in a style.
      _isSame(other, painter == null ? _drawn : _visible);
  static final _drawn = [
    for (final property in _visible)
      if (!property.isOfLayer && property != StyleProperty.amounts) property,
  ];

  /// Whether the box and its content are at the same place in the layout.
  bool isPlacedLike(Style other) =>
      identical(this, other) || _isSame(other, _ofPlace);
  static final _ofPlace = [
    for (final property in StyleProperty.values)
      if (property.isPlace) property,
  ];

  /// Whether both styles move and fade the box as a whole in the same way.
  bool isMovedLike(Style other) =>
      _ofLayer.every((property) => property.meansSame(this, other));
  static final _ofLayer = [
    for (final property in StyleProperty.values)
      if (property.isOfLayer) property,
  ];

  bool _isSame(Style other,
      [List<StyleProperty> properties = StyleProperty.values]) {
    // This is called often, and a loop is the fastest way.
    for (final property in properties) {
      if (!property.isSame(this, other)) return false;
    }
    return true;
  }

  /// Whether there is something to see of the box itself, and not only of its
  /// content.
  bool get isDrawn =>
      fill != null ||
      overlayColor != null ||
      shape != null ||
      side != null ||
      shadows != null ||
      insetShadows != null ||
      outline != null ||
      painter != null;

  /// Whether a [test] is true for this style, or for one that it has for a
  /// state.
  bool any(bool Function(Style style) test) =>
      test(this) || _states.any((state) => state != null && state.any(test));
}
