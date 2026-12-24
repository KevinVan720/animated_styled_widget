import 'package:animated_styled_widget/animated_styled_widget.dart';
import 'package:animated_styled_widget/src/look.dart';
import 'package:animated_styled_widget/src/style_property.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Look between(Look a, Look b, double t) =>
      Look.between(a, b, t, Style.lerp(a.style, b.style, t));

  /// All that a box is between: what [of] each style it is, and how much there
  /// is of that.
  List<List<Object?>> ends(Look look, Object? Function(Style style) of) => [
        if (look.ends case final ends?)
          for (final (:style, :share, kind: _) in ends) [of(style), share],
      ];

  const narrow = Look(Style(width: 100)), wide = Look(Style(width: 200));
  const natural = Look(Style());

  test('Between two numbers, the style says it all', () {
    final look = between(narrow, wide, 0.25);
    expect(look.ends, isNull);
    expect(look.style.width, 125);
    expect(look.shareWithout(StyleProperty.width), 0);
  });

  test('Between a number and nothing, a box has two ends', () {
    final look = between(narrow, natural, 0.25);
    expect(ends(look, (style) => style.width), [
      [100, 0.75],
      [null, 0.25]
    ]);
    expect(look.shareWithout(StyleProperty.width), 0.25);
    expect(look.shareWithout(StyleProperty.height), 1);
  });

  test('At an end, there is nothing in between', () {
    expect(between(narrow, natural, 0), same(narrow));
    expect(between(narrow, natural, 1), same(natural));
  });

  test('Everything else is the same at both ends', () {
    final look = between(
        const Look(Style(
            width: 100, maxHeight: 10, padding: EdgeInsets.all(10), turns: 1)),
        const Look(Style(maxHeight: 50, padding: EdgeInsets.all(30), turns: 3)),
        0.25);
    expect(look.ends, hasLength(2));
    for (final (:style, share: _, kind: _) in look.ends!) {
      expect(style.maxHeight, 20);
      expect(style.padding, const EdgeInsets.all(15));
      expect(style.turns, 1.5);
    }
  });

  test('There is only one end for all numbers', () {
    // Half of it is 100 wide, a quarter 200, and the rest as wide as the
    // content.
    final look = between(narrow, between(wide, natural, 0.5), 0.5);
    expect(ends(look, (style) => style.width), [
      [closeTo(400 / 3, 1e-9), 0.75],
      [null, 0.25]
    ]);
    // So it doesn't matter in which order they come.
    final other = between(between(narrow, natural, 1 / 3), wide, 0.25);
    expect(ends(other, (style) => style.width), [
      [closeTo(400 / 3, 1e-9), 0.75],
      [null, closeTo(0.25, 1e-9)]
    ]);
  });

  test('What there is nothing of changes nothing', () {
    final look = between(narrow, natural, 0.25);
    for (final other in [wide, natural, const Look(Style(width: 0))]) {
      final next = between(look, look.merge(other.style), 0);
      expect(next.isLike(look), isTrue);
      expect(next.hasSameLayoutAs(look), isTrue);
    }
  });

  test('A closed box and one without an end are of another kind', () {
    for (final (a, b, isOther) in const [
      (Style(height: 0), Style(height: 50), true),
      (Style(height: 0), Style(), true),
      (Style(height: 0), Style(height: 0), false),
      (Style(width: double.infinity), Style(width: 50), true),
      (Style(width: double.infinity), Style(), true),
      (Style(childAlignment: Alignment.topLeft), Style(), true),
      (
        Style(selfAlignment: Alignment.topLeft),
        Style(selfAlignment: Alignment.center),
        false,
      ),
      (Style(minHeight: 10), Style(), true),
      (Style(margin: EdgeInsets.all(10)), Style(), false),
      (Style(padding: EdgeInsets.all(10)), Style(), false),
      (Style(textStyle: TextStyle(fontSize: 10)), Style(), false),
    ]) {
      expect(Look.kindOf(a) != Look.kindOf(b), isOther, reason: '$a, $b');
      expect(between(Look(a), Look(b), 0.5).ends != null, isOther,
          reason: '$a, $b');
    }
  });

  test('A frame on top of it can take away the difference', () {
    final look = between(narrow, natural, 0.25);
    expect(look.merge(const Style(width: 50)).ends, isNull);
    expect(look.merge(const Style(width: 50)).style.width, 50);
    // This is about something else.
    final higher = look.merge(const Style(height: 50));
    expect(ends(higher, (style) => (style.width, style.height)), [
      [(100, 50), 0.75],
      [(null, 50), 0.25]
    ]);
  });

  test('It can have some properties of another one', () {
    const other = Look(Style(width: 50, height: 60, turns: 1));
    final look = between(narrow, natural, 0.25);
    expect(look.replacing({StyleProperty.width}, other).ends, isNull);
    final same = look.replacing({StyleProperty.turns}, other);
    expect(same.style.turns, 1);
    expect(ends(same, (style) => (style.width, style.height)), [
      [(100, null), 0.75],
      [(null, null), 0.25]
    ]);
    // Both are between something.
    final both = look.replacing({StyleProperty.height},
        between(const Look(Style(height: 10)), natural, 0.5));
    expect(ends(both, (style) => (style.width, style.height)), [
      [(100, 10), 0.375], [(100, null), 0.375], //
      [(null, 10), 0.125], [(null, null), 0.125],
    ]);
  });

  test('It notices when only the shares are different', () {
    final look = between(narrow, natural, 0.25);
    final next = between(narrow, natural, 0.3);
    expect(next.style, look.style);
    expect(next.hasSameLayoutAs(look), isFalse);
    expect(next.isLike(look), isFalse);
    final other = between(wide, natural, 0.25);
    expect(other.style, look.style);
    expect(other.hasSameLayoutAs(look), isFalse);
    expect(other.isLike(look), isFalse);
    // This only makes a difference for the eyes.
    final red = look.merge(const Style(turns: 1));
    expect(red.hasSameLayoutAs(look), isTrue);
    expect(red.isLike(look), isFalse);
  });

  test('Something that bounces can have less than nothing of a style', () {
    final look = between(narrow, natural, -0.1);
    expect(ends(look, (style) => style.width), [
      [100, closeTo(1.1, 1e-9)],
      [null, closeTo(-0.1, 1e-9)]
    ]);
    expect(look.shareWithout(StyleProperty.width), 0);
  });
}
