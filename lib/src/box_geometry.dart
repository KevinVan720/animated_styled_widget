import 'dart:math' show max, min;

import 'package:animated_styled_widget/src/style.dart';
import 'package:flutter/rendering.dart';

/// Where a box and its content are.
class BoxGeometry {
  const BoxGeometry(this.space, this.box, this.content,
      [this.anchor = Alignment.center]);

  /// All the space that the box takes, with its margin, and with the room that
  /// it is aligned in.
  final Size space;

  /// Where the box is in this space.
  final Rect box;

  /// Where the content is in the box.
  final Rect content;

  /// Which point of the content stays where it is if the content turns out to
  /// be larger or smaller than that.
  final Alignment anchor;

  /// This geometry with a [share] of an [excess] on top of it.
  BoxGeometry plus(BoxGeometry excess, double share) => BoxGeometry(
        Size(max(0, space.width + excess.space.width * share),
            max(0, space.height + excess.space.height * share)),
        _plus(box, excess.box, share),
        _plus(content, excess.content, share),
        // With a FractionalOffset, the operators would do something else.
        Alignment(anchor.x + excess.anchor.x * share,
            anchor.y + excess.anchor.y * share),
      );

  /// What a box has too much of if it is so much wider and higher together with
  /// its content.
  static BoxGeometry growth(double width, double height) {
    final growth = Rect.fromLTWH(0, 0, width, height);
    return BoxGeometry(growth.size, growth, growth);
  }

  /// The same, but with only as much space as the [constraints] allow. What is
  /// in it gets larger or smaller together with it.
  BoxGeometry constrainedTo(BoxConstraints constraints) {
    final size = constraints.constrain(space);
    return size == space
        ? this
        : plus(growth(size.width - space.width, size.height - space.height), 1);
  }

  /// What the [other] geometry needs on top of it to become this one.
  BoxGeometry minus(BoxGeometry other) => BoxGeometry(
        Size(
            space.width - other.space.width, space.height - other.space.height),
        _minus(box, other.box),
        _minus(content, other.content),
        Alignment(anchor.x - other.anchor.x, anchor.y - other.anchor.y),
      );

  /// The sum of two excesses, each as many times as it says.
  static BoxGeometry sum(
          BoxGeometry a, double timesA, BoxGeometry b, double timesB) =>
      BoxGeometry(
          Size(a.space.width * timesA + b.space.width * timesB,
              a.space.height * timesA + b.space.height * timesB),
          _sum(a.box, timesA, b.box, timesB),
          _sum(a.content, timesA, b.content, timesB),
          Alignment(a.anchor.x * timesA + b.anchor.x * timesB,
              a.anchor.y * timesA + b.anchor.y * timesB));

  static Rect _sum(Rect a, double timesA, Rect b, double timesB) =>
      Rect.fromLTWH(
          a.left * timesA + b.left * timesB,
          a.top * timesA + b.top * timesB,
          a.width * timesA + b.width * timesB,
          a.height * timesA + b.height * timesB);

  /// This excess, with only a part of what the size of the box has too much of.
  BoxGeometry withPartOfSize(double x, double y) {
    // The space has just as much too much of it, unless it is always the same.
    double both(double a, double b) =>
        a * b <= 0 ? 0 : (a.abs() < b.abs() ? a : b);
    return BoxGeometry(
        Size(space.width - (1 - x) * both(space.width, box.width),
            space.height - (1 - y) * both(space.height, box.height)),
        Rect.fromLTWH(box.left, box.top, box.width * x, box.height * y),
        content,
        anchor);
  }

  /// No excess at all.
  static const none = BoxGeometry(Size.zero, Rect.zero, Rect.zero);

  /// The geometry on the way from [a] to [b].
  static BoxGeometry lerp(BoxGeometry a, BoxGeometry b, double t) =>
      a.plus(b.minus(a), t);

  /// Nothing is ever smaller than nothing, not even if it bounces.
  static Rect _plus(Rect rect, Rect excess, double share) => Rect.fromLTWH(
        rect.left + excess.left * share,
        rect.top + excess.top * share,
        max(0, rect.width + excess.width * share),
        max(0, rect.height + excess.height * share),
      );

