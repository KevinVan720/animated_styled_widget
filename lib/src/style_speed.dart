import 'dart:math' show max;

import 'package:animated_styled_widget/src/style.dart';
import 'package:animated_styled_widget/src/style_property.dart';
import 'package:animated_styled_widget/src/style_way.dart';
import 'package:flutter/widgets.dart';

/// How fast a style changes in a second.
///
/// Only something like a size or a position has a speed that somebody can see.
/// A color doesn't.
@immutable
class StyleSpeed {
  const StyleSpeed._(this._speeds);

  /// The speed of a box that doesn't move.
  static const none = StyleSpeed._({});

  /// The speed on the way from [a] to [b], if a box would go as many [times]
  /// all of it in a second.
  static StyleSpeed between(Style a, Style b, double times) => StyleSpeed._({
        for (final property in StyleProperty.values)
          if (property.hasSpeed && !property.isSame(a, b))
            if (_minus(property.of(b) ?? property.unset,
                    property.of(a) ?? property.unset)
                case final way?)
              property: _times(way, times),
      });

  final Map<StyleProperty<Object>, Object> _speeds;

  /// Whether nothing moves.
  bool get isNone => _speeds.isEmpty;

  /// Whether this [property] moves.
  bool isIn(StyleProperty property) => _speeds.containsKey(property);

  /// How fast everything is that a finger can move: the offset, and the value
  /// for a painter.
  StyleSpeed get ofFinger => StyleSpeed._({
        for (final property in const [
          StyleProperty.offset, StyleProperty.offsetFraction, //
        ])
          if (_speeds[property] case final speed?) property: speed,
        if (_speeds[StyleProperty.amounts] case StyleAmounts(:final value)
            when value != 0)
          StyleProperty.amounts: StyleAmounts(value: value),
      });

  /// Both speeds together.
  StyleSpeed operator +(StyleSpeed other) => StyleSpeed._({
        ..._speeds,
        for (final MapEntry(key: property, :value) in other._speeds.entries)
          property: switch (_speeds[property]) {
            null => value,
            final own => _plus(own, value),
          },
      });

  /// This speed, but so many [times] as fast.
  StyleSpeed operator *(double times) => StyleSpeed._({
        for (final MapEntry(key: property, :value) in _speeds.entries)
          property: _times(value, times),
      });

  /// The [value] of a [property] after so many [seconds] with this speed.
  T? move<T extends Object>(
      StyleProperty<T> property, T? value, double seconds) {
    final speed = _speeds[property], start = value ?? property.unset;
    // A closed box stays closed, and one that is as large as it can be too.
    if (speed == null ||
        start == null ||
        property.isSize && (start == 0 || start == double.infinity)) {
      return value;
    }
    final moved = _plus(start, _times(speed, seconds));
    return switch (moved) {
      final double size when property.isSize => max(0.0, size),
      final EdgeInsetsGeometry insets =>
        insets.clamp(EdgeInsets.zero, EdgeInsetsGeometry.infinity),
      _ => moved,
    } as T;
  }

  /// The [style] after so many [seconds] with this speed.
  Style after(Style style, double seconds) =>
      StyleWay(style, style, speed: this).at(1, push: seconds);

  static Object? _minus(Object? a, Object? b) => switch ((a, b)) {
        // The box itself knows how it gets to a size that isn't a number.
        (final double a, final double b) when a.isFinite && b.isFinite => a - b,
        (final Offset a, final Offset b) => a - b,
        (final EdgeInsetsGeometry a, final EdgeInsetsGeometry b) =>
          a.subtract(b),
        (final AlignmentGeometry a, final AlignmentGeometry b) =>
          _fromMiddle(a).add(_fromMiddle(b) * -1),
        (final StyleAmounts a, final StyleAmounts b) => a + b * -1,
        _ => null,
      };

  /// The same [alignment], but not as a [FractionalOffset]. That one counts
  /// from a corner, so the way from one to another would look like a place.
  static AlignmentGeometry _fromMiddle(AlignmentGeometry alignment) =>
      switch (alignment) {
        FractionalOffset(:final x, :final y) => Alignment(x, y),
        _ => alignment,
      };

  static Object _plus(Object a, Object b) => switch ((a, b)) {
        (final double a, final double b) => a + b,
        (final Offset a, final Offset b) => a + b,
        (final EdgeInsetsGeometry a, final EdgeInsetsGeometry b) => a.add(b),
        (final AlignmentGeometry a, final AlignmentGeometry b) => a.add(b),
        (final StyleAmounts a, final StyleAmounts b) => a + b,
        _ => throw ArgumentError('$a, $b'),
      };

  static Object _times(Object a, double times) => switch (a) {
        final double a => a * times,
        final Offset a => a * times,
        final EdgeInsetsGeometry a => a * times,
        final AlignmentGeometry a => a * times,
        final StyleAmounts a => a * times,
        _ => throw ArgumentError('$a'),
      };
}
