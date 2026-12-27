import 'dart:math';

import 'package:animated_styled_widget/animated_styled_widget.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'boxes_in_menus_test.dart' show Around;
import 'support/box.dart';
import 'support/marker.dart';

/// How many of these there are. More of them find more:
///
/// flutter test test/covered_boxes_test.dart --dart-define=films=5000
const films = int.fromEnvironment('films', defaultValue: 300);

/// The seed of the first one.
const first = int.fromEnvironment('first');

/// What is wrong in the film with this [seed], or null.
///
/// Some boxes in each other move. On the way, a page covers all of them, or
/// only the ones from a certain one on. These stand still until it is gone
/// again.
Future<String?> findMistake(WidgetTester tester, int seed) async {
  final random = Random(seed);
  T any<T>(List<T> values) => values[random.nextInt(values.length)];
  final count = 1 + random.nextInt(4);
  List<T> each<T>(T Function() make) => List.generate(count, (_) => make());

  double? length() => any(const [null, 40, 100, 170, double.infinity]);
  double space() => any(const [0, 0, 10]);
  final around = each(() => any(Around.values));
  final axes = each(() => any(Axis.values));
  // Some parents say how large a box is.
  double? told() => any(const [null, null, 60, 150]);
  final sizes = each(() => (told(), told()));
  final widths = each(length), heights = each(length);
  final paddings = each(space);
  final motions = each(
    () => any(const [
      StyleMotion.curve(Duration(milliseconds: 300)),
      StyleMotion.spring(),
      StyleMotion.none,
    ]),
  );
  final alignments = each(() => any(const [null, Alignment.center]));
  // Some of them only appear when somebody can see them.
  final hidden = each(() => any(const [
        null, null, null, //
        Style(height: 0), Style(width: 0, opacity: 0), Style(opacity: 0),
      ]));
  final content = Marker(Size.square(any(const [30, 80])));
  final covered = random.nextInt(count);
  void change() {
    for (int i = 0; i < count; i++) {
      if (random.nextInt(2) == 0) widths[i] = length();
      if (random.nextInt(2) == 0) heights[i] = length();
      if (random.nextInt(3) == 0) paddings[i] = space();
      if (random.nextInt(3) == 0) sizes[i] = (told(), told());
    }
  }

  Widget build({bool isCovered = false, bool isBelow = false, Object key = 0}) {
    Widget all = content;
    for (int i = count - 1; i >= 0; i--) {
      final (width, height) = sizes[i];
      all = around[i].build(
        SizedBox(
          width: width,
          height: height,
          child: StyledContainer(
            key: ValueKey(i),
            style: Style(
              width: widths[i],
              height: heights[i],
              padding: EdgeInsets.all(paddings[i]),
              childAlignment: alignments[i],
              motion: motions[i],
              hidden: hidden[i],
            ),
            child: all,
          ),
        ),
        axis: axes[i],
        next: 20,
      );
      if (i == covered) all = TickerMode(enabled: !isCovered, child: all);
    }
    return page(
      KeyedSubtree(
        key: ValueKey(key),
        child: SingleChildScrollView(
          padding: EdgeInsets.only(top: isBelow ? 1000 : 0),
          child: ConstrainedBox(
            constraints: BoxConstraints.loose(const Size.square(300)),
            child: all,
          ),
        ),
      ),
    );
  }

  List<Rect> places() => [
        for (int i = 0; i < count; i++)
          tester.box(find.byKey(ValueKey(i))).geometry.box,
      ];
  Future<bool> comesToRest() async {
    for (int i = 0; i < 400 && tester.binding.hasScheduledFrame; i++) {
      await tester.wait(16);
    }
    return !tester.binding.hasScheduledFrame;
  }

  await tester.pumpWidget(const SizedBox());
  if (random.nextInt(3) == 0) {
    await tester.pumpWidget(build(isBelow: true));
    if (!await comesToRest()) return 'never stops while nobody can see it';
  }
  await tester.pumpWidget(build());
  if (random.nextInt(3) == 0 && !await comesToRest()) return 'never appears';
  change();
  await tester.pumpWidget(build());
  final frames = random.nextInt(20);
  for (int i = 0; i < frames; i++) {
    await tester.wait(16);
  }
  if (random.nextBool()) change();
  await tester.pumpWidget(build(isCovered: true));
  if (!await comesToRest()) return 'never stops while it is covered';
  if (random.nextInt(4) == 0) {
    change();
    await tester.pumpWidget(build(isCovered: true));
    if (!await comesToRest()) return 'never stops when it changes';
  }
  await tester.pumpWidget(build());
  if (!await comesToRest()) return 'never stops after that';
  final there = places();
  await tester.pumpWidget(build(key: 1));
  if (!await comesToRest()) return 'a new one never stops';
  final expected = places();
  for (int i = 0; i < count; i++) {
    final (a, b) = (there[i], expected[i]);
    final far = [
      (a.left - b.left).abs(), (a.top - b.top).abs(), //
      (a.width - b.width).abs(), (a.height - b.height).abs(),
    ].reduce(max);
    if (far > 0.05) return 'box $i of $count is at $a, and not at $b';
  }
  return null;
}

