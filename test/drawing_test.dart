import 'dart:async';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:animated_styled_widget/animated_styled_widget.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart' show Layer, OpacityLayer;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/box.dart';
import 'support/drawn_picture.dart';
import 'support/pixels.dart';

const red = Color(0xFFCC2200), blue = Color(0xFF0044CC);
const yellow = Color(0xFFFFCC00), glass = Color(0x8000AA66);

/// The same box, made of widgets that come with Flutter.
Widget reference(Style style, {Widget? child}) {
  final shape =
      (style.shape ?? const RoundedRectangleBorder()) as OutlinedBorder;
  final plain = shape.copyWith(side: BorderSide.none);
  final radians = (style.turns ?? 0) * 2 * pi;
  Widget box = Padding(
    padding: style.padding ?? EdgeInsets.zero,
    child: child,
  );
  if (style.overlayColor != null) {
    box = DecoratedBox(
        decoration: ShapeDecoration(shape: plain, color: style.overlayColor),
        child: box);
  }
  if ((style.clipBehavior ?? Clip.none) != Clip.none) {
    box = ClipPath(
        clipper:
            ShapeBorderClipper(shape: plain, textDirection: TextDirection.ltr),
        clipBehavior: style.clipBehavior!,
        child: box);
  }
  box = DecoratedBox(
    // Flutter would draw the border behind the content.
    decoration: ShapeDecoration(
        shape: plain,
        color: style.gradient == null ? style.color : null,
        gradient: style.gradient,
        shadows: style.shadows),
    child: DecoratedBox(
      position: DecorationPosition.foreground,
      decoration: ShapeDecoration(
          shape: shape.copyWith(side: style.side ?? shape.side)),
      child: box,
    ),
  );
  if (style.outline case final outline?) {
    box = DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: ShapeDecoration(
            shape: plain.copyWith(
                side: outline.copyWith(
                    // There are two pixels between them.
                    strokeAlign: 1 + 4 / outline.width))),
        child: box);
  }
  if (style.opacity case final opacity?) {
    box = Opacity(opacity: opacity, child: box);
  }
  if (style.backdropBlur case final blur?) {
    box = Stack(
      children: [
        Positioned.fill(
          child: ClipPath(
            clipper: ShapeBorderClipper(shape: plain),
            child: BackdropFilter(
                filter: ui.ImageFilter.blur(sigmaX: blur, sigmaY: blur),
                child: const SizedBox.expand()),
          ),
        ),
        box,
      ],
    );
  }
  return Transform.translate(
    offset: (style.offset ?? Offset.zero) +
        (style.offsetFraction ?? Offset.zero)
            .scale(style.width ?? 0, style.height ?? 0),
    child: Transform.scale(
      scale: style.scale ?? 1,
      alignment: style.transformAlignment ?? Alignment.center,
      child: Transform.rotate(
        angle: radians,
        alignment: (style.transformAlignment ?? Alignment.center) as Alignment,
        child: SizedBox(width: style.width, height: style.height, child: box),
      ),
    ),
  );
}

/// Something that sticks out of the box a bit, to show where it is cut off.
const content = OverflowBox(
    minWidth: 0,
    minHeight: 0,
    maxWidth: 90,
    maxHeight: 24,
    child: SizedBox(
        width: 90,
        height: 24,
        child: DecoratedBox(
            decoration: BoxDecoration(
                gradient: LinearGradient(colors: [yellow, glass])))));

