import 'package:animated_styled_widget/src/box_geometry.dart';
import 'package:animated_styled_widget/src/style.dart';
import 'package:animated_styled_widget/src/style_property.dart';
import 'package:flutter/foundation.dart';

/// One of several styles that a box has to be laid out with to find out where
/// it is, and how much there is of it. The [kind] is what makes it different
/// from the others.
typedef StyleEnd = ({Style style, double share, int kind});

/// What a box looks like on the way between some styles.
///
/// A style can say that a box is halfway between a width of 100 and one of 200.
/// But none can say that it is halfway between 100 pixels and as wide as its
/// content. Only a box that has tried both can find that out. So this also
/// remembers what the box is between, as far as nothing else can say it.
@immutable
class Look {
  /// What a box looks like that has only this style.
  const Look(this.style) : _parts = const {};

  Look._(this.style, Iterable<(Style, double)> parts) : _parts = _byKind(parts);

  /// What the box looks like. If it is on the way to a size that isn't a
  /// number, or away from one, this has the one from the end of the way.
  final Style style;

  /// One style for each kind of place that the box is between, and how much
  /// there is of it. Empty if there is only one, because then the [style] says
  /// it all.
  final Map<int, (Style, double)> _parts;

  Iterable<(Style, double)> get _all =>
      _parts.isEmpty ? [(style, 1)] : _parts.values;

  /// All that can be of another kind. A margin or a padding can't: without one,
  /// it is 0.
  static const _places = [
    StyleProperty.width, StyleProperty.height, //
    StyleProperty.minWidth, StyleProperty.maxWidth,
    StyleProperty.minHeight, StyleProperty.maxHeight,
    StyleProperty.selfAlignment, StyleProperty.childAlignment,
  ];

  /// Only two values of the same kind can be mixed. The content of a closed box
  /// doesn't get smaller with it, so 0 is something else than any other number.
  static int _kindOf(Object? value) => switch (value) {
        null => 0,
        0 => 1,
        double.infinity => 2,
        _ => 3,
      };

  /// The kind of place that a [style] gives to a box. If two styles have the
  /// same one, each style between them says where the box is.
  static int kindOf(Style style) {
    int kind = 0;
    for (final property in _places) {
      kind = kind * 4 + _kindOf(property.of(style));
    }
    return kind;
  }

  static Map<int, (Style, double)> _byKind(Iterable<(Style, double)> parts) {
    final all = <int, (Style, double)>{};
    for (final (style, share) in parts) {
      final kind = kindOf(style);
      all[kind] = switch (all[kind]) {
        null => (style, share),
        (final other, final shareOfOther) => () {
            final sum = shareOfOther + share;
            // Something that bounces can have less than nothing of a style.
            final t = sum == 0 ? 0.0 : (share / sum).clamp(-1.0, 2.0);
            return (other.placedOnTheWayTo(style, t), sum);
          }(),
      };
    }
    return all.length < 2 ? const {} : all;
  }

  /// Whether both certainly look the same, because they have the very same
  /// style.
  bool isSameAs(Look other) =>
      identical(style, other.style) && _parts.isEmpty && other._parts.isEmpty;

  /// The same with a [frame] on top of it.
  Look merge(Style frame) => _parts.isEmpty
      ? Look(style.merge(frame))
      : Look._(style.merge(frame),
          [for (final (part, share) in _all) (part.merge(frame), share)]);

  /// The same, but with these [properties] of the [other] one.
  Look replacing(Set<StyleProperty> properties, Look other) {
    final all = style.replacing(properties, other.style);
    return _parts.isEmpty && other._parts.isEmpty
        ? Look(all)
        : Look._(all, [
            for (final (part, share) in _all)
              for (final (from, shareOfIt) in other._all)
                (part.replacing(properties, from), share * shareOfIt),
          ]);
  }

  /// The look on the way from [a] to [b], if [style] is the style there.
  static Look between(Look a, Look b, double t, Style style) {
    if (t == 0) return a;
    if (t == 1) return b;
    return a._parts.isEmpty &&
            b._parts.isEmpty &&
            kindOf(a.style) == kindOf(b.style)
        ? Look(style)
        : Look._(style, [
            for (final (part, share) in a._all) (part, share * (1 - t)),
            for (final (part, share) in b._all) (part, share * t),
          ]);
  }

  /// The styles that the box has to be laid out with, or null if [style] says
  /// where it is. They only differ in what can't be mixed.
  List<StyleEnd>? get ends {
    if (_parts.isEmpty) return null;
    final different = {
      for (final place in _places)
        if ({for (final (part, _) in _all) _kindOf(place.of(part))}.length > 1)
          place,
    };
    return [
      for (final MapEntry(key: kind, value: (part, share)) in _parts.entries)
        (style: style.replacing(different, part), share: share, kind: kind),
    ];
  }

  /// How much of it says nothing about this [property], from 0 to 1.
  double shareWithout(StyleProperty property) {
    double left = 0;
    for (final (part, share) in _all) {
      if (property.of(part) == null) left += share;
    }
    return left.clamp(0, 1);
  }

  /// Whether both put the box and its content at the same place in the layout.
  bool hasSameLayoutAs(Look other) =>
      haveSameLayout(style, other.style) &&
      _parts.length == other._parts.length &&
      _parts.entries.every((part) => switch (other._parts[part.key]) {
            null => false,
            (final style, final share) =>
              share == part.value.$2 && haveSameLayout(style, part.value.$1),
          });

  /// Whether a box looks the same with the [other] one.
  bool isLike(Look other) =>
      style.looksLike(other.style) && mapEquals(_parts, other._parts);
}