  static Rect _minus(Rect a, Rect b) => Rect.fromLTWH(
      a.left - b.left, a.top - b.top, a.width - b.width, a.height - b.height);

  /// The most that anything here is away from where it is in the [other] one.
  double distanceTo(BoxGeometry other) => max(
      max(
          max((space.width - other.space.width).abs(),
              (space.height - other.space.height).abs()),
          max((anchor.x - other.anchor.x).abs(),
              (anchor.y - other.anchor.y).abs())),
      max(_distance(box, other.box), _distance(content, other.content)));

  static double _distance(Rect a, Rect b) => max(
      max((a.left - b.left).abs(), (a.top - b.top).abs()),
      max((a.width - b.width).abs(), (a.height - b.height).abs()));

  /// How much wider the box is than the [other] one, and how much higher.
  Offset changeFrom(BoxGeometry other) {
    double most(double a, double b) => a.abs() > b.abs() ? a : b;
    return Offset(
        most(space.width - other.space.width, box.width - other.box.width),
        most(space.height - other.space.height, box.height - other.box.height));
  }

  /// The geometry between [a] and [b] that is the closest to this one.
  BoxGeometry clampBetween(BoxGeometry a, BoxGeometry b) {
    double length(double x, double a, double b) =>
        x.clamp(min(a, b), max(a, b));
    Rect rect(Rect x, Rect a, Rect b) => Rect.fromLTWH(
        length(x.left, a.left, b.left),
        length(x.top, a.top, b.top),
        length(x.width, a.width, b.width),
        length(x.height, a.height, b.height));
    return BoxGeometry(
        rect(Offset.zero & space, Offset.zero & a.space, Offset.zero & b.space)
            .size,
        rect(box, a.box, b.box),
        rect(content, a.content, b.content),
        Alignment(length(anchor.x, a.anchor.x, b.anchor.x),
            length(anchor.y, a.anchor.y, b.anchor.y)));
  }

  /// Everything about the width from [x], and everything about the height from
  /// [y].
  static BoxGeometry join(BoxGeometry x, BoxGeometry y) {
    Rect rect(Rect x, Rect y) =>
        Rect.fromLTWH(x.left, y.top, x.width, y.height);
    return BoxGeometry(Size(x.space.width, y.space.height), rect(x.box, y.box),
        rect(x.content, y.content), Alignment(x.anchor.x, y.anchor.y));
  }

  /// Whether nobody could see it as an excess.
  bool get isNothing => distanceTo(none) < visible;

  /// Everything below this length can't be seen, in pixels.
  static const visible = 0.01;

  /// Whether there is nothing to see of a box with this [width] or height. The
  /// thinnest line that a screen can show is wider than that.
  static bool isClosed(double width) => width < 0.2;

  /// Below this size, a box fades when it opens or closes, in pixels.
  static const ajar = 8.0;

  /// Whether there is nothing to see of the box.
  bool get hasClosedBox => isClosed(box.width) || isClosed(box.height);
}