const motion = StyleMotion.curve(Duration(milliseconds: 200), Curves.linear);
const inner = ValueKey('inner');

/// How many frames the app still draws, or null if it never stops.
Future<int?> framesLeft(WidgetTester tester) async {
  for (int count = 0; count < 200; count++) {
    if (!tester.binding.hasScheduledFrame) return count;
    await tester.wait(16);
  }
  return null;
}

void main() {
  group('In another box that has only one size to choose from, a box', () {
    Widget around(double height, Widget child) => SizedBox(
          width: 100,
          height: height,
          child: StyledContainer(style: const Style(), child: child),
        );

    testWidgets('waits below a page and then goes on', (tester) async {
      Widget build(double height, Color color, {bool isCovered = false}) =>
          page(TickerMode(
            enabled: !isCovered,
            child: around(
              height,
              StyledContainer(
                key: inner,
                style: Style(color: color, motion: motion),
              ),
            ),
          ));
      double height() => tester.box(find.byKey(inner)).geometry.box.height;
      const red = Color(0xFFFF0000), blue = Color(0xFF0000FF);
      await tester.pumpWidget(build(100, red));
      await tester.pumpWidget(build(200, blue));
      await tester.wait(100);
      final before = height();
      expect(before, inExclusiveRange(110, 190));

      // This used to draw one frame after the other for as long as the page
      // was there.
      await tester.pumpWidget(build(200, blue, isCovered: true));
      expect(await framesLeft(tester), lessThan(3));
      expect(height(), before);
      await tester.pumpWidget(build(200, blue));
      expect(await framesLeft(tester), isNotNull);
      expect(height(), 200);
    });

    testWidgets('waits until somebody can see it', (tester) async {
      final scrolling = ScrollController();
      addTearDown(scrolling.dispose);
      await tester.pumpWidget(page(
        SingleChildScrollView(
          controller: scrolling,
          child: Column(children: [
            const SizedBox(height: 1000),
            around(
              100,
              const StyledContainer(
                key: inner,
                style: Style(
                    height: 100,
                    selfAlignment: Alignment.topCenter,
                    motion: motion,
                    hidden: Style(height: 0)),
              ),
            ),
            const SizedBox(height: 300),
          ]),
        ),
      ));
      double height() => tester.box(find.byKey(inner)).geometry.box.height;
      expect(await framesLeft(tester), lessThan(3));
      expect(height(), 0);
      scrolling.jumpTo(700);
      await tester.pump();
      await tester.pump();
      await tester.wait(100);
      expect(height(), inExclusiveRange(10, 90));
      expect(await framesLeft(tester), isNotNull);
      expect(height(), 100);
    });

    testWidgets('can also be taken away while it waits', (tester) async {
      Widget build(double height, {bool isThere = true}) => page(TickerMode(
            enabled: height == 100,
            child: around(
              height,
              isThere
                  ? const StyledContainer(style: Style(motion: motion))
                  : const SizedBox(key: inner),
            ),
          ));
      await tester.pumpWidget(build(100));
      await tester.pumpWidget(build(200));
      expect(await framesLeft(tester), lessThan(3));
      await tester.pumpWidget(build(200, isThere: false));
      expect(await framesLeft(tester), lessThan(3));
      expect(tester.getSize(find.byKey(inner)), const Size(100, 200));
      expect(tester.box().geometry.content, Offset.zero & const Size(100, 200));
    });
  });

  testWidgets('Boxes that stand still never keep the app awake', (
    tester,
  ) async {
    // If a box gets very narrow, a column in it can be too low for its content.
    // That is as it should be.
    final report = FlutterError.onError!;
    FlutterError.onError = (details) {
      if (!'${details.exception}'.contains('overflowed')) report(details);
    };
    final mistakes = <String>[];
    for (int seed = first; seed < first + films; seed++) {
      if (await findMistake(tester, seed) case final mistake?) {
        mistakes.add('$seed: $mistake');
      }
    }
    FlutterError.onError = report;
    expect(mistakes.join('\n'), isEmpty, reason: '${mistakes.length} mistakes');
  });
}
