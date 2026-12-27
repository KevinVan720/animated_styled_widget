@TestOn('vm')
library;

import 'package:animated_styled_widget/animated_styled_widget.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/film.dart';
import 'support/painters.dart';

const red = Color(0xFFCC2200), blue = Color(0xFF0044CC);
const base = Style(
  color: Color(0xFFFFCC00),
  padding: EdgeInsets.all(8),
  motion: StyleMotion.curve(Duration(milliseconds: 400), Curves.linear),
);
const lines = LinearGradient(colors: [red, blue]);
const rings = RadialGradient(colors: [blue, red]);

/// Each property from nothing to something, from one value to another one, and
/// between kinds.
const pairs = <String, (Style, Style)>{
  'width: none > 120': (Style(), Style(width: 120)),
  'width: none > 20': (Style(), Style(width: 20)),
  'width: 60 > 120': (Style(width: 60), Style(width: 120)),
  'width: none > 0': (Style(), Style(width: 0)),
  'width: 120 > 0': (Style(width: 120), Style(width: 0)),
  'width: none > infinity': (Style(), Style(width: double.infinity)),
  'width: 60 > infinity': (Style(width: 60), Style(width: double.infinity)),
  'height: none > 60': (Style(), Style(height: 60)),
  'height: none > 0': (Style(), Style(height: 0)),
  'height: 60 > 0': (Style(height: 60), Style(height: 0)),
  'both: none > 0': (Style(), Style(width: 0, height: 0)),
  'minWidth: none > 120': (Style(), Style(minWidth: 120)),
  'maxWidth: none > 30': (Style(), Style(maxWidth: 30)),
  'maxHeight: none > 0': (Style(), Style(maxHeight: 0)),
  'minHeight: none > 70': (Style(), Style(minHeight: 70)),
  'margin: none > 40 on the left': (
    Style(),
    Style(margin: EdgeInsets.only(left: 40))
  ),
  'padding: 8 > 20': (Style(), Style(padding: EdgeInsets.all(20))),
  'padding: 8 > start 40': (
    Style(),
    Style(padding: EdgeInsetsDirectional.only(start: 40))
  ),
  'selfAlignment: none > right': (
    Style(),
    Style(selfAlignment: Alignment.centerRight)
  ),
  'selfAlignment: left > right': (
    Style(selfAlignment: Alignment.centerLeft),
    Style(selfAlignment: Alignment.bottomRight)
  ),
  'childAlignment: none > right': (
    Style(width: 120),
    Style(width: 120, childAlignment: Alignment.centerRight)
  ),
  'childAlignment: none > right, no size': (
    Style(),
    Style(childAlignment: Alignment.centerRight)
  ),
  'childAlignment: left > right': (
    Style(width: 120, childAlignment: Alignment.centerLeft),
    Style(width: 120, childAlignment: Alignment.centerRight)
  ),
  'width: closes in the middle': (
    Style(childAlignment: Alignment.center, width: 120),
    Style(childAlignment: Alignment.center, width: 0)
  ),
  'color: yellow > blue': (Style(), Style(color: blue)),
  'overlayColor: none > dark': (
    Style(),
    Style(overlayColor: Color(0x66000000))
  ),
  'gradient: none > lines': (Style(), Style(gradient: lines)),
  'gradient: lines > rings': (Style(gradient: lines), Style(gradient: rings)),
  'shape: box > star': (
    Style(width: 60, height: 60),
    Style(width: 60, height: 60, shape: StarBorder(points: 5))
  ),
  'shape: box > circle': (
    Style(width: 60, height: 60),
    Style(width: 60, height: 60, shape: CircleBorder())
  ),
  'shape: box > bubble': (
    Style(width: 60, height: 60),
    Style(width: 60, height: 60, shape: BubbleShapeBorder())
  ),
  'shape: box > line on the left': (
    Style(),
    Style(shape: Border(left: BorderSide(color: blue, width: 8)))
  ),
  'shape: line on the left > under it': (
    Style(shape: Border(left: BorderSide(color: blue, width: 8))),
    Style(shape: Border(bottom: BorderSide(color: red, width: 8)))
  ),
  'shape: box > line under it': (
    Style(),
    Style(
        shape: LinearBorder(
            side: BorderSide(color: blue, width: 8),
            bottom: LinearBorderEdge()))
  ),
  'side: none > 5': (Style(), Style(side: BorderSide(color: blue, width: 5))),
  'side: 5 > line on the left': (
    Style(side: BorderSide(color: red, width: 5)),
    Style(shape: Border(left: BorderSide(color: blue, width: 8)))
  ),
  'side: 5 > line under a star': (
    Style(side: BorderSide(color: red, width: 5), shape: StarBorder()),
    Style(
        shape: LinearBorder(
            side: BorderSide(color: blue, width: 8),
            bottom: LinearBorderEdge()))
  ),
  'side: gradient > line on the left': (
    Style(side: DynamicBorderSide(gradient: lines, width: 6)),
    Style(shape: Border(left: BorderSide(color: blue, width: 8)))
  ),
  'side: 5 inside > outside': (
    Style(side: BorderSide(color: blue, width: 5)),
    Style(side: BorderSide(color: blue, width: 5, strokeAlign: 1))
  ),
  'side: none > gradient': (
    Style(),
    Style(side: DynamicBorderSide(gradient: lines, width: 6))
  ),
  'side: of the shape > own': (
    Style(shape: StadiumBorder(side: BorderSide(color: red, width: 4))),
    Style(side: BorderSide(color: blue, width: 8))
  ),
  'shadows: none > one': (
    Style(),
    Style(shadows: [BoxShadow(color: Color(0xAA000000), offset: Offset(6, 6))])
  ),
  'shadows: one > two': (
    Style(shadows: [BoxShadow(color: Color(0xAA000000), offset: Offset(6, 6))]),
    Style(shadows: [
      BoxShadow(color: blue, offset: Offset(-6, 6)),
      BoxShadow(color: red, spreadRadius: 6)
    ])
  ),
  'insetShadows: none > one': (
    Style(),
    Style(insetShadows: [BoxShadow(blurRadius: 6, offset: Offset(4, 4))])
  ),
  'outline: none > 3': (
    Style(),
    Style(outline: BorderSide(color: blue, width: 3))
  ),
  'opacity: none > 0.2': (Style(), Style(opacity: 0.2)),
  'opacity: none > 0': (Style(), Style(opacity: 0)),
  'offset: none > 20': (Style(), Style(offset: Offset(20, 0))),
  'offsetFraction: none > a half': (
    Style(),
    Style(offsetFraction: Offset(0, 0.5))
  ),
  'offsetFraction: with another size': (
    Style(width: 40, offsetFraction: Offset(0.5, 0)),
    Style(width: 80, offsetFraction: Offset(-0.25, 0))
  ),
  'scale: none > 1.4': (Style(), Style(scale: 1.4)),
  'scale: none > 0': (Style(), Style(scale: 0)),
  'scale: from a corner': (
    Style(),
    Style(scale: 1.4, transformAlignment: Alignment.topLeft)
  ),
  'turns: none > 0.1': (Style(), Style(turns: 0.1)),
  'text: none > white': (
    Style(),
    Style(textStyle: TextStyle(color: Color(0xFFFFFFFF)))
  ),
  'text: red > blue': (
    Style(textStyle: TextStyle(color: red)),
    Style(textStyle: TextStyle(color: blue))
  ),
  'text: none > size 26': (Style(), Style(textStyle: TextStyle(fontSize: 26))),
  'text: size 15 > 26': (
    Style(textStyle: TextStyle(fontSize: 15)),
    Style(textStyle: TextStyle(fontSize: 26))
  ),
  'text: none > spacing 4': (
    Style(),
    Style(textStyle: TextStyle(letterSpacing: 4))
  ),
  'text: none > height 2': (Style(), Style(textStyle: TextStyle(height: 2))),
  'text: none > underline': (
    Style(),
    Style(textStyle: TextStyle(decoration: TextDecoration.underline))
  ),
  'text: none > shadow': (
    Style(),
    Style(textStyle: TextStyle(shadows: [Shadow(offset: Offset(4, 4))]))
  ),
  'text: none > background': (
    Style(),
    Style(textStyle: TextStyle(backgroundColor: red))
  ),
  'clip: none > circle': (
    Style(width: 60, height: 60, shape: CircleBorder()),
    Style(
        width: 60,
        height: 60,
        shape: CircleBorder(),
        clipBehavior: Clip.antiAlias)
  ),
  'clip: none > star in a wide box': (
    Style(width: 160, height: 40, shape: StarBorder(points: 5)),
    Style(
        width: 160,
        height: 40,
        shape: StarBorder(points: 5),
        clipBehavior: Clip.antiAlias)
  ),
  'clip: small circle > large': (
    Style(width: 10, height: 10, shape: CircleBorder()),
    Style(width: 80, height: 80, shape: CircleBorder())
  ),
  'clip: small bubble > large': (
    Style(width: 40, height: 10, shape: BubbleShapeBorder(arrowHeight: 20)),
    Style(width: 40, height: 80, shape: BubbleShapeBorder(arrowHeight: 20))
  ),
  'clip: closed star > open': (
    Style(width: 80, height: 0, shape: StarBorder()),
    Style(width: 80, height: 80, shape: StarBorder())
  ),
  'icon: none > red': (Style(), Style(textStyle: TextStyle(color: red))),
  'icon: red > blue': (
    Style(textStyle: TextStyle(color: red)),
    Style(textStyle: TextStyle(color: blue))
  ),
  'painter: none > brackets': (Style(), Style(painter: Brackets())),
  'painter: brackets > stripes': (
    Style(painter: Brackets()),
    Style(painter: Stripes(6))
  ),
  'painter: 4 stripes > 6': (
    Style(painter: Stripes(4)),
    Style(painter: Stripes(6))
  ),
};