/// What a [Style] says about the place of a box and its content.
///
/// The result is the same as that of a [Container] with the same properties.
class BoxPlan {
  /// Creates the plan for a box with a [style] in a place with these
  /// [constraints].
  ///
  /// If the box is closed, its content still has the constraints that it has
  /// [kept] from the time when it was open.
  factory BoxPlan(
    Style style,
    BoxConstraints constraints, {
    required bool hasChild,
    required TextDirection? textDirection,
    BoxConstraints? kept,
  }) {
    final margin = _resolve(style.margin, textDirection);
    final padding = _resolve(style.padding, textDirection);
    final selfAlignment = style.selfAlignment?.resolve(textDirection);
    final childAlignment = style.childAlignment?.resolve(textDirection);

    BoxConstraints room = constraints.deflate(margin);
    if (selfAlignment != null) room = room.loosen();
    final wanted = _limits(style, room), limits = wanted.enforce(room);
    BoxConstraints inside(BoxConstraints limits) {
      final inside = limits.deflate(padding);
      return childAlignment == null ? inside : inside.loosen();
    }

    BoxConstraints forChild = inside(limits);
    bool closesWidth = false, closesHeight = false;
    if (wanted.maxWidth == 0 || wanted.maxHeight == 0) {
      final open = _limits(style, room, isOpen: true).enforce(room);
      bool closes(double wanted, double most, double open) =>
          wanted == 0 && most < BoxGeometry.ajar && most < open;
      closesWidth = closes(wanted.maxWidth, limits.maxWidth, open.maxWidth);
      closesHeight = closes(wanted.maxHeight, limits.maxHeight, open.maxHeight);
      final ifOpen = inside(open);
      final hidden = kept ??
          ifOpen.copyWith(
              maxWidth: min(ifOpen.maxWidth, _farEnough),
              maxHeight: min(ifOpen.maxHeight, _farEnough));
      forChild = BoxConstraints(
        minWidth: closesWidth ? hidden.minWidth : forChild.minWidth,
        maxWidth: closesWidth ? hidden.maxWidth : forChild.maxWidth,
        minHeight: closesHeight ? hidden.minHeight : forChild.minHeight,
        maxHeight: closesHeight ? hidden.maxHeight : forChild.maxHeight,
      );
    }
    return BoxPlan._(
      style: style,
      textDirection: textDirection,
      kept: kept,
      constraints: constraints,
      margin: margin,
      padding: padding,
      selfAlignment: selfAlignment,
      childAlignment: childAlignment,
      anchor: childAlignment ??
          (textDirection == TextDirection.rtl
              ? Alignment.topRight
              : Alignment.topLeft),
      limits: limits,
      forChild: forChild,
      closesWidth: closesWidth,
      closesHeight: closesHeight,
      hasChild: hasChild,
    );
  }

  BoxPlan._({
    required Style style,
    required TextDirection? textDirection,
    required BoxConstraints? kept,
    required this.constraints,
    required this.margin,
    required this.padding,
    required this.selfAlignment,
    required this.childAlignment,
    required this.anchor,
    required this.limits,
    required this.forChild,
    required this.closesWidth,
    required this.closesHeight,
    required this.hasChild,
  })  : _style = style,
        _textDirection = textDirection,
        _kept = kept;

  final Style _style;
  final TextDirection? _textDirection;
  final BoxConstraints? _kept;

  /// Whether this is what comes out if somebody makes a plan with all of this.
  bool isFor(
    Style style,
    BoxConstraints constraints, {
    required bool hasChild,
    required TextDirection? textDirection,
    BoxConstraints? kept,
  }) =>
      identical(style, _style) &&
      constraints == this.constraints &&
      hasChild == this.hasChild &&
      textDirection == _textDirection &&
      (!closes || kept == _kept);

  /// How much space the content of a box gets that was never open, if there
  /// would be no end to it. A list can't do without one. This is about a
  /// screen.
  static const _farEnough = 1000.0;

  final BoxConstraints constraints;
  final EdgeInsets margin, padding;
  final Alignment? selfAlignment, childAlignment;

  /// See [BoxGeometry.anchor].
  final Alignment anchor;

  /// How large the box can be.
  final BoxConstraints limits;

  /// What the content is told. A closed box doesn't squeeze it, but cuts it
  /// off.
  final BoxConstraints forChild;

  /// Whether the style closes the box in this direction, so that nobody can see
  /// its content.
  ///
  /// This is also true if its parent keeps it open by a few pixels. A box
  /// around it does that for a moment when it bounces.
  final bool closesWidth, closesHeight;
  bool get closes => closesWidth || closesHeight;

  final bool hasChild;

  /// A box that places its content is as large as it can be, and so is an empty
  /// one.
  bool get _fills => !hasChild || childAlignment != null;
  bool get fillsWidth =>
      (_fills || _style.width == double.infinity) && limits.hasBoundedWidth;
  bool get fillsHeight =>
      (_fills || _style.height == double.infinity) && limits.hasBoundedHeight;

  /// Whether the style itself says how wide or how high the box is.
  bool get givesWidth => _style.width?.isFinite ?? false;
  bool get givesHeight => _style.height?.isFinite ?? false;

  /// Whether the box has the same size with any content.
  bool get isGiven =>
      !hasChild ||
      (fillsWidth || limits.hasTightWidth) &&
          (fillsHeight || limits.hasTightHeight);

