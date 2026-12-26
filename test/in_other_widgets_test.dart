import 'dart:math';

import 'package:animated_styled_widget/animated_styled_widget.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/box.dart';
import 'support/marker.dart';
import 'support/pixels.dart';

const linear = StyleMotion.curve(Duration(milliseconds: 100), Curves.linear);

void main() {
  final box = find.byType(StyledContainer);

  /// Shows a widget with a small box and then with a large one, and calls
  /// [check] in each frame of the motion, with how far it is.
  Future<void> grow(
      WidgetTester tester, Widget Function({required bool isLarge}) build,
      {Style small = const Style(width: 50, height: 20),
      Style large = const Style(width: 150, height: 60),
      required void Function(double t) check}) async {
    await tester.pumpWidget(build(isLarge: false));
    check(0);
    await tester.pumpWidget(build(isLarge: true));
    for (int i = 0; i <= 10; i++) {
      check(i / 10);
      await tester.wait(10);
    }
    expect(tester.takeException(), isNull);
    expect(tester.binding.hasScheduledFrame, isFalse);
  }

  StyledContainer sized({required bool isLarge, Widget? child}) =>
      StyledContainer(
        style: isLarge
            ? const Style(width: 150, height: 60, motion: linear)
            : const Style(width: 50, height: 20, motion: linear),
        child: child,
      );

  const next = Key('next');
  const neighbour = SizedBox(key: next, width: 30, height: 30);

  Rect rectOf(WidgetTester tester, Key key) => tester.getRect(find.byKey(key));

  testWidgets('What is next to it moves along', (tester) async {
    for (final MapEntry(key: name, value: parent)
        in <String, Widget Function(List<Widget>)>{
      'Row': (children) => Row(children: children),
      'Column': (children) => Column(children: children),
      'Wrap': (children) => Wrap(children: children),
      'ListView': (children) => ListView(children: [
            for (final child in children)
              Align(
                  alignment: Alignment.topLeft, heightFactor: 1, child: child),
          ]),
      'SingleChildScrollView': (children) =>
          SingleChildScrollView(child: Column(children: children)),
      'CustomScrollView': (children) => CustomScrollView(slivers: [
            for (final child in children)
              SliverToBoxAdapter(child: Center(child: child)),
          ]),
      'IntrinsicHeight': (children) => IntrinsicHeight(
          child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: children)),
      'IntrinsicWidth': (children) => IntrinsicWidth(
          child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: children)),
      'Table': (children) => Table(
            defaultColumnWidth: const IntrinsicColumnWidth(),
            children: [TableRow(children: children)],
          ),
    }.entries) {
      await grow(
          tester,
          ({required isLarge}) => page(parent([
                sized(isLarge: isLarge),
                neighbour,
              ])), check: (t) {
        final rect = tester.getRect(box), other = rectOf(tester, next);
        expect(rect.size,
            within(distance: 1e-9, from: Size(50 + 100 * t, 20 + 40 * t)),
            reason: '$name at $t');
        expect(
            (other.left - rect.right).abs() < 1e-9 ||
                (other.top - rect.bottom).abs() < 1e-9,
            isTrue,
            reason: '$name at $t: $rect $other');
      });
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('A row in a table grows with it', (tester) async {
    const below = Key('below');
    await grow(
        tester,
        ({required isLarge}) => page(Align(
              alignment: Alignment.topLeft,
              child: Table(
                columnWidths: const {0: IntrinsicColumnWidth()},
                children: [
                  TableRow(children: [
                    sized(isLarge: isLarge),
                    const TableCell(
                        verticalAlignment: TableCellVerticalAlignment.fill,
                        child: SizedBox(key: next)),
                  ]),
                  const TableRow(
                      children: [SizedBox(), Text('Hi', key: below)]),
                ],
              ),
            )), check: (t) {
      expect(rectOf(tester, next).height, closeTo(20 + 40 * t, 1e-9));
      expect(rectOf(tester, below).top, closeTo(20 + 40 * t, 1e-9));
      // The other column has the rest of the width.
      expect(rectOf(tester, next).left, closeTo(50 + 100 * t, 1e-9));
    });
  });

  testWidgets('If it had to be smaller than it wanted, it grows from there',
      (tester) async {
    const inner = Key('inner');
    for (final isHigher in [true, false]) {
      await grow(
        tester,
        ({required isLarge}) {
          final child = StyledContainer(
            key: inner,
            style: Style(
              width: 60,
              height: 60,
              // It also wants to have another size at the same time.
              margin: EdgeInsets.all(isLarge ? 5 : 0),
              motion: linear,
            ),
          );
          return page(StyledContainer(
            style: Style(
              width: isHigher || isLarge ? null : 40,
              height: isHigher && !isLarge ? 40 : null,
              childAlignment: Alignment.topLeft,
              motion: linear,
            ),
            child: isHigher
                ? IntrinsicHeight(
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [Flexible(child: child)],
                    ),
                  )
                : IntrinsicWidth(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [child],
                    ),
                  ),
          ));
        },
        check: (t) {
          final Size(:width, :height) =
              tester.box(find.byKey(inner)).geometry.box.size;
          // In the first frame, it can't know yet whether it gets more space
          // now. So it can be one frame behind.
          expect(isHigher ? height : width,
              moreOrLessEquals(40 + 20 * t, epsilon: 1.01),
              reason: 'higher: $isHigher, $t');
          expect(isHigher ? width : height, 60);
        },
      );
      await tester.pumpWidget(const SizedBox());
    }
  });

  group('A box that gets less space than it asks for', () {
    const bouncy = StyleMotion.spring(bounce: 0.5);
    const slow = StyleMotion.curve(Duration(milliseconds: 200), Curves.linear);
    // This first goes a bit into the other direction.
    const backwards =
        StyleMotion.curve(Duration(milliseconds: 200), Curves.easeInBack);
    final content = find.byType(Marker);

    for (final axis in Axis.values) {
      final isWide = axis == Axis.horizontal;
      double of(Size size) => isWide ? size.width : size.height;

      Style style(double? length,
              {double padding = 0, StyleMotion motion = bouncy}) =>
          Style(
              width: isWide ? length : null,
              height: isWide ? null : length,
              padding: isWide
                  ? EdgeInsets.symmetric(horizontal: padding)
                  : EdgeInsets.symmetric(vertical: padding),
              motion: motion);

      /// If it [isAsked], the parent finds out how much the box wants, and then
      /// gives it that or the [most] that there is.
      /// It can also have to give it at [least] so much.
      Widget build(double most, Style style,
          {double least = 0,
          double around = 0,
          bool isAsked = true,
          int? plays,
          Widget child = const Marker(Size(100, 100))}) {
        final box = StyledContainer(
          style: style,
          animations: [
            if (plays != null)
              Keyframes(
                  [const Style(), Style(width: 60, height: 60), const Style()],
                  trigger: StyleTrigger.change(plays),
                  timeline:
                      const StyleTimeline.time(Duration(milliseconds: 200)),
                  curve: Curves.linear),
          ],
          child: child,
        );
        final padded = Padding(padding: EdgeInsets.all(around), child: box);
        return page(ConstrainedBox(
          constraints: isWide
              ? BoxConstraints(minWidth: least, maxWidth: most)
              : BoxConstraints(minHeight: least, maxHeight: most),
          child: switch (axis) {
            _ when !isAsked => padded,
            Axis.horizontal => IntrinsicWidth(child: padded),
            Axis.vertical => IntrinsicHeight(child: padded),
          },
        ));
      }

      testWidgets('stays in there ($axis)', (tester) async {
        final frames = {
          true: <(double, double)>[],
          false: <(double, double)>[]
        };
        for (final MapEntry(key: isAsked, value: all) in frames.entries) {
          await tester.pumpWidget(const SizedBox());
          for (final (length, padding, motion, frames) in const [
            (100.0, 20.0, bouncy, 1),
            (102.0, 20.0, bouncy, 20),
            (160.0, 0.0, bouncy, 4),
            (150.0, 5.0, bouncy, 4),
            (95.0, 20.0, bouncy, 20),
            (140.0, 0.0, backwards, 2),
            (150.0, 0.0, backwards, 20),
            // It is as large as its content.
            (null, 0.0, backwards, 2),
            (null, 20.0, backwards, 2),
            (null, 30.0, backwards, 20),
          ]) {
            await tester.pumpWidget(build(
                90, style(length, padding: padding, motion: motion),
                isAsked: isAsked));
            for (int i = 0; i < frames; i++) {
              all.add((
                of(tester.box().geometry.box.size),
                of(tester.getSize(content))
              ));
              await tester.wait(16);
            }
          }
        }
        for (final (i, (box, content)) in frames[true]!.indexed) {
          expect(box, closeTo(90, 0.01), reason: 'frame $i');
          // What is in it is where it would be without the question.
          expect(content, closeTo(frames[false]![i].$2, 0.01),
              reason: 'frame $i');
        }
      });

      testWidgets('goes no further than that ($axis)', (tester) async {
        for (final motion in const [linear, StyleMotion.spring(), bouncy]) {
          // It can also get another style anywhere on its way.
          for (int next = 0; next < 30; next += 2) {
            await tester.pumpWidget(const SizedBox());
            await tester.pumpWidget(build(130, style(60, motion: motion)));
            await tester.pumpWidget(build(130, style(140, motion: motion)));
            double last = 60;
            for (int i = 0; i < 40; i++) {
              if (i == next) {
                await tester.pumpWidget(
                    build(130, style(150, padding: 10, motion: motion)));
              }
              final reason = '$motion, $next, frame $i';
              final length = of(tester.box().geometry.box.size);
              expect(length, inInclusiveRange(last - 0.01, 130.01),
                  reason: reason);
              if (motion != bouncy) {
                expect(of(tester.getSize(content)), lessThan(130.01),
                    reason: reason);
              }
              last = length;
              await tester.wait(8);
            }
            expect(last, closeTo(130, 0.01));
          }
        }
      });

      testWidgets('leaves it when keyframes say so ($axis)', (tester) async {
        await tester
            .pumpWidget(build(90, style(100, motion: linear), plays: 0));
        await tester
            .pumpWidget(build(90, style(130, motion: linear), plays: 1));
        double least = 90;
        for (int i = 0; i < 40; i++) {
          final Style(:width, :height) = tester.style();
          final length = of(tester.box().geometry.box.size);
          expect(length, lessThan(90.01), reason: 'frame $i');
          expect(
              length, greaterThan(min(90, (isWide ? width : height)!) - 0.01),
              reason: 'frame $i');
          expect(of(tester.getSize(content)), closeTo(length, 1.1),
              reason: 'frame $i');
          least = min(least, length);
          await tester.wait(8);
        }
        expect(least, lessThan(75));
        await tester.pumpAndSettle();
        expect(of(tester.box().geometry.box.size), closeTo(90, 0.01));
      });

      testWidgets('fills it when there is more ($axis)', (tester) async {
        await tester.pumpWidget(build(90, style(100)));
        // It asks for more and more until it gets all of that. And it still
        // wants more then.
        await tester.pumpWidget(build(130, style(140)));
        double last = 90;
        for (int i = 0; i < 40; i++) {
          final length = of(tester.box().geometry.box.size);
          expect(length, inInclusiveRange(last - 0.01, last + 5),
              reason: 'frame $i');
          last = length;
          await tester.wait(8);
        }
        expect(last, closeTo(130, 0.1));
      });

      testWidgets('lays out its content for what there really is ($axis)',
          (tester) async {
        // In one line, the text would be 390 wide. Before, it isn't cut off.
        const before = Text('word', style: TextStyle(fontSize: 10));
        final child = isWide
            ? const Text('word word word word word word word word',
                style: TextStyle(fontSize: 10))
            : const Marker(Size(100, 400));
        for (final around in const [0.0, 10.0]) {
          Widget show(double? length, Widget child) =>
              build(200, style(length, motion: linear),
                  around: around, child: child);
          await tester.pumpWidget(const SizedBox());
          await tester.pumpWidget(show(60, before));
          await tester.pumpWidget(show(null, child));
          for (int i = 0; i < 15; i++) {
            expect(of(tester.getSize(find.byWidget(child))),
                closeTo(200 - 2 * around, 0.01),
                reason: 'frame $i, with $around around it');
            await tester.wait(8);
          }
        }
      });

      testWidgets('goes on if it has to fill it all of a sudden ($axis)',
          (tester) async {
        for (int next = 1; next < 12; next++) {
          await tester.pumpWidget(const SizedBox());
          await tester.pumpWidget(build(130, style(60, motion: slow)));
          await tester.pumpWidget(build(130, style(400, motion: slow)));
          double last = 60;
          for (int i = 0; i < 30; i++) {
            if (i == next) {
              await tester
                  .pumpWidget(build(130, style(400, motion: slow), least: 130));
            }
            final length = of(tester.box().geometry.box.size);
            expect(length, inInclusiveRange(last - 0.01, last + 14),
                reason: '$next, frame $i');
            last = length;
            await tester.wait(8);
          }
          expect(last, closeTo(130, 0.01));
        }
      });

      testWidgets('takes its content along when there is more ($axis)',
          (tester) async {
        // The content can also be another one then.
        for (final length in const [100.0, 104.0]) {
          await tester.pumpWidget(const SizedBox());
          await tester.pumpWidget(build(60, style(null, motion: slow)));
          await tester.pumpWidget(build(
              300, style(null, padding: 10, motion: slow),
              child: Marker(Size.square(length))));
          for (int i = 0; i < 30; i++) {
            final box = of(tester.box().geometry.box.size);
            final padding = min(i / 25, 1) * 20;
            expect(box, closeTo(60 + min(i / 25, 1) * (length - 40), 0.1),
                reason: 'frame $i');
            expect(of(tester.getSize(content)), closeTo(box - padding, 0.1),
                reason: 'frame $i');
            await tester.wait(8);
          }
        }
      });

      testWidgets('is where it belongs once there is enough again ($axis)',
          (tester) async {
        final style140 = style(140, motion: slow);
        final style260 = style(260, motion: slow);
        for (int frames = 1; frames < 23; frames += 3) {
          await tester.pumpWidget(const SizedBox());
          await tester.pumpWidget(build(300, style140));
          await tester.pumpWidget(build(300, style260));
          for (int i = 0; i < 30; i++) {
            // Its style stays the same all the time.
            if (i == 2) await tester.pumpWidget(build(90, style260));
            if (i == 2 + frames) await tester.pumpWidget(build(300, style260));
            final box = of(tester.box().geometry.box.size);
            if (i < 2 || i >= 2 + frames) {
              expect(box, closeTo(140 + min(i / 25, 1) * 120, 0.1),
                  reason: 'after $frames frames, frame $i');
            } else {
              expect(box, lessThan(140 + 2 / 25 * 120 + 0.1),
                  reason: 'after $frames frames, frame $i');
            }
            await tester.wait(8);
          }
        }
      });

      testWidgets('does not go back if there is more and more ($axis)',
          (tester) async {
        final goal = style(260, motion: slow);
        await tester.pumpWidget(build(300, style(140, motion: slow)));
        await tester.pumpWidget(build(300, goal));
        double last = 140;
        for (int i = 0; i < 30; i++) {
          // At first, there is less than it asks for, and then it is enough.
          if (i >= 2) await tester.pumpWidget(build(90 + 14.0 * (i - 2), goal));
          final box = of(tester.box().geometry.box.size);
          expect(box, inInclusiveRange(last - 0.05, last + 14),
              reason: 'frame $i');
          last = box;
          await tester.wait(8);
        }
        expect(last, closeTo(260, 0.01));
      });

      testWidgets('takes its time if there is less all of a sudden ($axis)',
          (tester) async {
        for (int frames = 1; frames < 25; frames += 3) {
          await tester.pumpWidget(const SizedBox());
          await tester.pumpWidget(build(300, style(140, motion: slow)));
          await tester.pumpWidget(build(300, style(260, motion: slow)));
          for (int i = 0; i < frames; i++) {
            await tester.wait(8);
          }
          double last = of(tester.box().geometry.box.size);
          // It still gets there in the 200 ms that its motion takes.
          final most = (last - 90) / (25 - frames) + 0.1;
          await tester.pumpWidget(build(90, style(260, motion: slow)));
          for (int i = 0; i < 40; i++) {
            final length = of(tester.box().geometry.box.size);
            expect(length, inInclusiveRange(last - most, last + 0.01),
                reason: 'after $frames frames, frame $i');
            last = length;
            await tester.wait(8);
          }
          expect(last, closeTo(90, 0.01));
        }
      });

      testWidgets('turns around if there is more again ($axis)',
          (tester) async {
        for (int frames = 1; frames < 20; frames += 3) {
          await tester.pumpWidget(const SizedBox());
          await tester.pumpWidget(build(300, style(140, motion: slow)));
          await tester.pumpWidget(build(300, style(260, motion: slow)));
          for (int i = 0; i < 12; i++) {
            await tester.wait(8);
          }
          await tester.pumpWidget(build(90, style(260, motion: slow)));
          for (int i = 0; i < frames; i++) {
            await tester.wait(8);
          }
          double last = of(tester.box().geometry.box.size);
          await tester.pumpWidget(build(300, style(240, motion: slow)));
          for (int i = 0; i < 30; i++) {
            final length = of(tester.box().geometry.box.size);
            expect(length, inInclusiveRange(last - 0.01, last + 6.1),
                reason: 'after $frames frames, frame $i');
            last = length;
            await tester.wait(8);
          }
          expect(last, closeTo(240, 0.01));
        }
      });

      testWidgets('goes on from there, whatever moves then ($axis)',
          (tester) async {
        final inner = find.byKey(const Key('inner'));
        const time = StyleTimeline.time(Duration(milliseconds: 160));
        Widget build(double most, double length,
            {double around = 0, int plays = 0}) {
          final box = StyledContainer(
            key: const Key('inner'),
            style: style(length, motion: slow),
            animations: [
              Keyframes([const Style(), style(80), const Style()],
                  trigger: StyleTrigger.change(plays),
                  timeline: time,
                  curve: Curves.linear),
            ],
            child: const Marker(Size(30, 30)),
          );
          return page(StyledContainer(
            style: Style(padding: EdgeInsets.all(around), motion: slow),
            child: ConstrainedBox(
              constraints: isWide
                  ? BoxConstraints(maxWidth: most)
                  : BoxConstraints(maxHeight: most),
              child: isWide
                  ? IntrinsicWidth(child: box)
                  : IntrinsicHeight(child: box),
            ),
          ));
        }

        for (int next = 1; next < 20; next++) {
          await tester.pumpWidget(const SizedBox());
          await tester.pumpWidget(build(90, 200));
          // It gets more space and another style, keyframes begin, and later
          // the box around it moves, too.
          await tester.pumpWidget(build(300, 130, plays: 1));
          double last = 90;
          for (int i = 0; i < 60; i++) {
            if (i == next) {
              await tester.pumpWidget(build(300, 130, plays: 1, around: 10));
            }
            final length = of(tester.getSize(inner));
            expect(length, closeTo(last, 6), reason: '$next, frame $i');
            last = length;
            await tester.wait(8);
          }
          expect(last, closeTo(130, 0.01));
        }
      });

      group('and has a box in it ($axis)', () {
        final outer = box.first, inner = box.last;

        Widget within(double most, Style style, Style inner) =>
            build(most, style,
                child: StyledContainer(
                    style: inner, child: const Marker(Size(30, 30))));

        testWidgets('that gets another style', (tester) async {
          for (final length in const [160.0, 120.0]) {
            for (int next = 1; next < 25; next += 2) {
              await tester.pumpWidget(const SizedBox());
              await tester.pumpWidget(within(
                  90, style(null, motion: slow), style(60, motion: slow)));
              final now = style(null, padding: 10, motion: slow);
              await tester
                  .pumpWidget(within(90, now, style(140, motion: slow)));
              double last = 60;
              for (int i = 0; i < 50; i++) {
                if (i == next) {
                  await tester
                      .pumpWidget(within(90, now, style(length, motion: slow)));
                }
                final box = of(tester.box(outer).geometry.box.size);
                // It wants more than there is all the time.
                expect(box, inInclusiveRange(last - 0.05, 90.01),
                    reason: '$length after $next frames, frame $i');
                last = box;
                await tester.wait(8);
              }
            }
          }
        });

        testWidgets('that suddenly gets more space from it', (tester) async {
          Widget build(double around, double length) {
            final box = StyledContainer(
                style: style(length, motion: slow),
                child: const Marker(Size(30, 30)));
            return page(StyledContainer(
              style: style(around, motion: StyleMotion.none)
                  .merge(const Style(childAlignment: Alignment.topLeft)),
              child: isWide
                  ? IntrinsicWidth(child: box)
                  : IntrinsicHeight(child: box),
            ));
          }

          for (int next = 1; next < 15; next += 3) {
            await tester.pumpWidget(const SizedBox());
            await tester.pumpWidget(build(60, 60));
            await tester.pumpWidget(build(60, 200));
            for (int i = 0; i < 30; i++) {
              if (i == next) await tester.pumpWidget(build(300, 200));
              // It goes on for the time that its own motion still takes.
              final part = ((i - next) / (25 - next)).clamp(0, 1);
              expect(of(tester.box(inner).geometry.box.size),
                  closeTo(60 + 140 * part, 0.1),
                  reason: 'after $next frames, frame $i');
              await tester.wait(8);
            }
          }
        });

        testWidgets('that fills it', (tester) async {
          final fills = [
            style(double.infinity, motion: slow),
            Style(
                minWidth: isWide ? 150 : null,
                minHeight: isWide ? null : 150,
                motion: slow),
          ];
          for (final inside in fills) {
            for (int next = 1; next < 20; next += 2) {
              await tester.pumpWidget(const SizedBox());
              await tester.pumpWidget(within(
                  60, style(100, motion: slow), style(20, motion: slow)));
              await tester
                  .pumpWidget(within(60, style(200, motion: slow), inside));
              double last = 20;
              for (int i = 0; i < 40; i++) {
                if (i == next) {
                  await tester.pumpWidget(
                      within(300, style(200, motion: slow), inside));
                }
                // It never goes back.
                final box = of(tester.box(inner).geometry.box.size);
                expect(box, greaterThan(last - 0.05),
                    reason: '$inside after $next frames, frame $i');
                last = box;
                await tester.wait(8);
              }
              expect(last, closeTo(200, 0.01));
            }
          }
        });

        testWidgets('that fills it in the end', (tester) async {
          Widget beside(double most, Style around, Style style) {
            final parts = Flex(
              direction: flipAxis(axis),
              mainAxisSize: MainAxisSize.min,
              children: [
                StyledContainer(style: style),
                SizedBox(width: isWide ? 80 : 20, height: isWide ? 20 : 80),
              ],
            );
            return build(most, around,
                isAsked: false,
                child: isWide
                    ? IntrinsicWidth(child: parts)
                    : IntrinsicHeight(child: parts));
          }

          Style around(double padding) =>
              style(null, padding: padding, motion: slow)
                  .merge(const Style(childAlignment: Alignment.topLeft));
          await tester
              .pumpWidget(beside(60, around(0), style(100, motion: slow)));
          await tester
              .pumpWidget(beside(100, around(1), style(200, motion: slow)));
          double last = 60;
          for (int i = 0; i < 30; i++) {
            final length = of(tester.getSize(find.byType(Flex)));
            expect(length, inInclusiveRange(last - 0.01, last + 7),
                reason: 'frame $i');
            last = length;
            await tester.wait(8);
          }
          expect(last, closeTo(98, 0.01));
        });
      });
    }

    testWidgets('goes straight to its place when there is more of it',
        (tester) async {
      // Its content is like a text, which is higher in a narrow box.
      Widget build(double most, double padding) => page(ConstrainedBox(
            constraints: BoxConstraints(maxWidth: most),
            child: IntrinsicWidth(
              child: StyledContainer(
                style: Style(padding: EdgeInsets.all(padding), motion: linear),
                child: const Marker(Size(130, 30)),
              ),
            ),
          ));
      await tester.pumpWidget(build(90, 0));
      await tester.wait(16);
      const start = Size(90, 130 / 90 * 30), end = Size(154, 54);
      expect(tester.getSize(box), start);
      // The space and the style can change in the same frame.
      await tester.pumpWidget(build(210, 12));
      for (int i = 0; i <= 10; i++) {
        final Size(:width, :height) = tester.getSize(box);
        final expected = Size.lerp(start, end, i / 10)!;
        expect(width, closeTo(expected.width, 0.05), reason: 'frame $i');
        expect(height, closeTo(expected.height, 0.05), reason: 'frame $i');
        await tester.wait(10);
      }
      expect(tester.getSize(box), end);
    });
  });

  group('If its parent adds something to what it asks for', () {
    // This doesn't mean that the box needs all of that on its way.
    const next = Key('next');
    Widget center(Widget child) => Center(child: child);
    final parents = <String, (Widget Function(Widget box), Finder)>{
      'a dialog stays as wide as its title': (
        (box) => AlertDialog(
            title: const Text('Do you want to delete it?'), content: box),
        find.byType(IntrinsicWidth)
      ),
      'the columns of a table go straight to their places': (
        (box) => center(SizedBox(
            width: 400,
            child: Table(
                defaultColumnWidth: const IntrinsicColumnWidth(),
                children: [
                  TableRow(children: [box, const Text('Open', key: next)]),
                ]))),
        find.byKey(next)
      ),
      'a field gets as wide as the entry of its menu': (
        (box) => center(DropdownMenu(initialSelection: 1, dropdownMenuEntries: [
              DropdownMenuEntry(value: 1, label: 'Mail', labelWidget: box),
            ])),
        find.byType(DropdownMenu<int>)
      ),
      'a tile gets as wide as its title': (
        (box) => center(IntrinsicWidth(
            child: ListTile(title: box, trailing: const Icon(Icons.check)))),
        find.byType(ListTile)
      ),
      'a menu only gets one step wider': (
        (box) => center(IntrinsicWidth(
            key: next,
            stepWidth: 56,
            child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: box))),
        find.byKey(next)
      ),
    };
    for (final MapEntry(key: name, value: (parent, finder))
        in parents.entries) {
      testWidgets(name, (tester) async {
        final isLarge = ValueNotifier(true);
        addTearDown(isLarge.dispose);
        await tester.pumpWidget(MaterialApp(
            home: Material(
                child: parent(ValueListenableBuilder(
                    valueListenable: isLarge,
                    builder: (context, isLarge, child) => StyledContainer(
                        style: Style(padding: EdgeInsets.all(isLarge ? 12 : 4)),
                        child: child),
                    child: const Marker(Size(72, 20)))))));
        double left() => tester.getRect(finder).left;
        final ends = [left()];
        isLarge.value = false;
        await tester.pumpAndSettle();
        ends.add(left());
        // It can also turn around on its way.
        for (final turn in [1, 5, 40]) {
          isLarge.value = true;
          for (int i = 0; i < 80; i++) {
            if (i == turn) isLarge.value = false;
            await tester.wait(16);
            expect(
                left(),
                inInclusiveRange(
                    ends.reduce(min) - 0.5, ends.reduce(max) + 0.5),
                reason: 'frame $i, turned in frame $turn');
          }
        }
      });
    }
  });

  group('The color of a tile in it goes along', () {
    // The Material around the box draws it, and also the ink of a button. In a
    // list, there is something between them that hides from it what has moved.
    const yellow = Color(0xFFFFCC00);
    const tile = ListTile(tileColor: yellow, title: Text('Mail'));
    final parents = <String, Widget Function(Widget box)>{
      'on a page': (box) => Align(alignment: Alignment.topLeft, child: box),
      'in a list': (box) => ListView(children: [box]),
    };
    for (final MapEntry(key: name, value: parent) in parents.entries) {
      testWidgets(name, (tester) async {
        for (final style in const [
          Style(offset: Offset(0, 100)),
          Style(padding: EdgeInsets.only(top: 100)),
        ]) {
          Future<Pixels> show(Style style) => pixelsOf(
              tester,
              Material(
                  type: MaterialType.transparency,
                  child: parent(StyledContainer(
                      style: style.copyWith(motion: linear), child: tile))),
              size: const Size(200, 200));
          await tester.pumpWidget(const SizedBox());
          await show(const Style());
          Pixels pixels = await show(style);
          for (int i = 0; i <= 10; i++) {
            // The tile is 56 high.
            final reason = '$style, frame $i';
            expect(pixels.at(190, 10 * i + 4), yellow, reason: reason);
            expect(pixels.at(190, 10 * i + 52), yellow, reason: reason);
            if (i > 0) {
              expect(pixels.at(190, 10 * i - 4), isNot(yellow), reason: reason);
            }
            await tester.wait(10);
            pixels = await pixelsNow(tester);
          }
        }
      });
    }
  });

  testWidgets('A text in it breaks at its edge, also on the way',
      (tester) async {
    const slow = StyleMotion.curve(Duration(milliseconds: 200), Curves.linear);
    const text = Text('word word word word word word word word',
        style: TextStyle(fontSize: 10));
    for (final (isAsked, around) in const [
      (false, 0.0),
      (true, 0.0),
      (true, 10.0),
    ]) {
      for (final lengths in const [
        [60.0, null],
        [60.0, 170.0, null],
        [null, 60.0],
        [null, 100.0, 170.0],
        [60.0, double.infinity, 100.0],
      ]) {
        await tester.pumpWidget(const SizedBox());
        double? last;
        for (final (i, length) in lengths.indexed) {
          final box = Padding(
            padding: EdgeInsets.all(around),
            child: StyledContainer(
                style: Style(width: length, motion: slow), child: text),
          );
          await tester.pumpWidget(page(ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 200),
            child: isAsked ? IntrinsicWidth(child: box) : box,
          )));
          // The next style comes while it still moves.
          for (int frame = 0; frame < (i == 1 ? 15 : 30); frame++) {
            final reason = '$lengths, $i, frame $frame, asked: $isAsked, '
                'with $around around it';
            final width = tester.getSize(find.byWidget(text)).width;
            expect(width, closeTo(tester.box().geometry.box.width, 0.01),
                reason: reason);
            expect(width, closeTo(last ?? width, 14), reason: reason);
            last = width;
            await tester.wait(8);
          }
        }
      }
    }
  });

  testWidgets('A table is as wide as what it contains', (tester) async {
    const bouncy = StyleMotion.spring(bounce: 0.5);
    for (final (large, text) in const [
      (Style(width: 90, motion: bouncy), 'A b'),
      (
        Style(maxWidth: 120, textStyle: TextStyle(fontSize: 20)),
        'A text that is longer than the ones around it'
      ),
    ]) {
      Widget build({required bool isLarge}) => page(Center(
              child: Table(
            defaultColumnWidth: const IntrinsicColumnWidth(),
            children: [
              TableRow(children: [
                StyledContainer(
                    style: isLarge ? large : const Style(),
                    child: Text(isLarge ? text : 'A b')),
                neighbour,
              ])
            ],
          )));
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(build(isLarge: false));
      await tester.pumpWidget(build(isLarge: true));
      double last = tester.getSize(box).width;
      while (tester.binding.hasScheduledFrame) {
        await tester.wait(16);
        final width = tester.getSize(box).width;
        expect((width - last).abs(), lessThan(20));
        last = width;
      }
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('A row around it does not get higher because it gets wider',
      (tester) async {
    // The row asks how high the box would be with the width that it has at the
    // moment. The text doesn't break in the end, so it doesn't on the way
    // either.
    const words = Key('words');
    for (final (from, to) in const [
      (EdgeInsets.zero, EdgeInsets.symmetric(horizontal: 60)),
      (EdgeInsets.symmetric(horizontal: 60), EdgeInsets.zero),
    ]) {
      Widget build(EdgeInsets padding) => page(IntrinsicHeight(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                StyledContainer(
                    style: Style(padding: padding, motion: linear),
                    child: const Text('A few words',
                        key: words, style: TextStyle(fontSize: 20))),
                const SizedBox(key: next, width: 10),
              ],
            ),
          ));
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(build(from));
      final width = tester.getSize(box).width;
      final height = tester.getSize(find.byKey(words)).height;
      await tester.pumpWidget(build(to));
      for (int i = 0; i <= 10; i++) {
        expect(tester.getSize(box).width,
            closeTo(width + (to.left - from.left) * i / 5, 1e-6));
        for (final key in [words, next]) {
          expect(rectOf(tester, key).height, height, reason: '$to, frame $i');
        }
        await tester.wait(10);
      }
    }
  });

  testWidgets('It moves to the next line of a Wrap when it has to',
      (tester) async {
    await grow(
        tester,
        ({required isLarge}) => page(Center(
              child: SizedBox(
                width: 130,
                child: Wrap(children: [neighbour, sized(isLarge: isLarge)]),
              ),
            )), check: (t) {
      // It can't be wider than the parent.
      final width = min(130, 50 + 100 * t);
      expect(tester.getSize(box).width, closeTo(width, 1e-9));
      expect(tester.getRect(box).top > rectOf(tester, next).top,
          width > 100 + 1e-9);
    });
  });

  testWidgets('Texts in it stay on the line of the texts around it',
      (tester) async {
    double baseline(String text) {
      final paragraph = tester.renderObject<RenderBox>(find.text(text));
      final distance = paragraph.getDryBaseline(
          paragraph.constraints, TextBaseline.alphabetic);
      return paragraph.localToGlobal(Offset(0, distance!)).dy;
    }

    Widget build({required bool isLarge}) => page(Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            const Text('Total'),
            StyledContainer(
              style: Style(
                  padding: EdgeInsets.all(isLarge ? 30 : 4),
                  textStyle: TextStyle(fontSize: isLarge ? 40 : 14),
                  motion: linear),
              child: const Text('42'),
            ),
          ],
        ));
    await tester.pumpWidget(build(isLarge: false));
    await tester.pumpWidget(build(isLarge: true));
    for (int i = 0; i <= 11; i++) {
      expect(baseline('Total'), closeTo(baseline('42'), 1e-6), reason: '$i');
      await tester.wait(10);
    }
    expect(tester.getSize(box).height, 100);

    // The same in the middle of a text.
    Widget inText({required bool isLarge}) =>
        page(Text.rich(TextSpan(children: [
          const TextSpan(text: 'It is '),
          WidgetSpan(
            alignment: PlaceholderAlignment.baseline,
            baseline: TextBaseline.alphabetic,
            child: sized(isLarge: isLarge, child: const Text('42')),
          ),
          const TextSpan(text: ' of them'),
        ])));
    await tester.pumpWidget(inText(isLarge: false));
    await tester.pumpWidget(inText(isLarge: true));
    for (int i = 0; i <= 10; i++) {
      expect(tester.getSize(box).width, closeTo(50 + 10 * i, 1e-9));
      await tester.wait(10);
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('They also do that while a box around them measures',
      (tester) async {
    Widget build(String text, double padding, Style style) =>
        page(StyledContainer(
          key: ValueKey(style.motion),
          style: Style(padding: EdgeInsets.all(padding), motion: linear),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              const Text('Total'),
              StyledContainer(style: style, child: Text(text)),
            ],
          ),
        ));
    for (final motion in [StyleMotion.none, linear]) {
      final small = Style(padding: const EdgeInsets.all(8), motion: motion);
      await tester.pumpWidget(build('0', 0, small));
      // In the end, nobody has to ask the text how large this box is. But the
      // line of the text is another one in each frame.
      final large = small.copyWith(width: 150, height: 40);
      for (int i = 0; i <= 11; i++) {
        await tester.pumpWidget(build('$i' * (i + 1), 20, large));
        expect(tester.takeException(), isNull);
        expect(tester.getTopLeft(find.text('$i' * (i + 1))).dy,
            closeTo(tester.getTopLeft(find.text('Total')).dy, 1e-6));
        await tester.wait(10);
      }
    }
  });

  testWidgets('They also do that if nothing depends on the size of their box',
      (tester) async {
    Widget build({required bool isLarge}) => page(Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            const Text('Total'),
            StyledContainer(
              style: Style(
                  padding: EdgeInsets.all(isLarge ? 30 : 4), motion: linear),
              child: SizedBox(
                width: 100,
                height: 60,
                child: StyledContainer(
                  style: Style(
                      padding: EdgeInsets.only(top: isLarge ? 20 : 0),
                      motion: linear),
                  child: const Text('42'),
                ),
              ),
            ),
          ],
        ));
    await tester.pumpWidget(build(isLarge: false));
    await tester.pumpWidget(build(isLarge: true));
    for (int i = 0; i <= 11; i++) {
      expect(tester.takeException(), isNull, reason: '$i');
      expect(tester.getTopLeft(find.text('Total')).dy,
          closeTo(tester.getTopLeft(find.text('42')).dy, 1e-6),
          reason: '$i');
      await tester.wait(10);
    }
  });

  group('A widget that has asked for one hears when it changes', () {
    // Nothing but the baseline changes for the widgets around this [box].
    Widget total(Widget box) => page(IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              const Text('Total'),
              SizedBox(
                width: 100,
                height: 90,
                child: Padding(padding: const EdgeInsets.all(2), child: box),
              ),
            ],
          ),
        ));

    void expectSameLine(WidgetTester tester, [int? step]) {
      expect(tester.takeException(), isNull, reason: '$step');
      expect(tester.getTopLeft(find.text('Total')).dy,
          closeTo(tester.getTopLeft(find.text('42')).dy, 1e-6),
          reason: '$step');
    }

    testWidgets('on the way', (tester) async {
      Widget build({required bool isLarge}) => total(StyledContainer(
            style: Style(
                padding: EdgeInsets.only(top: isLarge ? 40 : 0),
                childAlignment: Alignment.topLeft,
                motion: linear),
            child: StyledContainer(
              style: Style(
                  padding: EdgeInsets.all(isLarge ? 8 : 4), motion: linear),
              child: const Text('42'),
            ),
          ));
      await tester.pumpWidget(build(isLarge: false));
      await tester.pumpWidget(build(isLarge: true));
      final tops = <double>{};
      for (int i = 0; i <= 11; i++) {
        expectSameLine(tester, i);
        tops.add(tester.getTopLeft(find.text('42')).dy);
        await tester.wait(10);
      }
      expect(tops, hasLength(11));
    });

    testWidgets('after that', (tester) async {
      Widget build({required double top, required double topInside}) =>
          total(StyledContainer(
            style: Style(
                padding: EdgeInsets.only(top: top),
                childAlignment: Alignment.topLeft,
                motion: linear),
            child: Column(
              children: [
                SizedBox(
                  height: 30,
                  child: StyledContainer(
                    style: Style(
                        padding: EdgeInsets.only(top: topInside),
                        motion: StyleMotion.none),
                    child: const Text('42'),
                  ),
                ),
                StyledContainer(style: Style(height: top, motion: linear)),
              ],
            ),
          ));
      await tester.pumpWidget(build(top: 0, topInside: 0));
      for (final topInside in [0.0, 10.0, 4.0]) {
        await tester.pumpWidget(build(top: 20, topInside: topInside));
        await tester.pumpAndSettle();
        expectSameLine(tester);
        await tester.pumpWidget(build(top: 20, topInside: topInside + 6));
        expectSameLine(tester);
        await tester.pumpWidget(build(top: 0, topInside: topInside + 6));
        await tester.pumpAndSettle();
      }
    });
  });

  testWidgets('It does not change its mind about them in the same frame',
      (tester) async {
    Widget line(Widget box) => Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [box, const Text('kg')],
        );
    const slow = StyleMotion.curve(Duration(milliseconds: 400), Curves.linear);
    Widget build({required bool isLarge}) => page(IntrinsicHeight(
          child: line(StyledContainer(
            style: Style(height: isLarge ? 100 : 60, motion: linear),
            child: line(StyledContainer(
              style: Style(
                  height: double.infinity,
                  padding: EdgeInsets.only(top: isLarge ? 0 : 20),
                  childAlignment: Alignment.center,
                  motion: slow),
              child: const Text('42'),
            )),
          )),
        ));
    await tester.pumpWidget(build(isLarge: true));
    await tester.pumpWidget(build(isLarge: false));
    // The outer box is there first. From then on, it only has one question
    // instead of two, but the inner one has gone two ways until then.
    for (int i = 0; i <= 41; i++) {
      await tester.wait(10);
      expect(tester.takeException(), isNull, reason: '$i');
    }
  });

  testWidgets('New content is never squeezed, whoever has asked for the box',
      (tester) async {
    for (final parent in <Widget Function(Widget)>[
      (child) => child,
      (child) => IntrinsicHeight(child: child),
      (child) => IntrinsicWidth(child: IntrinsicHeight(child: child)),
    ]) {
      Widget build(double? width, Size content) => page(IntrinsicWidth(
            child: StyledContainer(
              style: Style(width: width, motion: linear),
              child: parent(StyledContainer(
                child: StyledContainer(child: Marker(content, key: next)),
              )),
            ),
          ));
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(build(null, const Size(30, 20)));
      await tester.pumpWidget(build(60, const Size(30, 20)));
      await tester.wait(50);
      await tester.pumpWidget(build(double.infinity, const Size(150, 20)));
      expect(tester.getSize(find.byKey(next)), const Size(150, 20));
    }
  });

  testWidgets('It stays in the middle of a widget that always has one size',
      (tester) async {
    Widget build({required bool isLarge}) => page(StyledContainer(
          style: const Style(
              width: 200,
              height: 100,
              childAlignment: Alignment.center,
              motion: StyleMotion.none),
          child: SizedBox(
            width: isLarge ? 100 : 60,
            height: 20,
            child: StyledContainer(
              style: Style(
                  margin: EdgeInsets.all(isLarge ? 5 : 0), motion: linear),
              child: const Marker(Size(10, 10)),
            ),
          ),
        ));
    await tester.pumpWidget(build(isLarge: false));
    await tester.pumpWidget(build(isLarge: true));
    for (int i = 0; i <= 11; i++) {
      final inner = tester.box(box.last);
      expect(inner.localToGlobal(inner.geometry.box.center),
          within(distance: 1e-6, from: const Offset(400, 300)),
          reason: '$i');
      await tester.wait(10);
    }
  });

  testWidgets('It moves in everything that first asks how large it is',
      (tester) async {
    // Both of these can't do without an end to their space.
    const message = Row(children: [
      SizedBox(width: 24, height: 24),
      Expanded(child: Text('This password is wrong.')),
    ]);
    const card = Column(children: [Text('Short'), Spacer(), Text('Buy')]);
    final parents = <String, (Widget, Widget Function(Widget box))>{
      'a dialog': (message, (box) => AlertDialog(content: box)),
      'a column of a dialog': (
        message,
        (box) => AlertDialog(
            title: const Text('Account'),
            content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [const Text('Password'), box]))
      ),
      'a menu': (message, (box) => Center(child: IntrinsicWidth(child: box))),
      'a table': (
        message,
        (box) => Center(
                child: Table(
                    defaultColumnWidth: const IntrinsicColumnWidth(),
                    children: [
                  TableRow(children: [box, const Text('Next')])
                ]))
      ),
      'cards of the same height': (
        card,
        (box) => Center(
                child: IntrinsicHeight(
                    child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                  Expanded(child: box),
                  const Expanded(
                      child: Text('A text that needs a lot more space than '
                          'the one in the box next to it')),
                ])))
      ),
    };
    const small = Style(padding: EdgeInsets.all(4), motion: linear);
    const large =
        Style(padding: EdgeInsets.all(12), textStyle: TextStyle(fontSize: 20));
    const frames = [Style(), large, Style()];
    final boxes = <String, Widget Function(Widget child, {required bool isOn})>{
      'another style': (child, {required isOn}) => StyledContainer(
          style: isOn ? small.merge(large) : small, child: child),
      'a hidden style': (child, {required isOn}) => StyledContainer(
          style: small.copyWith(hidden: const Style(height: 0)),
          hidden: isOn,
          child: child),
      for (final (name, trigger, timeline) in [
        (
          'the time',
          StyleTrigger.change,
          const StyleTimeline.time(Duration(milliseconds: 200))
        ),
        (
          'the same again and again',
          (_) => const StyleTrigger.enter(WidgetState.selected),
          const StyleTimeline.repeat(Duration(milliseconds: 100), reverse: true)
        ),
        (
          'a state',
          (_) => const StyleTrigger.visible(),
          const StyleTimeline.state(WidgetState.selected)
        ),
        (
          'a value',
          (_) => const StyleTrigger.visible(),
          const StyleTimeline.value()
        ),
      ])
        name: (child, {required isOn}) => StyledContainer(
            style: small,
            states: {if (isOn) WidgetState.selected},
            value: isOn ? 0.7 : 0,
            animations: [
              Keyframes(frames, trigger: trigger(isOn), timeline: timeline)
            ],
            child: child),
    };
    for (final MapEntry(key: parent, value: (child, around))
        in parents.entries) {
      for (final MapEntry(key: name, value: build) in boxes.entries) {
        await tester.pumpWidget(const SizedBox());
        double least = double.infinity, most = 0;
        for (final isOn in [false, true, false]) {
          await tester.pumpWidget(MaterialApp(
              home: Material(child: around(build(child, isOn: isOn)))));
          for (int i = 0; i < 15; i++) {
            final reason = '$name in $parent, $isOn, frame $i';
            expect(tester.takeException(), isNull, reason: reason);
            // It has all the space that it has asked for, and nothing else.
            expect(tester.box().geometry.box.topLeft, Offset.zero,
                reason: reason);
            final Size(:width, :height) = tester.getSize(box);
            least = min(least, width + height);
            most = max(most, width + height);
            await tester.wait(16);
          }
        }
        // Cards of the same height are stretched, so none of them can close.
        if (!name.contains('hidden') || !parent.contains('cards')) {
          expect(most, greaterThan(least + 5), reason: '$name in $parent');
        }
        expect(tester.takeException(), isNull);
      }
    }
    await tester.pumpWidget(const SizedBox());
  });

  group('If a line breaks in a box, it still fills its place', () {
    const text = Text('Aaaaa Bbbbb Ccccc');
    final parents = <String, Widget Function(Widget box)>{
      'cards of the same height': (box) => IntrinsicHeight(
              child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                Expanded(child: box),
                const SizedBox(width: 5, height: 24),
              ])),
      'a menu': (box) => IntrinsicWidth(child: box),
      'a table': (box) =>
          Table(defaultColumnWidth: const IntrinsicColumnWidth(), children: [
            TableRow(children: [box])
          ]),
      'a row': (box) => Row(children: [Expanded(child: box)]),
    };
    for (final MapEntry(key: name, value: parent) in parents.entries) {
      testWidgets('in $name', (tester) async {
        const slow =
            StyleMotion.curve(Duration(milliseconds: 480), Curves.linear);
        const small = Style(
            padding: EdgeInsets.all(4),
            textStyle: TextStyle(fontSize: 10, height: 1));
        for (final other in const [
          Style(textStyle: TextStyle(fontSize: 17)),
          Style(padding: EdgeInsets.all(24)),
          Style(padding: EdgeInsets.symmetric(horizontal: 30)),
          Style(
              padding: EdgeInsets.all(18),
              textStyle: TextStyle(fontStyle: FontStyle.italic)),
        ]) {
          final large = small.merge(other);
          for (final (kind, build) in <(String, Widget Function(bool isOn))>[
            (
              'another style',
              (isOn) => StyledContainer(
                  style: (isOn ? large : small).copyWith(motion: slow),
                  child: text)
            ),
            (
              'keyframes',
              (isOn) => StyledContainer(
                    style: small,
                    animations: [
                      Keyframes([small, large, small],
                          trigger: StyleTrigger.change(isOn),
                          timeline: const StyleTimeline.time(
                              Duration(milliseconds: 960)),
                          curve: Curves.linear)
                    ],
                    child: text,
                  )
            ),
          ]) {
            Widget page(bool isOn) => MaterialApp(
                home: Material(
                    child: Center(
                        child: SizedBox(
                            width: 130,
                            child: Center(child: parent(build(isOn)))))));
            await tester.pumpWidget(const SizedBox());
            double heightOfText() =>
                tester.getSize(find.text(text.data!)).height;
            await tester.pumpWidget(page(false));
            expect(heightOfText(), 20);
            await tester.pumpWidget(page(true));
            Size before = tester.getSize(box);
            double most = 0;
            for (int i = 0; i < 80; i++) {
              final reason = '$kind, $other, frame $i';
              expect(tester.takeException(), isNull, reason: reason);
              final size = tester.getSize(box);
              expect(tester.box().geometry.box.size,
                  within(distance: 0.01, from: size),
                  reason: reason);
              // Each line is at least 10 pixels high.
              expect((size.height - before.height).abs(), lessThan(5),
                  reason: reason);
              before = size;
              most = max(most, heightOfText());
              await tester.wait(16);
            }
            expect(most, greaterThanOrEqualTo(30),
                reason: 'A line has to break');
          }
        }
        await tester.pumpWidget(const SizedBox());
      });
    }
  });

  testWidgets('What it contains can depend on how much space there is',
      (tester) async {
    final widths = <double>[];
    Widget build({required bool isLarge}) => page(Center(
          child: StyledContainer(
            style: Style(
                width: isLarge ? 150 : 50,
                padding: const EdgeInsets.all(5),
                motion: linear),
            child: LayoutBuilder(builder: (context, constraints) {
              widths.add(constraints.maxWidth);
              return SizedBox(height: constraints.maxWidth / 2);
            }),
          ),
        ));
    await tester.pumpWidget(build(isLarge: false));
    expect(widths, [40]);
    await tester.pumpWidget(build(isLarge: true));
    for (int i = 0; i <= 10; i++) {
      expect(widths.last, closeTo(40 + 10 * i, 1e-9));
      expect(tester.getSize(box),
          within(distance: 1e-6, from: Size(50 + 10.0 * i, 30 + 5.0 * i)));
      await tester.wait(10);
    }
    expect(tester.takeException(), isNull);

    // Without a width, it takes all that there is, also when it appears.
    await tester.pumpWidget(page(StyledContainer(
      key: const Key('appears'),
      style: const Style(
          padding: EdgeInsets.all(5),
          motion: linear,
          hidden: Style(padding: EdgeInsets.all(20), opacity: 0)),
      child: LayoutBuilder(builder: (context, constraints) {
        widths.add(constraints.maxWidth);
        return const SizedBox(width: 30, height: 30);
      }),
    )));
    for (int i = 0; i < 12; i++) {
      await tester.wait(10);
    }
    expect(widths.last, 790);
    expect(tester.getSize(box), const Size(40, 40));
    expect(tester.takeException(), isNull);
  });

  testWidgets('What that builds keeps its state', (tester) async {
    final starts = <String>[];
    final keys = {'wide': GlobalKey(), 'narrow': GlobalKey()};
    Widget build({required bool isNarrow, bool hasGlobalKeys = false}) =>
        Center(
          child: SizedBox(
            width: 300,
            child: StyledContainer(
              style: Style(
                  padding: EdgeInsets.symmetric(horizontal: isNarrow ? 100 : 0),
                  motion: linear),
              child: LayoutBuilder(builder: (context, constraints) {
                final name = constraints.maxWidth > 200 ? 'wide' : 'narrow';
                return _Started(name,
                    key: hasGlobalKeys ? keys[name] : ValueKey(name),
                    starts: starts);
              }),
            ),
          ),
        );
    await tester.pumpWidget(build(isNarrow: false));
    starts.clear();
    await tester.pumpWidget(build(isNarrow: true));
    while (tester.binding.hasScheduledFrame) {
      await tester.wait(5);
    }
    // The box only has to know once how large all of it will be.
    expect(starts, ['narrow', 'wide', 'narrow']);

    // With such a key, the old one stays until the new one is really there.
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(build(isNarrow: false, hasGlobalKeys: true));
    starts.clear();
    await tester.pumpWidget(build(isNarrow: true, hasGlobalKeys: true));
    while (tester.binding.hasScheduledFrame) {
      await tester.wait(5);
    }
    expect(starts, ['narrow', 'narrow']);
  });

  testWidgets('What it contains stays as it is while it closes',
      (tester) async {
    final scroll = ScrollController(initialScrollOffset: 300);
    final pages = PageController(initialPage: 2);
    addTearDown(scroll.dispose);
    addTearDown(pages.dispose);
    const row = SizedBox(height: 40, child: Text('Row'));
    const contents = {
      'SizedBox.expand': SizedBox.expand(child: Text('Hi')),
      'Column with Expanded': Column(children: [Expanded(child: Text('Hi'))]),
      'Column that stretches': Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [Text('Hi')]),
      'Stack': Stack(children: [Positioned(bottom: 0, child: Text('Hi'))]),
      'Scaffold': Scaffold(body: Text('Hi')),
      'TextField': Material(child: TextField()),
    };
    for (final MapEntry(key: name, value: content) in {
      ...contents,
      'ListView': ListView.builder(
          controller: scroll, itemBuilder: (context, i) => row),
      'SingleChildScrollView': SingleChildScrollView(
          controller: scroll, child: Column(children: List.filled(40, row))),
      'CustomScrollView': CustomScrollView(controller: scroll, slivers: [
        SliverList.builder(itemBuilder: (context, i) => row),
      ]),
      'GridView': GridView.count(
          controller: scroll,
          crossAxisCount: 2,
          children: List.filled(40, row)),
      'PageView': PageView(controller: pages, children: List.filled(5, row)),
    }.entries) {
      for (final closed in const [Style(width: 0), Style(height: 0)]) {
        Widget build({required bool isOpen}) => MaterialApp(
              home: Center(
                child: StyledContainer(
                  style:
                      (isOpen ? const Style(width: 200, height: 200) : closed)
                          .copyWith(motion: linear),
                  child: KeyedSubtree(key: next, child: content),
                ),
              ),
            );
        await tester.pumpWidget(const SizedBox());
        // If it is closed from the start, nobody knows how large it will be.
        await tester.pumpWidget(build(isOpen: false));
        await tester.pumpWidget(build(isOpen: true));
        await tester.wait(110);
        final before = tester.getSize(find.byKey(next));
        if (scroll.hasClients) scroll.jumpTo(300);
        if (pages.hasClients) pages.jumpToPage(2);
        await tester.pump();
        for (final isOpen in [false, true]) {
          await tester.pumpWidget(build(isOpen: isOpen));
          for (int i = 0; i < 12; i++) {
            final Size(:width, :height) = tester.getSize(find.byKey(next));
            // In the other direction, the box has the size of its content.
            if (closed.width == 0) expect(width, before.width, reason: name);
            if (closed.height == 0) expect(height, before.height, reason: name);
            await tester.wait(10);
          }
          expect(tester.takeException(), isNull, reason: '$name $closed');
        }
        expect(tester.getSize(find.byKey(next)), before, reason: name);
        if (scroll.hasClients) expect(scroll.offset, 300, reason: name);
        if (pages.hasClients) expect(pages.page, 2, reason: name);
      }
    }
  });

  testWidgets('Its content can change', (tester) async {
    Widget build(String text, Style style) => page(StyledContainer(
        style: style.copyWith(motion: linear), child: Text(text)));
    double width() => tester.getSize(box).width;
    await tester.pumpWidget(build('Save', const Style()));
    final short = width();
    // On its own, the box has a new size at once, like every other widget.
    await tester.pumpWidget(build('Saving changes', const Style()));
    final long = width();
    expect(long, greaterThan(short * 2));
    expect(tester.binding.hasScheduledFrame, isFalse);

    // Together with a new style, it moves there.
    await tester.pumpWidget(build('Save', const Style()));
    await tester.pumpWidget(
        build('Saving changes', const Style(padding: EdgeInsets.all(20))));
    for (int i = 0; i <= 10; i++) {
      expect(width(), closeTo(short + (long + 40 - short) * i / 10, 1e-6));
      await tester.wait(10);
    }

    // And also if there was nothing before.
    await tester.pumpWidget(page(const StyledContainer(
        style: Style(width: 10, height: 10, motion: linear))));
    await tester.wait(100);
    await tester.wait(10);
    await tester.pumpWidget(build('Save', const Style()));
    expect(width(), closeTo(10, 1e-9));
    await tester.wait(50);
    expect(width(), closeTo((10 + short) / 2, 1e-9));
    await tester.wait(60);
    expect(width(), short);
  });

  testWidgets('It gets there smoothly if its content does', (tester) async {
    // This is what the README recommends for a content that changes.
    Widget build(double height, {double padding = 10}) => Center(
          child: StyledContainer(
            style: Style(
                padding: EdgeInsets.all(padding),
                color: Colors.red,
                motion: linear),
            child: AnimatedSize(
              duration: const Duration(milliseconds: 100),
              child: SizedBox(key: next, width: 50, height: height),
            ),
          ),
        );
    double height() => tester.getSize(box).height;
    await tester.pumpWidget(build(40));
    expect(height(), 60);
    await tester.pumpWidget(build(140));
    expect(height(), 60);
    await tester.wait(50);
    expect(height(), closeTo(110, 1e-9));
    await tester.wait(50);
    expect(height(), 160);
    // Both at once. This takes a bit longer.
    await tester.pumpWidget(build(40, padding: 30));
    double last = height();
    while (tester.binding.hasScheduledFrame) {
      await tester.wait(10);
      expect((height() - last).abs(), lessThan(10));
      last = height();
    }
    expect(last, 100);
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('It can be the background of a button', (tester) async {
    int taps = 0;
    const style = Style(
      color: Color(0xFF000000),
      shape: StadiumBorder(),
      motion: linear,
      hovered: Style(color: Color(0xFF640000)),
      pressed: Style(color: Color(0xFFC80000)),
      disabled: Style(opacity: 0.5),
    );
    Widget build({required bool isOn}) => MaterialApp(
          home: Center(
            child: TextButton(
              clipBehavior: Clip.none,
              style: TextButton.styleFrom(
                backgroundColor: Colors.transparent,
                splashFactory: NoSplash.splashFactory,
              ).copyWith(
                overlayColor: const WidgetStatePropertyAll(Colors.transparent),
                backgroundBuilder: (context, states, child) =>
                    StyledContainer.controlled(
                        states: states, style: style, child: child),
              ),
              onPressed: isOn ? () => taps++ : null,
              child: const Text('Buy'),
            ),
          ),
        );
    await tester.pumpWidget(build(isOn: true));
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    addTearDown(mouse.removePointer);
    int red() => (tester.style().color!.r * 255).round();
    expect(red(), 0);
    final button = find.descendant(
        of: find.byType(TextButton), matching: find.byType(Material));
    expect(tester.getSize(box), tester.getSize(button));

    await mouse.moveTo(tester.getCenter(box));
    await tester.wait(0);
    await tester.wait(50);
    expect(red(), 50);
    await tester.wait(60);
    expect(red(), 100);
    await mouse.down(tester.getCenter(box));
    await tester.wait(0);
    await tester.wait(110);
    expect(red(), 200);
    await mouse.up();
    await tester.wait(0);
    await tester.wait(110);
    expect((red(), taps), (100, 1));
    await tester.pumpWidget(build(isOn: false));
    await tester.wait(110);
    expect(tester.style().opacity, 0.5);
    expect(tester.takeException(), isNull);
  });

  testWidgets('A button in it can be tapped, also on the way', (tester) async {
    int taps = 0;
    Widget build({required bool isLarge}) => MaterialApp(
          home: Center(
            child: StyledContainer(
              style: Style(
                  padding: EdgeInsets.all(isLarge ? 40 : 4),
                  offset: Offset(0, isLarge ? 200 : 0),
                  scale: isLarge ? 2 : 1,
                  turns: isLarge ? 0.25 : 0,
                  motion: linear),
              child: TextButton(
                  onPressed: () => taps++, child: const Text('Tap me')),
            ),
          ),
        );
    await tester.pumpWidget(build(isLarge: false));
    await tester.pumpWidget(build(isLarge: true));
    for (int i = 0; i <= 10; i++) {
      await tester.tap(find.text('Tap me'));
      await tester.wait(10);
      expect(taps, i + 1);
    }
  });

  group('A line of text in two boxes in a menu stays in one line', () {
    Widget menu(Widget child) => IntrinsicWidth(child: child);
    final text = find.text('Rename'), boxes = find.byType(StyledContainer);
    for (final (name, isInTwo, size) in const [
      ('when they get larger', false, 10.0),
      ('when they do that in another one', true, 10.0),
      ('when its letters do too', true, 17.7),
    ]) {
      testWidgets(name, (tester) async {
        Widget box(double padding, TextStyle? letters, Widget child) =>
            StyledContainer(
                style: Style(
                    padding: EdgeInsets.all(padding),
                    textStyle: letters,
                    motion: linear),
                child: child);
        Widget build(double padding, double size) {
          final inner = box(padding, null, const Text('Rename'));
          return page(menu(box(padding, TextStyle(fontSize: size),
              isInTwo ? menu(inner) : inner)));
        }

        await tester.pumpWidget(build(8, 10));
        await tester.pumpAndSettle();
        await tester.pumpWidget(build(13.3, size));
        for (int frame = 1; frame <= 12; frame++) {
          await tester.wait(10);
          final way = min(0.1 * frame, 1);
          final letter = 10 + (size - 10) * way;
          expect(tester.getSize(text).height, lessThan(letter + 1),
              reason: 'frame $frame');
          for (final (finder, sides) in [(boxes.last, 2), (boxes.first, 4)]) {
            // On Linux, each letter can be 1/64 of a pixel narrower.
            expect(tester.getSize(finder).width,
                closeTo(6 * letter + sides * (8 + 5.3 * way), 0.1),
                reason: 'frame $frame');
          }
        }
      });
    }
  });

  testWidgets('It goes on like that when it is laid out twice in a frame',
      (tester) async {
    bool isTwice = false;
    Widget build(double padding, double size) => page(_LaidOut(
        () => isTwice ? 2 : 1,
        child: StyledContainer(
            style: Style(textStyle: TextStyle(fontSize: size), motion: linear),
            child: StyledContainer(
                style: Style(padding: EdgeInsets.all(padding), motion: linear),
                child: const Text('Rename')))));
    await tester.pumpWidget(build(8, 10));
    await tester.pumpAndSettle();
    await tester.pumpWidget(build(13, 20));
    for (int frame = 1; frame <= 12; frame++) {
      isTwice = frame.isOdd;
      await tester.wait(10);
      expect(tester.getSize(box.first).width,
          closeTo(76 + 70 * min(0.1 * frame, 1), 1e-6),
          reason: 'frame $frame');
    }
  });

  testWidgets('A box can take its color from the texts around it',
      (tester) async {
    Widget build(double padding) => page(StyledContainer(
        style: Style(
            motion: linear,
            textStyle: TextStyle(
                color: const Color(0xFF1B1B1F), fontSize: 10 + padding)),
        child: Builder(
            builder: (context) => StyledContainer(
                style: Style(
                    color: DefaultTextStyle.of(context).style.color,
                    padding: EdgeInsets.all(padding),
                    motion: linear)))));
    await tester.pumpWidget(build(0));
    await tester.pumpWidget(build(20));
    for (int frame = 1; frame <= 12; frame++) {
      await tester.wait(10);
      // It doesn't start again in each frame.
      expect(tester.style(box.last).padding!.horizontal / 2,
          closeTo(min(2 * frame, 20), 1e-6));
    }
  });

  testWidgets('It can answer several questions of its parent at once',
      (tester) async {
    late List<double> answers;
    Widget build(Style style) => page(_Asking(
        (child) => answers = [
              for (final width in [60.0, 400.0, 30.0]) ...[
                child.getMaxIntrinsicHeight(width),
                child.getDryLayout(BoxConstraints(maxWidth: width)).height,
              ],
            ],
        child: StyledContainer(
            style: style.copyWith(motion: linear),
            child: const Marker(Size(120, 20)))));
    Future<void> expectHeights(double Function(int frame) padding) async {
      for (int frame = 0; frame <= 12; frame++) {
        final more = padding(frame);
        expect(
            answers,
            [
              for (final height in [40, 20, 80]) ...[
                for (int i = 0; i < 2; i++) closeTo(height + more, 1e-6),
              ],
            ],
            reason: 'frame $frame');
        // So the parent asks again.
        tester.box().markNeedsLayout();
        await tester.wait(10);
      }
    }

    await tester.pumpWidget(build(const Style(color: Colors.red)));
    await expectHeights((frame) => 0);
    // It stays as high as it is, although it changes.
    await tester.pumpWidget(build(const Style(color: Colors.blue)));
    await expectHeights((frame) => 0);
    await tester.pumpWidget(build(
        const Style(color: Colors.blue, padding: EdgeInsets.only(top: 50))));
    await expectHeights((frame) => min(5.0 * frame, 50));
  });

  testWidgets('It works with a Hero, and in another place of the tree',
      (tester) async {
    final key = GlobalKey();
    Widget inner({required bool isLarge}) => KeyedSubtree(
        key: key, child: sized(isLarge: isLarge, child: const Text('Hi')));
    await tester.pumpWidget(page(Center(child: inner(isLarge: false))));
    await tester.pumpWidget(
        page(Align(alignment: Alignment.topLeft, child: inner(isLarge: true))));
    for (int i = 0; i <= 10; i++) {
      expect(tester.getSize(box),
          within(distance: 1e-9, from: Size(50 + 10.0 * i, 20 + 4.0 * i)));
      await tester.wait(10);
    }

    final navigator = GlobalKey<NavigatorState>();
    Widget hero({required bool isLarge}) =>
        Center(child: Hero(tag: 'hero', child: sized(isLarge: isLarge)));
    await tester.pumpWidget(
        MaterialApp(navigatorKey: navigator, home: hero(isLarge: false)));
    navigator.currentState!.push(
        MaterialPageRoute<void>(builder: (context) => hero(isLarge: true)));
    for (int i = 0; i < 40; i++) {
      await tester.wait(16);
    }
    expect(tester.takeException(), isNull);
    expect(tester.getSize(box), const Size(150, 60));
  });
}

/// Says when its state is created.
class _Started extends StatefulWidget {
  const _Started(this.name, {required super.key, required this.starts});
  final String name;
  final List<String> starts;

  @override
  State<_Started> createState() => _StartedState();
}

class _StartedState extends State<_Started> {
  @override
  void initState() {
    super.initState();
    widget.starts.add(widget.name);
  }

  @override
  Widget build(BuildContext context) => const SizedBox(height: 20);
}

/// Lays out its child as often as this [times] says, and gives it a bit more
/// space each time.
class _LaidOut extends SingleChildRenderObjectWidget {
  const _LaidOut(this.times, {super.child});
  final int Function() times;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderLaidOut(times);
}

class _RenderLaidOut extends RenderProxyBox {
  _RenderLaidOut(this.times);
  final int Function() times;

  @override
  void performLayout() {
    for (int left = times(); left > 0; left--) {
      child!.layout(
          constraints.copyWith(maxHeight: constraints.maxHeight - left),
          parentUsesSize: true);
    }
    size = child!.size;
  }
}

/// Asks its child something before it gives it its place.
class _Asking extends SingleChildRenderObjectWidget {
  const _Asking(this.ask, {super.child});
  final void Function(RenderBox child) ask;

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderAsking(ask);
}

class _RenderAsking extends RenderProxyBox {
  _RenderAsking(this.ask);
  final void Function(RenderBox child) ask;

  @override
  void performLayout() {
    ask(child!);
    super.performLayout();
  }
}