Style randomStyle(Random random) {
  T? maybe<T>(List<T> values) =>
      random.nextBool() ? null : values[random.nextInt(values.length)];
  Color color() => const [red, blue, yellow, glass][random.nextInt(4)];
  double some(int most) => random.nextInt(most).toDouble();
  return Style(
    width: 40 + some(50),
    height: 30 + some(40),
    padding: maybe([EdgeInsets.fromLTRB(some(9), some(9), some(9), some(9))]),
    color: maybe([color()]),
    gradient: random.nextInt(3) > 0
        ? null
        : [
            LinearGradient(colors: [color(), color()]),
            RadialGradient(colors: [color(), color()]),
          ][random.nextInt(2)],
    shape: maybe([
      RoundedRectangleBorder(borderRadius: BorderRadius.circular(some(20))),
      const StadiumBorder(),
      const CircleBorder(),
      StadiumBorder(side: BorderSide(color: color(), width: 1 + some(5))),
      const BubbleShapeBorder(cornerRadius: 6),
      const StarShapeBorder(corners: 6),
    ]),
    side: maybe([
      BorderSide(color: color(), width: 1 + some(5), strokeAlign: some(3) - 1),
    ]),
    shadows: maybe([
      [
        BoxShadow(
            color: color(),
            offset: Offset(some(9), some(9)),
            blurRadius: some(5),
            spreadRadius: some(4)),
        BoxShadow(color: color(), offset: Offset(-some(9), 0)),
      ],
    ]),
    overlayColor: maybe([color().withValues(alpha: 0.3)]),
    outline: maybe([BorderSide(color: color(), width: 1 + some(4))]),
    clipBehavior: maybe([Clip.antiAlias, Clip.none]),
    opacity: maybe([0.4, 0.8, 1, 0]),
    offset: maybe([Offset(some(20) - 10, some(20) - 10)]),
    offsetFraction: maybe([Offset(some(4) / 20 - 0.1, some(4) / 20 - 0.1)]),
    scale: maybe([0.5 + random.nextDouble()]),
    turns: maybe([random.nextDouble()]),
    transformAlignment: maybe(const [Alignment.topLeft, Alignment(0.4, -0.2)]),
    motion: StyleMotion.none,
  );
}

