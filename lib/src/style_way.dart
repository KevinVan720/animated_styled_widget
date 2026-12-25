import 'package:animated_styled_widget/src/style.dart';
import 'package:animated_styled_widget/src/style_property.dart';
import 'package:animated_styled_widget/src/style_speed.dart';

/// The way of a box from one style to another one.
///
/// It only finds out once which properties change. In each frame, it has
/// nothing to do for all the others.
class StyleWay {
  /// Creates the way from [begin] to [end]. The box can already have had a
  /// [speed] at the start.
  StyleWay(this.begin, this.end, {this.speed = StyleSpeed.none});

  /// The styles at both ends.
  final Style begin, end;
  final StyleSpeed speed;

  late final List<bool> _changes = [
    for (final property in StyleProperty.values)
      speed.isIn(property) || !property.staysSame(begin, end),
  ];

  /// The style of the box after a part [t] of the way.
  ///
  /// Unlike in [Style.lerp], a size is already the one of the [end] if the box
  /// is closed, or only as large as its content, with one of both styles. The
  /// box itself knows how it gets there.
  ///
  /// The [speed] has given it a [push], as if it had gone on like that for this
  /// many seconds.
  Style at(double t, {double push = 0}) =>
      StyleInternals.of(<T extends Object>(StyleProperty<T> property) {
        final end = property.of(this.end);
        if (!_changes[property.index]) return end;
        final value = property.isSize && (property.of(begin) == 0 || end == 0)
            ? end
            : property.lerp(begin, this.end, t);
        return push == 0 ? value : speed.move(property, value, push);
      });
}