  /// Where everything is with a [content] of this size.
  BoxGeometry place(Size content) {
    final wanted = padding.inflateSize(content);
    final size = limits.constrain(Size(
      fillsWidth ? limits.maxWidth : wanted.width,
      fillsHeight ? limits.maxHeight : wanted.height,
    ));

    final outside = margin.inflateSize(size), place = selfAlignment;
    final space = constraints.constrain(place == null
        ? outside
        : Size(
            constraints.hasBoundedWidth ? constraints.maxWidth : outside.width,
            constraints.hasBoundedHeight
                ? constraints.maxHeight
                : outside.height,
          ));
    final box = place == null
        ? margin.topLeft & size
        : place.inscribe(size, margin.deflateRect(Offset.zero & space));
    return BoxGeometry(space, box, placeContent(content, size), anchor);
  }

  /// Where a [content] of this size is in a [box] of this size.
  Rect placeContent(Size content, Size box) =>
      anchor.inscribe(content, padding.deflateRect(Offset.zero & box));

  /// If it counts as [isOpen], a size of 0 is no limit.
  static BoxConstraints _limits(Style style, BoxConstraints room,
      {bool isOpen = false}) {
    if (style.width == null &&
        style.height == null &&
        style.minWidth == null &&
        style.maxWidth == null &&
        style.minHeight == null &&
        style.maxHeight == null) {
      return const BoxConstraints();
    }
    double? size(double? size) => size == 0 && isOpen ? null : size;
    // Nothing can be as large as a room without an end.
    double? length(double? length, double most) =>
        length == double.infinity && most == double.infinity
            ? null
            : size(length);
    final minWidth = style.minWidth ?? 0, minHeight = style.minHeight ?? 0;
    return BoxConstraints(
      minWidth: minWidth,
      maxWidth: max(minWidth, size(style.maxWidth) ?? double.infinity),
      minHeight: minHeight,
      maxHeight: max(minHeight, size(style.maxHeight) ?? double.infinity),
    ).tighten(
      width: length(style.width, room.maxWidth),
      height: length(style.height, room.maxHeight),
    );
  }

  /// How wide or high the box is if its content is as large as [ofContent]
  /// tells for the space that is left for it in the other direction.
  static double intrinsicSize(
    Style style,
    Axis axis,
    double extent,
    TextDirection? textDirection,
    double Function(double extent) ofContent,
  ) {
    final margin = _resolve(style.margin, textDirection);
    final padding = _resolve(style.padding, textDirection);
    final limits = _limits(style, const BoxConstraints());
    final isWide = axis == Axis.horizontal;
    double constrain(double size) =>
        isWide ? limits.constrainWidth(size) : limits.constrainHeight(size);

    final around = isWide ? margin.horizontal : margin.vertical;
    if (isWide ? limits.hasTightWidth : limits.hasTightHeight) {
      return around + constrain(0);
    }
    final outside = isWide ? margin.vertical : margin.horizontal;
    final inside = isWide ? padding.vertical : padding.horizontal;
    final room = max(0.0, extent - outside);
    final left =
        (isWide ? limits.constrainHeight(room) : limits.constrainWidth(room)) -
            inside;
    return around +
        constrain((isWide ? padding.horizontal : padding.vertical) +
            ofContent(max(0, left)));
  }

  static EdgeInsets _resolve(
      EdgeInsetsGeometry? insets, TextDirection? textDirection) {
    if (insets == null) return EdgeInsets.zero;
    assert(insets.isNonNegative, 'A margin or a padding can not be negative.');
    return insets.resolve(textDirection);
  }
}

/// Whether two styles put a box and its content at the same place in the
/// layout.
bool haveSameLayout(Style a, Style b) =>
    a.width == b.width &&
    a.height == b.height &&
    a.minWidth == b.minWidth &&
    a.maxWidth == b.maxWidth &&
    a.minHeight == b.minHeight &&
    a.maxHeight == b.maxHeight &&
    a.margin == b.margin &&
    a.padding == b.padding &&
    a.selfAlignment == b.selfAlignment &&
    a.childAlignment == b.childAlignment;