/// What is in the box, if it isn't a text.
Widget childOf(String name) => switch (name.split(':').first) {
      // Something that is larger than the box, and draws around it.
      'clip' when name.contains('large') || name.contains('open') =>
        const ColoredBox(color: blue, child: SizedBox.expand()),
      'clip' => const OverflowBox(
          maxWidth: 180,
          maxHeight: 60,
          child: DecoratedBox(
              decoration: BoxDecoration(gradient: lines),
              child: SizedBox.expand())),
      'icon' => Builder(
          builder: (context) => ColoredBox(
              color: IconTheme.of(context).color ?? const Color(0xFF000000),
              child: const SizedBox.square(dimension: 30))),
      _ => const Text('Style'),
    };

/// These can't be in between. The size of the box still is.
const switches = <String, (Style, Style)>{
  'text: none > bold': (
    Style(),
    Style(textStyle: TextStyle(fontWeight: FontWeight.w900))
  ),
  'text: none > italic': (
    Style(),
    Style(textStyle: TextStyle(fontStyle: FontStyle.italic))
  ),
  'text: none > other font': (
    Style(),
    Style(textStyle: TextStyle(fontFamily: 'Condensed'))
  ),
};

void main() {
  _filmFadingLine();

  Future<double> shareOfOneFrame(
      WidgetTester tester, String name, Style from, Style to) async {
    final result = await film(
        tester,
        (step) => KeyedSubtree(
            key: ValueKey('$name $from'),
            child: StyledContainer(
                style: base.merge(step == 0 ? from : to),
                child: childOf(name))),
        size: const Size(180, 90),
        pixelRatio: 2);
    expect(result.change, greaterThan(50), reason: 'Nothing happens');
    return result.biggest.$1;
  }

  // The motion takes 25 frames, so one of them should be about 4% of it.
  for (final MapEntry(key: name, value: (a, b)) in pairs.entries) {
    testWidgets(name, (tester) async {
      await loadFonts(tester);
      // What sticks out of a shape is cut off from the outside to the inside.
      final most = name.startsWith('clip:') ? 0.25 : 0.11;
      expect(await shareOfOneFrame(tester, name, a, b), lessThan(most));
      expect(await shareOfOneFrame(tester, name, b, a), lessThan(most));
    });
  }

  for (final MapEntry(key: name, value: (a, b)) in switches.entries) {
    testWidgets('$name, which can only switch', (tester) async {
      await loadFonts(tester);
      await shareOfOneFrame(tester, name, a, b);
      // But the size of the box doesn't.
      final width = <double>[];
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(_box(a));
      await tester.pumpWidget(_box(b));
      for (int i = 0; i < 27; i++) {
        width.add(tester.getSize(find.byType(StyledContainer)).width);
        await tester.pump(const Duration(milliseconds: 16));
      }
      final whole = (width.last - width.first).abs();
      for (int i = 1; i < width.length; i++) {
        expect((width[i] - width[i - 1]).abs(), lessThan(0.18 * whole));
      }
    });
  }
}

/// The shape changes in every frame, so that nobody knows any more that its
/// morph comes from a line at the bottom.
void _filmFadingLine() =>
    testWidgets('A line at the bottom fades, even if nothing ever rests',
        (tester) async {
      final result = await film(
          tester,
          (step) => StyledContainer(
              style: Style(
                  width: 120,
                  height: 40,
                  side: step >= 9 ? const BorderSide(color: blue) : null,
                  shape: step == 0
                      ? const LinearBorder(
                          side: BorderSide(color: red, width: 12),
                          bottom: LinearBorderEdge())
                      : RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(step / 100)),
                  motion: base.motion)),
          steps: {for (int i = 0; i < 28; i++) i: i + 1},
          size: const Size(180, 90));
      expect(result.change, greaterThan(500), reason: 'Nothing happens');
      final (jump, frame) = result.jump;
      expect(jump, lessThan(2), reason: 'Frame $frame');
    });

Widget _box(Style style) => Directionality(
      textDirection: TextDirection.ltr,
      child: Center(
        child: StyledContainer(
            style: base
                .merge(const Style(textStyle: TextStyle(fontFamily: 'Roboto')))
                .merge(style),
            child: const Text('Style')),
      ),
    );
