import 'package:flutter/rendering.dart';

/// A parent that knows itself what it does with a child that gets longer.
abstract interface class GrowingBoxParent {
  /// How far the child moves along this [axis] if it gets longer by [growth],
  /// and how much longer the parent gets itself.
  (double move, double growth) fitGrowingChild(double growth, Axis axis);
}

/// How far the start of a [box] moves along an [axis] if the box gets longer by
/// [growth], and nothing else changes.
///
/// In most places, it stays where it is. But a [Center] keeps the middle of the
/// box where it is, for example. And a list that starts at its end, such as a
/// chat, keeps its end there.
///
/// Flutter has no way to ask a parent for that. So this only knows its own ones
/// that align their children.
double moveOfGrowingBox(RenderBox box, double growth, Axis axis) {
  double move = 0;
  RenderBox child = box;
  while (growth.abs() > 1e-6) {
    final parent = child.parent;
    if (parent is! RenderBox || parent is RenderAbstractViewport) {
      return _isKeptAtEnd(child, axis) ? move - growth : move;
    }
    final (moved, grown) = parent is GrowingBoxParent
        ? (parent as GrowingBoxParent).fitGrowingChild(growth, axis)
        : _fit(parent, child, growth, axis);
    move += moved;
    growth = grown;
    child = parent;
  }
  return move;
}

/// Whether a scroll view keeps the end of a [child] where it is, and not its
/// start.
bool _isKeptAtEnd(RenderBox child, Axis axis) {
  switch (child.parent) {
    case RenderSliver(
        constraints: SliverConstraints(
          :final axisDirection,
          :final growthDirection
        )
      ):
      return axisDirectionToAxis(axisDirection) == axis &&
          axisDirectionIsReversed(applyGrowthDirectionToAxisDirection(
              axisDirection, growthDirection));
    case final RenderAbstractViewport view:
      double offsetOf(double place) => view
          .getOffsetToReveal(child, 0,
              rect: axis == Axis.horizontal
                  ? Rect.fromLTWH(place, 0, 0, 0)
                  : Rect.fromLTWH(0, place, 0, 0),
              axis: axis)
          .offset;
      return offsetOf(1) < offsetOf(0);
    case _:
      return false;
  }
}

/// What a [parent] does with a [child] that gets longer, see
/// [GrowingBoxParent.fitGrowingChild].
(double, double) _fit(
    RenderBox parent, RenderBox child, double growth, Axis axis) {
  final isWide = axis == Axis.horizontal;
  double lengthOf(RenderBox box) => isWide ? box.size.width : box.size.height;
  double middleOf(AlignmentGeometry alignment, TextDirection? textDirection) {
    final Alignment(:x, :y) = alignment.resolve(textDirection);
    return (1 + (isWide ? x : y)) / 2;
  }

  final BoxConstraints(:minWidth, :maxWidth, :minHeight, :maxHeight) =
      parent.constraints;
  final (least, most) = isWide ? (minWidth, maxWidth) : (minHeight, maxHeight);
  final length = lengthOf(parent), next = lengthOf(child) + growth;

  // How much of the space that is left is in front of the child, from 0 to 1.
  double share = 0;
  // How long the parent wants to be.
  double wanted = length + growth;
  switch (parent) {
    case RenderFlex() when parent.direction == axis:
      return _fitRow(parent, child, growth, least, most, lengthOf);
    case RenderFlex():
      share = switch (parent.crossAxisAlignment) {
        CrossAxisAlignment.center => 0.5,
        CrossAxisAlignment.end => 1,
        _ => 0,
      };
      if (_isFlipped(parent, axis)) share = 1 - share;
      wanted = _longest(parent, child, next, lengthOf);
    case RenderStack():
      share = middleOf(parent.alignment, parent.textDirection);
      final StackParentData(:isPositioned, :left, :top, :right, :bottom) =
          child.parentData! as StackParentData;
      if (isPositioned) {
        final (start, end) = isWide ? (left, right) : (top, bottom);
        if (start != null) share = 0;
        if (start == null && end != null) share = 1;
        wanted = length;
      } else {
        wanted = _longest(parent, child, next, lengthOf);
      }
    case RenderAligningShiftedBox():
      share = middleOf(parent.alignment, parent.textDirection);
      wanted = next;
      if (parent is RenderPositionedBox) {
        final factor = isWide ? parent.widthFactor : parent.heightFactor;
        wanted = factor == null && most.isFinite ? most : next * (factor ?? 1);
      }
  }
  final grown = wanted.clamp(least, most) - length;
  return ((grown - growth) * share, grown);
}

/// What a [row] that is between [least] and [most] long does with a [child] that
/// gets longer, see [GrowingBoxParent.fitGrowingChild].
(double, double) _fitRow(RenderFlex row, RenderBox child, double growth,
    double least, double most, double Function(RenderBox) lengthOf) {
  final length = lengthOf(row);
  // A column in a list is as long as its children, and it can have a lot of
  // them.
  if (most.isInfinite && length > least && length + growth >= least) {
    return (0, growth);
  }

  int count = 0, index = 0;
  double taken = row.spacing * (row.childCount - 1);
  // The children that share the space that the others leave. If they are
  // expanded, they also fill it.
  double flex = 0, expanded = 0, expandedBefore = 0;
  bool isShare = false;
  for (RenderBox? other = row.firstChild;
      other != null;
      other = row.childAfter(other)) {
    final data = other.parentData! as FlexParentData;
    final part = data.flex ?? 0;
    flex += part;
    if (other == child) {
      index = count;
      expandedBefore = expanded;
      isShare = part > 0;
    } else if (data.fit != FlexFit.loose) {
      expanded += part;
    }
    taken += lengthOf(other);
    count++;
  }

  // The expanded ones make room for the child, unless it has its own share.
  final lost = isShare || flex == 0 ? 0 : growth / flex;
  final more = growth - lost * expanded;
  final wanted = row.mainAxisSize == MainAxisSize.max && most.isFinite
      ? most
      : taken + more;
  final grown = wanted.clamp(least, most) - length;
  // How much of the space that is left is in front of the child, from 0 to 1.
  final share = switch (row.mainAxisAlignment) {
    MainAxisAlignment.end => 1.0,
    MainAxisAlignment.center => 0.5,
    MainAxisAlignment.spaceBetween when count > 1 => index / (count - 1),
    MainAxisAlignment.spaceAround => (index + 0.5) / count,
    MainAxisAlignment.spaceEvenly => (index + 1) / (count + 1),
    _ => 0.0,
  };
  final move = (grown - more) * share - lost * expandedBefore;
  return (
    _isFlipped(row, row.direction) ? grown - growth - move : move,
    grown,
  );
}

/// Whether a row or a column begins on its other side along this [axis].
bool _isFlipped(RenderFlex parent, Axis axis) => axis == Axis.horizontal
    ? parent.textDirection == TextDirection.rtl
    : parent.verticalDirection == VerticalDirection.up;

/// The length of the longest child that decides about the size of the [parent],
/// if that of the [child] is [next].
double _longest(
    ContainerRenderObjectMixin<RenderBox, ContainerBoxParentData<RenderBox>>
        parent,
    RenderBox child,
    double next,
    double Function(RenderBox) lengthOf) {
  double longest = next;
  final most = lengthOf(parent as RenderBox);
  for (RenderBox? other = parent.firstChild;
      other != null && longest < most;
      other = parent.childAfter(other)) {
    final isPart = other != child &&
        !(other.parentData is StackParentData &&
            (other.parentData! as StackParentData).isPositioned);
    if (isPart && lengthOf(other) > longest) longest = lengthOf(other);
  }
  return longest;
}