void main() {
  for (int part = 0; part < 5; part++) {
    testWidgets('A box looks like one that is made of Flutter widgets, $part',
        (tester) async {
      final random = Random(part);
      for (int i = 0; i < 60; i++) {
        Style style = randomStyle(random);
        if (style.shape is MorphableShapeBorder) {
          // Another test looks at these outlines.
          style = style.copyWith(outline: BorderSide.none);
        }
        final mine = await pixelsOf(tester,
            StyledContainer(key: UniqueKey(), style: style, child: content));
        final theirs = await pixelsOf(tester, reference(style, child: content));
        // Only a few pixels at the edges may be different, or all of them by an
        // amount that nobody can see.
        final (count, worst) = mine.differenceTo(theirs);
        if (worst > 20) {
          expect(count, lessThan(150), reason: '$i worst $worst $style');
        }
      }
    });
  }

  testWidgets('An outline is always equally far from the shape',
      (tester) async {
    const start = Offset(30, 20), size = Size(100, 80);
    for (final shape in const <ShapeBorder>[
      RoundedRectangleBorder(),
      RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(9))),
      CircleBorder(),
      StadiumBorder(),
      StarBorder(),
      BeveledRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(20))),
      StarShapeBorder(corners: 5),
      BubbleShapeBorder(cornerRadius: 10),
      MorphShapeBorder(
          begin: CircleBorder(), end: StarShapeBorder(corners: 5), t: 0.5),
    ]) {
      final pixels = await pixelsOf(
          tester,
          StyledContainer(
              style: Style(
                  width: size.width,
                  height: size.height,
                  shape: shape,
                  outline: const BorderSide(color: red, width: 6),
                  motion: StyleMotion.none)));
      final path = shape.getOuterPath(start & size);
      final points = [
        for (final metric in path.computeMetrics())
          for (double at = 0; at < metric.length; at += 0.5)
            metric.getTangentForOffset(at)!.position,
      ];
      int wrong = 0, right = 0;
      for (int y = 0; y < pixels.height; y++) {
        for (int x = 0; x < pixels.width; x++) {
          final here = Offset(x + 0.5, y + 0.5);
          final distance = path.contains(here)
              ? 0.0
              : points.map((point) => (point - here).distance).reduce(min);
          // An edge between two pixels is neither the one nor the other.
          final isEdge = [2, 8].any((edge) => (distance - edge).abs() < 0.9);
          if (isEdge) continue;
          final isRed = pixels.at(x, y) == red;
          isRed == (distance > 2 && distance < 8) ? right++ : wrong++;
        }
      }
      expect(right, greaterThan(15000));
      expect(wrong, 0, reason: '$shape');
    }
  });

  testWidgets('What is behind it can be blurred', (tester) async {
    for (final shape in const [
      RoundedRectangleBorder(), CircleBorder(), StadiumBorder(), //
    ]) {
      for (final color in [null, glass]) {
        final style = Style(
            width: 90,
            height: 60,
            shape: shape,
            color: color,
            side: const BorderSide(color: red, width: 3),
            backdropBlur: 4,
            motion: StyleMotion.none);
        final mine = await pixelsOf(
            tester, StyledContainer(style: style, child: content));
        final theirs = await pixelsOf(tester, reference(style, child: content));
        expect(mine.differenceTo(theirs).$1, lessThan(60), reason: '$style');
        // The stripes are gone in the middle, and still there around it.
        final sharp = await pixelsOf(
            tester,
            StyledContainer(
                style: style.copyWith(backdropBlur: 0), child: content));
        expect(mine.differenceTo(sharp).$1, greaterThan(2000));
        expect(mine.at(4, 4), sharp.at(4, 4));
      }
    }
  });

  testWidgets('Half of a blur is there if half of the box is', (tester) async {
    // How far the colors in the middle of the box are from their average.
    Future<double> contrast(double opacity, {double blur = 6}) async {
      final pixels = await pixelsOf(
          tester,
          StyledContainer(
              style: Style(
                  width: 120,
                  height: 80,
                  backdropBlur: blur,
                  opacity: opacity,
                  motion: StyleMotion.none)));
      final row = [for (int x = 40; x < 120; x++) pixels.at(x, 60).r];
      final average = row.reduce((a, b) => a + b) / row.length;
      return row.fold(0.0, (sum, r) => sum + (r - average).abs()) / row.length;
    }

    final all = [
      for (final opacity in [0.0, 0.3, 0.6, 1.0]) await contrast(opacity)
    ];
    expect(all.first, greaterThan(0.2));
    for (int i = 1; i < all.length; i++) {
      expect(all[i], lessThan(all[i - 1]));
    }
    expect(all.last, lessThan(0.05));
    // A small one is there, too.
    expect(await contrast(1, blur: 0.9), lessThan(all.first - 0.01));
  });

  group('A box on its way', () {
    const motion =
        StyleMotion.curve(Duration(milliseconds: 100), Curves.linear);
    const plain = Style(width: 60, height: 40, color: yellow, motion: motion);
    final moves = {
      'an offset': plain.copyWith(offset: const Offset(20, 5)),
      'an offset by a part of itself':
          plain.copyWith(offsetFraction: const Offset(0.2, 0)),
      'a scale': plain.copyWith(scale: 1.4),
      'turns': plain.copyWith(
          turns: 0.2, transformAlignment: AlignmentDirectional.topStart),
      'an opacity': plain.copyWith(opacity: 0.4),
      'no opacity': plain.copyWith(opacity: 0),
      'all of that': plain.copyWith(
          offset: const Offset(20, 5), scale: 1.4, turns: 0.2, opacity: 0.4),
    };

    testWidgets('has a layer of its own, but only while it needs one',
        (tester) async {
      final color = plain.copyWith(color: red);
      final size = plain.copyWith(width: 80, height: 50);
      final blur = plain.copyWith(backdropBlur: 2);
      final box = find.byType(StyledContainer);
      bool hasLayer() => tester.renderObject(box).needsCompositing;
      for (final style in [...moves.values, blur, color, size]) {
        await pixelsOf(tester, const StyledContainer(style: plain));
        expect(hasLayer(), isFalse);
        for (final next in [style, plain]) {
          await pixelsOf(tester, StyledContainer(style: next));
          for (int i = 1; i < 10; i++) {
            await tester.pump(const Duration(milliseconds: 10));
            // Something around it that cuts it off has to know this, even if
            // the layer hardly changes anything yet. If the size changes, what
            // is around the box has to be drawn again anyway.
            expect(hasLayer(), style != size, reason: '$next, frame $i');
          }
          await tester.pump(const Duration(milliseconds: 10));
          final isTranslucent = next.opacity == 0.4 || next == blur;
          expect(hasLayer(), isTranslucent, reason: '$next');
        }
      }
    });

    testWidgets('does not draw anything again if it only moves or fades',
        (tester) async {
      int inside = 0, around = 0;
      const size = Size(60, 40);
      final content =
          CustomPaint(painter: _OnPaint(() => inside++), size: size);
      final neighbor =
          CustomPaint(painter: _OnPaint(() => around++), size: size);
      Future<Pixels> show(Style style) => pixelsOf(
          tester,
          Row(children: [
            StyledContainer(style: style, child: content),
            neighbor
          ]));
      for (final MapEntry(key: name, value: style) in moves.entries) {
        await show(plain);
        for (final next in [style, plain]) {
          await show(next);
          inside = around = 0;
          for (int i = 1; i < 10; i++) {
            await tester.pump(const Duration(milliseconds: 10));
          }
          expect((inside, around), (1, 1), reason: 'It has a layer for $name');
          await tester.pump(const Duration(milliseconds: 10));
          final isGone = next.opacity == 0;
          expect((inside, around), (isGone ? 1 : 2, 2),
              reason: 'It does not have one for $name any more');
          await tester.pump(const Duration(milliseconds: 10));
          expect(around, 2);
        }
      }

      // Everything else is only about the box itself.
      for (final color in [red, yellow]) {
        await show(plain.copyWith(color: color));
        inside = around = 0;
        for (int i = 1; i < 10; i++) {
          await tester.pump(const Duration(milliseconds: 10));
        }
        expect((inside, around), (9, 1));
        await tester.pump(const Duration(milliseconds: 10));
        expect(around, 2);
      }
    });

    // With a screen reader, there is one more layout when it starts.
    testWidgets('keeps the layer while something else moves it',
        semanticsEnabled: false, (tester) async {
      int inside = 0;
      final song = ValueNotifier(0.0);
      addTearDown(song.dispose);
      Widget box(double x, {bool isDragged = false}) => StyledContainer(
            style: plain.copyWith(offset: Offset(x, 0)),
            states: {if (isDragged) WidgetState.dragged},
            animations: [
              Keyframes(const [Style(), Style(turns: 0.25), Style()],
                  timeline: StyleTimeline.animation(song))
            ],
            child: CustomPaint(painter: _OnPaint(() => inside++)),
          );
      Future<void> show(Widget box) async {
        await tester.pumpWidget(page(box));
        // It can also stay where it is for a while.
        await tester.pump(const Duration(milliseconds: 200));
      }

      bool hasLayer() =>
          tester.renderObject(find.byType(StyledContainer)).needsCompositing;

      await show(box(0));
      expect(hasLayer(), isFalse);

      // A finger.
      await show(box(0, isDragged: true));
      await show(box(5, isDragged: true));
      inside = 0;
      for (final x in [10.0, 25.0, 25.0, -5.0]) {
        await show(box(x, isDragged: true));
        expect((hasLayer(), inside), (true, 0), reason: 'dragged to $x');
      }
      await show(box(40));
      expect(hasLayer(), isFalse);

      // A song.
      song.value = 0.1;
      await show(box(40));
      inside = 0;
      for (final progress in [0.2, 0.5, 0.5, 0.9]) {
        song.value = progress;
        await tester.pump(const Duration(milliseconds: 200));
        expect((hasLayer(), inside), (true, 0), reason: 'at $progress');
      }
      song.value = 1;
      await tester.pump(const Duration(milliseconds: 200));
      expect(hasLayer(), isFalse);
    });

    testWidgets('looks the same as without a layer', (tester) async {
      Widget box(Style style) => StyledContainer(
          style: style,
          child: const Text('Hello', style: TextStyle(color: red)));
      final looks = <(Style, Pixels)>[];
      for (final style in moves.values) {
        await tester.pumpWidget(const SizedBox());
        await pixelsOf(tester, box(plain));
        await pixelsOf(tester, box(style));
        for (int i = 1; i <= 10; i++) {
          await tester.pump(const Duration(milliseconds: 10));
          looks
              .add((Style.lerp(plain, style, i / 10), await pixelsNow(tester)));
        }
      }
      for (final (style, look) in looks) {
        await tester.pumpWidget(const SizedBox());
        final still = await pixelsOf(tester, box(style));
        expect(look.differenceTo(still).$2, lessThanOrEqualTo(2),
            reason: '$style');
      }
    });

    testWidgets('looks the same in what draws its children in its own way',
        (tester) async {
      final parents = <String, Widget Function(Widget box)>{
        // This one draws the item in the middle twice, but a layer can only be
        // in one place.
        'a wheel with a magnifier': (box) => ListWheelScrollView(
            itemExtent: 40,
            useMagnifier: true,
            magnification: 1.4,
            children: [box]),
        'a wheel that fades the others': (box) => ListWheelScrollView(
            itemExtent: 40,
            overAndUnderCenterOpacity: 0.5,
            children: [const SizedBox(), box]),
        // A canvas can't fade a layer.
        'a text that fades out': (box) => Text.rich(
            TextSpan(children: [
              const TextSpan(text: 'Ab '),
              WidgetSpan(child: box),
              const TextSpan(text: ' and more words'),
            ]),
            maxLines: 1,
            softWrap: false,
            overflow: TextOverflow.fade,
            style: const TextStyle(fontSize: 14, color: red)),
      };
      for (final MapEntry(key: name, value: parent) in parents.entries) {
        for (final style in [
          moves['an offset']!,
          moves['an opacity']!,
          plain.copyWith(color: red),
        ]) {
          Widget build(Style style) => parent(StyledContainer(style: style));
          await tester.pumpWidget(const SizedBox());
          await pixelsOf(tester, build(plain));
          await pixelsOf(tester, build(style));
          await tester.pump(const Duration(milliseconds: 50));
          final look = await pixelsNow(tester);
          await tester.pumpWidget(const SizedBox());
          final still =
              await pixelsOf(tester, build(Style.lerp(plain, style, 0.5)));
          expect(look.differenceTo(still).$2, lessThanOrEqualTo(2),
              reason: '$name, $style');
        }
      }
    });

    testWidgets('has no layer if many others are drawn again', (tester) async {
      Future<int> layers(int count, Style style) async {
        Widget boxes(Style style) => Directionality(
            textDirection: TextDirection.ltr,
            child: Wrap(children: [
              for (int i = 0; i < count; i++) StyledContainer(style: style)
            ]));
        await tester.pumpWidget(const SizedBox());
        await tester.pumpWidget(boxes(plain));
        await tester.pumpWidget(boxes(style));
        for (int i = 0; i < 3; i++) {
          await tester.pump(const Duration(milliseconds: 10));
        }
        return tester
            .renderObjectList(find.byType(StyledContainer))
            .where((box) => box.needsCompositing)
            .length;
      }

      final red = plain.copyWith(color: const Color(0xFFCC2200));
      expect(await layers(1, red), 1);
      expect(await layers(5, red), 5);
      expect(await layers(50, red), lessThan(10));
      expect(await layers(1, red), 1);
      // If nothing is drawn again, it is always worth it.
      expect(await layers(50, moves['an offset']!), 50);
    });

    testWidgets('can appear and disappear at once', (tester) async {
      final song = ValueNotifier(0.0);
      addTearDown(song.dispose);
      for (final blur in [0.0, 3.0]) {
        Widget box() => StyledContainer(
              key: UniqueKey(),
              style: Style(
                  width: 60, height: 40, color: glass, backdropBlur: blur),
              animations: [
                Keyframes(
                  const [
                    Style(opacity: 0, offset: Offset(-20, 0)),
                    Style(opacity: 0),
                    Style(),
                    Style(offset: Offset(20, 0)),
                  ],
                  timeline: StyleTimeline.animation(song),
                )
              ],
            );
        const progress = [
          0.1, 0.3, 0.7, 0.9, 0.2, 0.9, 0.5, 0.6, 0.8, 0.5, 0.1, 1.0, 0.0, //
          0.9, 0.4, 0.2, 0.7,
        ];
        final references = <Pixels>[];
        for (final value in progress) {
          song.value = value;
          references.add(await pixelsOf(tester, box()));
        }
        song.value = 0.4;
        await pixelsOf(tester, box());
        for (int i = 0; i < progress.length; i++) {
          song.value = progress[i];
          expect(tester.binding.hasScheduledFrame, isTrue);
          await tester.pump();
          final now = await pixelsNow(tester);
          expect(now.differenceTo(references[i]).$2, lessThanOrEqualTo(2),
              reason: 'at ${progress[i]}, step $i, with a blur of $blur');
        }
      }
    });
  });

  testWidgets('If it only fades, it does not draw its content again',
      (tester) async {
    int paints = 0;
    final painter = _OnPaint(() => paints++);
    // Without the boundary, the first frame could also be drawn because there
    // is a new layer.
    for (final content in [
      CustomPaint(painter: painter, size: const Size(60, 40)),
      RepaintBoundary(
          child: CustomPaint(painter: painter, size: const Size(60, 40))),
    ]) {
      const motion =
          StyleMotion.curve(Duration(milliseconds: 100), Curves.linear);
      Widget box(double opacity, {Color color = yellow}) => StyledContainer(
          style: Style(color: color, opacity: opacity, motion: motion),
          child: content);
      Future<Pixels> still(double opacity, {Color color = yellow}) async {
        await tester.pumpWidget(const SizedBox());
        return pixelsOf(tester, box(opacity, color: color));
      }

      await still(1);
      await pixelsOf(tester, box(0));
      paints = 0;
      final looks = <Pixels>[];
      late Layer layer;
      for (int i = 0; i < 9; i++) {
        await tester.pump(const Duration(milliseconds: 10));
        looks.add(await pixelsNow(tester));
        layer = tester.layers.whereType<OpacityLayer>().single;
      }
      expect(paints, lessThanOrEqualTo(1));
      await tester.pump(const Duration(milliseconds: 20));
      expect(tester.layers.whereType<OpacityLayer>(), isEmpty);
      expect(layer.debugDisposed, isTrue, reason: 'Nobody needs it any more');
      for (int i = 0; i < 9; i++) {
        final reference = await still(0.9 - i / 10);
        expect(looks[i].differenceTo(reference).$2, lessThanOrEqualTo(1));
      }

      // Together with something else, it draws all of it.
      await still(0.8);
      await pixelsOf(tester, box(0.4, color: red));
      await tester.pump(const Duration(milliseconds: 110));
      final now = await pixelsNow(tester);
      final reference = await still(0.4, color: red);
      expect(now.differenceTo(reference).$2, lessThanOrEqualTo(1));
    }
  });

  testWidgets('A picture knows how many pixels the screen has', (tester) async {
    final picture = _Asked();
    addTearDown(DrawnPicture.forgetPictures);
    await tester.pumpWidget(MediaQuery(
        data: const MediaQueryData(devicePixelRatio: 2.5),
        child: Directionality(
            textDirection: TextDirection.rtl,
            child: StyledContainer(
                style: Style(
                    width: 40,
                    height: 40,
                    image: DecorationImage(image: picture))))));
    expect(picture.asked, isNotEmpty);
    for (final configuration in picture.asked) {
      expect(configuration.devicePixelRatio, 2.5);
      expect(configuration.textDirection, TextDirection.rtl);
    }
  });

  group('An inner shadow', () {
    Future<Pixels> shadow(WidgetTester tester, BoxShadow shadow,
            {ShapeBorder? shape}) =>
        pixelsOf(
            tester,
            StyledContainer(
                style: Style(
                    width: 100,
                    height: 80,
                    color: yellow,
                    shape: shape,
                    insetShadows: [shadow],
                    motion: StyleMotion.none)));

    testWidgets('is as wide as it says on each side', (tester) async {
      // The box is from 30 to 130 and from 20 to 100.
      final moved = await shadow(
          tester, const BoxShadow(color: red, offset: Offset(6, 4)));
      expect([moved.at(33, 60), moved.at(35, 60), moved.at(37, 60)],
          [red, red, yellow]);
      expect([moved.at(80, 23), moved.at(80, 25)], [red, yellow]);
      expect([moved.at(128, 60), moved.at(80, 98)], [yellow, yellow]);
      final wide =
          await shadow(tester, const BoxShadow(color: red, spreadRadius: 5));
      for (final (x, y, dx, dy) in const [
        (30, 60, 1, 0), (129, 60, -1, 0), (80, 20, 0, 1), (80, 99, 0, -1), //
      ]) {
        expect(wide.at(x, y), red);
        expect(wide.at(x + 4 * dx, y + 4 * dy), red);
        expect(wide.at(x + 6 * dx, y + 6 * dy), yellow);
      }
      // A very wide one covers everything.
      final full =
          await shadow(tester, const BoxShadow(color: red, spreadRadius: 50));
      expect([full.at(80, 60), full.at(32, 22)], [red, red]);
    });

    testWidgets('stays in the shape', (tester) async {
      final pixels = await shadow(
          tester, const BoxShadow(color: red, blurRadius: 8, spreadRadius: 6),
          shape: const CircleBorder());
      // The circle is from 40 to 120.
      final outside = await pixelsOf(tester, const SizedBox());
      expect(pixels.at(34, 60), outside.at(34, 60));
      expect(pixels.at(42, 60).b, lessThan(0.1));
      expect(pixels.at(42, 60), isNot(yellow));
      expect(pixels.at(80, 60), yellow);
    });
  });

  testWidgets('A picture is cut off at the shape, and fades into a color',
      (tester) async {
    final picture = await DrawnPicture.create(
        tester, 4, 4, (canvas) => canvas.drawPaint(Paint()..color = blue));
    final decoration = DecorationImage(image: picture, fit: BoxFit.cover);
    Widget box(Style style) => StyledContainer(
        style: const Style(
                width: 100,
                height: 80,
                shape: CircleBorder(),
                motion: StyleMotion.curve(
                    Duration(milliseconds: 100), Curves.linear))
            .merge(style));
    await pixelsOf(tester, box(Style(image: decoration)));
    await tester.pump();
    final whole = await pixelsNow(tester);
    expect([whole.at(80, 60), whole.at(80, 22)], [blue, blue]);
    expect(whole.at(34, 24), isNot(blue));

    await pixelsOf(tester, box(const Style(color: red)));
    await tester.pump(const Duration(milliseconds: 50));
    final half = (await pixelsNow(tester)).at(80, 60);
    expect(half, isSameColorAs(Color.lerp(blue, red, 0.5)!, threshold: 0.02));
    await tester.pump(const Duration(milliseconds: 60));
    expect((await pixelsNow(tester)).at(80, 60), red);
  });

  testWidgets('A border with a gradient or a gap follows every shape',
      (tester) async {
    for (final shape in const [
      RoundedRectangleBorder(), CircleBorder(), StarBorder(), //
      BeveledRectangleBorder(), StarShapeBorder(corners: 5),
    ]) {
      final pixels = await pixelsOf(
          tester,
          StyledContainer(
              style: Style(
                  width: 100,
                  height: 80,
                  shape: shape,
                  side: const DynamicBorderSide(
                      width: 6, gradient: LinearGradient(colors: [red, blue])),
                  motion: StyleMotion.none)));
      int reds = 0, blues = 0;
      for (int y = 0; y < pixels.height; y++) {
        for (int x = 0; x < pixels.width; x++) {
          final color = pixels.at(x, y);
          if (color.r > 0.6 && color.b < 0.25) reds++;
          if (color.b > 0.6 && color.r < 0.25) blues++;
        }
      }

      expect(reds, greaterThan(50), reason: '$shape');
      expect(blues, greaterThan(50), reason: '$shape');
    }
  });

  group('A shape with lines of its own', () {
    const line = BorderSide(color: red, width: 6);
    const shapes = <ShapeBorder>[
      Border(left: line),
      Border(top: line, right: BorderSide(color: blue, width: 3)),
      Border.fromBorderSide(line),
      BorderDirectional(start: line, bottom: BorderSide(color: blue)),
      LinearBorder(side: line, bottom: LinearBorderEdge(size: 0.5)),
      RoundedRectangleShapeBorder(
          borderRadius: BorderRadius.all(Radius.circular(12)),
          borderSides: RectangleBorderSides.only(
              top: DynamicBorderSide(color: red, width: 6))),
      _Dashes(),
      _Dashes(side: line),
    ];
    const box =
        Style(width: 100, height: 70, color: yellow, motion: StyleMotion.none);

    testWidgets('draws them itself', (tester) async {
      for (final direction in TextDirection.values) {
        for (final shape in shapes) {
          final mine = await pixelsOf(
              tester, StyledContainer(style: box.merge(Style(shape: shape))),
              direction: direction);
          final theirs = await pixelsOf(
              tester,
              SizedBox(
                  width: 100,
                  height: 70,
                  // Flutter draws a line that is shorter than the box at the
                  // wrong place, unless the box has a canvas of its own.
                  child: RepaintBoundary(
                      child: DecoratedBox(
                          decoration:
                              ShapeDecoration(color: yellow, shape: shape)))),
              direction: direction);
          expect(mine.differenceTo(theirs).$1, lessThan(60), reason: '$shape');
        }
      }
    });

    testWidgets('loses them if the style has a side', (tester) async {
      for (final shape in shapes) {
        const side = BorderSide(color: blue, width: 4);
        final mine = await pixelsOf(tester,
            StyledContainer(style: box.merge(Style(shape: shape, side: side))));
        // There is a red one nowhere, and a blue one on each side.
        for (final (x, y) in const [(31, 60), (128, 60), (80, 26), (80, 93)]) {
          expect(mine.at(x, y), blue, reason: '$shape');
        }
        for (int i = 0; i < mine.data.length; i += 4) {
          final isRed = mine.data[i] == 0xCC && mine.data[i + 1] == 0x22;
          expect(isRed, isFalse, reason: '$shape');
        }
      }
    });
  });

  testWidgets('It can also cut its content off at the shape while it opens',
      (tester) async {
    for (final shape in const <ShapeBorder>[
      CircleBorder(),
      StadiumBorder(),
      StarBorder(points: 5),
      BubbleShapeBorder(cornerRadius: 8, arrowHeight: 20),
    ]) {
      Widget box(double size) => StyledContainer(
          key: ValueKey(shape),
          style: Style(
              width: size,
              height: size,
              color: yellow,
              shape: shape,
              clipBehavior: Clip.antiAlias,
              motion: const StyleMotion.curve(
                  Duration(milliseconds: 100), Curves.linear)),
          child: const ColoredBox(color: red, child: SizedBox.expand()));
      await pixelsOf(tester, box(0));
      await pixelsOf(tester, box(100));
      for (int i = 1; i <= 11; i++) {
        await tester.pump(const Duration(milliseconds: 10));
        final pixels = await pixelsNow(tester);
        final side = min(100.0, 10.0 * i);
        final path = shape.getOuterPath(Rect.fromCenter(
            center: const Offset(80, 60), width: side, height: side));
        int reds = 0;
        for (int y = 0; y < pixels.height; y++) {
          for (int x = 0; x < pixels.width; x++) {
            if (pixels.at(x, y) != red) continue;
            reds++;
            // Except for the edge.
            final isNear = [
              for (final dx in [-1.0, 0.5, 2.0])
                for (final dy in [-1.0, 0.5, 2.0])
                  path.contains(Offset(x + dx, y + dy)),
            ].contains(true);
            expect(isNear, isTrue, reason: '$shape $side: $x, $y');
          }
        }
        expect(reds, greaterThan(side * side / 12), reason: '$shape $side');
      }
    }
  });

  testWidgets('A box from right to left', (tester) async {
    const style = Style(
        width: 80,
        height: 60,
        color: red,
        shape: RoundedRectangleBorder(
            borderRadius:
                BorderRadiusDirectional.only(topStart: Radius.circular(30))),
        motion: StyleMotion.none);
    // The box is from 40 to 120 and from 30 to 90.
    final ltr = await pixelsOf(tester, const StyledContainer(style: style));
    expect((ltr.at(42, 32) == red, ltr.at(117, 32) == red), (false, true));
    final rtl = await pixelsOf(tester, const StyledContainer(style: style),
        direction: TextDirection.rtl);
    expect((rtl.at(42, 32) == red, rtl.at(117, 32) == red), (true, false));
  });
}

