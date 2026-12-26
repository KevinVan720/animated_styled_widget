import 'dart:math';

import 'package:animated_styled_widget/animated_styled_widget.dart';
import 'package:animated_styled_widget/src/style.dart';
import 'package:animated_styled_widget/src/style_property.dart';
import 'package:animated_styled_widget/src/style_speed.dart';
import 'package:animated_styled_widget/src/style_way.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/all_properties.dart';
import 'support/random_style.dart';

void main() {
  final public = StyleProperty.values.where((property) => !property.isInternal);

  test('The tests know every property', () {
    expect(allProperties.keys, public.map((property) => property.name));
  });

  group('Every property and state', () {
    for (final MapEntry(key: name, value: (a, b))
        in {...allProperties, ...allStates}.entries) {
      test(name, () {
        // It is the only one that is there.
        for (final property in public) {
          expect(property.of(a), property.name == name ? isNotNull : isNull,
              reason: property.name);
        }

        // Two styles are only the same if they have the same value.
        expect(a, isNot(b));
        expect(a, isNot(const Style()));
        expect(const Style(), isNot(a));
        final copy = const Style().merge(a);
        expect(copy, isNot(same(a)));
        expect(copy, a);
        expect(copy.hashCode, a.hashCode);

        // The style on top wins, and what it leaves out stays.
        expect(a.merge(const Style()), a);
        expect(a.merge(null), same(a));
        if (allProperties.containsKey(name)) expect(a.merge(b), b);
        expect(everything().merge(b), isNot(everything()));

        // It is in the messages of errors and in the inspector.
        expect(a.toString(), contains('$name: '));
        expect(const Style().toString(), isNot(contains(name)));
      });
    }
  });

  test('copyWith takes all of them', () {
    for (final second in [false, true]) {
      final all = everything(second: second);
      final copy = const Style().copyWith(
        width: all.width,
        height: all.height,
        minWidth: all.minWidth,
        maxWidth: all.maxWidth,
        minHeight: all.minHeight,
        maxHeight: all.maxHeight,
        margin: all.margin,
        padding: all.padding,
        selfAlignment: all.selfAlignment,
        childAlignment: all.childAlignment,
        color: all.color,
        gradient: all.gradient,
        image: all.image,
        overlayColor: all.overlayColor,
        shape: all.shape,
        side: all.side,
        shadows: all.shadows,
        insetShadows: all.insetShadows,
        outline: all.outline,
        clipBehavior: all.clipBehavior,
        opacity: all.opacity,
        backdropBlur: all.backdropBlur,
        offset: all.offset,
        offsetFraction: all.offsetFraction,
        scale: all.scale,
        turns: all.turns,
        transformAlignment: all.transformAlignment,
        textStyle: all.textStyle,
        textAlign: all.textAlign,
        mouseCursor: all.mouseCursor,
        motion: all.motion,
        painter: all.painter,
        hovered: all.hovered,
        focused: all.focused,
        pressed: all.pressed,
        dragged: all.dragged,
        selected: all.selected,
        scrolledUnder: all.scrolledUnder,
        error: all.error,
        disabled: all.disabled,
        hidden: all.hidden,
      );
      expect(copy, all);
      expect(all.copyWith(), all);
    }
  });

  test('copyWith replaces all of a text style, or of a style for a state', () {
    const style = Style(
      textStyle: TextStyle(color: red, fontSize: 10),
      hovered: Style(color: red, width: 10),
      selected: Style(scale: 2),
    );
    expect(
        style.copyWith(
            textStyle: const TextStyle(fontSize: 20),
            hovered: const Style(width: 20)),
        const Style(
            textStyle: TextStyle(fontSize: 20),
            hovered: Style(width: 20),
            selected: Style(scale: 2)));
    // All of what a box is filled with is a single thing.
    expect(const Style(gradient: lines).copyWith(color: blue),
        const Style(color: blue));
  });

  group('Merging', () {
    test('joins text styles', () {
      const style = Style(textStyle: TextStyle(color: red, fontSize: 10));
      expect(style.merge(const Style(textStyle: TextStyle(fontSize: 20))),
          const Style(textStyle: TextStyle(color: red, fontSize: 20)));
    });

    test('joins the styles for a state', () {
      const style = Style(
          hovered: Style(color: red, width: 10, pressed: Style(height: 1)));
      expect(
          style.merge(const Style(
              hovered: Style(width: 20, pressed: Style(width: 2)),
              selected: Style(scale: 2))),
          const Style(
              hovered: Style(
                  color: red, width: 20, pressed: Style(width: 2, height: 1)),
              selected: Style(scale: 2)));
    });

    test('A color replaces a gradient, and not the other way around', () {
      const style = Style(color: red, gradient: lines);
      expect(style.merge(const Style(color: blue)), const Style(color: blue));
      expect(style.merge(const Style(color: blue, gradient: rings)),
          const Style(color: blue, gradient: rings));
      expect(style.merge(const Style(gradient: rings)),
          const Style(color: red, gradient: rings));
      // An overlay is on top of it.
      expect(style.merge(const Style(overlayColor: blue)).gradient, lines);
    });

    test('The border of a new shape replaces the side', () {
      const style = Style(side: BorderSide(color: red));
      const bordered = StadiumBorder(side: BorderSide(color: blue));
      expect(style.merge(const Style(shape: bordered)),
          const Style(shape: bordered));
      // Some have lines that aren't the same everywhere.
      const line = DynamicBorderSide(color: blue);
      for (final shape in const <ShapeBorder>[
        Border(left: line),
        Border.fromBorderSide(line),
        BorderDirectional(start: line),
        LinearBorder(side: line, bottom: LinearBorderEdge()),
        RoundedRectangleShapeBorder(
            borderSides: RectangleBorderSides.only(top: line)),
      ]) {
        expect(style.merge(Style(shape: shape)).side, isNull);
      }
      // These shapes have none.
      for (final shape in const <ShapeBorder>[
        StadiumBorder(), Border(), BorderDirectional(), //
        RoundedRectangleShapeBorder(),
      ]) {
        expect(style.merge(Style(shape: shape)).side, style.side);
      }
    });
  });

  group('States', () {
    const states = [
      WidgetState.hovered, WidgetState.focused, WidgetState.pressed, //
      WidgetState.dragged, WidgetState.selected, WidgetState.scrolledUnder,
      WidgetState.error, WidgetState.disabled,
    ];
    // Each of them has another width.
    final style = allStates.values
        .fold(const Style(width: 0), (all, pair) => all.merge(pair.$2));

    test('There is a style for each state of Flutter', () {
      expect(states, unorderedEquals(WidgetState.values));
    });

    test('Only the styles of the states that it is in count', () {
      expect(style.resolve({}).width, 0);
      for (final (index, state) in states.indexed) {
        expect(style.resolve({state}).width, index + 1, reason: '$state');
      }
      expect(style.resolve({}, hidden: true).width, 9);
    });

    test('The later one wins', () {
      for (final (index, state) in states.indexed) {
        for (final other in states.take(index)) {
          // In whichever order they come.
          expect(style.resolve({state, other}).width, index + 1);
          expect(style.resolve({other, state}).width, index + 1);
        }
      }
      expect(style.resolve({...states}, hidden: true).width, 9);
    });

    test('They only change what they have', () {
      const style = Style(
        width: 100,
        color: red,
        textStyle: TextStyle(fontSize: 10),
        hovered: Style(color: blue),
        disabled: Style(textStyle: TextStyle(color: red)),
      );
      expect(
          style.resolve({WidgetState.hovered, WidgetState.disabled}),
          const Style(
              width: 100,
              color: blue,
              textStyle: TextStyle(fontSize: 10, color: red)));
    });

    test('A state can have styles for other ones', () {
      const style = Style(
        color: red,
        hovered: Style(width: 1),
        selected: Style(
          color: blue,
          hovered: Style(width: 2, pressed: Style(height: 3)),
        ),
      );
      expect(style.resolve({WidgetState.hovered}),
          const Style(color: red, width: 1));
      expect(style.resolve({WidgetState.selected}), const Style(color: blue));
      expect(style.resolve({WidgetState.selected, WidgetState.hovered}),
          const Style(color: blue, width: 2));
      expect(
          style.resolve({
            WidgetState.selected, WidgetState.hovered, WidgetState.pressed, //
          }),
          const Style(color: blue, width: 2, height: 3));
    });

    test('The result has no states', () {
      expect(everything().resolve({}).hovered, isNull);
      for (final state in states) {
        final resolved = everything().resolve({state}, hidden: true);
        expect([
          resolved.hovered, resolved.focused, resolved.pressed, //
          resolved.selected, resolved.error, resolved.disabled,
          resolved.hidden,
        ], everyElement(isNull));
      }
      // Then there is nothing to do.
      const plain = Style(width: 1);
      expect(plain.resolve({WidgetState.hovered}), same(plain));
    });
  });

  group('Between two styles', () {
    final a = everything(), b = everything(second: true);
    Style plain(Style style) => style.resolve({});

    test('The ends are the styles themselves', () {
      expect(Style.lerp(a, b, 0), plain(a));
      expect(Style.lerp(a, b, 1), plain(b));
      expect(Style.lerp(a, a, 0.5), plain(a));
      expect(StyleTween(begin: a, end: b).transform(0), a);
      expect(StyleTween(begin: a, end: b).transform(1), b);
      expect(
          StyleTween(begin: a, end: b).transform(0.25), Style.lerp(a, b, 0.25));
    });

    test('Everything is half way', () {
      final half = Style.lerp(a, b, 0.5);
      expect(half.width, 20);
      expect(half.height, 21);
      expect(half.minWidth, 22);
      expect(half.maxWidth, 23);
      expect(half.minHeight, 24);
      expect(half.maxHeight, 25);
      expect(half.margin, const EdgeInsets.fromLTRB(2.5, 3, 3.5, 4));
      expect(half.padding, const EdgeInsets.fromLTRB(5.5, 6, 6.5, 7));
      expect(half.selfAlignment, const Alignment(-0.5, -0.5));
      expect(half.childAlignment, Alignment.center);
      expect(half.overlayColor, isSameColorAs(const Color(0x33808080)));
      expect(half.side, isA<BorderSide>().having((s) => s.width, 'width', 4));
      expect(half.outline, isA<BorderSide>().having((s) => s.width, 'w', 5));
      expect(half.shadows, hasLength(2));
      expect(half.shadows!.first.blurRadius, 1);
      expect(half.insetShadows!.single.offset, const Offset(1.5, 2));
      expect(half.opacity, 0.5);
      expect(half.backdropBlur, 4);
      expect(half.offset, const Offset(3, 6));
      expect(half.scale, 1);
      expect(half.turns, 0.25);
      expect(half.transformAlignment, Alignment.bottomCenter);
      expect(half.textStyle!.fontSize, 20);
      expect(half.shape, isA<MorphShapeBorder>());
      // What can't be mixed is there at once, or from the middle on.
      expect(half.mouseCursor, b.mouseCursor);
      expect(half.motion, b.motion);
      expect(Style.lerp(a, b, 0.49).textAlign, a.textAlign);
      expect(half.textAlign, b.textAlign);
      expect(half.clipBehavior, b.clipBehavior);
    });

    test('Only sizes and positions go too far', () {
      final below = Style.lerp(a, b, -0.5), above = Style.lerp(a, b, 1.5);
      expect((below.width, above.width), (0, 40));
      expect((below.height, above.height), (1, 41));
      expect((below.scale, above.scale), (0, 2));
      expect((below.turns, above.turns), (0, 0.5));
      expect((below.offset, above.offset),
          (const Offset(-1, -2), const Offset(7, 14)));
      expect(above.childAlignment, const Alignment(-2, 2));
      // A size can't be less than nothing.
      expect(Style.lerp(a, b, -5).width, 0);

      expect((below.opacity, above.opacity), (0.25, 0.75));
      expect((below.backdropBlur, above.backdropBlur), (2, 6));
      expect((below.minWidth, above.minWidth), (12, 32));
      expect((below.margin, above.margin), (a.margin, b.margin));
      expect(above.overlayColor, isSameColorAs(b.overlayColor!));
      expect(above.textStyle!.fontSize, 30);
      expect(above.side!.width, 6);
    });

    test('The box itself knows how it gets to a size of 0', () {
      final sizes = <(Style Function(double size), double? Function(Style))>[
        ((size) => Style(width: size), (style) => style.width),
        ((size) => Style(height: size), (style) => style.height),
        ((size) => Style(minWidth: size), (style) => style.minWidth),
        ((size) => Style(minHeight: size), (style) => style.minHeight),
        ((size) => Style(maxWidth: size), (style) => style.maxWidth),
        ((size) => Style(maxHeight: size), (style) => style.maxHeight),
      ];
      for (final (make, sizeOf) in sizes) {
        double? between(double a, double b) =>
            sizeOf(StyleWay(make(a), make(b)).at(0.25));
        expect(between(10, 20), 12.5);
        expect(between(20, 0), 0);
        expect(between(0, 20), 20);

        // 20 pixels less each second. A minimum or a maximum has no speed.
        final speed = StyleSpeed.between(make(30), make(10), 1);
        final hasSpeed = !speed.isNone;
        double? after(double size, double seconds) =>
            sizeOf(speed.after(make(size), seconds));
        expect(after(50, 0.5), hasSpeed ? 40 : 50);
        expect(after(50, 5), hasSpeed ? 0 : 50);
        expect(after(0, -1), 0);
        expect(after(double.infinity, 1), double.infinity);
      }
      // A length that is no size can be anything.
      final speed =
          StyleSpeed.between(const Style(scale: 3), const Style(scale: 1), 1);
      expect(speed.after(const Style(scale: 1), 2).scale, -3);
    });

    test('A box on its way has everything that has changed', () {
      final random = Random(3);
      for (int i = 0; i < 400; i++) {
        final a = randomStyle(random), other = randomStyle(random);
        // Most of the time, only a few properties change.
        final changes = random.nextDouble();
        final b = StyleInternals.of(
            <T extends Object>(StyleProperty<T> property) =>
                property.of(random.nextDouble() < changes ? other : a));
        final way = StyleWay(a, b);
        for (final t in [0.0, 0.3, 1.0, 1.2]) {
          final style = way.at(t);
          for (final property in StyleProperty.values) {
            expect(property.of(style), property.lerp(a, b, t),
                reason: '${property.name} at $t, from $a to $b');
          }
        }
      }
    });

    test('What only one of them has starts from what it is without it', () {
      const none = Style();
      Style half(Style style) => Style.lerp(none, style, 0.5);
      expect(half(const Style(margin: EdgeInsets.all(8))).margin,
          const EdgeInsets.all(4));
      expect(half(const Style(padding: EdgeInsets.all(8))).padding,
          const EdgeInsets.all(4));
      expect(half(const Style(opacity: 0)).opacity, 0.5);
      expect(half(const Style(scale: 2)).scale, 1.5);
      expect(half(const Style(turns: 1)).turns, 0.5);
      expect(half(const Style(backdropBlur: 8)).backdropBlur, 4);
      expect(
          half(const Style(offset: Offset(2, 4))).offset, const Offset(1, 2));
      expect(half(const Style(overlayColor: Color(0x80000000))).overlayColor!.a,
          closeTo(0.25, 0.01));
      expect(
          half(const Style(outline: BorderSide(width: 4))).outline!.width, 2);
      final shadow = half(const Style(
              shadows: [BoxShadow(offset: Offset(4, 0), blurRadius: 2)]))
          .shadows!
          .single;
      expect(shadow.offset, const Offset(2, 0));
      expect(shadow.color.a, closeTo(0.5, 0.01));
      // Only the box itself knows how large it is without a size.
      expect(half(const Style(width: 10)).width, 10);
      expect(Style.lerp(const Style(width: 10), none, 0.1).width, isNull);
      expect(half(const Style(width: double.infinity)).width, double.infinity);
      expect(
          half(const Style(childAlignment: Alignment.topLeft)).childAlignment,
          Alignment.topLeft);
    });

    test('A color that stays the same is exactly the same', () {
      const color = Color(0xFF1B1B1F);
      Style style(double size) => Style(
          width: size,
          color: color,
          textStyle: TextStyle(
              fontSize: size,
              color: color,
              backgroundColor: color,
              decorationColor: color,
              shadows: const [Shadow(color: color)]));
      for (int i = 1; i < 100; i++) {
        final Style(:width, :color, :textStyle) =
            Style.lerp(style(10), style(20), i / 100);
        expect(textStyle!.fontSize, width);
        expect(
            (color, textStyle), (style(width!).color, style(width).textStyle),
            reason: '$i');
      }
    });

    test('A shadow that appears already has its colors', () {
      const colors = [Color(0xFF0044CC), Color(0xFFFFCC00)];
      const shadow =
          ShapeShadow(blurRadius: 4, gradient: LinearGradient(colors: colors));
      for (final (a, b, t) in const [
        (Style(), Style(shadows: [shadow]), 0.25),
        (Style(shadows: [shadow]), Style(), 0.75),
      ]) {
        final between = Style.lerp(a, b, t).shadows!.single as ShapeShadow;
        expect(between.gradient!.colors,
            [for (final color in colors) color.withValues(alpha: 0.25)]);
      }
    });

    test('A border can belong to the shape or to the style', () {
      const shape =
          Style(shape: StadiumBorder(side: BorderSide(color: red, width: 2)));
      const own = Style(side: BorderSide(color: blue, width: 6));
      expect(Style.lerp(shape, own, 0.5).side!.width, 4);
      expect(Style.lerp(own, shape, 0.25).side!.width, 5);
      // A border that is only on one side fades instead.
      const line = Style(shape: Border(left: BorderSide(width: 6)));
      for (final between in [
        Style.lerp(own, line, 0.5),
        Style.lerp(line, own, 0.5),
      ]) {
        expect(between.side, isNull);
        expect(between.shape, isA<MorphShapeBorder>());
        // It finds its way back.
        expect(Style.lerp(between, own, 1), own);
        expect(Style.lerp(between, line, 0.5).side, isNull);
        expect(Style.lerp(between, own, 0.5).side, isNull);
      }
      // The shape does it alone if both have one.
      const other =
          Style(shape: StadiumBorder(side: BorderSide(color: red, width: 6)));
      final half = Style.lerp(shape, other, 0.5);
      expect(half.side, isNull);
      expect((half.shape! as StadiumBorder).side.width, 4);
    });

    test('Two shapes of the same kind stay of that kind', () {
      Style rounded(double radius) => Style(
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(radius)));
      expect(Style.lerp(rounded(2), rounded(6), 0.5), rounded(4));
      expect(
          Style.lerp(rounded(2), const Style(shape: CircleBorder()), 0.5).shape,
          isA<MorphShapeBorder>());
    });

    test('The fill goes from one to the other', () {
      Decoration fill(Style a, Style b, double t) => Style.lerp(a, b, t).fill!;
      const color = Style(color: red), other = Style(color: blue);
      expect((fill(color, other, 0.5) as BoxDecoration).color,
          isSameColorAs(Color.lerp(red, blue, 0.5)!));
      // A color and a gradient need no cross-fade.
      expect(
          (fill(color, const Style(gradient: lines), 0.5) as BoxDecoration)
              .gradient,
          isA<LinearGradient>());
      // A gradient hides the color below it, so that one can't shine through.
      expect(
          fill(const Style(color: blue, gradient: lines),
              const Style(color: red, gradient: lines), 0.5),
          const BoxDecoration(gradient: lines));
      expect(
          fill(const Style(gradient: lines), const Style(gradient: rings), 0.5),
          isNot(isA<BoxDecoration>()));
      expect(
          Style.lerp(const Style(), const Style(scale: 2), 0.5).fill, isNull);
      // On the way, any other fill can still go on top.
      final mix = Style.lerp(
          const Style(gradient: lines), const Style(gradient: rings), 0.5);
      expect(mix.merge(const Style(scale: 2)).fill, mix.fill);
      for (final MapEntry(key: name, value: (over, _))
          in allProperties.entries) {
        if (!const {'color', 'gradient', 'image'}.contains(name)) continue;
        expect(mix.merge(over).fill, isA<BoxDecoration>(), reason: name);
      }
    });

    test('A cut starts and stops little by little', () {
      const cut = Style(clipBehavior: Clip.antiAlias), none = Style();
      expect((cut.cut, none.cut), (1, 0));
      expect(const Style(clipBehavior: Clip.none).cut, 0);
      for (final t in [0.25, 0.75]) {
        expect(Style.lerp(none, cut, t).cut, t);
        expect(Style.lerp(cut, none, t).cut, 1 - t);
        expect(Style.lerp(cut, none, t).clipBehavior, Clip.antiAlias);
        expect(Style.lerp(none, cut, t).clipBehavior, Clip.antiAlias);
      }
      // Also if the way starts in the middle of another one.
      final half = Style.lerp(none, cut, 0.5);
      expect(Style.lerp(half, none, 0.5).cut, 0.25);
      expect(Style.lerp(half, cut, 0.5).cut, 0.75);
      expect(half.merge(none).cut, 0.5);
      expect(half.merge(cut).cut, 1);
    });

    test('Everything can go on from the middle', () {
      final half = Style.lerp(a, b, 0.5);
      for (final t in [-0.2, 0.0, 0.3, 1.0, 1.2]) {
        for (final style in [a, b, half, const Style()]) {
          Style.lerp(half, style, t);
          Style.lerp(style, half, t);
        }
      }
      expect(Style.lerp(half, b, 1), plain(b));
      expect(Style.lerp(half, half, 0.5), half);
    });
  });
}
