import 'dart:math' show max, min, sin;

import 'package:animated_styled_widget/animated_styled_widget.dart';
import 'package:animated_styled_widget/src/box_clock.dart';
import 'package:animated_styled_widget/src/box_geometry.dart';
import 'package:animated_styled_widget/src/box_trace.dart';
import 'package:animated_styled_widget/src/style.dart' show StyleInternals;
import 'package:animated_styled_widget/src/style_animation.dart' show Moment;
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/all_properties.dart';
import 'support/box.dart';
import 'support/painters.dart';

const yellow = Color(0xFFFFCC00);

const linear = StyleMotion.curve(Duration(milliseconds: 100), Curves.linear);

void main() {
  Widget box(Style style, {VoidCallback? onEnd, Widget? child}) =>
      page(StyledContainer(style: style, onEnd: onEnd, child: child));

  /// Where the box is on the screen in each of the next frames.
  Future<List<double>> track(
      WidgetTester tester, int frames, double Function() measure,
      {int milliseconds = 4}) async {
    final all = [measure()];
    for (int i = 0; i < frames; i++) {
      await tester.wait(milliseconds);
      all.add(measure());
    }
    return all;
  }

  group('A spring', () {
    testWidgets('is what a box moves like, for about 300 ms', (tester) async {
      await tester.pumpWidget(box(const Style(width: 100)));
      await tester.pumpWidget(box(const Style(width: 200)));
      final widths = await track(tester, 125, () => tester.style().width!);
      for (int i = 1; i < widths.length; i++) {
        expect(widths[i], greaterThanOrEqualTo(widths[i - 1]));
      }
      expect(widths[1], lessThan(101));
      expect(widths[75], inExclusiveRange(197, 200));
      expect(widths.last, 200);
      expect(tester.style(), const Style(width: 200));
      await tester.pump();
      expect(tester.binding.hasScheduledFrame, isFalse);
    });

    testWidgets('takes over the speed of a faster or a slower motion',
        (tester) async {
      Style at(double x, StyleMotion motion) =>
          Style(width: 50, motion: motion, offset: Offset(x, 0));
      double x() => tester.style().offset?.dx ?? 0;
      StyleMotion spring(int milliseconds, [double bounce = 0]) =>
          StyleMotion.spring(
              duration: Duration(milliseconds: milliseconds), bounce: bounce);
      for (final first in [
        spring(150),
        spring(400),
        spring(200, 0.5),
        linear
      ]) {
        for (final second in [spring(100), spring(350), spring(350, 0.5)]) {
          for (final goal in [600.0, 0.0, 300.0]) {
            await tester.pumpWidget(box(at(0, StyleMotion.none)));
            await tester.pumpWidget(box(at(500, first)));
            await tester.wait(40);
            // In so little time, even a fast spring can't change much.
            const moment = Duration(microseconds: 50);
            final start = x();
            await tester.pump(moment);
            final middle = x();
            await tester.pumpWidget(box(at(goal, second)));
            expect(x(), closeTo(middle, 1e-9));
            await tester.pump(moment);
            final step = middle - start;
            expect(step, greaterThan(0.01));
            expect(x() - middle, closeTo(step, 0.2 * step),
                reason: '$first, $second, $goal');
          }
        }
      }
    });

    testWidgets('is at rest when it stops, no matter how fast it was',
        (tester) async {
      for (final bounce in [0.0, 0.4, 0.8]) {
        Style at(double x) => Style(
            width: 50,
            offset: Offset(x, 0),
            motion: StyleMotion.spring(bounce: bounce));
        for (final goal in [0.0, 99.0, 101.0, 500.0]) {
          await tester.pumpWidget(box(at(0)));
          await tester.pumpAndSettle();
          await tester.pumpWidget(box(at(1000)));
          await tester.wait(60);
          await tester.pumpWidget(box(at(goal)));
          double last = 0, step = 0;
          for (int i = 0; tester.binding.hasScheduledFrame; i++) {
            expect(i, lessThan(2000));
            await tester.wait(2);
            final x = tester.style().offset?.dx ?? 0;
            step = (x - last).abs();
            last = x;
          }
          expect(last, goal);
          expect(step, lessThan(1.1), reason: 'bounce $bounce, to $goal');
        }
      }
    });

    test('does not take much longer than it needs', () {
      for (final ratio in [0.2, 0.6, 1.0]) {
        for (final (start, speed) in [
          (0.0, 0.0), (0.5, 3.0), (0.99, 40.0), (0.2, -20.0), //
        ]) {
          final spring =
              SmoothSpring(31, ratio: ratio, start: start, speed: speed);
          double lastAway = 0, lastSeen = 0;
          for (double t = 0; t < 4 * spring.seconds; t += 1e-3) {
            final way = (spring.x(t) - 1).abs();
            if (way > 1e-3) lastAway = t;
            if (way > 1e-4) lastSeen = t;
          }
          final reason = 'ratio $ratio, from $start with $speed';
          expect(lastAway, lessThanOrEqualTo(spring.seconds), reason: reason);
          expect(lastSeen, greaterThan(0.9 * spring.seconds), reason: reason);
        }
      }
    });

    test('has to come to rest at some time', () {
      for (final bounce in [-0.1, 1.0, 1.5]) {
        expect(() => StyleMotion.spring(bounce: bounce), throwsAssertionError);
      }
    });

    testWidgets('takes its speed along if it is interrupted', (tester) async {
      const motion = StyleMotion.spring(duration: Duration(milliseconds: 400));
      Style at(double x, [double y = 0]) =>
          Style(width: 50, motion: motion, offset: Offset(x, y));
      await tester.pumpWidget(box(at(0)));
      await tester.pumpWidget(box(at(100)));
      double x() => tester.style().offset?.dx ?? 0;
      final before = await track(tester, 25, x);
      // Further, back to where it came from, and to a place in between.
      for (final goal in [180.0, 0.0, 90.0]) {
        await tester.pumpWidget(box(at(0)));
        await tester.pumpAndSettle();
        await tester.pumpWidget(box(at(100)));
        expect(await track(tester, 25, x), before);
        final speed = before[25] - before[24];
        await tester.pumpWidget(box(at(goal)));
        final after = await track(tester, 120, x);
        expect(after[0], before.last);
        // The brakes need some time.
        expect(after[1] - after[0], closeTo(speed, 0.35 * speed),
            reason: 'to $goal');
        expect(after[1], greaterThan(after[0]));
        for (int i = 2; i < after.length; i++) {
          expect(after[i] - after[i - 1],
              closeTo(after[i - 1] - after[i - 2], 0.35 * speed),
              reason: 'to $goal, frame $i');
        }
        expect(after.last, closeTo(goal, 0.5));
      }
    });

    testWidgets('only lets sizes and positions bounce', (tester) async {
      const motion = StyleMotion.spring(bounce: 0.6);
      await tester.pumpWidget(box(
          const Style(width: 100, opacity: 0.2, color: red, motion: motion)));
      await tester.pumpWidget(box(const Style(
          width: 200,
          opacity: 0.8,
          color: blue,
          offset: Offset(50, 0),
          scale: 2,
          turns: 1,
          motion: motion)));
      final styles = <Style>[];
      for (int i = 0; i < 200; i++) {
        await tester.wait(8);
        styles.add(tester.style());
      }
      double most(double? Function(Style style) of) =>
          styles.map((style) => of(style) ?? 0).reduce((a, b) => a > b ? a : b);
      expect(most((style) => style.width), greaterThan(210));
      expect(most((style) => style.offset?.dx), greaterThan(55));
      expect(most((style) => style.scale), greaterThan(2.1));
      expect(most((style) => style.turns), greaterThan(1.1));
      expect(most((style) => style.opacity), 0.8);
      expect(most((style) => style.color?.b), closeTo(0.8, 1e-6));
      expect(styles.last.width, 200);
    });

    testWidgets('never goes further than the box was about to go',
        (tester) async {
      Style at(double x, StyleMotion motion) =>
          Style(motion: motion, width: 10, offset: Offset(x, 0));
      StyleMotion spring(int milliseconds, [double bounce = 0]) =>
          StyleMotion.spring(
              duration: Duration(milliseconds: milliseconds), bounce: bounce);
      double x() => tester.style().offset?.dx ?? 0;
      for (final first in [spring(400), linear]) {
        for (final (time, bounce) in [
          (100, 0.0), (400, 0.0), (1500, 0.0), (10000, 0.0), (10000, 0.5), //
        ]) {
          for (final isBack in [false, true]) {
            await tester.pumpWidget(box(at(0, StyleMotion.none)));
            await tester.pumpWidget(box(at(500, first)));
            await tester.wait(60);
            final now = x();
            expect(now, inExclusiveRange(100, 350));
            // It is told to stop almost here, or to go back. A fast spring does
            // it at once. A slow one can't, and would take the box far beyond
            // everything.
            final goal = isBack ? 0.0 : now + 1;
            await tester.pumpWidget(box(at(goal, spring(time, bounce))));
            final after =
                await track(tester, 400, x, milliseconds: max(1, time ~/ 100));
            final farthest = after.reduce(max);
            final reason = '$first, $time ms, back: $isBack';
            expect(farthest, inExclusiveRange(now + (isBack ? 1 : 10), 502),
                reason: reason);
            if (time == 100) expect(farthest, lessThan(now + 50));
            // It doesn't lose more of its speed than it has to.
            if (time == 10000) {
              // On the way back, the spring already pulls a bit.
              expect(farthest, isBack ? greaterThan(400) : closeTo(500, 5));
            }
            expect(after.last, closeTo(goal, bounce == 0 ? 0 : 1));
          }
        }
      }
    });

    testWidgets('only pushes what was already moving', (tester) async {
      const motion = StyleMotion.spring(duration: Duration(milliseconds: 400));
      await tester.pumpWidget(
          box(const Style(width: 100, height: 100, scale: 1, motion: motion)));
      await tester.pumpWidget(box(const Style(
          width: 100, height: 100, offset: Offset(400, 0), motion: motion)));
      await tester.wait(64);
      // The other way for one thing, and something else for all the others.
      await tester.pumpWidget(box(const Style(
          width: 200,
          height: 30,
          offset: Offset(-100, 50),
          scale: 2,
          opacity: 0,
          motion: motion)));
      final all = <Style>[];
      for (int i = 0; i < 300; i++) {
        all.add(tester.style());
        await tester.wait(4);
      }
      bool only(double Function(Style style) of, {required bool rises}) {
        for (int i = 1; i < all.length; i++) {
          final step = of(all[i]) - of(all[i - 1]);
          if (rises ? step < 0 : step > 0) return false;
        }
        return true;
      }

      expect(only((style) => style.offset!.dx, rises: false), isFalse);
      expect(only((style) => style.offset!.dy, rises: true), isTrue);
      expect(only((style) => style.width!, rises: true), isTrue);
      expect(only((style) => style.height!, rises: false), isTrue);
      expect(only((style) => style.scale!, rises: true), isTrue);
      expect(only((style) => style.opacity ?? 1, rises: false), isTrue);
    });

    testWidgets('takes the speed of a size along that comes from the content',
        (tester) async {
      const motion = StyleMotion.spring(duration: Duration(milliseconds: 400));
      const content = SizedBox(width: 50, height: 20);
      double width() => tester.getSize(find.byType(StyledContainer)).width;
      // Each of them is on its own way when it is interrupted.
      const styles = [
        Style(width: 0, motion: motion),
        Style(motion: motion),
        Style(padding: EdgeInsets.all(70), motion: motion),
        Style(width: 260, motion: motion),
        Style(width: double.infinity, motion: motion),
        Style(maxWidth: 20, motion: motion),
        // These have a size without the content, too.
        Style(childAlignment: Alignment.center, motion: motion),
        Style(width: 60, height: 64, motion: motion),
        Style(width: 200, height: 30, motion: motion),
      ];
      for (final a in styles) {
        for (final b in styles) {
          for (final c in styles) {
            if (identical(a, b) || identical(b, c)) continue;
            Widget build(Style style) => page(Center(
                child: SizedBox(
                    width: 300,
                    child: Center(
                        child:
                            StyledContainer(style: style, child: content)))));
            await tester.pumpWidget(build(a));
            await tester.pumpAndSettle();
            await tester.pumpWidget(build(b));
            for (int i = 0; i < 9; i++) {
              await tester.wait(8);
            }
            // In so little time, the box can hardly get faster or slower.
            final before = await track(tester, 1, width, milliseconds: 1);
            await tester.pumpWidget(build(c));
            final after = await track(tester, 4, width, milliseconds: 1);
            expect(after[0], closeTo(before[1], 1e-6), reason: '$a, $b, $c');
            final step = before[1] - before[0];
            for (int i = 1; i < after.length; i++) {
              expect(after[i] - after[i - 1], closeTo(step, 0.08 * i),
                  reason: '$a, $b, $c');
            }
          }
        }
      }
    });
  });

  testWidgets('A curve takes exactly its time', (tester) async {
    await tester
        .pumpWidget(box(const Style(width: 100, opacity: 0.5, color: red)));
    await tester.pumpWidget(
        box(const Style(width: 200, opacity: 1, color: blue, motion: linear)));
    for (int i = 0; i <= 10; i++) {
      final Style(:width, :opacity, :color) = tester.style();
      expect(width, closeTo(100 + i * 10, 1e-9));
      expect(tester.getSize(find.byType(StyledContainer)).width,
          closeTo(100 + i * 10, 1e-9));
      expect(opacity, closeTo(0.5 + i * 0.05, 1e-9));
      expect(color, isSameColorAs(Color.lerp(red, blue, i / 10)!));
      await tester.wait(10);
    }
    await tester.pump();
    expect(tester.binding.hasScheduledFrame, isFalse);

    // Back in the middle takes half of it.
    await tester.pumpWidget(box(const Style(width: 100, motion: linear)));
    await tester.wait(50);
    await tester.pumpWidget(
        box(const Style(width: 200, opacity: 1, color: blue, motion: linear)));
    await tester.wait(25);
    expect(tester.style().width, closeTo(175, 1e-9));
    await tester.wait(25);
    expect(tester.style().width, closeTo(200, 1e-9));
  });

  testWidgets('A curve can start in the other direction', (tester) async {
    for (final curve in [
      Curves.easeInBack, Curves.easeInOutBack, Curves.elasticIn, //
      Curves.elasticInOut,
    ]) {
      final motion =
          StyleMotion.curve(const Duration(milliseconds: 100), curve);
      for (final time in [4, 20, 40]) {
        await tester.pumpWidget(box(Style(width: 100, motion: motion)));
        await tester.wait(110);
        await tester.pumpWidget(box(Style(width: 200, motion: motion)));
        await tester.wait(time);
        final before = tester.style().width!;
        // And back again.
        await tester.pumpWidget(box(Style(width: 100, motion: motion)));
        final widths = await track(tester, 27, () => tester.style().width!);
        expect(widths.first, closeTo(before, 1e-9), reason: '$curve $time');
        expect(widths.last, 100, reason: '$curve $time');
        expect(tester.binding.hasScheduledFrame, isFalse);
      }
    }
  });

  testWidgets('A size that depends on the content takes the same time',
      (tester) async {
    const content = SizedBox(width: 50, height: 30);
    Size size() => tester.getSize(find.byType(StyledContainer));
    for (final (from, to) in const [
      (Style(), Style(width: 200, height: 130)),
      (Style(width: 200, height: 130), Style()),
      (Style(width: 0, height: 0), Style()),
      (Style(), Style(padding: EdgeInsets.all(20))),
      (Style(padding: EdgeInsets.all(20)), Style(width: 200, height: 130)),
      (Style(width: 200, height: 130), Style(minWidth: 80, maxHeight: 10)),
    ]) {
      final sizes = <Size>[];
      for (final style in [to, from]) {
        await tester.pumpWidget(
            box(style.copyWith(motion: StyleMotion.none), child: content));
        sizes.add(size());
      }
      await tester.pumpWidget(box(to.copyWith(motion: linear), child: content));
      for (int i = 0; i <= 10; i++) {
        final expected = Size.lerp(sizes[1], sizes[0], i / 10)!;
        expect(size().width, closeTo(expected.width, 1e-9),
            reason: '$from to $to at $i');
        expect(size().height, closeTo(expected.height, 1e-9),
            reason: '$from to $to at $i');
        await tester.wait(10);
      }
    }
  });

  testWidgets('It does not jump if a line breaks, no matter when',
      (tester) async {
    // In the font of tests, each letter is as wide as it is high. So this
    // breaks when the letters have a size of 13.33.
    Widget build(double size, StyleMotion motion) => page(SizedBox(
        width: 120,
        child: box(
            Style(
                textStyle: TextStyle(fontSize: size, height: 1),
                motion: motion),
            child: const Text('Hello Ann'))));
    double height() => tester.box().size.height;
    for (final motion in const [
      linear,
      StyleMotion.spring(),
      StyleMotion.spring(bounce: 0.4)
    ]) {
      for (final size in [13.34, 13.35, 13.4, 13.5, 14.0, 15.0, 17.0, 24.0]) {
        await tester.pumpWidget(build(size, StyleMotion.none));
        final end = height();
        // Browsers break it a few hundredths of a pixel later.
        if (size >= 14) expect(end, 2 * size.round());
        await tester.pumpWidget(build(10, StyleMotion.none));
        expect(height(), 10);
        await tester.pumpWidget(build(size, motion));
        final all = await track(tester, 200, height, milliseconds: 5);
        // Flutter lets each line be as high as a number of whole pixels. So two
        // of them can become 2 higher at once.
        expect(all.last, end);
        for (int i = 1; i < all.length; i++) {
          expect(all[i] - all[i - 1], inInclusiveRange(-2.5, 3.5),
              reason: '$motion to $size, frame $i');
        }
        await tester.pump();
        expect(tester.binding.hasScheduledFrame, isFalse);
      }
    }
  });

  testWidgets('It does not jump if its content is suddenly another one',
      (tester) async {
    Widget build(double width, double height) =>
        box(Style(width: width, motion: linear),
            child: SizedBox(height: height));
    for (final (step, isSmooth) in [(0.9, false), (3.0, true), (-6.0, true)]) {
      await tester.pumpWidget(build(100, 20));
      await tester.pumpAndSettle();
      await tester.pumpWidget(build(200, 20));
      await tester.wait(40);
      await tester.pumpWidget(build(200, 20 + step));
      double height() => tester.box().size.height;
      final all = await track(tester, 80, height);
      // Nobody sees a small step while everything else moves.
      expect(all.first, isSmooth ? closeTo(20, 1) : 20 + step);
      for (int i = 1; i < all.length; i++) {
        expect((all[i] - all[i - 1]).abs(), lessThan(0.5), reason: '$step $i');
      }
      expect(all.last, 20 + step);
    }

    // It can also change back in the next frame.
    await tester.pumpWidget(build(100, 20));
    await tester.pumpAndSettle();
    for (final (width, height) in [(200.0, 20.0), (200.0, 38.0)]) {
      await tester.pumpWidget(build(width, height));
      await tester.wait(20);
    }
    double before = tester.box().size.height;
    await tester.pumpWidget(build(200, 20));
    for (int i = 0; i < 60; i++) {
      final now = tester.box().size.height;
      expect((now - before).abs(), lessThan(1.5), reason: 'Frame $i');
      before = now;
      await tester.wait(5);
    }
    expect(before, 20);
  });

  testWidgets('It does not jump if boxes in it need another line',
      (tester) async {
    Widget build({required bool isOn}) => page(SizedBox(
        width: 400,
        child: StyledContainer(
            style: Style(
                padding: EdgeInsets.all(isOn ? 9 : 0),
                motion: const StyleMotion.curve(
                    Duration(milliseconds: 400), Curves.linear)),
            child: Wrap(children: [
              // This one gets wider really fast, but not higher.
              StyledContainer(
                  style: Style(
                      width: isOn ? 350 : 30, height: 20, motion: linear)),
              const SizedBox(width: 90, height: 20),
            ]))));
    await tester.pumpWidget(build(isOn: false));
    final all = <double>[];
    for (int i = 0; i < 120; i++) {
      all.add(tester.box().size.height);
      if (i == 0) {
        await tester.pumpWidget(build(isOn: true));
      } else {
        await tester.wait(5);
      }
    }
    expect(all.first, 20);
    expect(all.last, 58);
    for (int i = 1; i < all.length; i++) {
      expect(all[i] - all[i - 1], inInclusiveRange(0, 1.2), reason: '$i');
    }
  });

  testWidgets('It gets higher evenly while its letters get larger',
      (tester) async {
    // Flutter lets each line be as high as a number of whole pixels. So three
    // of them always become 3 higher at once.
    Widget build(double size) => box(
        Style(
            width: 100,
            textStyle: TextStyle(fontSize: size),
            motion: const StyleMotion.curve(
                Duration(milliseconds: 480), Curves.linear)),
        child: const Text('Aaaaa Bbbbb Ccccc'));
    await tester.pumpWidget(build(10));
    await tester.pumpWidget(build(16));
    double heightOfText() => tester.getSize(find.byType(Text)).height;
    final all = <double>[], text = <double>[];
    for (int i = 0; i < 50; i++) {
      all.add(tester.box().size.height);
      text.add(heightOfText());
      await tester.wait(16);
    }
    expect(all.first, 30);
    expect(all.last, 48);
    double most = 0;
    for (int i = 1; i < all.length; i++) {
      most = max(most, text[i] - text[i - 1]);
      expect(all[i] - all[i - 1], inInclusiveRange(0, 1.2), reason: 'Frame $i');
    }
    expect(most, 3);
  });

  testWidgets('Other letters do not change its pace', (tester) async {
    for (final other in const [
      TextStyle(fontWeight: FontWeight.w900),
      TextStyle(fontStyle: FontStyle.italic),
      TextStyle(fontFamily: 'Another one'),
    ]) {
      Widget build({required bool isOn}) => box(
          Style(
              width: isOn ? 200 : 100,
              padding: EdgeInsets.all(isOn ? 30 : 0),
              textStyle: isOn ? other : null,
              motion: linear),
          child: const Text('Aaaaa Bbbbb'));
      await tester.pumpWidget(build(isOn: false));
      await tester.pumpAndSettle();
      await tester.pumpWidget(build(isOn: true));
      for (int i = 0; i <= 10; i++) {
        final size = tester.box().size;
        expect(size.width, closeTo(100 + i * 10, 1e-6), reason: '$other, $i');
        await tester.wait(10);
      }
    }
  });

  testWidgets('A word does not break only because the box bounces',
      (tester) async {
    const bouncy =
        StyleMotion.spring(duration: Duration(milliseconds: 400), bounce: 0.6);
    const text = Text('Hello',
        style: TextStyle(fontSize: 20), textDirection: TextDirection.ltr);
    Size size() => tester.getSize(find.byType(RichText));
    // Each line has a rectangle of its own.
    int lines() => tester
        .renderObject<RenderParagraph>(find.byType(RichText))
        .getBoxesForSelection(
            const TextSelection(baseOffset: 0, extentOffset: 5))
        .length;
    for (final (from, to) in const [
      // As wide as the text, or with a text that finds its own place in it.
      (Style(width: 300), Style()),
      (
        Style(width: 300),
        Style(width: 300, height: 50, childAlignment: Alignment.center)
      ),
      // It only had two lines before.
      (Style(width: 60), Style()),
    ]) {
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(box(from.copyWith(motion: bouncy), child: text));
      await tester.pumpWidget(box(to.copyWith(motion: bouncy), child: text));
      double least = double.infinity;
      for (int i = 0; i < 100; i++) {
        await tester.wait(10);
        expect(lines(), 1, reason: '$from, frame $i');
        least = min(least, tester.box().geometry.box.width);
      }
      if (to == const Style()) expect(least, lessThan(95));
      await tester.pumpAndSettle();
      expect(size(), const Size(100, 20));
    }
  });

  testWidgets('A line that breaks does not need more frames than there are',
      (tester) async {
    Widget build(double size) => page(SizedBox(
        width: 120,
        child: box(Style(textStyle: TextStyle(fontSize: size, height: 1)),
            child: const Text('Hello Ann'))));
    await tester.pumpWidget(build(10));
    await tester.pumpWidget(build(15));
    await tester.pump(const Duration(seconds: 1));
    expect(tester.box().size.height, 30);
  });

  test('Sudden changes are added up before a size is cut off at 0', () {
    BoxGeometry wide(double width) {
      final rect = Rect.fromLTWH(0, 0, width, 0);
      return BoxGeometry(rect.size, rect, rect);
    }

    final trace =
        BoxTrace(wide(60), motion: 0, turns: 0, moment: Moment.end, surprises: [
      Surprise(wide(-90), since: 0),
      Surprise(wide(50), since: 0),
    ]);
    expect(trace.geometry.box.width, 20);
    expect(trace.geometry.space.width, 20);
  });

  testWidgets('It can be taken away on the way', (tester) async {
    Widget build(double? width) =>
        box(Style(width: width), child: const SizedBox(width: 50, height: 20));
    for (final milliseconds in [0, 1, 50]) {
      await tester.pumpWidget(build(null));
      await tester.pumpWidget(build(200));
      await tester.wait(milliseconds);
      await tester.pumpWidget(const SizedBox());
      expect(tester.binding.transientCallbackCount, 0);
      await tester.pump();
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('It waits if the clock of the device is set back',
      (tester) async {
    void frame(Duration time) => tester.binding
      ..handleBeginFrame(time)
      ..handleDrawFrame();
    double width() => tester.style().width!;
    for (final motion in [const StyleMotion.spring(), linear]) {
      await tester.pumpWidget(box(Style(width: 100, motion: motion)));
      await tester.pumpWidget(box(Style(width: 200, motion: motion)));
      await tester.wait(20);
      await tester.wait(30);
      final before = width();
      expect(before, inExclusiveRange(105, 195));
      final now = tester.binding.currentSystemFrameTimeStamp;
      frame(now - const Duration(seconds: 3));
      expect(width(), before);
      frame(now - const Duration(milliseconds: 2980));
      expect(width(), inExclusiveRange(before, 200));
      await tester.pumpAndSettle();
      expect(width(), 200);
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('It is there at once if it loses its motion on the way',
      (tester) async {
    int ends = 0;
    Widget at(double width, StyleMotion motion) =>
        box(Style(width: width, height: 10, motion: motion),
            child: const SizedBox(), onEnd: () => ends++);
    await tester.pumpWidget(at(100, linear));
    await tester.pumpWidget(at(200, linear));
    await tester.wait(50);
    expect(tester.rectOnScreen().width, 150);
    // Another motion is for the next time.
    await tester.pumpWidget(at(200, const StyleMotion.spring()));
    await tester.wait(10);
    expect(tester.rectOnScreen().width, closeTo(160, 1e-9));
    expect(ends, 0);
    await tester.pumpWidget(at(200, StyleMotion.none));
    expect(tester.rectOnScreen().width, 200);
    await tester.pump();
    expect(ends, 1);
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  group('A box that is dragged', () {
    const frame = Duration(microseconds: 16667);

    /// This is all that the README recommends.
    Widget at(Offset place,
            {bool isDragged = true,
            bool usesFraction = false,
            StyleMotion motion = const StyleMotion.spring(
                duration: Duration(milliseconds: 500), bounce: 0.2)}) =>
        Center(
            child: StyledContainer(
                states: {if (isDragged) WidgetState.dragged},
                style: Style(
                    width: 10,
                    height: 10,
                    offset: usesFraction ? null : place,
                    offsetFraction: usesFraction ? place / 10 : null,
                    motion: motion,
                    dragged: const Style(scale: 2))));
    Offset place(WidgetTester tester) =>
        tester.getCenter(find.byType(StyledContainer).first) +
        (tester.style().offset ?? Offset.zero) +
        (tester.style().offsetFraction ?? Offset.zero) * 10 -
        const Offset(400, 300);

    for (final (name, motion) in const [
      ('spring', StyleMotion.spring()),
      ('curve', StyleMotion.curve(Duration(milliseconds: 300))),
    ]) {
      testWidgets(
          'is always below the finger, while a $name does everything else',
          (tester) async {
        await tester.pumpWidget(at(Offset.zero, isDragged: false));
        await tester.pumpWidget(at(Offset.zero, motion: motion));
        final scales = <double>[];
        for (int i = 1; i <= 24; i++) {
          final finger = Offset(sin(i / 3) * 80, i * 5);
          await tester.pumpWidget(at(finger, motion: motion), duration: frame);
          expect(place(tester), offsetMoreOrLessEquals(finger, epsilon: 1e-6));
          scales.add(tester.style().scale!);
        }
        expect(scales.first, inExclusiveRange(1, 1.5));
        for (int i = 1; i < scales.length; i++) {
          expect(scales[i], greaterThanOrEqualTo(scales[i - 1]));
        }
        expect(scales.last, closeTo(2, 0.01));
      });
    }

    for (final usesFraction in [false, true]) {
      testWidgets(
          'goes on with the speed of the finger'
          '${usesFraction ? ', also with a fraction' : ''}', (tester) async {
        Widget box(Offset place, {bool isDragged = true}) =>
            at(place, isDragged: isDragged, usesFraction: usesFraction);
        await tester.pumpWidget(box(Offset.zero, isDragged: false));
        Offset finger = Offset.zero;
        const step = Offset(1000 / 60, -500 / 60);
        for (int i = 0; i < 12; i++) {
          await tester.pumpWidget(box(finger += step), duration: frame);
        }
        await tester.pumpWidget(box(Offset.zero, isDragged: false),
            duration: frame);
        expect(place(tester), offsetMoreOrLessEquals(finger, epsilon: 1e-6));
        await tester.pump(const Duration(milliseconds: 2));
        final speed = (place(tester) - finger) * 500;
        expect(speed.dx, closeTo(1000, 100));
        expect(speed.dy, closeTo(-500, 50));
        final after = await track(tester, 300, () => place(tester).dx);
        expect(after.reduce(max), greaterThan(finger.dx + 5));
        expect(after.last, 0);
      });
    }

    testWidgets('has no speed if the finger has stopped', (tester) async {
      await tester.pumpWidget(at(Offset.zero, isDragged: false));
      for (int i = 0; i <= 10; i++) {
        await tester.pumpWidget(at(Offset(i * 20, 0)), duration: frame);
      }
      await tester.pump(const Duration(milliseconds: 60));
      await tester.pumpWidget(at(Offset.zero, isDragged: false));
      final after = await track(tester, 300, () => place(tester).dx);
      expect(after.reduce(max), 200);
      expect(after.last, 0);

      // This finger stops, and then goes slowly into the other direction.
      for (int i = 0; i <= 10; i++) {
        await tester.pumpWidget(at(Offset(i * 20, 0)), duration: frame);
      }
      await tester.pump(const Duration(seconds: 1));
      for (int i = 1; i <= 2; i++) {
        await tester.pumpWidget(at(Offset(200.0 - i, 0)), duration: frame);
      }
      await tester.pumpWidget(at(const Offset(300, 0), isDragged: false));
      await tester.pump(const Duration(milliseconds: 1));
      expect((place(tester).dx - 198) * 1000, closeTo(-60, 20));
      await tester.pumpAndSettle();
    });

    testWidgets('stays where the finger leaves it', (tester) async {
      await tester.pumpWidget(at(Offset.zero, isDragged: false));
      for (int i = 0; i <= 10; i++) {
        await tester.pumpWidget(at(Offset(i * 20, 0)), duration: frame);
      }
      await tester.pumpWidget(at(const Offset(200, 0), isDragged: false),
          duration: frame);
      final after = await track(tester, 300, () => place(tester).dx);
      expect(after.toSet(), {200});
    });

    testWidgets('can be caught on the way', (tester) async {
      await tester.pumpWidget(at(Offset.zero, isDragged: false));
      await tester.pumpWidget(at(const Offset(300, 0), isDragged: false));
      await tester.pump(const Duration(milliseconds: 100));
      final caught = place(tester).dx;
      expect(caught, inExclusiveRange(20, 280));
      await tester.pumpWidget(at(const Offset(300, 0)));
      expect(place(tester).dx, closeTo(caught, 1e-6));
      // It still gets to where it is on its way to, seen from the finger.
      double finger = 0, last = caught;
      for (int i = 0; i < 60; i++) {
        finger -= 10;
        await tester.pumpWidget(at(Offset(300 + finger, 0)), duration: frame);
        final now = place(tester).dx;
        expect((now - last + 10).abs(), lessThan(40), reason: '$i');
        last = now;
      }
      expect(last, closeTo(300 + finger, 0.1));
    });
  });

  testWidgets('Without a motion, it is there at once', (tester) async {
    for (final motion in [
      StyleMotion.none, const StyleMotion.curve(Duration.zero), //
    ]) {
      await tester.pumpWidget(box(const Style(width: 100)));
      await tester.pumpAndSettle();
      await tester.pumpWidget(box(Style(width: 200, motion: motion)));
      expect(tester.getSize(find.byType(StyledContainer)).width, 200);
      await tester.pump();
      expect(tester.binding.hasScheduledFrame, isFalse);
    }
  });

  group('Of two colors, the more opaque one counts more', () {
    const even = StyleMotion.curve(Duration(milliseconds: 100), Curves.linear);
    const white = Color(0xFFFFFFFF), nothing = Color(0x00000000);

    testWidgets('so nothing gets dark on the way from transparent',
        (tester) async {
      Style style(Color color) => Style(
            motion: even,
            color: color,
            overlayColor: color,
            side: BorderSide(color: color, width: 4),
            outline: BorderSide(color: color, width: 4),
            shadows: [BoxShadow(color: color)],
            insetShadows: [BoxShadow(color: color)],
            textStyle: TextStyle(color: color),
          );
      await tester.pumpWidget(page(StyledContainer(style: style(nothing))));
      for (final (isShown, expected) in const [
        (true, 0.25), (true, 0.5), (true, 0.75), (false, 0.5), //
        (false, 0.25),
      ]) {
        await tester.pumpWidget(
            page(StyledContainer(style: style(isShown ? white : nothing))));
        await tester.wait(25);
        final now = tester.style();
        for (final (name, color) in [
          ('color', now.color),
          ('fill', (now.fill as BoxDecoration?)?.color),
          ('overlayColor', now.overlayColor),
          ('side', now.side?.color),
          ('outline', now.outline?.color),
          ('shadows', now.shadows?.single.color),
          ('insetShadows', now.insetShadows?.single.color),
          ('text', now.textStyle?.color),
          ('icons', now.iconColor),
        ]) {
          expect(color!.a, closeTo(expected, 1e-6), reason: name);
          expect([color.r, color.g, color.b], everyElement(closeTo(1, 1e-6)),
              reason: name);
        }
      }
    });

    testWidgets('also in the lines of a shape', (tester) async {
      Color? lineOf(ShapeBorder? shape) => switch (shape) {
            OutlinedBorder(:final side) => side.color,
            Border(:final left) => left.color,
            _ => null,
          };
      final shapes = <ShapeBorder Function(BorderSide)>[
        (side) => StadiumBorder(side: side),
        (side) => StarShapeBorder(side: side),
        (side) => LinearBorder.bottom(side: side),
        (side) => Border(left: side),
      ];
      for (final shape in shapes) {
        Widget box(Color color) => page(StyledContainer(
            key: ValueKey(shape),
            style: Style(
                motion: even,
                shape: shape(BorderSide(color: color, width: 4)))));
        await tester.pumpWidget(box(nothing));
        await tester.pumpWidget(box(white));
        await tester.wait(25);
        final color = lineOf(tester.style().shape)!;
        expect(color.a, closeTo(0.25, 1e-6), reason: '$shape');
        expect([color.r, color.g, color.b], everyElement(closeTo(1, 1e-6)));
      }
    });

    testWidgets('and one that has faded away is not missing at the end',
        (tester) async {
      const other = Color(0xFF0000FF);
      // The box is red. It gets blue and loses its red at the same time.
      Widget build(Color? color) => page(StyledContainer(
            style: Style(
              motion: even,
              color: color,
              overlayColor: color,
              side: color == null ? null : BorderSide(color: color),
              shadows: color == null ? null : [BoxShadow(color: color)],
            ),
            animations: const [
              Keyframes(
                [
                  Style(),
                  Style(
                    color: other,
                    overlayColor: other,
                    side: BorderSide(color: other),
                    shadows: [BoxShadow(color: other)],
                  ),
                ],
                timeline: StyleTimeline.time(Duration(milliseconds: 200)),
                curve: Curves.linear,
              ),
            ],
          ));
      await tester.pumpWidget(build(red));
      await tester.pumpWidget(build(null));
      List<double>? last;
      for (int time = 0; time < 200; time++) {
        await tester.wait(1);
        final now = tester.style();
        final colors = [
          for (final color in [
            now.color,
            (now.fill! as BoxDecoration).color,
            now.overlayColor,
            now.side!.color,
            now.shadows!.single.color,
          ])
            for (final part in [color!.r, color.g, color.b, color.a]) part,
        ];
        for (int i = 0; i < colors.length; i++) {
          expect(colors[i], closeTo(last?[i] ?? colors[i], 0.03),
              reason: '$i after $time ms');
        }
        last = colors;
      }
      await tester.pumpAndSettle();
    });
  });

  testWidgets('The style that it moves to has the motion', (tester) async {
    Widget box(Set<WidgetState> states) => page(StyledContainer(
        style: const Style(
            width: 100,
            motion: linear,
            pressed: Style(width: 90, motion: StyleMotion.none)),
        states: states));
    await tester.pumpWidget(box({}));
    await tester.pumpWidget(box({WidgetState.pressed}));
    expect(tester.style().width, 90);
    await tester.pumpWidget(box({}));
    expect(tester.style().width, 90);
    await tester.wait(50);
    expect(tester.style().width, 95);
  });

  testWidgets('It says when it has come to rest', (tester) async {
    int ends = 0;
    Widget at(double width, [StyleMotion motion = linear]) =>
        box(Style(width: width, motion: motion), onEnd: () => ends++);
    await tester.pumpWidget(at(100));
    await tester.wait(500);
    expect(ends, 0);
    await tester.pumpWidget(at(200));
    await tester.wait(50);
    expect(ends, 0);
    // It had no rest here.
    await tester.pumpWidget(at(300));
    await tester.wait(99);
    expect(ends, 0);
    await tester.wait(2);
    expect(ends, 1);
    await tester.pumpWidget(at(300));
    await tester.wait(500);
    expect(ends, 1);
    await tester.pumpWidget(at(100, StyleMotion.none));
    expect(ends, 2);
    await tester.pumpWidget(at(200, const StyleMotion.spring()));
    await tester.wait(200);
    expect(ends, 2);
    await tester.wait(400);
    expect(ends, 3);
  });

  testWidgets('It can be told to do something else when it has come to rest',
      (tester) async {
    double width = 100;
    late StateSetter setState;
    await tester.pumpWidget(StatefulBuilder(builder: (_, set) {
      setState = set;
      return box(Style(width: width, motion: linear),
          onEnd: () => set(() => width = width == 100 ? 200 : 100));
    }));
    setState(() => width = 200);
    final widths =
        await track(tester, 44, () => tester.style().width!, milliseconds: 10);
    expect(widths.where((width) => width > 198), hasLength(greaterThan(1)));
    expect(widths.where((width) => width < 102), hasLength(greaterThan(2)));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('It never says that while something is built', (tester) async {
    int ends = 0;
    late StateSetter setState;
    Style style = const Style();
    List<Keyframes> animations = const [];
    bool isOff = false;
    await tester.pumpWidget(StatefulBuilder(builder: (context, set) {
      setState = set;
      return page(
          StyledContainer(
              style: style,
              animations: animations,
              onEnd: () => set(() => ends++)),
          data: MediaQueryData(disableAnimations: isOff));
    }));
    Future<void> check(List<VoidCallback> changes) async {
      ends = 0;
      for (final change in changes) {
        setState(change);
        await tester.pump();
      }
      await tester.pump();
      await tester.pump(const Duration(seconds: 2));
      await tester.pump();
      expect((ends, tester.takeException()), (1, null));
      expect(tester.binding.hasScheduledFrame, isFalse);
    }

    const slow = StyleMotion.curve(Duration(seconds: 1), Interval(0.5, 1));
    const a = Style(width: 10, motion: slow),
        b = Style(width: 20, motion: slow);
    const pulse = Keyframes([Style(), Style(opacity: 0.5)],
        timeline: StyleTimeline.time(Duration(milliseconds: 400),
            delay: Duration(milliseconds: 100)));
    // Back at once, before the curve has moved anything.
    await check([() => style = a]);
    await check([() => style = b, () => style = a]);
    // Keyframes are gone before they start, or may not play any more.
    await check([
      () => animations = const [pulse],
      () => animations = const []
    ]);
    await check([
      () => animations = const [pulse],
      () => isOff = true
    ]);
  });

  group('Somebody who wants less motion', () {
    testWidgets('gets none if animations are off', (tester) async {
      const data = MediaQueryData(disableAnimations: true);
      int ends = 0;
      Widget box(double width, {MediaQueryData data = data}) => page(
          StyledContainer(
              style: Style(width: width, motion: linear), onEnd: () => ends++),
          data: data);
      await tester.pumpWidget(box(100));
      await tester.pumpWidget(box(200));
      expect(tester.style().width, 200);
      expect(ends, 1);
      // Also if it is on its way already.
      await tester.pumpWidget(box(100, data: const MediaQueryData()));
      await tester.wait(50);
      expect(tester.style().width, 150);
      await tester.pumpWidget(box(100));
      expect(tester.style().width, 100);
      await tester.pump();
      expect(tester.binding.hasScheduledFrame, isFalse);
    });

    testWidgets('gets one that does not bounce on iOS', (tester) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(reduceMotion: true);
      addTearDown(
          tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
      const motion = StyleMotion.spring(bounce: 0.6);
      await tester.pumpWidget(box(const Style(width: 100, motion: motion)));
      await tester.pumpWidget(box(const Style(width: 200, motion: motion)));
      final widths = await track(tester, 125, () => tester.style().width!);
      expect(widths.every((width) => width <= 200), isTrue);
      expect(widths[20], inExclusiveRange(110, 190));
      expect(widths[75], greaterThan(198));
      for (int i = 1; i < widths.length; i++) {
        expect(widths[i] - widths[i - 1], inInclusiveRange(0, 4));
      }
    });
  });

  testWidgets('It waits while nobody can see it', (tester) async {
    Widget box({required bool isOn, required double width}) => page(TickerMode(
        enabled: isOn,
        child: StyledContainer(style: Style(width: width, motion: linear))));
    await tester.pumpWidget(box(isOn: true, width: 100));
    await tester.pumpWidget(box(isOn: false, width: 200));
    await tester.wait(50);
    expect(tester.style().width, 100);
    expect(tester.binding.hasScheduledFrame, isFalse);
    await tester.pumpWidget(box(isOn: true, width: 200));
    await tester.wait(50);
    expect(tester.style().width, inInclusiveRange(150, 200));
    await tester.wait(100);
    expect(tester.style().width, 200);
  });

  testWidgets('The content is not built again, and never loses its state',
      (tester) async {
    int builds = 0, starts = 0;
    final content = _Content(onBuild: () => builds++, onStart: () => starts++);
    // Every kind of layer comes and goes, and so do texts, painters and states.
    const styles = [
      Style(motion: linear),
      Style(motion: linear, opacity: 0.5),
      Style(motion: linear, scale: 2, turns: 0.5),
      Style(motion: linear, clipBehavior: Clip.antiAlias),
      Style(motion: linear, backdropBlur: 5),
      Style(motion: linear, width: 0),
      Style(motion: linear, painter: Brackets()),
      Style(motion: linear, childAlignment: Alignment.center),
      Style(motion: linear, focused: Style(color: red)),
      Style(motion: linear, hidden: Style(width: 0)),
    ];
    await tester.pumpWidget(box(styles.first, child: content));
    for (final from in styles) {
      for (final to in styles) {
        await tester.pumpWidget(box(from, child: content));
        await tester.wait(50);
        await tester.pumpWidget(box(to, child: content));
        await tester.wait(50);
      }
    }
    expect((builds, starts), (1, 1));

    // Only what depends on a text style is built again when that moves.
    await tester.pumpWidget(box(
        const Style(motion: linear, textStyle: TextStyle(fontSize: 50)),
        child: content));
    await tester.wait(50);
    await tester.wait(60);
    expect((builds, starts), (1, 1));
  });

  testWidgets('The box itself is only built again if its texts change',
      (tester) async {
    int builds = 0;
    debugOnRebuildDirtyWidget = (element, _) {
      if (element.widget is StyledContainer) builds++;
    };
    addTearDown(() => debugOnRebuildDirtyWidget = null);
    Widget at(double size, Color color, {TextStyle? text}) => page(
          StyledContainer(
            style: Style(
                width: size, color: color, textStyle: text, motion: linear),
            animations: const [
              Keyframes([Style(turns: 0), Style(turns: 1)],
                  timeline: StyleTimeline.repeat(Duration(seconds: 1))),
            ],
            child: const Text('Hello'),
          ),
        );
    Future<int> buildsOnTheWay() async {
      builds = 0;
      for (int i = 0; i < 9; i++) {
        await tester.wait(10);
      }
      return builds;
    }

    await tester.pumpWidget(at(100, yellow));
    await tester.pumpWidget(at(200, red));
    expect(await buildsOnTheWay(), 0);
    await tester.pumpWidget(at(200, red, text: const TextStyle(color: yellow)));
    expect(await buildsOnTheWay(), 9);
    await tester.wait(50);
    expect(await buildsOnTheWay(), 0);
  });

  testWidgets('The texts around it can change on the way', (tester) async {
    Widget box({required double around, required double? own}) => page(
          DefaultTextStyle(
            style: TextStyle(fontSize: around, color: red),
            child: StyledContainer(
              style: Style(
                  motion: linear,
                  textStyle: own == null ? null : TextStyle(fontSize: own)),
              child: const Text('Hello'),
            ),
          ),
        );
    double size() =>
        tester.widget<RichText>(find.byType(RichText)).text.style!.fontSize!;
    await tester.pumpWidget(box(around: 10, own: null));
    await tester.pumpWidget(box(around: 10, own: 30));
    await tester.wait(50);
    expect(size(), 20);
    await tester.pumpWidget(box(around: 50, own: 30));
    expect(size(), 40);
    await tester.wait(50);
    expect(size(), 30);
  });

  testWidgets('An icon keeps its color if something else changes on the way',
      (tester) async {
    Color color() => tester
        .firstWidget<IconTheme>(find.descendant(
            of: find.byType(StyledContainer), matching: find.byType(IconTheme)))
        .data
        .color!;
    Widget box(Color fill, {double value = 0, Color? text = yellow}) => page(
          IconTheme(
            data: const IconThemeData(color: red),
            child: StyledContainer(
              value: value,
              style: Style(
                  color: fill,
                  painter: const Brackets(),
                  motion: linear,
                  textStyle: TextStyle(color: text)),
              child: const SizedBox.square(dimension: 10),
            ),
          ),
        );
    for (final (text, icon) in const [(yellow, yellow), (null, red)]) {
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(box(red, text: text));
      await tester.pumpWidget(box(blue, text: text));
      for (int i = 0; i < 12; i++) {
        await tester.wait(10);
        expect(color(), icon);
        // This looks the same as before.
        if (i == 3) await tester.pumpWidget(box(blue, text: text));
      }
    }
    // It goes on to its new color, if there is one.
    await tester.pumpWidget(box(red, text: blue));
    await tester.wait(50);
    final half = color();
    expect(half, isSameColorAs(Color.lerp(red, blue, 0.5)!));
    await tester.pumpWidget(box(red, text: blue));
    expect(color(), isSameColorAs(half));
    await tester.wait(60);
    expect(color(), blue);
  });

  testWidgets('A text gets its new alignment halfway', (tester) async {
    Widget box(TextAlign? align) => page(DefaultTextStyle(
          style: const TextStyle(),
          textAlign: TextAlign.justify,
          child: StyledContainer(
            style: Style(motion: linear, textAlign: align),
            child: const Text('Hello'),
          ),
        ));
    TextAlign align() =>
        tester.renderObject<RenderParagraph>(find.text('Hello')).textAlign;
    await tester.pumpWidget(box(TextAlign.end));
    expect(align(), TextAlign.end);
    TextAlign last = TextAlign.end;
    for (final next in [TextAlign.center, null, TextAlign.right]) {
      await tester.pumpWidget(box(next));
      await tester.wait(40);
      expect(align(), last);
      await tester.wait(20);
      last = next ?? TextAlign.justify;
      expect(align(), last);
      await tester.wait(50);
      expect(align(), last);
    }
  });

  testWidgets('An icon also has the right color with an animation on top',
      (tester) async {
    const icon = Key('icon');
    Widget box(Color? text, Style frame) => page(
          DefaultTextStyle(
            style: const TextStyle(color: yellow),
            child: IconTheme(
              data: const IconThemeData(color: red),
              child: StyledContainer(
                key: ValueKey(frame),
                style: Style(motion: linear, textStyle: TextStyle(color: text)),
                animations: [
                  Keyframes([frame, frame],
                      timeline: const StyleTimeline.animation(
                          AlwaysStoppedAnimation(0.5))),
                ],
                child: const SizedBox.square(key: icon, dimension: 10),
              ),
            ),
          ),
        );
    for (final (frame, expected) in [
      // This one has nothing to do with it.
      (const Style(scale: 2), Color.lerp(red, blue, 0.5)!),
      (const Style(textStyle: TextStyle(color: yellow)), yellow),
    ]) {
      await tester.pumpWidget(box(null, frame));
      await tester.pumpWidget(box(blue, frame));
      await tester.wait(50);
      final color = IconTheme.of(tester.element(find.byKey(icon))).color!;
      expect(color, isSameColorAs(expected), reason: '$frame');
    }
  });

  testWidgets('It can be moved to another place, or go away, at any time',
      (tester) async {
    final key = GlobalKey();
    Widget box(double width) => StyledContainer(
        key: key,
        style: Style(width: width, height: 10, motion: linear),
        child: const Text('Hello'));
    await tester.pumpWidget(page(Column(children: [box(100)])));
    await tester.pumpWidget(page(Column(children: [box(200)])));
    await tester.wait(50);
    expect(tester.getSize(find.byKey(key)).width, 150);
    await tester.pumpWidget(page(Row(children: [box(200)])));
    expect(tester.getSize(find.byKey(key)).width, 150);
    await tester.wait(25);
    expect(tester.getSize(find.byKey(key)).width, closeTo(175, 1e-9));
    await tester.pumpWidget(const SizedBox());
    await tester.wait(100);
    expect(tester.takeException(), isNull);
  });

  testWidgets('A new style that looks the same changes nothing',
      (tester) async {
    Style style() => Style(
        width: 100,
        shadows: [BoxShadow(blurRadius: 2.0 * 3)],
        gradient: LinearGradient(colors: [red, blue].toList()),
        painter: Stripes(int.parse('3')));
    await tester.pumpWidget(box(style()));
    await tester.pump();
    await tester.pumpWidget(box(style()));
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('It only lays out what it has to', (tester) async {
    int layouts = 0;
    final content = _CountLayouts(() => layouts++);
    Widget at(Style style) => box(style, child: content);
    const same = Style(motion: linear, width: 100, height: 100);
    await tester.pumpWidget(at(same));
    layouts = 0;
    // The size stays the same.
    await tester.pumpWidget(at(same.copyWith(
        color: red, offset: const Offset(5, 5), scale: 2, opacity: 0.5)));
    for (int i = 0; i < 12; i++) {
      await tester.wait(10);
    }
    expect(layouts, 0);
  });
}

class _Content extends StatefulWidget {
  const _Content({required this.onBuild, required this.onStart});
  final VoidCallback onBuild, onStart;
  @override
  State<_Content> createState() => _ContentState();
}

class _ContentState extends State<_Content> {
  @override
  void initState() {
    super.initState();
    widget.onStart();
  }

  @override
  Widget build(BuildContext context) {
    widget.onBuild();
    return const SizedBox(width: 50, height: 20);
  }
}

class _CountLayouts extends SingleChildRenderObjectWidget {
  const _CountLayouts(this.onLayout);
  final VoidCallback onLayout;
  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderCountLayouts(onLayout);
}

class _RenderCountLayouts extends RenderProxyBox {
  _RenderCountLayouts(this.onLayout);
  final VoidCallback onLayout;
  @override
  void performLayout() {
    onLayout();
    size = constraints.smallest;
  }
}
