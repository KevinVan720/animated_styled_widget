import 'dart:math' show max;

import 'package:animated_styled_widget/animated_styled_widget.dart';
import 'package:animated_styled_widget/src/keyframes.dart';
import 'package:animated_styled_widget/src/style.dart';
import 'package:animated_styled_widget/src/style_timeline.dart';
import 'package:animated_styled_widget/src/style_trigger.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/box.dart';

const linear = StyleMotion.curve(Duration(milliseconds: 100), Curves.linear);

/// Goes 100 pixels to the right in 200 ms, starting at [Style.opacity] 0.
const enter = Keyframes([
  Style(offset: Offset(0, 0), opacity: 0),
  Style(offset: Offset(100, 0), opacity: 1),
],
    timeline: StyleTimeline.time(Duration(milliseconds: 200)),
    curve: Curves.linear);

/// The same, but without an end.
final beat = enter.copyWith(
    timeline: const StyleTimeline.repeat(Duration(milliseconds: 200)));

void main() {
  double x(WidgetTester tester, [Finder? finder]) =>
      tester.style(finder).offset?.dx ?? 0;

  /// The position every 50 ms.
  Future<List<double>> track(WidgetTester tester, int frames,
      [Finder? finder]) async {
    final all = <double>[];
    for (int i = 0; i < frames; i++) {
      all.add(double.parse(x(tester, finder).toStringAsFixed(6)));
      await tester.wait(50);
    }
    return all;
  }

  /// The whole of [enter].
  const whole = <double>[0, 25, 50, 75, 100, 50, 0, 0];
  const box = Key('box');

  group('If somebody can see the box', () {
    late ScrollController controller;
    setUp(() => controller = ScrollController());
    tearDown(() => controller.dispose());

    /// A page in which the box is 1000 pixels down. The screen has 600.
    Widget list(Widget child, {Clip clip = Clip.hardEdge}) =>
        page(SingleChildScrollView(
          controller: controller,
          clipBehavior: clip,
          child: Column(children: [
            const SizedBox(height: 1000),
            child,
            const SizedBox(height: 1000),
          ]),
        ));

    StyledContainer boxWith(StyleTrigger trigger,
            {Keyframes keyframes = enter,
            Style style = const Style(),
            VoidCallback? onEnd}) =>
        StyledContainer(
            key: box,
            style: const Style(width: 100, height: 100, motion: linear)
                .merge(style),
            animations: [keyframes.copyWith(trigger: trigger)],
            onEnd: onEnd);

    testWidgets('it starts, and before that it waits', (tester) async {
      int ends = 0;
      await tester.pumpWidget(
          list(boxWith(const StyleTrigger.visible(), onEnd: () => ends++)));
      await tester.wait(3000);
      expect(tester.style().opacity, 0);
      expect(tester.binding.hasScheduledFrame, isFalse);
      controller.jumpTo(399);
      await tester.pump();
      await tester.pump();
      expect(tester.binding.hasScheduledFrame, isFalse);

      // It doesn't lose a frame.
      controller.jumpTo(401);
      await tester.pump();
      expect(await track(tester, 8), whole);
      expect(ends, 1);

      // That was all.
      controller.jumpTo(0);
      await tester.pumpAndSettle();
      controller.jumpTo(500);
      await tester.pump();
      expect(await track(tester, 3), [0, 0, 0]);
      expect(ends, 1);
    });

    testWidgets('it starts again each time that the box comes back',
        (tester) async {
      await tester
          .pumpWidget(list(boxWith(const StyleTrigger.visible(once: false))));
      for (int i = 0; i < 3; i++) {
        controller.jumpTo(500);
        await tester.pump();
        expect(await track(tester, 8), whole);
        // Not while it is only a bit outside.
        controller.jumpTo(1050);
        await tester.pump();
        expect(await track(tester, 2), [0, 0]);
        controller.jumpTo(500);
        await tester.pump();
        expect(await track(tester, 2), [0, 0]);
        controller.jumpTo(i == 1 ? 1100 : 0);
        await tester.pump();
        expect(tester.binding.hasScheduledFrame, i != 5);
        await tester.pumpAndSettle();
      }
    });

    testWidgets('it can want to see more than a bit', (tester) async {
      for (final (fraction, start) in [
        (0.0, 400.0), (0.25, 425.0), (0.5, 450.0), (1.0, 500.0), //
      ]) {
        await tester.pumpWidget(const SizedBox());
        await tester.pumpWidget(
            list(boxWith(StyleTrigger.visible(fraction: fraction))));
        controller.jumpTo(start - 1);
        await tester.pump();
        expect(await track(tester, 3), [0, 0, 0], reason: '$fraction');
        controller.jumpTo(start + 1);
        await tester.pump();
        expect(await track(tester, 8), whole, reason: '$fraction');
      }
      // Coming from below, it is the other way round.
      await tester.pumpWidget(const SizedBox());
      await tester
          .pumpWidget(list(boxWith(const StyleTrigger.visible(fraction: 0.5))));
      controller.jumpTo(1100);
      await tester.pump();
      controller.jumpTo(1051);
      await tester.pump();
      expect(await track(tester, 3), [0, 0, 0]);
      controller.jumpTo(1049);
      await tester.pump();
      expect(await track(tester, 3), [0, 25, 50]);
      await tester.pumpAndSettle();
      // The margin is not a part of it.
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(list(boxWith(
          const StyleTrigger.visible(fraction: 0.5),
          style: const Style(margin: EdgeInsets.all(300)))));
      controller.jumpTo(749);
      await tester.pump();
      expect(await track(tester, 3), [0, 0, 0]);
      controller.jumpTo(751);
      await tester.pump();
      expect(await track(tester, 3), [0, 25, 50]);
      await tester.pumpAndSettle();
      for (final fraction in [-0.1, 1.1]) {
        expect(() => StyleTrigger.visible(fraction: fraction),
            throwsAssertionError);
      }
    });

    testWidgets('it can also open at the end of a chat', (tester) async {
      // Here, the closed box is at the bottom, and opens to the top.
      await tester.pumpWidget(page(ListView(
          reverse: true,
          padding: const EdgeInsets.all(20),
          children: const [
            StyledContainer(
              key: box,
              style: Style(height: 100),
              animations: [
                Keyframes([Style(height: 0), Style()],
                    trigger: StyleTrigger.visible(fraction: 1),
                    timeline: StyleTimeline.time(Duration(milliseconds: 200)),
                    curve: Curves.linear)
              ],
            ),
            SizedBox(height: 1000),
          ])));
      final heights = <double>[];
      for (int i = 0; i < 5; i++) {
        await tester.wait(50);
        heights.add(tester.getSize(find.byKey(box)).height);
      }
      expect(heights, [
        for (final height in [0, 25, 50, 75, 100]) closeTo(height, 26)
      ]);
      expect(heights.last, 100);
    });

    testWidgets('what follows something can wait for that, too',
        (tester) async {
      Widget build(StyleTrigger trigger) => list(StyledContainer(
              key: box,
              style: const Style(width: 100, height: 100, motion: linear),
              value: 1,
              animations: [
                Keyframes(const [Style(), Style(offset: Offset(40, 0))],
                    trigger: trigger, timeline: const StyleTimeline.value())
              ]));
      // Usually, it is already there when somebody sees it.
      await tester.pumpWidget(build(const StyleTrigger.visible()));
      expect(await track(tester, 2), [40, 40]);
      controller.jumpTo(500);
      await tester.pump();
      expect(await track(tester, 2), [40, 40]);

      controller.jumpTo(0);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(build(const StyleTrigger.visible(fraction: 0.5)));
      controller.jumpTo(449);
      await tester.pump();
      expect(await track(tester, 2), [0, 0]);
      controller.jumpTo(451);
      await tester.pump();
      expect(await track(tester, 4), [0, 20, 40, 40]);
      controller.jumpTo(0);
      await tester.pump();
      expect(await track(tester, 2), [40, 40]);

      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(build(const StyleTrigger.visible(once: false)));
      for (int i = 0; i < 2; i++) {
        controller.jumpTo(0);
        await tester.pump();
        await tester.pump();
        expect(await track(tester, 2), [0, 0]);
        controller.jumpTo(500);
        await tester.pump();
        expect(await track(tester, 4), [0, 20, 40, 40]);
      }
      expect(tester.binding.hasScheduledFrame, isFalse);
    });

    testWidgets('a box that is larger than the screen only has to fill it',
        (tester) async {
      await tester.pumpWidget(list(boxWith(
          const StyleTrigger.visible(fraction: 1),
          style: const Style(height: 900, width: 1200))));
      controller.jumpTo(998);
      await tester.pump();
      expect(await track(tester, 3), [0, 0, 0]);
      controller.jumpTo(1000);
      await tester.pump();
      expect(await track(tester, 3), [0, 25, 50]);
      await tester.pumpAndSettle();

      // The same in a list that is even smaller than that.
      for (final axis in Axis.values) {
        await tester.pumpWidget(const SizedBox());
        await tester.pumpWidget(page(SizedBox.square(
            dimension: 200,
            child: SingleChildScrollView(
                controller: controller,
                scrollDirection: axis,
                child: Flex(direction: axis, children: [
                  const SizedBox.square(dimension: 1000),
                  boxWith(const StyleTrigger.visible(fraction: 1),
                      style: const Style(width: 400, height: 400)),
                ])))));
        controller.jumpTo(998);
        await tester.pump();
        expect(await track(tester, 3), [0, 0, 0]);
        controller.jumpTo(1000);
        await tester.pump();
        expect(await track(tester, 3), [0, 25, 50]);
        await tester.pumpAndSettle();
      }
    });

    testWidgets('where its style moves it does not matter', (tester) async {
      // They all start outside of the screen, or of the place of the box.
      for (final first in const [
        Style(offset: Offset(0, 3000)),
        Style(offset: Offset(-2000, 0)),
        Style(margin: EdgeInsets.only(top: 900)),
        Style(selfAlignment: Alignment(1, 30)),
        Style(height: 0),
        Style(width: 0),
        Style(scale: 0),
        Style(opacity: 0),
      ]) {
        await tester.pumpWidget(page(StyledContainer(
            key: UniqueKey(),
            style: const Style(width: 100, height: 100, motion: linear),
            animations: [
              Keyframes([first, const Style()],
                  timeline:
                      const StyleTimeline.time(Duration(milliseconds: 200)))
            ])));
        await tester.wait(200);
        await tester.wait(100);
        expect(tester.binding.hasScheduledFrame, isFalse, reason: '$first');
        expect(tester.style().looksLike(const Style(width: 100, height: 100)),
            isTrue,
            reason: '$first');
      }
    });

    testWidgets('that is not so while something else hides it', (tester) async {
      // Each of them hides the box, and shows it again.
      final hiding = <String, Widget Function(Widget child, bool isHidden)>{
        'Offstage': (child, isHidden) =>
            Offstage(offstage: isHidden, child: child),
        'IndexedStack': (child, isHidden) => IndexedStack(
            index: isHidden ? 0 : 1, children: [const SizedBox(), child]),
        'Visibility': (child, isHidden) => Visibility(
            visible: !isHidden,
            maintainState: true,
            maintainAnimation: true,
            maintainSize: true,
            child: child),
        'TickerMode': (child, isHidden) =>
            TickerMode(enabled: !isHidden, child: child),
        'Opacity': (child, isHidden) =>
            Opacity(opacity: isHidden ? 0 : 1, child: child),
        'ClipRect': (child, isHidden) => ClipRect(
            child: Align(
                alignment: Alignment.topLeft,
                heightFactor: isHidden ? 0 : 1,
                child: child)),
        'Transform.scale': (child, isHidden) =>
            Transform.scale(scale: isHidden ? 0 : 1, child: child),
        'Transform.translate': (child, isHidden) => Transform.translate(
            offset: Offset(0, isHidden ? 700 : 0), child: child),
        'another box': (child, isHidden) => StyledContainer(
            style: Style(opacity: isHidden ? 0 : 1, motion: StyleMotion.none),
            child: child),
        'a closed box': (child, isHidden) => StyledContainer(
            style: Style(height: isHidden ? 0 : null, motion: StyleMotion.none),
            child: child),
        'a hidden box': (child, isHidden) => StyledContainer(
            style: const Style(motion: StyleMotion.none),
            hidden: isHidden,
            child: child),
      };
      for (final MapEntry(key: name, value: hide) in hiding.entries) {
        await tester.pumpWidget(const SizedBox());
        final finder = find.byKey(box, skipOffstage: false);
        Widget build(bool isHidden) =>
            page(hide(boxWith(const StyleTrigger.visible()), isHidden));
        await tester.pumpWidget(build(true));
        await tester.wait(1000);
        expect(tester.style(finder).opacity, 0, reason: name);
        await tester.pumpWidget(build(false));
        expect(await track(tester, 8, finder), whole, reason: name);
      }
    });

    testWidgets('a page only has to come to the front', (tester) async {
      final navigator = GlobalKey<NavigatorState>();
      final finder = find.byKey(box, skipOffstage: false);
      await tester.pumpWidget(MaterialApp(
        navigatorKey: navigator,
        home: const Text('First'),
      ));
      navigator.currentState!.push(PageRouteBuilder<void>(
          transitionDuration: Duration.zero,
          pageBuilder: (context, _, __) => const Text('In front')));
      await tester.pumpAndSettle();
      // This one is under it from the start.
      navigator.currentState!.pushReplacement(PageRouteBuilder<void>(
          transitionDuration: const Duration(milliseconds: 500),
          transitionsBuilder: (context, animation, _, child) =>
              FadeTransition(opacity: animation, child: child),
          pageBuilder: (context, _, __) =>
              boxWith(const StyleTrigger.visible())));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 1));
      expect(x(tester, finder), 0);
      expect(await track(tester, 3, finder), [0, 25, 50]);
      await tester.pumpAndSettle();
    });

    testWidgets('one that is hidden waits until it is shown', (tester) async {
      Widget build({required bool hidden}) => page(StyledContainer(
          key: box,
          style: const Style(width: 50, motion: linear),
          hidden: hidden,
          animations: const [enter]));
      await tester.pumpWidget(build(hidden: true));
      await tester.wait(1000);
      expect(tester.binding.hasScheduledFrame, isFalse);
      await tester.pumpWidget(build(hidden: false));
      expect(await track(tester, 8), whole);
    });

    testWidgets('without an end, it only moves while somebody can see it',
        (tester) async {
      await tester.pumpWidget(
          list(boxWith(const StyleTrigger.visible(), keyframes: beat)));
      await tester.pump();
      expect(tester.binding.hasScheduledFrame, isFalse);
      controller.jumpTo(500);
      await tester.pump();
      expect(await track(tester, 5), [0, 25, 50, 75, 0]);
      controller.jumpTo(0);
      await tester.pump();
      await tester.pump();
      expect(tester.binding.hasScheduledFrame, isFalse);
      final last = x(tester);
      await tester.wait(12345);
      expect(x(tester), last);
      controller.jumpTo(500);
      await tester.pump();
      expect(x(tester), last);
      await tester.wait(50);
      expect(x(tester), closeTo((last + 25) % 100, 1e-6));
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('a new row of a list is there at once', (tester) async {
      // A row that isn't clipped comes in earlier.
      for (final clip in [Clip.none, Clip.hardEdge]) {
        await tester.pumpWidget(page(ListView.builder(
            key: ValueKey(clip),
            controller: controller,
            clipBehavior: clip,
            itemExtent: 100,
            itemBuilder: (context, index) => StyledContainer(
                key: ValueKey(index),
                style: const Style(motion: linear),
                animations: const [enter]))));
        await tester.pumpAndSettle();
        for (int row = 6; row < 30; row++) {
          final finder = find.byKey(ValueKey(row), skipOffstage: false);
          controller.jumpTo(row * 100 - 600);
          await tester.pump();
          expect(x(tester, finder), 0, reason: '$row');
          expect(tester.style(finder).opacity, 0, reason: '$row');
          await tester.wait(50);
          controller.jumpTo(row * 100 - 599);
          await tester.pump();
          expect(await track(tester, 3, finder), [0, 25, 50], reason: '$row');
        }
        controller.jumpTo(0);
        await tester.pumpAndSettle();
      }
    });

    testWidgets('a screen reader also finds one that nobody has seen yet',
        (tester) async {
      final semantics = tester.ensureSemantics();
      const text = Text('Hello', textDirection: TextDirection.ltr);
      Widget build(StyledContainer child) => list(child);
      // It waits below the screen.
      await tester.pumpWidget(
          build(const StyledContainer(animations: [enter], child: text)));
      expect(tester.style().opacity, 0);
      expect(find.semantics.byLabel('Hello'), findsOne);
      await tester.pumpWidget(build(const StyledContainer(
          key: Key('1'),
          style: Style(hidden: Style(opacity: 0)),
          child: text)));
      expect(tester.style().opacity, 0);
      expect(find.semantics.byLabel('Hello'), findsOne);
      // But if it is meant to be invisible, nobody should find it.
      await tester.pumpWidget(build(const StyledContainer(
          key: Key('2'), style: Style(opacity: 0), child: text)));
      expect(find.semantics.byLabel('Hello'), findsNothing);
      await tester.pumpWidget(build(const StyledContainer(
          key: Key('3'), hidden: true, animations: [enter], child: text)));
      expect(find.semantics.byLabel('Hello'), findsNothing);

      // Whoever goes there also gets to see it.
      await tester.pumpWidget(build(const StyledContainer(
          key: Key('4'), animations: [enter], child: text)));
      final node = tester.getSemantics(find.text('Hello'));
      tester.binding.performSemanticsAction(SemanticsActionEvent(
          type: SemanticsAction.showOnScreen,
          viewId: tester.view.viewId,
          nodeId: node.id));
      await tester.pumpAndSettle();
      expect(controller.offset, greaterThan(0));
      expect(tester.style().opacity ?? 1, 1);
      semantics.dispose();
    });

    testWidgets('its hidden style also waits for that', (tester) async {
      int ends = 0;
      Widget build({double width = 100, bool hidden = false}) =>
          list(StyledContainer(
              style: Style(
                  width: width,
                  height: 100,
                  motion: linear,
                  hidden: const Style(opacity: 0, offset: Offset(0, 1000))),
              hidden: hidden,
              onEnd: () => ends++));
      await tester.pumpWidget(build());
      await tester.wait(1000);
      expect(tester.style().opacity, 0);
      expect((ends, tester.binding.hasScheduledFrame), (0, false));
      // It can change before that.
      await tester.pumpWidget(build(width: 200));
      await tester.wait(1000);
      expect(tester.style().opacity, 0);
      expect(tester.binding.hasScheduledFrame, isFalse);
      controller.jumpTo(500);
      await tester.pump();
      expect(tester.style().opacity, 0);
      await tester.wait(50);
      expect(tester.style().opacity, closeTo(0.5, 1e-9));
      await tester.wait(50);
      expect(tester.style().opacity ?? 1, 1);
      expect((tester.style().width, ends), (200, 1));
      await tester.pumpWidget(const SizedBox());

      // Nobody has to see how it goes away again.
      ends = 0;
      await tester.pumpWidget(build());
      controller.jumpTo(0);
      await tester.pump();
      await tester.pumpWidget(build(hidden: true));
      await tester.wait(200);
      expect((tester.style().opacity, ends), (0, 1));
      expect(tester.binding.hasScheduledFrame, isFalse);
    });

    testWidgets('a closed box opens the one that cuts it off', (tester) async {
      const closed = Style(height: 0, opacity: 0), child = SizedBox(height: 80);
      const boxes = [
        StyledContainer(
            style: Style(motion: linear, hidden: closed), child: child),
        StyledContainer(animations: [
          Keyframes([closed, Style()])
        ], child: child),
      ];
      Widget cut(Widget child) => StyledContainer(
          style: const Style(clipBehavior: Clip.hardEdge), child: child);
      Widget clip(Widget child) => ClipRect(child: child);
      Widget below(Widget child) =>
          Column(children: [const SizedBox(width: 100, height: 50), child]);
      for (final opens in boxes) {
        for (final (card, height) in [
          (cut(below(opens)), 50),
          (clip(below(opens)), 50),
          // They have no size before that.
          (cut(opens), 0),
          (clip(opens), 0),
          (cut(cut(clip(opens))), 0),
        ]) {
          Size size() => tester.getSize(find.byKey(box));
          await tester.pumpWidget(list(KeyedSubtree(key: box, child: card)));
          await tester.wait(500);
          expect(size().height, height);
          expect(tester.binding.hasScheduledFrame, isFalse);
          controller.jumpTo(700);
          await tester.pumpAndSettle();
          expect(size().height, height + 80);
          controller.jumpTo(0);
          await tester.pumpWidget(const SizedBox());
        }
      }

      // One that is closed on purpose keeps what is in it for later.
      for (final opens in boxes) {
        for (final style in const [
          Style(height: 0, motion: StyleMotion.none),
          Style(opacity: 0, motion: StyleMotion.none),
        ]) {
          Widget build(Style style) =>
              list(StyledContainer(key: box, style: style, child: opens));
          double height() => tester.getSize(find.byWidget(opens)).height;
          await tester.pumpWidget(build(style));
          controller.jumpTo(700);
          await tester.pumpAndSettle();
          expect(height(), 0);
          await tester.pumpWidget(build(const Style()));
          await tester.pump();
          expect(height(), 0);
          await tester.pumpAndSettle();
          expect(height(), 80);
          controller.jumpTo(0);
          await tester.pumpWidget(const SizedBox());
        }
      }
    });
  });

  group('A state', () {
    testWidgets('starts them when the box gets into it or out of it',
        (tester) async {
      Widget build(StyleTrigger trigger, {required bool isSelected}) =>
          page(StyledContainer(
              key: ValueKey(trigger),
              states: {if (isSelected) WidgetState.selected},
              style: const Style(motion: linear),
              animations: [enter.copyWith(trigger: trigger)]));
      const into = StyleTrigger.enter(WidgetState.selected);
      const outOf = StyleTrigger.leave(WidgetState.selected);
      for (final (trigger, start) in [(into, false), (outOf, true)]) {
        await tester.pumpWidget(build(trigger, isSelected: start));
        for (int i = 0; i < 2; i++) {
          expect(await track(tester, 3), [0, 0, 0]);
          await tester.pumpWidget(build(trigger, isSelected: !start));
          expect(await track(tester, 8), whole);
          await tester.pumpWidget(build(trigger, isSelected: start));
        }
        // It plays to the end, also if the state is over before that.
        await tester.pumpWidget(build(trigger, isSelected: !start));
        await tester.pumpWidget(build(trigger, isSelected: start));
        expect(await track(tester, 8), whole);
        // If the box has always been like that, nothing has happened.
        await tester.pumpWidget(const SizedBox());
        await tester.pumpWidget(build(trigger, isSelected: !start));
        expect(await track(tester, 3), [0, 0, 0]);
      }
      // The same goes for a trigger that has only just come.
      await tester.pumpWidget(page(const StyledContainer(
          states: {WidgetState.selected}, animations: [enter])));
      await tester.pumpAndSettle();
      await tester.pumpWidget(page(StyledContainer(
          states: const {WidgetState.selected, WidgetState.error},
          animations: [enter.copyWith(trigger: into)])));
      expect(await track(tester, 3), [0, 0, 0]);
      await tester.pumpWidget(page(StyledContainer(states: const {
        WidgetState.selected,
        WidgetState.error
      }, animations: [
        enter.copyWith(trigger: const StyleTrigger.enter(WidgetState.error))
      ])));
      expect(await track(tester, 3), [0, 0, 0]);
    });

    testWidgets('lets them go on for as long as it lasts', (tester) async {
      Widget build(StyleTrigger trigger, {required bool isSelected}) =>
          page(StyledContainer(
              states: {if (isSelected) WidgetState.selected},
              style: const Style(motion: linear),
              animations: [beat.copyWith(trigger: trigger)]));
      const into = StyleTrigger.enter(WidgetState.selected);
      const outOf = StyleTrigger.leave(WidgetState.selected);
      await tester.pumpWidget(build(into, isSelected: true));
      expect(await track(tester, 5), [0, 25, 50, 75, 0]);
      await tester.pumpWidget(build(into, isSelected: false));
      expect(await track(tester, 4), [25, 12.5, 0, 0]);
      expect(tester.binding.hasScheduledFrame, isFalse);
      await tester.pumpWidget(build(into, isSelected: true));
      expect(await track(tester, 3), [0, 25, 50]);
      // With another trigger, it can also be over, or begin.
      await tester.pumpWidget(build(outOf, isSelected: true));
      expect(await track(tester, 4), [75, 37.5, 0, 0]);
      expect(tester.binding.hasScheduledFrame, isFalse);
      await tester.pumpWidget(build(outOf, isSelected: false));
      expect(await track(tester, 3), [0, 25, 50]);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('can also be one that the box knows itself', (tester) async {
      final node = FocusNode();
      addTearDown(node.dispose);
      Widget build(WidgetState state, {Set<WidgetState> states = const {}}) =>
          page(StyledContainer(
              key: ValueKey(state),
              style: const Style(width: 100, height: 100, motion: linear),
              states: states,
              animations: [beat.copyWith(trigger: StyleTrigger.enter(state))],
              child: Focus(focusNode: node, child: const SizedBox())));
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);

      await tester.pumpWidget(build(WidgetState.hovered));
      await mouse.moveTo(const Offset(400, 300));
      await tester.pump();
      expect(await track(tester, 3), [0, 25, 50]);
      await mouse.moveTo(Offset.zero);
      await tester.pump();
      expect(await track(tester, 4), [75, 37.5, 0, 0]);

      await tester.pumpWidget(build(WidgetState.pressed));
      final finger = await tester.startGesture(const Offset(400, 300));
      await tester.pump();
      expect(await track(tester, 3), [0, 25, 50]);
      await finger.up();
      await tester.pump();
      expect(await track(tester, 4), [75, 37.5, 0, 0]);

      await tester.pumpWidget(build(WidgetState.focused));
      node.requestFocus();
      await tester.idle();
      await tester.pump();
      expect(await track(tester, 3), [0, 25, 50]);
      node.unfocus();
      await tester.idle();
      await tester.pump();
      expect(await track(tester, 4), [75, 37.5, 0, 0]);

      // A disabled box doesn't know anything of that.
      await tester.pumpWidget(
          build(WidgetState.pressed, states: const {WidgetState.disabled}));
      final other = await tester.startGesture(const Offset(400, 300));
      await tester.pump();
      expect(await track(tester, 3), [0, 0, 0]);
      await other.up();
    });

    testWidgets('can be over before there is another frame', (tester) async {
      await tester.pumpWidget(page(StyledContainer(
          style: const Style(width: 100, height: 100, motion: linear),
          animations: [
            enter.copyWith(
                trigger: const StyleTrigger.enter(WidgetState.pressed))
          ])));
      final finger = await tester.startGesture(const Offset(400, 300));
      await finger.up();
      await tester.pump();
      expect(await track(tester, 8), whole);
    });
  });

  testWidgets('A tap starts them, but nothing else that a finger does',
      (tester) async {
    int taps = 0;
    Widget build({Set<WidgetState> states = const {}}) => page(GestureDetector(
          onTap: () => taps++,
          child: StyledContainer(
              style: const Style(width: 100, height: 100, motion: linear),
              states: states,
              animations: [enter.copyWith(trigger: const StyleTrigger.tap())]),
        ));
    const middle = Offset(400, 300);
    await tester.pumpWidget(build());
    expect(await track(tester, 3), [0, 0, 0]);
    await tester.tapAt(middle);
    await tester.pump();
    expect(await track(tester, 8), whole);
    expect(taps, 1);

    await tester.tapAt(const Offset(10, 10));
    await tester.dragFrom(middle, const Offset(0, 50));
    final finger = await tester.startGesture(middle);
    await finger.cancel();
    await tester.pump();
    expect(await track(tester, 3), [0, 0, 0]);

    await tester.pumpWidget(build(states: const {WidgetState.disabled}));
    await tester.tapAt(middle);
    await tester.pump();
    expect(await track(tester, 3), [0, 0, 0]);
    expect(taps, 2);

    // What repeats goes on until it is taken away.
    await tester.pumpWidget(page(StyledContainer(
        style: const Style(width: 100, height: 100, motion: linear),
        animations: [beat.copyWith(trigger: const StyleTrigger.tap())])));
    expect(await track(tester, 2), [0, 0]);
    await tester.tapAt(middle);
    await tester.pump();
    expect(await track(tester, 6), [0, 25, 50, 75, 0, 25]);
    await tester.tapAt(middle);
    await tester.pump();
    expect((await track(tester, 6)).last, closeTo(25, 25));
    await tester.pumpWidget(page(const StyledContainer()));
    await tester.pumpAndSettle();
    expect(x(tester), 0);
  });

  testWidgets('Another value starts them', (tester) async {
    Widget build(Object? value, {Keyframes keyframes = enter}) =>
        page(StyledContainer(
            key: ValueKey(keyframes),
            style: const Style(motion: linear),
            animations: [
              keyframes.copyWith(trigger: StyleTrigger.change(value))
            ]));
    await tester.pumpWidget(build(null));
    for (final value in [1, 'a', null, 2.5, true]) {
      expect(await track(tester, 2), [0, 0]);
      await tester.pumpWidget(build(value));
      expect(await track(tester, 8), whole);
      await tester.pumpWidget(build(value));
    }
    // This one goes on after that.
    await tester.pumpWidget(build(1, keyframes: beat));
    expect(await track(tester, 2), [0, 0]);
    await tester.pumpWidget(build(2, keyframes: beat));
    expect(await track(tester, 6), [0, 25, 50, 75, 0, 25]);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Anything that has listeners can start them', (tester) async {
    final first = _Bell(), second = _Bell();
    addTearDown(first.dispose);
    addTearDown(second.dispose);
    Widget build(Listenable listenable) =>
        page(StyledContainer(style: const Style(motion: linear), animations: [
          enter.copyWith(trigger: StyleTrigger.listenable(listenable))
        ]));
    await tester.pumpWidget(build(first));
    expect(await track(tester, 2), [0, 0]);
    first.ring();
    await tester.pump();
    expect(await track(tester, 8), whole);
    await tester.pumpWidget(build(second));
    expect(await track(tester, 2), [0, 0]);
    expect((first.isHeard, second.isHeard), (false, true));
    second.ring();
    await tester.pump();
    expect(await track(tester, 3), [0, 25, 50]);
    // This also works while they play. The first frame says where that starts.
    second.ring();
    await tester.pump();
    expect(await track(tester, 8), whole);
    await tester.pumpWidget(const SizedBox());
    expect(second.isHeard, isFalse);
    second.ring();
    expect(tester.takeException(), isNull);
  });

  testWidgets('Somebody can ask for less motion at any time', (tester) async {
    final bell = _Bell();
    addTearDown(bell.dispose);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    const center = Offset(400, 300);
    for (final (trigger, start) in <(StyleTrigger, Future<void> Function())>[
      (const StyleTrigger.tap(), () => tester.tapAt(center)),
      (
        const StyleTrigger.enter(WidgetState.hovered),
        () => mouse.moveTo(center)
      ),
      (StyleTrigger.listenable(bell), () async => bell.ring()),
    ]) {
      Widget build({bool isOff = false}) => page(
          StyledContainer(
              key: ValueKey(trigger),
              style: const Style(
                  width: 100, height: 100, color: Colors.red, motion: linear),
              animations: [
                enter.copyWith(
                    trigger: trigger,
                    timeline: const StyleTimeline.time(
                        Duration(milliseconds: 200),
                        delay: Duration(milliseconds: 20)))
              ]),
          data: MediaQueryData(disableAnimations: isOff));
      Future<double> furthest() async {
        double most = 0;
        for (int i = 0; i < 40; i++) {
          await tester.wait(10);
          most = max(most, x(tester));
        }
        await mouse.moveTo(Offset.zero);
        await tester.pumpAndSettle();
        return most;
      }

      await tester.pumpWidget(build());
      await tester.pump();
      await start();
      expect(await furthest(), greaterThan(80), reason: '$trigger');

      // The widgets around it say it.
      await tester.pumpWidget(build(isOff: true));
      await start();
      expect(await furthest(), 0, reason: '$trigger');
      await tester.pumpWidget(build());
      await start();
      expect(await furthest(), greaterThan(80), reason: '$trigger');

      // Or an iPhone does, and then nothing is built again.
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(reduceMotion: true);
      await tester.pump();
      await start();
      expect(await furthest(), 0, reason: '$trigger');
      tester.platformDispatcher.clearAccessibilityFeaturesTestValue();
      await tester.pump();
      await start();
      expect(await furthest(), greaterThan(80), reason: '$trigger');
    }
  });

  testWidgets('What repeats goes on when somebody allows it again',
      (tester) async {
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(reduceMotion: true);
    await tester.pumpWidget(page(StyledContainer(
        style: const Style(width: 100, height: 100), animations: [beat])));
    await tester.pumpAndSettle();
    expect(x(tester), 0);
    expect(tester.binding.hasScheduledFrame, isFalse);
    tester.platformDispatcher.clearAccessibilityFeaturesTestValue();
    // A device only draws a frame if somebody asks for one.
    for (int i = 0; i < 5; i++) {
      expect(tester.binding.hasScheduledFrame, isTrue);
      await tester.wait(10);
    }
    expect(x(tester), greaterThan(10));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Whoever wants less motion hears that it is over',
      (tester) async {
    final bell = _Bell();
    addTearDown(bell.dispose);
    int ends = 0;
    Widget build(int step, {bool isEssential = false}) => page(
        StyledContainer(
            key: ValueKey(isEssential),
            style: const Style(width: 100, height: 100, motion: linear),
            states: {if (step == 1) WidgetState.error},
            onEnd: () => ends++,
            animations: [
              for (final trigger in [
                const StyleTrigger.visible(),
                StyleTrigger.change(step == 2),
                const StyleTrigger.enter(WidgetState.error),
                const StyleTrigger.tap(),
                StyleTrigger.listenable(bell),
              ])
                enter.copyWith(trigger: trigger, isEssential: isEssential)
            ]),
        data: const MediaQueryData(disableAnimations: true));
    for (final isEssential in [false, true]) {
      ends = 0;
      Future<void> check(int count) async {
        for (int i = 0; i < 8; i++) {
          if (!isEssential) expect(x(tester), 0);
          await tester.wait(50);
        }
        expect(ends, count);
        expect(tester.binding.hasScheduledFrame, isFalse);
      }

      Widget at(int step) => build(step, isEssential: isEssential);
      await tester.pumpWidget(at(0));
      await check(1);
      await tester.pumpWidget(at(1));
      await check(2);
      await tester.pumpWidget(at(2));
      await check(3);
      await tester.tapAt(const Offset(400, 300));
      await check(4);
      bell.ring();
      await check(5);
    }
  });

  group('Together with every timeline, one', () {
    const error = WidgetState.error, selected = WidgetState.selected;
    const short = Duration(milliseconds: 200);
    final song = ValueNotifier(0.5), bell = ValueNotifier(0);
    // The box is in the middle of all of them, except for the last one.
    final timelines = [
      const StyleTimeline.time(short),
      const StyleTimeline.time(short, delay: Duration(milliseconds: 50)),
      const StyleTimeline.repeat(short, reverse: true),
      const StyleTimeline.repeat(short, reverse: true, count: 2),
      const StyleTimeline.view(),
      const StyleTimeline.scroll(),
      StyleTimeline.animation(song),
      StyleTimeline.listenable(song, () => song.value),
      const StyleTimeline.value(),
      const StyleTimeline.state(error),
    ];

    for (final (name, trigger) in <(String, StyleTrigger Function(int count))>[
      ('that starts when it is seen', (_) => const StyleTrigger.visible()),
      ('that starts each time', (_) => const StyleTrigger.visible(once: false)),
      ('for a state', (_) => const StyleTrigger.enter(selected)),
      ('without a state', (_) => const StyleTrigger.leave(selected)),
      ('for a tap', (_) => const StyleTrigger.tap()),
      ('for another value', StyleTrigger.change),
      ('that listens to something', (_) => StyleTrigger.listenable(bell)),
    ]) {
      testWidgets('$name does what it should', (tester) async {
        for (final timeline in timelines) {
          final controller = ScrollController(initialScrollOffset: 350);
          addTearDown(controller.dispose);
          int count = 0;
          bool isSelected = trigger(0) is LeaveTrigger, isThere = true;
          late Keyframes keyframes;
          Future<void> show() {
            keyframes = Keyframes(const [Style(), Style(offset: Offset(40, 0))],
                trigger: trigger(count),
                timeline: timeline,
                curve: Curves.linear);
            return tester.pumpWidget(page(ListView(
              key: ValueKey(timeline),
              controller: controller,
              children: [
                const SizedBox(height: 600),
                Center(
                  child: StyledContainer(
                    key: box,
                    style: const Style(
                        width: 100,
                        height: 100,
                        color: Colors.red,
                        motion: linear),
                    states: {error, if (isSelected) selected},
                    value: 0.5,
                    animations: [if (isThere) keyframes],
                  ),
                ),
                const SizedBox(height: 600),
              ],
            )));
          }

          double last = 0;
          Future<List<double>> watch(int milliseconds) async {
            final all = <double>[];
            for (int i = 0; i < milliseconds; i += 10) {
              await tester.wait(10);
              all.add(x(tester, find.byKey(box)));
              // Before the first frame, nobody has seen where it was.
              if (i > 0 || count > 0) {
                expect(all.last, closeTo(last, 4.5), reason: '$keyframes, $i');
              }
              last = all.last;
            }
            return all;
          }

          await show();
          var way = await watch(500);
          if (keyframes.trigger is! VisibleTrigger) {
            expect(way, everyElement(0), reason: '$keyframes, before');
            count++;
            switch (keyframes.trigger) {
              case EnterTrigger():
                isSelected = true;
              case LeaveTrigger():
                isSelected = false;
              case TapTrigger():
                await tester.tap(find.byKey(box));
              case ListenableTrigger():
                bell.value++;
              default:
            }
            await show();
            way = await watch(500);
          }
          final most = timeline is StateTimeline || timeline is TimeTimeline;
          expect(way.reduce(max), closeTo(most ? 40 : 20, 2.5),
              reason: '$keyframes');
          if (!keyframes.isEndless) {
            expect(way.last, 0, reason: '$keyframes, over');
          } else if (timeline is! TimeTimeline) {
            expect(way.last, closeTo(most ? 40 : 20, 1e-6),
                reason: '$keyframes, still there');
          }

          // Now nothing says any more that it should go on.
          count++;
          switch (keyframes.trigger) {
            case EnterTrigger():
              isSelected = false;
            case LeaveTrigger():
              isSelected = true;
            default:
              isThere = false;
          }
          await show();
          way = await watch(300);
          expect(way.last, 0, reason: '$keyframes, away');
          expect(tester.binding.hasScheduledFrame, isFalse);
        }
      });
    }
  });
}

/// Something that only tells that it has happened.
class _Bell extends ChangeNotifier {
  void ring() => notifyListeners();
  bool get isHeard => hasListeners;
}
