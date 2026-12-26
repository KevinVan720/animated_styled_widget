import 'dart:math' show Random, max;

import 'package:animated_styled_widget/animated_styled_widget.dart';
import 'package:animated_styled_widget/src/keyframes.dart';
import 'package:animated_styled_widget/src/style.dart';
import 'package:animated_styled_widget/src/style_trigger.dart';
import 'package:flutter/rendering.dart' show RenderBox, RenderParagraph;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:leak_tracker_flutter_testing/leak_tracker_flutter_testing.dart'
    show LeakTesting;

import 'support/all_properties.dart';
import 'support/box.dart';

const linear = StyleMotion.curve(Duration(milliseconds: 100), Curves.linear);

/// To the right, to the left, and back, in 300 ms.
const shake = Keyframes([
  Style(),
  Style(offset: Offset(30, 0)),
  Style(offset: Offset(-30, 0)),
  Style(),
],
    timeline: StyleTimeline.time(Duration(milliseconds: 300)),
    curve: Curves.linear);

/// Turns around in 200 ms, again and again.
const spin = Keyframes([Style(), Style(turns: 1)],
    timeline: StyleTimeline.repeat(Duration(milliseconds: 200)),
    curve: Curves.linear);

void main() {
  double x(WidgetTester tester) => tester.style().offset?.dx ?? 0;

  /// The position every 50 ms.
  Future<List<double>> track(WidgetTester tester, int frames) async {
    final all = <double>[];
    for (int i = 0; i < frames; i++) {
      all.add(double.parse(x(tester).toStringAsFixed(6)));
      await tester.wait(50);
    }
    return all;
  }

  const whole = <double>[0, 15, 30, 0, -30, -15, 0, 0, 0];

  test('Which frames it is between', () {
    const frames = Keyframes([Style(), Style(), Style()], curve: Curves.linear);
    expect(frames.at(0), (0, 0));
    expect(frames.at(0.25), (0, 0.5));
    expect(frames.at(0.5), (1, 0));
    expect(frames.at(0.75), (1, 0.5));
    expect(frames.at(1), (1, 1));
    // Something that bounces goes on like in the first or in the last step.
    expect(frames.at(-0.1), (0, -0.2));
    expect(frames.at(1.25), (1, 1.5));

    const stops = Keyframes([Style(), Style(), Style(), Style()],
        stops: [0.2, 0.4, 0.4, 0.8], curve: Curves.linear);
    expect(stops.at(0.1), (0, 0));
    expect(stops.at(0.3).$2, closeTo(0.5, 1e-9));
    // Two at the same time: it is there at once.
    expect(stops.at(0.4), (2, 0));
    expect(stops.at(0.6).$2, closeTo(0.5, 1e-9));
    expect(stops.at(0.9), (2, 1));
    // Not if the first or the last frame lasts a while.
    expect(stops.at(-0.1), (0, 0));
    expect(stops.at(1.1), (2, 1));
    const last = Keyframes([Style(), Style(), Style()], stops: [0, 1, 1]);
    expect(last.at(1), (1, 1));
    expect(last.at(1.1), (1, 1));

    // Each step has the curve, or one of its own.
    const curved = Keyframes([Style(), Style(), Style()], curve: Curves.easeIn);
    expect(curved.at(0.25), (0, Curves.easeIn.transform(0.5)));
    expect(curved.at(0.75), (1, Curves.easeIn.transform(0.5)));
    expect(curved.at(1.25), (1, 1.5));
    const different = Keyframes([Style(), Style(), Style()],
        curve: Curves.easeIn, curves: [Curves.easeOut, Curves.linear]);
    expect(different.at(0.25), (0, Curves.easeOut.transform(0.5)));
    expect(different.at(0.75), (1, 0.5));
    // What follows something else shouldn't be ahead of it, or behind it.
    const usual = Keyframes([Style(), Style()]);
    expect(usual.at(0.2), (0, Curves.ease.transform(0.2)));
    expect(
        usual.copyWith(timeline: const StyleTimeline.view()).at(0.2), (0, 0.2));

    expect(const Keyframes([Style()]).at(0.5), (0, 0));
  });

  testWidgets('They say what is wrong with them',
      // Flutter doesn't tidy up after a widget that couldn't be built.
      experimentalLeakTesting: LeakTesting.settings.withIgnoredAll(),
      (tester) async {
    for (final (index, (keyframes, message)) in [
      (const Keyframes([], trigger: StyleTrigger.tap()), 'at least one frame'),
      (
        const Keyframes([Style(), Style()], stops: [0]),
        'a stop for each frame'
      ),
      for (final stops in const [
        [0.0, 50.0, 100.0], [0.0, 1.0, 0.5], [-1.0, 0.0, 1.0], //
        [0.0, 0.5, double.nan],
      ])
        (
          Keyframes(const [Style(), Style(), Style()], stops: stops),
          'go from 0 to 1, and never back: $stops'
        ),
      (
        const Keyframes([Style(), Style()], curves: [Curves.ease, Curves.ease]),
        'a curve for each step'
      ),
    ].indexed) {
      expect(keyframes.debugCheck,
          throwsA(predicate((error) => '$error'.contains(message))));
      if (index > 0) continue;
      await tester.pumpWidget(page(StyledContainer(animations: [keyframes])));
      expect(tester.takeException().toString(), contains(message));
      await tester.pumpWidget(const SizedBox());
      tester.takeException();
    }
    for (final stops in [
      null, <double>[0, 0.5, 1], <double>[0.2, 0.2, 0.7], <double>[0, 1, 1], //
    ]) {
      expect(
          Keyframes(const [Style(), Style(), Style()], stops: stops)
              .debugCheck(),
          isTrue);
    }
  });

  test('Two are the same if they say the same', () {
    Keyframes make(
            {double width = 1,
            List<double>? stops,
            int duration = 1,
            int delay = 0,
            Curve? curve,
            List<Curve>? curves,
            StyleTrigger trigger = const StyleTrigger.visible(),
            StyleTimeline? timeline,
            bool isEssential = false}) =>
        Keyframes([Style(width: width), const Style()],
            stops: stops,
            curve: curve,
            curves: curves,
            trigger: trigger,
            timeline: timeline ??
                StyleTimeline.time(Duration(seconds: duration),
                    delay: Duration(seconds: delay)),
            isEssential: isEssential);
    expect(make(), make());
    expect(make().hashCode, make().hashCode);
    // Most curves have no `==`.
    Keyframes flipped() => make(curve: Curves.easeIn.flipped);
    expect(flipped(), flipped());
    expect(flipped().hashCode, flipped().hashCode);
    Keyframes eachFlipped() => make(curves: [Curves.easeIn.flipped]);
    expect(eachFlipped(), eachFlipped());

    final notifier = ValueNotifier(0.0);
    addTearDown(notifier.dispose);
    final all = [
      make(),
      make(width: 2),
      make(stops: [0, 1]),
      make(duration: 2),
      make(delay: 1),
      make(curve: Curves.linear),
      make(curves: [Curves.linear]),
      make(isEssential: true),
      for (final trigger in [
        const StyleTrigger.visible(fraction: 0.5),
        const StyleTrigger.visible(once: false),
        const StyleTrigger.enter(WidgetState.hovered),
        const StyleTrigger.enter(WidgetState.pressed),
        const StyleTrigger.leave(WidgetState.hovered),
        const StyleTrigger.tap(),
        const StyleTrigger.change(1),
        const StyleTrigger.change(2),
        StyleTrigger.listenable(notifier),
      ])
        make(trigger: trigger),
      for (final timeline in [
        const StyleTimeline.repeat(Duration(seconds: 1)),
        const StyleTimeline.repeat(Duration(seconds: 1), count: 2),
        const StyleTimeline.repeat(Duration(seconds: 1), reverse: true),
        const StyleTimeline.view(),
        const StyleTimeline.view(axis: Axis.vertical),
        const StyleTimeline.scroll(),
        const StyleTimeline.scroll(distance: 100),
        StyleTimeline.animation(notifier),
        StyleTimeline.listenable(notifier, () => notifier.value),
        const StyleTimeline.value(),
        const StyleTimeline.state(WidgetState.selected),
        const StyleTimeline.state(WidgetState.error),
      ])
        make(timeline: timeline),
    ];
    for (final (i, one) in all.indexed) {
      for (final (j, other) in all.indexed) {
        expect(one == other, i == j, reason: '$one and $other');
      }
      expect(one.copyWith(), one);
      expect(one.copyWith().hashCode, one.hashCode);
    }
  });

  testWidgets('They play when the box appears, and then not again',
      (tester) async {
    Widget box(Keyframes keyframes) =>
        page(StyledContainer(animations: [keyframes]));
    await tester.pumpWidget(box(shake));
    expect(await track(tester, 9), whole);
    expect(tester.binding.hasScheduledFrame, isFalse);

    // Whatever changes in them, they have already played.
    for (final other in [
      shake.copyWith(frames: [...shake.frames]),
      shake.copyWith(curve: Curves.linear.flipped),
      shake.copyWith(
          timeline: const StyleTimeline.time(Duration(milliseconds: 500))),
      shake.copyWith(
          frames: const [Style(), Style(offset: Offset(10, 0)), Style()]),
      shake.copyWith(isEssential: true),
    ]) {
      await tester.pumpWidget(box(other));
      expect(await track(tester, 3), [0, 0, 0]);
      expect(tester.binding.hasScheduledFrame, isFalse);
    }
  });

  testWidgets('They play again each time that something else changes',
      (tester) async {
    Widget box(Object? value) => page(StyledContainer(
        animations: [shake.copyWith(trigger: StyleTrigger.change(value))]));
    await tester.pumpWidget(box(null));
    expect(await track(tester, 3), [0, 0, 0]);
    await tester.pumpWidget(box(1));
    expect(await track(tester, 9), whole);
    await tester.pumpWidget(box(1));
    expect(await track(tester, 3), [0, 0, 0]);

    // If they play already, they go on from where the box is.
    await tester.pumpWidget(box(2));
    expect(await track(tester, 2), [0, 15]);
    await tester.pumpWidget(box(3));
    expect(await track(tester, 9), [30, 30, 30, 0, -30, -15, 0, 0, 0]);
  });

  testWidgets('They lie over the style, which can change', (tester) async {
    Widget box(Style style) => page(StyledContainer(
            style: style.copyWith(motion: linear),
            animations: const [
              Keyframes([
                Style(),
                Style(width: 100, hovered: Style(width: 1000)),
                Style(),
              ],
                  timeline: StyleTimeline.time(Duration(milliseconds: 400)),
                  curve: Curves.linear)
            ]));
    await tester.pumpWidget(box(const Style(width: 50, opacity: 0.4)));
    await tester.wait(100);
    expect((tester.style().width, tester.style().opacity), (75, 0.4));
    await tester.pumpWidget(box(const Style(width: 150, opacity: 0.8)));
    await tester.wait(50);
    // The style itself is at 100, and the keyframes are at 0.75.
    expect(tester.style().width, closeTo(100, 1e-9));
    expect(tester.style().opacity, closeTo(0.6, 1e-9));
    await tester.wait(50);
    expect((tester.style().width, tester.style().opacity), (100, 0.8));
    await tester.wait(100);
    expect(tester.style().width, closeTo(125, 1e-9));
  });

  testWidgets('They can wait before they start', (tester) async {
    await tester.pumpWidget(page(
        const StyledContainer(style: Style(offset: Offset(7, 0)), animations: [
      Keyframes([
        Style(offset: Offset(20, 0)),
        Style(offset: Offset(40, 0)),
        Style(offset: Offset(7, 0)),
      ],
          timeline: StyleTimeline.time(Duration(milliseconds: 200),
              delay: Duration(milliseconds: 150)),
          curve: Curves.linear)
    ])));
    // The first frame is there from the start.
    expect(await track(tester, 9), [20, 20, 20, 20, 30, 40, 23.5, 7, 7]);
  });

  testWidgets('They can repeat until they are taken away', (tester) async {
    Widget box({required bool isOn, VoidCallback? onEnd}) =>
        page(StyledContainer(
            style: const Style(motion: linear),
            onEnd: onEnd,
            animations: [
              if (isOn)
                const Keyframes([
                  Style(),
                  Style(offset: Offset(40, 0)),
                  Style(),
                ],
                    timeline: StyleTimeline.repeat(Duration(milliseconds: 200)),
                    curve: Curves.linear)
            ]));
    int ends = 0;
    await tester.pumpWidget(box(isOn: true, onEnd: () => ends++));
    expect(await track(tester, 11), [0, 20, 40, 20, 0, 20, 40, 20, 0, 20, 40]);
    // Then the box goes home with its own motion.
    await tester.pumpWidget(box(isOn: false, onEnd: () => ends++));
    expect(x(tester), 20);
    expect(await track(tester, 5), [20, 10, 0, 0, 0]);
    expect(ends, 1);
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('At the end, the box moves back to its style', (tester) async {
    int ends = 0;
    Widget box(Keyframes keyframes) => page(StyledContainer(
        key: UniqueKey(),
        style: const Style(motion: linear),
        onEnd: () => ends++,
        animations: [keyframes]));
    await tester.pumpWidget(box(const Keyframes([
      Style(offset: Offset(10, 0)),
      Style(offset: Offset(20, 0)),
    ],
        timeline: StyleTimeline.time(Duration(milliseconds: 100)),
        curve: Curves.linear)));
    expect(await track(tester, 7), [10, 15, 20, 10, 0, 0, 0]);
    expect(ends, 1);

    // A single one is only where it starts.
    await tester
        .pumpWidget(box(const Keyframes([Style(offset: Offset(10, 0))])));
    expect((await track(tester, 6)).last, 0);
    expect(ends, 2);

    // These are already there.
    await tester.pumpWidget(box(shake));
    expect((await track(tester, 14)).last, 0);
    expect(ends, 3);
  });

  testWidgets('They can play more than once, also back and forth',
      (tester) async {
    int ends = 0;
    Future<List<double>> play(StyleTimeline timeline, int frames) async {
      ends = 0;
      await tester.pumpWidget(page(StyledContainer(
          key: UniqueKey(),
          style: const Style(motion: linear),
          onEnd: () => ends++,
          animations: [
            Keyframes(const [Style(), Style(offset: Offset(40, 0))],
                timeline: timeline, curve: Curves.linear)
          ])));
      return track(tester, frames);
    }

    const round = Duration(milliseconds: 100);
    expect(await play(const StyleTimeline.repeat(round, count: 2), 9),
        [0, 20, 0, 20, 40, 20, 0, 0, 0]);
    expect(ends, 1);
    expect(
        await play(
            const StyleTimeline.repeat(round, count: 2, reverse: true), 7),
        [0, 20, 40, 20, 0, 0, 0]);
    expect(ends, 1);
    expect(
        await play(
            const StyleTimeline.repeat(round, count: 3, reverse: true), 10),
        [0, 20, 40, 20, 0, 20, 40, 20, 0, 0]);
    expect(ends, 1);
    expect(tester.binding.hasScheduledFrame, isFalse);
    expect(await play(const StyleTimeline.repeat(round, reverse: true), 8),
        [0, 20, 40, 20, 0, 20, 40, 20]);
    expect(
        await play(
            const StyleTimeline.repeat(round,
                reverse: true, delay: Duration(milliseconds: 50)),
            6),
        [0, 0, 20, 40, 20, 0]);
    expect(ends, 0);
  });

  testWidgets('Another length counts from where they are', (tester) async {
    Widget box(int milliseconds, {bool reverse = false}) =>
        page(StyledContainer(animations: [
          Keyframes(const [Style(), Style(offset: Offset(40, 0))],
              timeline: StyleTimeline.repeat(
                  Duration(milliseconds: milliseconds),
                  reverse: reverse),
              curve: Curves.linear)
        ]));
    await tester.pumpWidget(box(200));
    expect(await track(tester, 3), [0, 10, 20]);
    await tester.pumpWidget(box(400));
    expect(await track(tester, 4), [30, 35, 0, 5]);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('If they stand still, nobody has to wait for them',
      (tester) async {
    int ends = 0;
    for (final keyframes in [
      const Keyframes([Style(offset: Offset(30, 0))],
          timeline: StyleTimeline.repeat(Duration(seconds: 1))),
      Keyframes([shake.frames[1], shake.frames[2]],
          timeline: const StyleTimeline.repeat(Duration.zero)),
    ]) {
      Widget box(List<Keyframes> animations) => page(StyledContainer(
          style: const Style(motion: linear),
          animations: animations,
          onEnd: () => ends++));
      ends = 0;
      await tester.pumpWidget(box([keyframes]));
      await tester.pump();
      await tester.pump();
      expect(x(tester), 30);
      expect(ends, 0);
      expect(tester.binding.hasScheduledFrame, isFalse);
      // The box stays like that until they are taken away.
      await tester.pumpWidget(box(const []));
      expect((await track(tester, 3)), [30, 15, 0]);
      expect(ends, 1);
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('Something that turns stops for as long as somebody wants',
      (tester) async {
    Widget box(
            {bool isOff = false, List<Keyframes> animations = const [spin]}) =>
        page(
            StyledContainer(
                style: const Style(motion: linear), animations: animations),
            data: MediaQueryData(disableAnimations: isOff));
    double turns() => tester.style().turns ?? 0;
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    void setReduced({required bool isReduced}) =>
        tester.platformDispatcher.accessibilityFeaturesTestValue =
            FakeAccessibilityFeatures(reduceMotion: isReduced);

    // Also if it may not play at first.
    await tester.pumpWidget(box(isOff: true));
    await tester.pump();
    expect((turns(), tester.binding.hasScheduledFrame), (0, false));
    for (int i = 0; i < 2; i++) {
      await tester.pumpWidget(box());
      await tester.wait(50);
      expect(turns(), closeTo(0.25, 1e-9));
      await tester.pumpWidget(box(isOff: true));
      await tester.pump();
      expect((turns(), tester.binding.hasScheduledFrame), (0, false));
    }

    // Nothing is built again when this changes on an iPhone.
    await tester.pumpWidget(box());
    await tester.wait(50);
    setReduced(isReduced: true);
    await tester.pump();
    expect(turns(), closeTo(0.25, 1e-9));
    await tester.wait(1000);
    await tester.pump();
    expect((turns(), tester.binding.hasScheduledFrame), (0, false));
    setReduced(isReduced: false);
    await tester.pump();
    await tester.wait(50);
    expect(turns(), closeTo(0.25, 1e-9));

    // If they are gone, there is nothing that can go on.
    await tester.pumpWidget(box(isOff: true));
    await tester.pumpWidget(box(isOff: true, animations: const []));
    await tester.pumpWidget(box(animations: const []));
    await tester.pump();
    expect((turns(), tester.binding.hasScheduledFrame), (0, false));
  });

  testWidgets('Nobody who wants less motion has to see them', (tester) async {
    int ends = 0;
    Widget box(Object value, {required bool isOff}) => page(
        StyledContainer(
            animations: [shake.copyWith(trigger: StyleTrigger.change(value))],
            onEnd: () => ends++),
        data: MediaQueryData(disableAnimations: isOff));
    await tester.pumpWidget(box(1, isOff: true));
    await tester.pumpWidget(box(2, isOff: true));
    expect(await track(tester, 4), [0, 0, 0, 0]);
    // Whoever waits for the end still hears about it.
    expect(ends, 1);
    await tester.pumpWidget(box(2, isOff: false));
    await tester.pumpWidget(box(3, isOff: false));
    expect(await track(tester, 2), [0, 15]);
    // They stop at once.
    await tester.pumpWidget(box(3, isOff: true));
    expect(await track(tester, 3), [0, 0, 0]);

    // On iOS, the system says it like this.
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(reduceMotion: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await tester.pumpWidget(box(4, isOff: false));
    expect(await track(tester, 4), [0, 0, 0, 0]);
  });

  testWidgets('unless they are essential', (tester) async {
    double turns(WidgetTester tester) => tester.style().turns ?? 0;
    Widget box({required bool isOff, bool isThere = true}) => page(
        StyledContainer(animations: [
          if (isThere) spin.copyWith(isEssential: true),
        ]),
        data: MediaQueryData(disableAnimations: isOff));
    await tester.pumpWidget(box(isOff: true));
    await tester.wait(50);
    expect(turns(tester), closeTo(0.25, 1e-9));
    // They just go on.
    await tester.pumpWidget(box(isOff: false));
    await tester.wait(50);
    expect(turns(tester), closeTo(0.5, 1e-9));
    await tester.pumpWidget(box(isOff: true));
    await tester.wait(50);
    expect(turns(tester), closeTo(0.75, 1e-9));
    // At the end, nothing moves any more.
    await tester.pumpWidget(box(isOff: true, isThere: false));
    expect(turns(tester), 0);
    await tester.pump();
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('A box can appear and play at the same time', (tester) async {
    await tester.pumpWidget(page(const StyledContainer(
        style: Style(opacity: 1, motion: linear, hidden: Style(opacity: 0)),
        animations: [shake])));
    expect((tester.style().opacity, x(tester)), (0, 0));
    await tester.wait(50);
    expect(tester.style().opacity, closeTo(0.5, 1e-9));
    expect(x(tester), closeTo(15, 1e-9));
    await tester.wait(50);
    expect(tester.style().opacity, closeTo(1, 1e-9));
    expect(x(tester), closeTo(30, 1e-9));
  });

  for (final (name, frame) in const [
    ('a size', Style(width: 50, height: 50)),
    ('a minimum', Style(minWidth: 80, childAlignment: Alignment.topLeft)),
    ('a maximum', Style(maxWidth: 80, maxHeight: 10)),
  ]) {
    testWidgets('They can give $name to a box that is on its own way',
        (tester) async {
      const content = SizedBox(width: 100, height: 20);
      final keyframes = Keyframes([const Style(), frame, const Style()],
          timeline: const StyleTimeline.time(Duration(milliseconds: 200)),
          curve: Curves.linear);
      const styles = [
        Style(motion: linear),
        Style(width: 0, motion: linear),
        Style(width: 250, motion: linear),
        Style(padding: EdgeInsets.all(40), motion: linear),
        Style(childAlignment: Alignment.topRight, motion: linear),
        Style(selfAlignment: Alignment.topRight, motion: linear),
      ];
      Widget build(Style style, {int? plays}) => page(SizedBox(
          width: 300,
          height: 200,
          child: Center(
              child: StyledContainer(
                  style: style,
                  animations: [
                    if (plays != null)
                      keyframes.copyWith(trigger: StyleTrigger.change(plays)),
                  ],
                  child: content))));

      for (final from in styles) {
        for (final to in styles) {
          if (identical(from, to)) continue;
          await tester.pumpWidget(build(to));
          await tester.pumpAndSettle();
          final goal = tester.rectOnScreen();
          for (final start in [0, 30, 96, 104, 180]) {
            await tester.pumpWidget(build(from, plays: 0));
            await tester.pumpAndSettle();
            await tester.pumpWidget(build(from, plays: 1));
            for (int i = 0; i < start; i += 2) {
              await tester.wait(2);
            }
            Rect last = tester.rectOnScreen();
            await tester.pumpWidget(build(to, plays: 1));
            for (int i = 0; i < 160; i++) {
              final now = tester.rectOnScreen();
              // Each of both motions can be as fast as 300 pixels in 100 ms.
              for (final way in [
                now.left - last.left,
                now.top - last.top,
                now.width - last.width,
                now.height - last.height,
              ]) {
                expect(way.abs(), lessThan(12),
                    reason: '$from to $to after $start ms, frame $i');
              }
              last = now;
              await tester.wait(2);
            }
            await tester.pumpAndSettle();
            expect(tester.rectOnScreen(), rectMoreOrLessEquals(goal));
          }
        }
      }
    });
  }

  group('A line that breaks', () {
    const styles = {
      'larger letters': (
        Style(width: 120),
        Style(textStyle: TextStyle(fontSize: 16)),
      ),
      'less width': (Style(width: 220), Style(width: 90)),
      'less space': (Style(maxWidth: 220), Style(maxWidth: 90)),
      'a larger padding': (
        Style(width: 220),
        Style(padding: EdgeInsets.symmetric(horizontal: 60)),
      ),
      'more space between letters': (
        Style(width: 120),
        Style(textStyle: TextStyle(letterSpacing: 6)),
      ),
    };

    for (final MapEntry(key: name, value: (style, frame)) in styles.entries) {
      testWidgets('does not make them jump with $name', (tester) async {
        Widget build(int trigger) => page(StyledContainer(
              style:
                  const Style(textStyle: TextStyle(fontSize: 10)).merge(style),
              animations: [
                Keyframes([const Style(), frame, const Style()],
                    trigger: StyleTrigger.change(trigger),
                    timeline:
                        const StyleTimeline.time(Duration(milliseconds: 800)),
                    curve: Curves.linear)
              ],
              child: const Text('Aaaaa Bbbbb Ccccc'),
            ));
        await tester.pumpWidget(build(0));
        final start = tester.box().size.height;
        await tester.pumpWidget(build(1));
        final heights = <double>[], text = <double>[];
        for (int i = 0; i < 125; i++) {
          heights.add(tester.box().size.height);
          text.add(tester.getSize(find.byType(Text)).height);
          await tester.wait(10);
        }
        double most = 0;
        for (int i = 1; i < heights.length; i++) {
          most = max(most, (text[i] - text[i - 1]).abs());
          expect((heights[i] - heights[i - 1]).abs(), lessThan(2),
              reason: 'Frame $i: $heights');
        }
        expect(most, greaterThan(9), reason: 'A line has to break');
        expect(heights.first, start);
        expect(heights.last, start);
        await tester.pump();
        expect(tester.binding.hasScheduledFrame, isFalse);
      });
    }

    testWidgets('stays as it is when another animation comes or goes',
        (tester) async {
      const others = {
        'nothing': Style(),
        'the same width': Style(width: 90),
        'another width': Style(width: 60),
        'as wide as possible': Style(width: double.infinity),
        'a largest width': Style(maxWidth: 130),
        'a smallest height': Style(minHeight: 90),
        'a padding': Style(padding: EdgeInsets.symmetric(horizontal: 30)),
        'an alignment': Style(childAlignment: Alignment.center),
        'a closed box': Style(height: 0),
      };
      Keyframes halfway(Style style) => Keyframes([const Style(), style],
          timeline: const StyleTimeline.value(), curve: Curves.linear);
      for (final MapEntry(key: name, value: other) in others.entries) {
        for (final isFirst in [true, false]) {
          // Halfway between 90 pixels and as wide as the text.
          final own = halfway(const Style(width: 90));
          Widget build({required bool isThere}) => page(StyledContainer(
                key: ValueKey((name, isFirst)),
                style: const Style(
                    motion: linear,
                    maxWidth: 220,
                    textStyle: TextStyle(fontSize: 10)),
                value: 0.5,
                animations: [
                  if (isThere && isFirst) halfway(other),
                  own,
                  if (isThere && !isFirst) halfway(other),
                ],
                child: const Text('Aaaaa Bbbbb Ccccc Ddddd Eeeee'),
              ));
          await tester.pumpWidget(build(isThere: false));
          final start = tester.box().size;
          expect(start.width, 155);
          for (final isThere in [true, false]) {
            final last = tester.box().size;
            await tester.pumpWidget(build(isThere: isThere));
            expect(tester.box().size, last,
                reason: '$name, first: $isFirst, there: $isThere');
            await tester.wait(400);
          }
          expect(tester.box().size, start, reason: '$name, first: $isFirst');
        }
      }
    });

    testWidgets('is there at once with the first frame', (tester) async {
      Widget build(int trigger) => page(StyledContainer(
            style: const Style(width: 220, textStyle: TextStyle(fontSize: 10)),
            animations: [
              Keyframes(const [
                Style(width: 90, textStyle: TextStyle(fontSize: 20)),
                Style(width: 90, textStyle: TextStyle(fontSize: 20)),
              ],
                  trigger: StyleTrigger.change(trigger),
                  timeline:
                      const StyleTimeline.time(Duration(milliseconds: 100)))
            ],
            child: const Text('Aaaa Bbbb Cccc'),
          ));
      await tester.pumpWidget(build(0));
      expect(tester.box().size, const Size(220, 10));
      await tester.pumpWidget(build(1));
      for (int i = 0; i < 5; i++) {
        expect(tester.box().size, const Size(90, 60), reason: 'Frame $i');
        await tester.wait(20);
      }
    });
  });

  testWidgets('Other letters do not change their pace', (tester) async {
    for (final other in const [
      TextStyle(fontWeight: FontWeight.w900),
      TextStyle(fontStyle: FontStyle.italic),
      TextStyle(fontFamily: 'Another one'),
    ]) {
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(page(StyledContainer(
        style: const Style(width: 100),
        animations: [
          Keyframes([
            const Style(),
            Style(
                width: 200, padding: const EdgeInsets.all(30), textStyle: other)
          ],
              curve: Curves.linear,
              timeline: const StyleTimeline.repeat(Duration(milliseconds: 100),
                  reverse: true)),
        ],
        child: const Text('Aaaaa Bbbbb'),
      )));
      // It also turns around right when it gets there.
      for (final way in [
        for (int i = 0; i < 2; i++) ...[
          for (int i = 0; i < 10; i++) i,
          for (int i = 10; i > 0; i--) i,
        ],
      ]) {
        expect(tester.box().size.width, closeTo(100 + way * 10, 1e-6),
            reason: '$other, $way');
        await tester.wait(10);
      }
    }
  });

  testWidgets('They can change everything', (tester) async {
    await tester.pumpWidget(page(StyledContainer(
      style: const Style(motion: linear),
      animations: [
        Keyframes([
          const Style(),
          // There are no files for the images.
          for (final MapEntry(key: name, value: (_, style))
              in allProperties.entries)
            if (name != 'image') style,
          everything(second: true, hasImage: false),
          const Style(),
        ], timeline: const StyleTimeline.time(Duration(milliseconds: 1000)))
      ],
      child: const Text('Hello'),
    )));
    for (int i = 0; i < 80; i++) {
      await tester.wait(16);
    }
    expect(tester.takeException(), isNull);
    expect(tester.style().toJson(), const Style(motion: linear).toJson());
  });

  testWidgets('They can move the content or the box to one of its corners',
      (tester) async {
    const corner = Alignment.bottomRight, content = Key('content');
    for (final frame in const [
      Style(childAlignment: corner),
      Style(selfAlignment: corner),
    ]) {
      for (final share in [0.0, 0.25, 0.5, 0.75, 1.0]) {
        await tester.pumpWidget(page(SizedBox(
          width: 300,
          height: 200,
          child: Center(
            child: StyledContainer(
              key: ValueKey((frame, share)),
              value: share,
              animations: [
                Keyframes([const Style(), frame],
                    timeline: const StyleTimeline.value(),
                    curve: Curves.linear),
              ],
              child: const SizedBox(key: content, width: 100, height: 50),
            ),
          ),
        )));
        // It needs all of the space for that.
        final box = tester.getRect(find.byType(StyledContainer));
        expect(box.size, Size(100 + 200 * share, 50 + 150 * share));
        expect(tester.getRect(find.byKey(content)).shift(-box.topLeft),
            Offset(200 * share, 150 * share) & const Size(100, 50));
      }
    }
  });

  testWidgets('Texts and icons change from what they look like around the box',
      (tester) async {
    const around = Color(0xFF000000), other = Color(0xFFFF0000);
    await tester.pumpWidget(page(const DefaultTextStyle(
      style: TextStyle(fontSize: 10, color: around, letterSpacing: 1),
      child: IconTheme(
        data: IconThemeData(color: around),
        child: StyledContainer(
          animations: [
            Keyframes([
              Style(),
              Style(textStyle: TextStyle(fontSize: 30, color: other)),
            ],
                timeline: StyleTimeline.time(Duration(milliseconds: 100)),
                curve: Curves.linear),
          ],
          child: Text('Hello'),
        ),
      ),
    )));
    for (final share in [0.0, 0.25, 0.5, 0.75]) {
      final text =
          tester.renderObject<RenderParagraph>(find.text('Hello')).text.style!;
      final icons = IconTheme.of(tester.element(find.text('Hello')));
      expect(text.fontSize, closeTo(10 + 20 * share, 1e-6));
      expect(text.letterSpacing, 1);
      expect(text.color!.r, closeTo(share, 1e-6));
      expect(icons.color!.r, closeTo(share, 1e-6));
      await tester.wait(25);
    }
  });

  testWidgets('What is in a box that closes both ways is as large as it should',
      (tester) async {
    // Each of them is closed at one end, so nobody has ever seen its content.
    const flat = Style(width: 120, height: 0), narrow = Style(width: 0);
    for (final frames in [
      [flat, narrow.copyWith(height: 80)],
      [narrow.copyWith(height: 80), flat],
    ]) {
      await tester.pumpWidget(page(StyledContainer(
        key: ValueKey(frames.first),
        animations: [
          Keyframes(frames,
              timeline: const StyleTimeline.time(Duration(milliseconds: 100)),
              curve: Curves.linear),
        ],
        child: const SizedBox.expand(key: Key('content')),
      )));
      await tester.wait(50);
      expect(tester.box().geometry.box.size, const Size(60, 40));
      expect(tester.getSize(find.byKey(const Key('content'))),
          const Size(120, 80));
    }
  });

  group('Several of them', () {
    testWidgets('play at the same time', (tester) async {
      Widget box(int mistakes) => page(StyledContainer(animations: [
            shake.copyWith(trigger: StyleTrigger.change(mistakes)),
            spin,
            const Keyframes([Style(opacity: 0), Style()],
                timeline: StyleTimeline.time(Duration(milliseconds: 100)),
                curve: Curves.linear),
          ]));
      await tester.pumpWidget(box(0));
      expect((x(tester), tester.style().opacity), (0, 0));
      await tester.wait(50);
      expect(x(tester), 0);
      expect(tester.style().opacity, closeTo(0.5, 1e-9));
      expect(tester.style().turns, closeTo(0.25, 1e-9));
      await tester.pumpWidget(box(1));
      await tester.wait(100);
      expect(x(tester), closeTo(30, 1e-9));
      expect(tester.style().opacity ?? 1, 1);
      expect(tester.style().turns, closeTo(0.75, 1e-9));
      await tester.wait(300);
      expect(x(tester), 0);
      expect(tester.style().turns, closeTo(0.25, 1e-9));
    });

    testWidgets('can change the same, and then the last one wins',
        (tester) async {
      Keyframes to(double x, {int seconds = 1, double? turns}) =>
          Keyframes([Style(offset: Offset(x, 0), turns: turns)],
              timeline: StyleTimeline.repeat(Duration(seconds: seconds)));
      Future<(double, double?)> show(List<Keyframes> animations) async {
        await tester.pumpWidget(page(StyledContainer(
            style: const Style(motion: linear), animations: animations)));
        await tester.pumpAndSettle();
        return (x(tester), tester.style().turns);
      }

      expect(await show([to(10, turns: 0.5), to(20, seconds: 2)]), (20, 0.5));
      expect(await show([to(20, seconds: 2), to(10, turns: 0.5)]), (10, 0.5));
      // One that hasn't much to say yet lies over the other one, too.
      await tester
          .pumpWidget(page(StyledContainer(key: UniqueKey(), animations: [
        to(40),
        const Keyframes([Style(), Style(offset: Offset(0, 0))],
            timeline: StyleTimeline.time(Duration(milliseconds: 200)),
            curve: Curves.linear),
      ])));
      expect(await track(tester, 4), [40, 30, 20, 10]);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('stay as they are if others come and go', (tester) async {
      int ends = 0;
      Widget box(
              {bool isFirst = false, bool isLast = false, bool isOn = true}) =>
          page(StyledContainer(
              style: const Style(motion: linear),
              onEnd: () => ends++,
              animations: [
                if (isFirst)
                  const Keyframes([Style(opacity: 0.2)],
                      timeline: StyleTimeline.repeat(Duration(seconds: 1))),
                if (isOn) ...[shake, spin],
                if (isLast)
                  const Keyframes([Style(), Style(offset: Offset(0, 50))],
                      timeline: StyleTimeline.repeat(Duration(seconds: 1)),
                      curve: Curves.linear),
              ]));
      await tester.pumpWidget(box());
      await tester.wait(50);
      await tester.pumpWidget(box(isFirst: true));
      expect(x(tester), closeTo(15, 1e-9));
      await tester.wait(50);
      expect(x(tester), closeTo(30, 1e-9));
      expect(tester.style().turns, closeTo(0.5, 1e-9));
      expect(tester.style().opacity, 0.2);
      await tester.pumpWidget(box(isFirst: true, isLast: true));
      await tester.wait(50);
      expect(tester.style().turns, closeTo(0.75, 1e-9));
      // Only what is gone moves home.
      await tester.pumpWidget(box(isLast: true));
      await tester.wait(50);
      expect(tester.style().turns ?? 0, closeTo(0, 1e-9));
      expect(tester.style().opacity, closeTo(0.6, 1e-9));
      expect(tester.style().offset!.dy, closeTo(5, 1e-9));
      await tester.wait(50);
      expect(tester.style().opacity ?? 1, 1);
      await tester.pumpWidget(box(isOn: false));
      await tester.pumpAndSettle();
      expect(tester.style().looksLike(const Style()), isTrue);
      expect(ends, 1);
    });

    testWidgets('can change places', (tester) async {
      const left = Keyframes([Style(offset: Offset(-40, 0), turns: 0.5)],
              timeline: StyleTimeline.repeat(Duration(seconds: 1))),
          right = Keyframes([Style(offset: Offset(40, 0))],
              timeline: StyleTimeline.repeat(Duration(seconds: 2)));
      Widget box(List<Keyframes> animations) => page(StyledContainer(
          style: const Style(motion: linear), animations: animations));
      await tester.pumpWidget(box(const [left, right]));
      expect(x(tester), 40);
      await tester.pumpWidget(box(const [right, left]));
      expect(await track(tester, 4), [40, 0, -40, -40]);
      // Also on the way.
      await tester.pumpWidget(box(const [left, right]));
      expect(await track(tester, 1), [-40]);
      await tester.pumpWidget(box(const [right, left]));
      expect(await track(tester, 4), [0, -20, -40, -40]);
      expect(tester.style().turns, 0.5);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('do not need more work with each of them', (tester) async {
      int layouts = 0;
      Widget box(int count) => page(StyledContainer(
          key: ValueKey(count),
          animations: [
            for (int i = 0; i < count; i++)
              Keyframes([Style(height: 10.0 * i), const Style()],
                  timeline: StyleTimeline.time(const Duration(seconds: 1),
                      delay: Duration(milliseconds: 10 * i)))
          ],
          child: _OnLayout(() => layouts++)));
      for (final count in [1, 4, 12]) {
        await tester.pumpWidget(box(count));
        int most = 0;
        for (int i = 0; i < 5; i++) {
          layouts = 0;
          await tester.wait(100);
          most = max(most, layouts);
        }
        // Each of them has another height, and then there is that of the
        // content.
        expect(most, lessThanOrEqualTo(count + 2));
      }
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('can be the same ones twice', (tester) async {
      Widget box(int count) =>
          page(StyledContainer(style: const Style(motion: linear), animations: [
            for (int i = 0; i < count; i++)
              shake.copyWith(trigger: StyleTrigger.change(count))
          ]));
      await tester.pumpWidget(box(2));
      expect(await track(tester, 2), [0, 0]);
      await tester.pumpWidget(box(3));
      // Only two of them were already there. The upper one starts where the
      // lower one is.
      expect(await track(tester, 7), [0, 22.5, 30, 0, -30, -22.5, 0]);
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('If they start again on the way, the size does not jump',
      (tester) async {
    double width() => tester.rectOnScreen().width;
    const wide = Style(width: 250);
    for (final (own, frame, start) in const [
      (Style(), wide, 50.0),
      (Style(width: 50), wide, 50.0),
      (Style(minWidth: 60), wide, 60.0),
      (Style(), Style(minWidth: 250), 50.0),
      // This one fills the space that it has.
      (Style(childAlignment: Alignment.center), wide, 400.0),
    ]) {
      Widget box(int value) => page(SizedBox(
          width: 400,
          child: Align(
              child: StyledContainer(
                  style: own.copyWith(motion: linear),
                  animations: [
                    Keyframes([const Style(), frame, const Style()],
                        trigger: StyleTrigger.change(value),
                        curve: Curves.linear)
                  ],
                  child: const SizedBox(width: 50, height: 10)))));
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(box(0));
      double furthest = 0, last = width();
      for (final (value, length) in [15, 5, 25, 31, 60].indexed) {
        for (int i = 0; i < length; i++) {
          i == 0
              ? await tester.pumpWidget(box(value + 1),
                  duration: const Duration(milliseconds: 10))
              : await tester.wait(10);
          // On the way, that is about 10 pixels.
          expect(width(), closeTo(last, 25),
              reason: '$own, $frame, start ${value + 1}, frame $i');
          last = width();
          furthest = max(furthest, (last - start).abs());
        }
      }
      expect(furthest, greaterThan(130));
      expect(width(), start);
    }
  });

  testWidgets('If only one thing about them changes, the rest goes on',
      (tester) async {
    const red = Color(0xFFFF0000), blue = Color(0xFF0000FF);
    final song = ValueNotifier(0.75);
    addTearDown(song.dispose);
    for (final (timeline, expected) in <(StyleTimeline, List<double>)>[
      (
        const StyleTimeline.time(Duration(milliseconds: 400)),
        [75, 87.5, 100, 50, 0]
      ),
      (
        const StyleTimeline.repeat(Duration(milliseconds: 400)),
        [75, 87.5, 0, 12.5, 25]
      ),
      (
        const StyleTimeline.repeat(Duration(milliseconds: 400), reverse: true),
        [75, 87.5, 100, 87.5, 75]
      ),
      (StyleTimeline.animation(song), [75, 75, 75, 75, 75]),
    ]) {
      Widget box(Color color) => page(StyledContainer(
          key: ValueKey(timeline),
          style: const Style(motion: linear),
          animations: [
            Keyframes([
              Style(width: 300, color: color),
              Style(width: 300, color: color, offset: const Offset(100, 0)),
            ], curve: Curves.linear, timeline: timeline)
          ],
          child: const SizedBox()));
      await tester.pumpWidget(box(red));
      await tester.wait(300);
      await tester.pumpWidget(box(blue));
      final colors = <Color?>[], widths = <double>[], all = <double>[];
      for (int i = 0; i < 5; i++) {
        colors.add(tester.style().color);
        widths.add(tester.rectOnScreen().width);
        all.addAll(await track(tester, 1));
      }
      expect(all, expected, reason: '$timeline');
      expect(widths.take(3), everyElement(closeTo(300, 1e-9)));
      expect(colors[0], red);
      expect(colors[1], isNot(anyOf(red, blue)));
      expect(colors[2], blue);
    }
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('After a long time, the size does not jump either',
      (tester) async {
    final song = ValueNotifier(0.5);
    addTearDown(song.dispose);
    Widget box(Style last) => page(StyledContainer(
        style: const Style(motion: linear),
        animations: [
          Keyframes([const Style(), last],
              timeline: StyleTimeline.animation(song))
        ],
        child: const SizedBox(width: 100, height: 100)));
    for (final seconds in [0, 5]) {
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(box(const Style(width: 300)));
      await tester.wait(1000 * seconds);
      expect(tester.box().size, const Size(200, 100));
      await tester.pumpWidget(box(const Style(height: 300)));
      Size last = const Size(200, 100);
      expect(tester.box().size, last);
      while (tester.binding.hasScheduledFrame) {
        await tester.wait(10);
        final size = tester.box().size;
        expect(size.width, closeTo(last.width, 25));
        expect(size.height, closeTo(last.height, 25));
        last = size;
      }
      expect(last, const Size(100, 200));
    }
  });

  testWidgets('They can be other ones each time that they start',
      (tester) async {
    Widget box(int attempt, {required bool isRight}) =>
        page(StyledContainer(style: const Style(motion: linear), animations: [
          Keyframes(
              isRight
                  ? const [Style(), Style(scale: 2), Style()]
                  : const [Style(), Style(offset: Offset(100, 0)), Style()],
              trigger: StyleTrigger.change(attempt),
              curve: Curves.linear)
        ]));
    await tester.pumpWidget(box(0, isRight: false));
    await tester.pumpWidget(box(1, isRight: false));
    await tester.wait(150);
    expect(x(tester), closeTo(75, 1e-9));
    // The first step also takes the box back from where it was.
    await tester.pumpWidget(box(2, isRight: true));
    expect(await track(tester, 5), [75, 56.25, 37.5, 18.75, 0]);
    expect(tester.style().scale, closeTo(1.75, 1e-9));
  });

  /// Lets anything happen to a box with this [style] and [child] that has some
  /// keyframes, which can say one thing of all that it looks like [there].
  ///
  /// It calls [onChange] after each change, before the time goes on, and
  /// [onStep] after each millisecond. In such a short time, even the fastest
  /// box hardly gets anywhere. So whatever does that has jumped.
  Future<void> letAnythingHappen(
    WidgetTester tester, {
    required int seed,
    required Style style,
    required Widget child,
    required Style Function(Random random, double way) there,
    required VoidCallback onStart,
    required void Function(String reason) onChange,
    required void Function(String reason) onStep,
  }) async {
    final random = Random(seed);
    final song = ValueNotifier(0.0);
    int starts = 0;
    // They all begin and end with an empty frame, because a frame can say
    // itself that something jumps.
    Keyframes any() {
      Style next() => there(random, random.nextDouble() * 100 - 50);
      final duration = Duration(milliseconds: 300 + random.nextInt(400)),
          delay = Duration(milliseconds: random.nextInt(2) * 50);
      final reverse = random.nextBool();
      return Keyframes([
        const Style(),
        for (int i = random.nextInt(2); i >= 0; i--) next(),
        const Style(),
      ],
          curve: Curves.linear,
          trigger: switch (random.nextInt(4)) {
            0 => const StyleTrigger.visible(),
            1 => const StyleTrigger.enter(WidgetState.selected),
            2 => const StyleTrigger.leave(WidgetState.selected),
            _ => StyleTrigger.change(starts),
          },
          timeline: switch (random.nextInt(6)) {
            0 => StyleTimeline.time(duration, delay: delay),
            1 => StyleTimeline.repeat(duration, reverse: reverse),
            2 => StyleTimeline.repeat(duration,
                count: 1 + random.nextInt(3), reverse: reverse),
            3 => StyleTimeline.animation(song),
            4 => const StyleTimeline.value(),
            _ => const StyleTimeline.state(WidgetState.selected),
          });
    }

    final animations = [any(), any()];
    final states = <WidgetState>{};
    double value = 0;
    Widget box() => page(StyledContainer(
        key: ValueKey(seed),
        style: style,
        states: {...states},
        value: value,
        animations: [...animations],
        child: child));

    await tester.pumpWidget(box());
    onStart();
    for (int step = 0; step < 120; step++) {
      final index = random.nextInt(animations.length);
      final change = random.nextInt(40);
      switch (change) {
        case 0:
          animations.insert(random.nextInt(animations.length + 1), any());
        case 1 when animations.length > 1:
          animations.removeAt(index);
        case 2:
          animations[index] = any();
        case 3:
          animations.shuffle(random);
        case 4:
          starts++;
          for (final (index, keyframes) in animations.indexed) {
            if (keyframes.trigger is ChangeTrigger) {
              animations[index] =
                  keyframes.copyWith(trigger: StyleTrigger.change(starts));
            }
          }
        case 5:
          // With more of them, there would be less time for each.
          final Keyframes(:frames) = animations[index];
          if (frames.length < 5) {
            animations[index] = animations[index]
                .copyWith(frames: [...frames, ...any().frames.skip(1)]);
          }
        case 6:
          states.contains(WidgetState.selected)
              ? states.clear()
              : states.add(WidgetState.selected);
        case 7:
          value = random.nextDouble();
        case 8:
          style = style.copyWith(turns: random.nextDouble() * 100);
        case 9:
          style =
              style.copyWith(padding: EdgeInsets.all(random.nextInt(50) * 1));
        default:
      }
      await tester.pumpWidget(box());
      onChange('Seed $seed, step $step, change $change');
      for (int i = 1; i <= 4; i++) {
        // There and back.
        song.value = 1 - ((step * 4 + i) % 400 / 200 - 1).abs();
        await tester.wait(1);
        onStep('Seed $seed, step $step, $i ms after change $change');
      }
    }
    await tester.pumpWidget(const SizedBox());
    song.dispose();
  }

  testWidgets('Whatever happens to them, nothing jumps', (tester) async {
    late List<double> last;
    List<double> look() {
      final Size(:width, :height) = tester.box().size;
      return [x(tester), tester.style().turns ?? 0, width, height];
    }

    void check(String reason, {required double way, required double size}) {
      for (final (index, now) in look().indexed) {
        expect(now, closeTo(last[index], index < 2 ? way : size),
            reason: reason);
      }
      last = look();
    }

    for (int seed = 0; seed < 30; seed++) {
      await letAnythingHappen(
        tester,
        seed: seed,
        style: const Style(motion: linear),
        child: const SizedBox(width: 100, height: 100),
        there: (random, way) => switch (random.nextInt(4)) {
          0 => Style(offset: Offset(way, 0)),
          1 => Style(turns: way),
          2 => Style(width: 100 + way),
          _ => Style(offset: Offset(way, 0), height: 100 + way, turns: way),
        },
        onStart: () => last = look(),
        // Its size already goes on from where it was a millisecond ago.
        onChange: (reason) => check(reason, way: 1e-6, size: 0.1),
        // If everything moves at once, it can be about as fast as that.
        onStep: (reason) => check(reason, way: 7, size: 7),
      );
    }
  });

  testWidgets(
      'A text that breaks into other lines does not make it jump either',
      (tester) async {
    for (int seed = 0; seed < 30; seed++) {
      final looks = <(Size, String)>[];
      void look(String reason) => looks.add((tester.box().size, reason));
      await letAnythingHappen(
        tester,
        seed: seed,
        style: const Style(
            motion: linear,
            maxWidth: 260,
            textStyle: TextStyle(fontSize: 14, height: 1)),
        child: const Text('Aaaaa Bbb Cccccc Dd Eeee Fffff'),
        there: (random, way) => switch (random.nextInt(6)) {
          0 => Style(width: 120 + way),
          1 => Style(maxWidth: 120 + way),
          2 => Style(padding: EdgeInsets.symmetric(horizontal: 25 + way / 2)),
          3 => Style(textStyle: TextStyle(letterSpacing: 3 + way / 20)),
          4 => const Style(textStyle: TextStyle(fontWeight: FontWeight.w900)),
          _ => Style(
              margin: EdgeInsets.all(25 + way / 2),
              textStyle: const TextStyle(fontStyle: FontStyle.italic)),
        },
        onStart: () => look('Seed $seed'),
        onChange: (reason) {
          final (Size(:width, :height), _) = looks.last;
          expect(tester.box().size.width, closeTo(width, 0.1), reason: reason);
          expect(tester.box().size.height, closeTo(height, 0.1),
              reason: reason);
        },
        onStep: look,
      );
      // In a narrow box, a text gets higher very fast. But then it is about as
      // fast just before or after that.
      for (final (name, lengthOf) in [
        ('width', (Size size) => size.width),
        ('height', (Size size) => size.height),
      ]) {
        final steps = [
          for (int i = 1; i < looks.length; i++)
            (lengthOf(looks[i].$1) - lengthOf(looks[i - 1].$1)).abs(),
        ];
        for (int i = 1; i < steps.length - 1; i++) {
          expect(
              steps[i], lessThan(max(6, 3 * max(steps[i - 1], steps[i + 1]))),
              reason: '${looks[i + 1].$2}: $name');
        }
      }
    }
  });

  testWidgets('If they change on the way, nothing jumps', (tester) async {
    const frames = {
      'a': [Style(), Style(offset: Offset(80, 0)), Style()],
      'b': [Style(), Style(offset: Offset(-80, 0)), Style()],
      'c': [Style(offset: Offset(60, 0)), Style(offset: Offset(20, 0))],
      'd': [Style(turns: 1), Style()],
    };
    Widget box(String name, {int milliseconds = 400}) =>
        page(StyledContainer(style: const Style(motion: linear), animations: [
          Keyframes(frames[name]!,
              timeline: StyleTimeline.repeat(
                  Duration(milliseconds: milliseconds),
                  reverse: true),
              curve: Curves.linear)
        ]));
    for (final after in [10, 90, 200, 390, 650]) {
      for (final (from, to) in [
        ('a', 'b'), ('b', 'c'), ('c', 'a'), ('d', 'a'), ('a', 'd'), //
      ]) {
        await tester.pumpWidget(const SizedBox());
        await tester.pumpWidget(box(from));
        await tester.wait(after);
        double last = x(tester);
        Future<void> watch(int frames, String what) async {
          for (int i = 0; i < frames; i++) {
            await tester.wait(2);
            // Both ways together can't be faster than that.
            expect((x(tester) - last).abs(), lessThan(4.5),
                reason: '$from to $to after $after ms, $what, frame $i');
            last = x(tester);
          }
        }

        await tester.pumpWidget(box(to));
        expect(x(tester), closeTo(last, 1e-9));
        await watch(20, 'on the way');
        // And back again, before it is there.
        await tester.pumpWidget(box(from));
        expect(x(tester), closeTo(last, 1e-9));
        await watch(30, 'on the way back');
        await tester.pumpWidget(box(from, milliseconds: 700));
        expect(x(tester), closeTo(last, 1e-9));
        await watch(80, 'slower');
      }
    }
    await tester.pumpWidget(const SizedBox());
  });
}

/// Tells each time that it is laid out.
class _OnLayout extends LeafRenderObjectWidget {
  const _OnLayout(this.onLayout);

  final VoidCallback onLayout;

  @override
  RenderBox createRenderObject(BuildContext context) =>
      _RenderOnLayout(onLayout);
}

class _RenderOnLayout extends RenderBox {
  _RenderOnLayout(this.onLayout);

  final VoidCallback onLayout;

  @override
  Size computeDryLayout(BoxConstraints constraints) =>
      constraints.constrain(const Size(30, 200));

  @override
  void performLayout() {
    onLayout();
    size = computeDryLayout(constraints);
  }
}