/// A border that somebody else has made. It draws its [side] in its own way.
class _Dashes extends OutlinedBorder {
  const _Dashes({super.side});
  @override
  OutlinedBorder copyWith({BorderSide? side}) =>
      _Dashes(side: side ?? this.side);
  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) =>
      Path()..addRect(rect);
  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) =>
      Path()..addRect(rect);
  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) {
    final paint = Paint()..color = side.color;
    for (double x = rect.left; x < rect.right; x += 20) {
      canvas.drawRect(Rect.fromLTWH(x, rect.top, 10, side.width + 2), paint);
    }
  }

  @override
  ShapeBorder scale(double t) => _Dashes(side: side.scale(t));
}

/// A picture that is never there, but remembers who has asked for it.
class _Asked extends ImageProvider<_Asked> {
  final asked = <ImageConfiguration>[];
  @override
  Future<_Asked> obtainKey(ImageConfiguration configuration) {
    asked.add(configuration);
    return SynchronousFuture(this);
  }

  @override
  ImageStreamCompleter loadImage(_Asked key, ImageDecoderCallback decode) =>
      OneFrameImageStreamCompleter(Completer<ImageInfo>().future);
}

/// Counts how often it draws.
class _OnPaint extends CustomPainter {
  const _OnPaint(this.onPaint);
  final VoidCallback onPaint;

  @override
  void paint(Canvas canvas, Size size) {
    onPaint();
    canvas.drawCircle(
        size.center(Offset.zero), size.shortestSide / 3, Paint()..color = blue);
  }

  @override
  bool shouldRepaint(_OnPaint oldDelegate) => false;
}
