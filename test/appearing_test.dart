import 'dart:math';

import 'package:animated_styled_widget/animated_styled_widget.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/box.dart';

const linear = StyleMotion.curve(Duration(milliseconds: 200), Curves.linear);
const inner = ValueKey('inner');

/// Until somebody has seen a box, it is as if it had just been built. So
/// nothing that changes until then makes a difference to one that is new.
void main() {
  RenderBox around(WidgetTester tester) =>
      tester.renderObject(find.byKey(const ValueKey('around')));
  Size size(WidgetTester tester) =>
      tester.box(find.byKey(inner)).geometry.box.size;
  Style style(WidgetTester tester) => tester.box(find.byKey(inner)).style;

  testWidgets('A box starts with the style that it has when it appears', (
    tester,
  ) async {
    const red = Color(0xFFFF0000), blue = Color(0xFF0000FF);
    final scrolling = ScrollController();
    addTearDown(scrolling.dispose);
    Widget build(Style style) => page(SingleChildScrollView(
          controller: scrolling,
          child: Column(children: [
            const SizedBox(height: 1000),
            StyledContainer(
              key: inner,
              style: style.copyWith(
                  height: 100, motion: linear, hidden: const Style(opacity: 0)),
            ),
            const SizedBox(height: 900),
          ]),
        ));
    await tester.pumpWidget(build(const Style(width: 100, color: red)));
    await tester.wait(100);
    await tester.pumpWidget(build(const Style(width: 200, color: blue)));
    expect(size(tester), const Size(200, 100));
    await tester.wait(100);
    expect(style(tester).opacity, 0);

    scrolling.jumpTo(700);
    await tester.pump();
    for (final opacity in [0.25, 0.5, 0.75, 1]) {
      await tester.wait(50);
      expect(style(tester).opacity ?? 1, closeTo(opacity, 0.001));
      expect(style(tester).color, blue);
      expect(size(tester), const Size(200, 100));
    }
  });

  testWidgets('A box appears if its space has become smaller', (tester) async {
    Widget build(double height, {bool isCovered = false}) => page(
          StyledContainer(
            style: Style(
                width: 200,
                height: height,
                childAlignment: Alignment.center,
                motion: StyleMotion.none),
            child: TickerMode(
              enabled: !isCovered,
              child: ConstrainedBox(
                constraints: BoxConstraints(maxHeight: height),
                child: const StyledContainer(
                  key: inner,
                  style: Style(
                      width: 50,
                      height: 300,
                      motion: linear,
                      hidden: Style(opacity: 0)),
                ),
              ),
            ),
          ),
        );
    await tester.pumpWidget(build(260, isCovered: true));
    await tester.pumpWidget(build(40, isCovered: true));
    await tester.wait(50);
    expect(size(tester), const Size(50, 40));
    expect(style(tester).opacity, 0);
    // It used to stay as high as before. In the middle of the smaller space, it
    // started above that, and so nobody ever saw it.
    await tester.pumpWidget(build(40));
    await tester.pumpAndSettle();
    expect(size(tester), const Size(50, 40));
    expect(style(tester).opacity, null);
  });

  group('What is around a box grows along with it:', () {
    for (final (name, build) in <(String, Widget Function(Widget box))>[
      ('IntrinsicWidth', (box) => IntrinsicWidth(child: box)),
      ('IntrinsicHeight', (box) => IntrinsicHeight(child: box)),
      (
        'a menu',
        (box) => IntrinsicWidth(
            child: Column(mainAxisSize: MainAxisSize.min, children: [box]))
      ),
      ('a wrap', (box) => Wrap(children: [box])),
    ]) {
      testWidgets(name, (tester) async {
        await tester.pumpWidget(page(KeyedSubtree(
          key: const ValueKey('around'),
          child: build(const StyledContainer(
            key: inner,
            style: Style(motion: linear, hidden: Style(width: 0, height: 0)),
            child: SizedBox(width: 80, height: 40),
          )),
        )));
        for (final part in [0, 0.25, 0.5, 0.75, 1]) {
          final Size(:width, :height) = around(tester).size;
          expect(width, closeTo(80 * part, 0.01));
          expect(height, closeTo(40 * part, 0.01));
          await tester.wait(50);
        }
      });
    }
  });

  group('The content of a box in a menu has its size from the start:', () {
    /// A box in another one, which appears or opens, with a text of 180 px.
    Widget boxes({required bool appears, required bool isOpen}) =>
        StyledContainer(
          key: const ValueKey('around'),
          style: Style(
              width: isOpen ? null : 0,
              motion: linear,
              hidden: appears ? const Style(width: 0) : null),
          child: const StyledContainer(
            key: inner,
            style: Style(motion: linear),
            child: Text('Some words in here', style: TextStyle(fontSize: 10)),
          ),
        );

    Future<void> film(WidgetTester tester, Widget Function(Widget box) menu,
        void Function(double part, double around, Size content) look,
        {required bool appears}) async {
      await tester.pumpWidget(const SizedBox());
      Widget build({required bool isOpen}) =>
          page(menu(boxes(appears: appears, isOpen: isOpen)));
      if (!appears) await tester.pumpWidget(build(isOpen: false));
      await tester.pumpWidget(build(isOpen: true));
      for (final part in [0.0, 0.25, 0.5, 0.75, 1.0]) {
        final box = tester.box(find.byKey(const ValueKey('around')));
        look(part, box.geometry.box.width, size(tester));
        await tester.wait(50);
      }
    }

    testWidgets('beside something else', (tester) async {
      for (final alignment in [
        CrossAxisAlignment.start,
        CrossAxisAlignment.stretch,
      ]) {
        for (final beside in [0.0, 20.0, 100.0, 160.0]) {
          await film(
            tester,
            appears: true,
            (box) => IntrinsicWidth(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: alignment,
                children: [box, SizedBox(width: beside, height: 10)],
              ),
            ),
            (part, around, content) {
              final reason = '$alignment beside $beside at $part';
              final width = alignment == CrossAxisAlignment.start
                  ? 180 * part
                  : max(beside, 180 * part);
              expect(around, closeTo(width, 0.01), reason: reason);
              expect(content, const Size(180, 10), reason: reason);
            },
          );
        }
      }
    });

    testWidgets('that is not wide enough for it', (tester) async {
      for (final appears in [true, false]) {
        double before = 0;
        await film(
          tester,
          appears: appears,
          (box) => ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 90),
              child: IntrinsicWidth(child: box)),
          (part, around, content) {
            expect(around, inInclusiveRange(before, 90));
            before = around;
            expect(content, const Size(90, 30),
                reason: 'appears: $appears, at $part');
          },
        );
        expect(before, 90);
      }
    });
  });

  testWidgets('A box that has faded in follows its space at once', (
    tester,
  ) async {
    // Nobody had to lay it out while it did that.
    Widget build(double width) => page(SizedBox(
          width: width,
          child: const Column(children: [
            StyledContainer(
              key: inner,
              style: Style(motion: linear, hidden: Style(opacity: 0)),
              child: Text('Two words', style: TextStyle(fontSize: 10)),
            ),
          ]),
        ));
    await tester.pumpWidget(build(100));
    await tester.pumpAndSettle();
    expect(size(tester).height, 10);
    await tester.pumpWidget(build(60));
    expect(size(tester).height, 20);
    await tester.pumpWidget(build(100));
    expect(size(tester).height, 10);
    expect(tester.binding.hasScheduledFrame, isFalse);
  });
}
