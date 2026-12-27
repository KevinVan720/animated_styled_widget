import 'dart:math' show Random, max, min;

import 'package:animated_styled_widget/animated_styled_widget.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/box.dart';

const linear = StyleMotion.curve(Duration(milliseconds: 100), Curves.linear);

/// [Style.turns] says how far they are.
const turning = [Style(turns: 0), Style(turns: 1)];

void main() {
  double progress(WidgetTester tester, [Finder? finder]) =>
      tester.style(finder).turns ?? 0;
  Matcher near(double value) => closeTo(value, 1e-9);

  late ScrollController controller;
  setUp(() => controller = ScrollController());
  tearDown(() => controller.dispose());

  /// Scrolls, and shows what comes out.
  Future<void> scroll(WidgetTester tester, double offset,
      [ScrollController? other]) async {
    (other ?? controller).jumpTo(offset);
    await tester.pump();
  }

  group('The way through a scroll view', () {
    /// 1000 pixels of something else, the [child], and 1000 pixels again.
    Widget list(Widget child,
            {Axis axis = Axis.vertical,
            bool reverse = false,
            TextDirection direction = TextDirection.ltr}) =>
        page(Directionality(
          textDirection: direction,
          child: SingleChildScrollView(
            controller: controller,
            scrollDirection: axis,
            reverse: reverse,
            child: Flex(
                direction: axis,
                mainAxisSize: MainAxisSize.min,
                verticalDirection:
                    reverse ? VerticalDirection.up : VerticalDirection.down,
                children: [
                  const SizedBox.square(dimension: 1000),
                  child,
                  const SizedBox.square(dimension: 1000),
                ]),
          ),
        ));
    const follower = StyledContainer(
        style: Style(width: 200, height: 200, motion: linear),
        animations: [Keyframes(turning, timeline: StyleTimeline.view())],
        child: SizedBox());

    testWidgets('starts where the box comes in and ends where it leaves',
        (tester) async {
      await tester.pumpWidget(list(follower));
      // The screen has 600 pixels. So it comes in at 400 and has left at 1200.
      for (final (offset, expected) in const [
        (0.0, 0.0), (400.0, 0.0), (600.0, 0.25), (800.0, 0.5), //
        (1000.0, 0.75), (1200.0, 1.0), (1500.0, 1.0), (401.0, 1 / 800),
      ]) {
        await scroll(tester, offset);
        expect(progress(tester), near(expected), reason: '$offset');
        // Nothing else has to happen for that.
        expect(tester.binding.hasScheduledFrame, isFalse);
      }
    });

    testWidgets('says what somebody sees on the screen', (tester) async {
      // Rows of any height, each of which says how far it is on its way.
      Widget row(int index) => StyledContainer(
              key: ValueKey(index),
              style: Style(height: 40.0 + index * 37 % 160),
              animations: const [
                Keyframes(turning, timeline: StyleTimeline.view())
              ]);
      Widget rows(int from) => SliverList.builder(
          itemCount: 30, itemBuilder: (_, index) => row(from + index));
      const middle = ValueKey('middle');
      final random = Random(1);
      for (final (name, view) in [
        (
          'a list',
          ListView.builder(
              controller: controller, itemBuilder: (_, index) => row(index))
        ),
        for (final anchor in [0.0, 0.3, 1.0])
          (
            'slivers from $anchor',
            CustomScrollView(
                controller: controller,
                anchor: anchor,
                center: middle,
                slivers: [
                  // This one goes up.
                  rows(100),
                  SliverPadding(
                      key: middle,
                      padding: const EdgeInsets.all(30),
                      sliver: rows(200)),
                  rows(300),
                ])
          ),
        (
          'a list that is only a part of a page',
          SingleChildScrollView(
              controller: controller,
              child: Column(children: [
                const SizedBox(height: 700),
                ListView(shrinkWrap: true, children: [
                  for (int i = 0; i < 9; i++) row(i),
                ]),
                const SizedBox(height: 700),
              ]))
        ),
      ]) {
        await tester.pumpWidget(const SizedBox());
        await tester.pumpWidget(page(view));
        await tester.pump();
        for (int i = 0; i < 20; i++) {
          final position = controller.position;
          final start = max(-1500.0, position.minScrollExtent),
              end = min(1500.0, position.maxScrollExtent);
          await scroll(tester, start + random.nextDouble() * (end - start));
          await tester.pump();
          for (final element in find.byType(StyledContainer).evaluate()) {
            final finder = find.byKey(element.widget.key!);
            final Rect(:top, :height) = tester.getRect(finder);
            expect(progress(tester, finder),
                closeTo(((600 - top) / (600 + height)).clamp(0, 1), 1e-6),
                reason: '$name, ${element.widget.key} at $top');
          }
        }
      }
    });

    testWidgets('can go in any direction', (tester) async {
      for (final (axis, reverse, direction, length) in const [
        (Axis.vertical, true, TextDirection.ltr, 600),
        (Axis.horizontal, false, TextDirection.ltr, 800),
        (Axis.horizontal, false, TextDirection.rtl, 800),
        (Axis.horizontal, true, TextDirection.ltr, 800),
      ]) {
        await tester.pumpWidget(const SizedBox());
        await tester.pumpWidget(
            list(follower, axis: axis, reverse: reverse, direction: direction));
        for (final expected in [0.25, 0.5, 0.9]) {
          await scroll(tester, 1000 - length + (length + 200) * expected);
          expect(progress(tester), near(expected),
              reason: '$axis, $reverse, $direction');
        }
      }
    });

    testWidgets('is known before anybody sees the box', (tester) async {
      controller.dispose();
      controller = ScrollController(initialScrollOffset: 800);
      // Nothing is drawn as long as nobody knows where it is.
      final drawn = <double>[];
      await tester.pumpWidget(list(StyledContainer(
          style: follower.style,
          animations: follower.animations,
          child: CustomPaint(
              painter: _OnPaint(() => drawn.add(progress(tester)))))));
      expect(drawn, isEmpty);
      await tester.pump();
      expect(drawn, [near(0.5)]);
      expect(tester.binding.hasScheduledFrame, isFalse);

      // In a list, the rows are there a bit before they come in.
      await tester.pumpWidget(page(ListView.builder(
          controller: controller,
          itemExtent: 100,
          itemBuilder: (context, index) => StyledContainer(
              key: ValueKey(index),
              animations: const [
                Keyframes(turning, timeline: StyleTimeline.view())
              ],
              child: const SizedBox()))));
      for (double offset = 800; offset < 3000; offset += 90) {
        await scroll(tester, offset);
        for (int row = (offset / 100).ceil(); row < offset / 100 + 5; row++) {
          final finder = find.byKey(ValueKey(row));
          final box = tester.box(finder);
          expect(box.paintsChild(box.child!), isTrue, reason: '$row, $offset');
          expect(progress(tester, finder),
              closeTo((offset + 600 - row * 100) / 700, 1e-9));
        }
      }
    });

    testWidgets('can say that the box looks like without any keyframes',
        (tester) async {
      controller.dispose();
      controller = ScrollController(initialScrollOffset: 800);
      int paints = 0;
      await tester.pumpWidget(list(StyledContainer(
          style: follower.style,
          animations: const [
            // It is in the middle, and that is the second frame.
            Keyframes([Style(), Style(), Style(turns: 1)],
                timeline: StyleTimeline.view())
          ],
          child: CustomPaint(painter: _OnPaint(() => paints++)))));
      expect(paints, 0, reason: 'Nobody knows where it is');
      await tester.pump();
      expect((paints, progress(tester)), (1, 0));
    });

    testWidgets('counts again when anything around the box is another size',
        (tester) async {
      Widget build(double before, double height) =>
          page(ListView(controller: controller, children: [
            SizedBox(height: before),
            StyledContainer(
                key: const Key('box'),
                style: Style(height: height),
                animations: const [
                  Keyframes(turning, timeline: StyleTimeline.view())
                ]),
            const SizedBox(height: 3000),
          ]));
      await tester.pumpWidget(build(600, 200));
      await scroll(tester, 400);
      expect(progress(tester), near(0.5));
      await tester.pumpWidget(build(1000, 200));
      await tester.pump();
      expect(progress(tester), near(0));
      expect(tester.binding.hasScheduledFrame, isFalse);
      await tester.pumpWidget(build(600, 200));
      await tester.pump();
      expect(progress(tester), near(0.5));
      // A box with another height has another middle.
      await tester.pumpWidget(build(600, 400));
      await tester.pumpAndSettle();
      expect(progress(tester), near(400 / 1000));
      tester.view.physicalSize = Size(800, 300) * tester.view.devicePixelRatio;
      addTearDown(tester.view.reset);
      await tester.pump();
      await tester.pump();
      expect(progress(tester), near(100 / 700));
    });

    testWidgets('has nothing to do with what the keyframes change',
        (tester) async {
      // Otherwise the box would tremble, or never come to rest.
      for (final (first, last) in const [
        (Style(offset: Offset(0, 300)), Style(offset: Offset(0, -300))),
        (Style(scale: 0), Style(scale: 2)),
        (Style(height: 0), Style(height: 400)),
        (Style(margin: EdgeInsets.only(top: 300)), Style()),
        (Style(opacity: 0), Style(opacity: 1)),
      ]) {
        await tester.pumpWidget(const SizedBox());
        await tester.pumpWidget(page(SizedBox(
            height: 600,
            child: ListView(controller: controller, children: [
              const SizedBox(height: 1000),
              StyledContainer(
                  style: const Style(height: 200, motion: linear),
                  animations: [
                    Keyframes([first, last],
                        timeline: const StyleTimeline.view()),
                    const Keyframes(turning, timeline: StyleTimeline.view()),
                  ]),
              const SizedBox(height: 3000),
            ]))));
        for (final expected in [0.0, 0.25, 0.5, 0.75, 1.0]) {
          await scroll(tester, 400 + 800 * expected);
          expect(progress(tester), near(expected), reason: '$first');
          await tester.pump();
          expect(progress(tester), near(expected), reason: '$first');
          expect(tester.binding.hasScheduledFrame, isFalse, reason: '$first');
        }
      }
    });

    testWidgets('is the same if its parent keeps the middle where it is',
        (tester) async {
      Widget inPage(Widget box, {required bool reverse}) => page(SizedBox(
          height: 600,
          child: ListView(controller: controller, reverse: reverse, children: [
            const SizedBox(height: 1000),
            box,
            const SizedBox(height: 1000)
          ])));
      const box = StyledContainer(
        key: Key('box'),
        style: Style(height: 100, motion: linear),
        animations: [
          Keyframes([Style(height: 0), Style(height: 300)],
              timeline: StyleTimeline.view()),
          Keyframes(turning, timeline: StyleTimeline.view()),
        ],
      );
      for (final (name, child, before) in <(String, Widget, double)>[
        ('nothing', box, 0),
        ('a page', const SizedBox(height: 400, child: Center(child: box)), 150),
        (
          'a row',
          const SizedBox(
              height: 400, child: Row(children: [Expanded(child: box)])),
          150
        ),
        (
          'another box',
          const StyledContainer(
              style: Style(height: 400, childAlignment: Alignment.center),
              child: box),
          150
        ),
      ]) {
        for (final reverse in [false, true]) {
          await tester.pumpWidget(const SizedBox());
          await tester.pumpWidget(inPage(child, reverse: reverse));
          // Without its keyframes, it has 100 of the 600 pixels.
          for (final expected in [0.0, 0.25, 0.5, 0.75, 1.0]) {
            await scroll(tester, 400 + before + 700 * expected);
            await tester.pump();
            expect(
                progress(
                    tester, find.byKey(const Key('box'), skipOffstage: false)),
                near(expected),
                reason: '$name, $reverse');
            expect(tester.binding.hasScheduledFrame, isFalse,
                reason: '$name, $reverse');
          }
        }
      }
    });

    testWidgets('never takes a box away that is already there', (tester) async {
      const key = GlobalObjectKey('box');
      Widget build(
              {bool isOn = true,
              bool isSelected = true,
              bool isCalm = false,
              String place = 'list'}) =>
          page(
              KeyedSubtree(
                key: ValueKey(place),
                child: ListView(children: [
                  const SizedBox(height: 290),
                  StyledContainer(
                    key: key,
                    style: const Style(motion: linear),
                    states: {if (isSelected) WidgetState.selected},
                    animations: [
                      if (isOn)
                        const Keyframes(turning,
                            trigger: StyleTrigger.enter(WidgetState.selected),
                            timeline: StyleTimeline.view()),
                    ],
                    child: const SizedBox(height: 20),
                  ),
                  const SizedBox(height: 1000),
                ]),
              ),
              data: MediaQueryData(disableAnimations: isCalm));
      for (final (name, before, isSmooth) in [
        ('nothing followed it', build(isOn: false), true),
        ('it was not selected', build(isSelected: false), true),
        ('nothing should move', build(isCalm: true), true),
        ('it was in another list', build(place: 'other'), false),
      ]) {
        await tester.pumpWidget(before);
        await tester.pumpAndSettle();
        await tester.pumpWidget(build());
        final way = <double>[];
        for (int i = 0; i < 4; i++) {
          final box = tester.box();
          expect(box.paintsChild(box.child!), isTrue, reason: '$name, $i');
          way.add(progress(tester));
          await tester.wait(50);
        }
        expect(
            way,
            isSmooth
                ? [near(0), near(0.25), near(0.5), near(0.5)]
                : everyElement(near(0.5)),
            reason: name);
        expect(tester.binding.hasScheduledFrame, isFalse);
      }
    });

    testWidgets('is none for something that only belongs to a row',
        (tester) async {
      final menu = OverlayPortalController();
      const box = StyledContainer(
          style: Style(turns: 7),
          animations: [Keyframes(turning, timeline: StyleTimeline.view())],
          child: SizedBox(width: 10, height: 10));
      await tester.pumpWidget(page(Overlay.wrap(
          child: ListView(children: [
        OverlayPortal(
          controller: menu,
          overlayChildBuilder: (_) => const Center(child: box),
          child: const SizedBox(height: 50),
        ),
        const SizedBox(height: 1000),
      ]))));
      menu.show();
      await tester.pump();
      await tester.pump();
      expect(tester.box().paintsChild(tester.box().child!), isTrue);
      expect(progress(tester), 7);
      expect(tester.binding.hasScheduledFrame, isFalse);
    });

    testWidgets('is about the closest one, or one along an axis',
        (tester) async {
      final sideways = ScrollController();
      addTearDown(sideways.dispose);
      Widget build(StyleTimeline timeline) => page(ListView(
            controller: controller,
            children: [
              const SizedBox(height: 1000),
              SizedBox(
                height: 200,
                child: ListView(
                    controller: sideways,
                    scrollDirection: Axis.horizontal,
                    children: [
                      const SizedBox(width: 1000),
                      StyledContainer(
                          style: const Style(width: 200, height: 200),
                          animations: [Keyframes(turning, timeline: timeline)]),
                      const SizedBox(width: 1000),
                    ]),
              ),
              const SizedBox(height: 1000),
            ],
          ));
      await tester.pumpWidget(build(const StyleTimeline.view()));
      await scroll(tester, 600);
      await scroll(tester, 700, sideways);
      // It comes in from the right at 200 and has left at 1200.
      expect(progress(tester), near(0.5));
      await scroll(tester, 800);
      expect(progress(tester), near(0.5));

      await tester
          .pumpWidget(build(const StyleTimeline.view(axis: Axis.vertical)));
      await tester.pumpAndSettle();
      expect(progress(tester), near(0.5));
      await scroll(tester, 600);
      expect(progress(tester), near(0.25));
      await scroll(tester, 500, sideways);
      expect(progress(tester), near(0.25));
    });

    testWidgets('is none without a scroll view', (tester) async {
      Widget build({required bool isInList}) {
        const child = StyledContainer(
            key: GlobalObjectKey('box'),
            style: Style(turns: 7, motion: linear),
            animations: [
              Keyframes(turning, timeline: StyleTimeline.view()),
              Keyframes([Style(opacity: 0), Style(opacity: 0)],
                  timeline: StyleTimeline.scroll()),
            ]);
        return page(isInList
            ? ListView(children: const [SizedBox(height: 300), child])
            : const SizedBox(key: Key('none'), child: child));
      }

      await tester.pumpWidget(build(isInList: false));
      expect((tester.style().turns, tester.style().opacity), (7, null));
      expect(
          tester.box().paintsChild(tester.box().child ?? tester.box()), isTrue);
      expect(tester.binding.hasScheduledFrame, isFalse);
      // It can also get into one, or out of it.
      await tester.pumpWidget(build(isInList: true));
      await tester.pumpAndSettle();
      expect(progress(tester), near(0.5));
      expect(tester.style().opacity, 0);
      await tester.pumpWidget(build(isInList: false));
      await tester.wait(50);
      expect(progress(tester), near(3.75));
      await tester.pumpAndSettle();
      expect((tester.style().turns, tester.style().opacity ?? 1), (7, 1));
      expect(tester.binding.hasScheduledFrame, isFalse);
    });

    testWidgets('goes on if the scroll view gets another position',
        (tester) async {
      Widget build(ScrollPhysics physics, ScrollController controller) =>
          page(ListView(
              physics: physics,
              controller: controller,
              children: const [
                SizedBox(height: 1000),
                SizedBox(height: 200, child: Center(child: follower)),
                SizedBox(height: 1000),
              ]));
      await tester.pumpWidget(build(const ClampingScrollPhysics(), controller));
      await scroll(tester, 600);
      expect(progress(tester), near(0.25));
      await tester.pumpWidget(build(const BouncingScrollPhysics(), controller));
      await tester.pumpAndSettle();
      expect(progress(tester), near(0.25));
      await scroll(tester, 800);
      expect(progress(tester), near(0.5));
      final other = ScrollController(initialScrollOffset: 700);
      addTearDown(other.dispose);
      await tester.pumpWidget(build(const BouncingScrollPhysics(), other));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await scroll(tester, 900, other);
      expect(progress(tester), near(0.625));
      await tester.pumpWidget(const SizedBox());
      expect(tester.takeException(), isNull);
    });

    testWidgets('also works in other scroll views', (tester) async {
      final all = <String, Widget Function(Widget child)>{
        'CustomScrollView': (child) =>
            CustomScrollView(controller: controller, slivers: [
              const SliverAppBar(pinned: true, toolbarHeight: 100),
              const SliverToBoxAdapter(child: SizedBox(height: 900)),
              SliverToBoxAdapter(child: child),
              const SliverToBoxAdapter(child: SizedBox(height: 2000)),
            ]),
        'GridView': (child) => GridView.count(
                controller: controller,
                crossAxisCount: 4,
                children: [
                  for (int i = 0; i < 40; i++)
                    i == 20 ? child : const SizedBox(),
                ]),
        'PageView': (child) => PageView(
            scrollDirection: Axis.vertical,
            children: [const SizedBox(), child, const SizedBox()]),
        'ListWheelScrollView': (child) => ListWheelScrollView(
                controller: controller,
                itemExtent: 200,
                children: [
                  for (int i = 0; i < 40; i++)
                    i == 5 ? child : const SizedBox(),
                ]),
      };
      for (final MapEntry(key: name, value: build) in all.entries) {
        if (name == 'ListWheelScrollView') {
          controller.dispose();
          controller = FixedExtentScrollController();
        }
        await tester.pumpWidget(const SizedBox());
        await tester.pumpWidget(MaterialApp(
            home: Material(
                child: build(const StyledContainer(animations: [
          Keyframes(turning, timeline: StyleTimeline.view())
        ])))));
        await tester.pumpAndSettle();
        if (name == 'PageView') {
          tester
              .state<ScrollableState>(find
                  .byWidgetPredicate((widget) => widget is Scrollable)
                  .first)
              .position
              .jumpTo(1);
          await tester.pump();
        }
        final finder = find.byType(StyledContainer, skipOffstage: false);
        double last = 0;
        int moves = 0;
        for (int i = 0; i < 40; i++) {
          final position = tester
              .state<ScrollableState>(find
                  .byWidgetPredicate((widget) => widget is Scrollable)
                  .first)
              .position;
          position.jumpTo(50.0 * i);
          await tester.pump();
          await tester.pump();
          expect(tester.takeException(), isNull, reason: name);
          if (finder.evaluate().isEmpty) continue;
          final now = progress(tester, finder);
          expect(now, greaterThanOrEqualTo(last), reason: '$name, $i');
          if (now > last) moves++;
          last = now;
        }
        expect(moves, greaterThan(5), reason: name);
      }
    });
  });

  group('How far something is scrolled', () {
    Widget build(
            {ScrollController? given,
            double? distance,
            double height = 1600}) =>
        page(Column(children: [
          StyledContainer(
              key: const Key('outside'),
              style: const Style(motion: linear),
              animations: [
                Keyframes(turning,
                    timeline: StyleTimeline.scroll(
                        controller: given ?? controller, distance: distance)),
              ]),
          Expanded(
              child: ListView(controller: given ?? controller, children: [
            StyledContainer(
                key: const Key('inside'),
                style: const Style(motion: linear),
                animations: [
                  Keyframes(turning,
                      timeline: StyleTimeline.scroll(distance: distance)),
                ]),
            SizedBox(height: height),
          ])),
        ]));
    final outside = find.byKey(const Key('outside'));
    final inside = find.byKey(const Key('inside'), skipOffstage: false);

    testWidgets('goes from its start to its end', (tester) async {
      await tester.pumpWidget(build());
      for (final (offset, expected) in const [
        (0.0, 0.0), (250.0, 0.25), (500.0, 0.5), (1000.0, 1.0), (100.0, 0.1), //
      ]) {
        await scroll(tester, offset);
        expect(progress(tester, outside), near(expected));
        if (offset <= 250) expect(progress(tester, inside), near(expected));
        // A list always wants one more frame after a jump.
        await tester.pump();
        expect(tester.binding.hasScheduledFrame, isFalse);
      }
      // It is longer now.
      await scroll(tester, 200);
      await tester.pumpWidget(build(height: 2600));
      await tester.pump();
      expect(progress(tester, outside), near(0.1));
      expect(progress(tester, inside), near(0.1));
      // There is nothing to scroll.
      await tester.pumpWidget(build(height: 0));
      await tester.pumpAndSettle();
      expect(progress(tester, outside), 0);
    });

    testWidgets('or only as far as somebody wants', (tester) async {
      await tester.pumpWidget(build(distance: 200));
      for (final (offset, expected) in const [
        (0.0, 0.0), (50.0, 0.25), (200.0, 1.0), (900.0, 1.0), //
      ]) {
        await scroll(tester, offset);
        expect(progress(tester, outside), near(expected));
      }
    });

    testWidgets('is that of the page if a list is only a part of it',
        (tester) async {
      Widget build({required double height}) => page(SingleChildScrollView(
            controller: controller,
            child: Column(children: [
              const SizedBox(height: 100),
              SizedBox(
                height: height,
                child: ListView(primary: false, children: const [
                  StyledContainer(style: Style(height: 300), animations: [
                    Keyframes(turning,
                        timeline: StyleTimeline.scroll(distance: 200))
                  ]),
                  SizedBox(height: 300),
                ]),
              ),
              const SizedBox(height: 1500),
            ]),
          ));
      // The list has nothing to scroll.
      await tester.pumpWidget(build(height: 600));
      await tester.pump();
      for (final (offset, expected) in const [(0.0, 0.0), (50.0, 0.25)]) {
        await scroll(tester, offset);
        expect(progress(tester), near(expected));
        await tester.pump();
        expect(tester.binding.hasScheduledFrame, isFalse);
      }
      // Now it has.
      await tester.pumpWidget(build(height: 400));
      await tester.pumpAndSettle();
      expect(progress(tester), 0);
      await tester.drag(find.byType(ListView), const Offset(0, -150));
      await tester.pumpAndSettle();
      expect(progress(tester), greaterThan(0.5));
      expect(controller.offset, 50);
    });

    testWidgets('can start anywhere, and change to another one',
        (tester) async {
      controller.dispose();
      controller = ScrollController(initialScrollOffset: 500);
      await tester.pumpWidget(build());
      await tester.pump();
      expect(progress(tester, outside), near(0.5));
      expect(tester.binding.hasScheduledFrame, isFalse);
      final other = ScrollController();
      addTearDown(other.dispose);
      // The list stays where it is.
      await tester.pumpWidget(build(given: other));
      await tester.pumpAndSettle();
      expect(progress(tester, outside), near(0.5));
      await scroll(tester, 900, other);
      expect(progress(tester, outside), near(0.9));
      await tester.pumpWidget(const SizedBox());
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('An animation can say how far they are', (tester) async {
    final first = AnimationController(vsync: tester),
        second = ValueNotifier(0.5);
    addTearDown(first.dispose);
    addTearDown(second.dispose);
    Widget box(StyleTimeline? timeline) => page(StyledContainer(
            style: const Style(turns: 0, motion: linear),
            animations: [
              if (timeline != null) Keyframes(turning, timeline: timeline)
            ]));
    await tester.pumpWidget(box(StyleTimeline.animation(first)));
    for (final value in [0.0, 0.3, 1.0, 0.7]) {
      first.value = value;
      await tester.pump();
      expect(progress(tester), near(value));
      expect(tester.binding.hasScheduledFrame, isFalse);
    }
    // Another one takes over, and the first one has nothing to say any more.
    await tester.pumpWidget(box(StyleTimeline.animation(second)));
    expect(progress(tester), near(0.7));
    await tester.wait(50);
    expect(progress(tester), near(0.6));
    first.value = 0.1;
    await tester.wait(50);
    expect(progress(tester), near(0.5));
    // It can also go too far, but not without an end, or be no number.
    for (final (value, expected) in const [
      (1.5, 1.5), (-3.0, -1.0), (0.4, 0.4), (double.nan, 0.0), //
      (double.infinity, 2.0),
    ]) {
      second.value = value;
      await tester.pump();
      expect(progress(tester), near(expected));
    }
    // Without the keyframes, the box goes home.
    second.value = 1;
    await tester.pumpWidget(box(null));
    second.value = 0.2;
    await tester.wait(50);
    expect(progress(tester), near(0.5));
    await tester.wait(50);
    expect(progress(tester), 0);
    await tester.pumpWidget(const SizedBox());
    first.value = 0.7;
    second.value = 0.7;
    expect(tester.takeException(), isNull);
  });

  testWidgets('An animation that bounces takes sizes and places along',
      (tester) async {
    final open = AnimationController.unbounded(vsync: tester);
    addTearDown(open.dispose);
    Future<Style> at(double value, List<double> stops) async {
      await tester.pumpWidget(const SizedBox());
      open.value = value;
      await tester.pumpWidget(page(StyledContainer(
        style: const Style(width: 100, scale: 1, color: Colors.black),
        animations: [
          Keyframes(const [
            Style(width: 50, scale: 0.8, opacity: 0.2, color: Colors.white),
            Style(width: 80, scale: 0.8, opacity: 0.2, color: Colors.white),
            Style(),
          ], stops: stops, timeline: StyleTimeline.animation(open))
        ],
      )));
      return tester.style();
    }

    // It goes on like it was between the last two frames.
    final after = await at(1.1, const [0, 0.5, 1]);
    expect(after.scale, near(1.04));
    expect(after.width, near(104));
    // But nothing is blacker than black, or more than there.
    expect(after.opacity ?? 1, 1);
    expect(after.color, isSameColorAs(Colors.black));
    final before = await at(-0.1, const [0, 0.5, 1]);
    expect(before.width, near(44));
    expect(before.scale, near(0.8));
    expect(before.opacity, near(0.2));
    // A frame that lasts until the end stays where it is.
    final waiting = await at(1.1, const [0.1, 0.5, 0.9]);
    expect(waiting.scale ?? 1, 1);
    expect(waiting.width, near(100));
    expect((await at(-0.1, const [0.1, 0.5, 0.9])).width, near(50));
  });

  testWidgets('It can be made anew each time', (tester) async {
    final song = _Song();
    addTearDown(song.dispose);
    final controller = AnimationController(vsync: tester);
    addTearDown(controller.dispose);
    // They are never the same as the last one, and the box still doesn't lag
    // behind.
    for (final timeline in <StyleTimeline Function()>[
      () => StyleTimeline.animation(controller.drive(Tween(begin: 0, end: 1))),
      () => StyleTimeline.listenable(
          Listenable.merge([song]), () => song.position / song.length),
    ]) {
      for (int i = 0; i <= 20; i++) {
        controller.value = i / 20;
        song.position = 6.0 * i;
        await tester.pumpWidget(page(StyledContainer(
            style: const Style(motion: linear),
            animations: [Keyframes(turning, timeline: timeline())])));
        expect(progress(tester), near(i / 20));
        await tester.wait(16);
        expect(progress(tester), near(i / 20));
      }
      // Nobody listens to the ones from before any more.
      expect(song.listeners, lessThanOrEqualTo(1));
      await tester.pumpWidget(const SizedBox());
      expect(song.listeners, 0);
    }
  });

  testWidgets('Anything else can say that, too', (tester) async {
    final song = _Song();
    addTearDown(song.dispose);
    int asked = 0;
    // Nobody keeps such a function, so it is another one each time.
    Widget build() => page(StyledContainer(animations: [
          Keyframes(turning,
              timeline: StyleTimeline.listenable(song, () {
                asked++;
                return song.position / song.length;
              }))
        ]));
    await tester.pumpWidget(build());
    expect(progress(tester), 0);
    song.position = 30;
    await tester.pump();
    expect(progress(tester), near(0.25));
    await tester.pumpWidget(build());
    expect(progress(tester), near(0.25));
    expect(tester.binding.hasScheduledFrame, isFalse);
    song.position = 60;
    await tester.pump();
    expect(progress(tester), near(0.5));
    expect(song.listeners, 1);
    await tester.pumpWidget(const SizedBox());
    expect(song.listeners, 0);
    asked = 0;
    song.position = 90;
    expect(asked, 0);
  });

  testWidgets('The value of the box moves smoothly', (tester) async {
    Widget build(double value) => page(StyledContainer(
            style: const Style(motion: linear),
            value: value,
            animations: const [
              Keyframes(turning, timeline: StyleTimeline.value())
            ]));
    await tester.pumpWidget(build(0.2));
    expect(progress(tester), near(0.2));
    await tester.pumpWidget(build(0.8));
    expect(progress(tester), near(0.2));
    await tester.wait(50);
    expect(progress(tester), near(0.5));
    await tester.wait(50);
    expect(progress(tester), near(0.8));
    expect(tester.binding.hasScheduledFrame, isFalse);
    await tester.pumpWidget(build(9));
    await tester.pumpAndSettle();
    expect(progress(tester), near(1));
    // As long as nobody knows how much there is, this isn't a number.
    for (final unknown in [0 / 0, 1 / 0]) {
      await tester.pumpWidget(build(unknown));
      await tester.pumpAndSettle();
      expect(progress(tester), 0);
      await tester.pumpWidget(build(0.6));
      await tester.wait(50);
      expect(progress(tester), near(0.3));
      await tester.wait(50);
      expect(progress(tester), near(0.6));
    }
  });

  testWidgets('The size of the box is never behind its style', (tester) async {
    // The value and the color start a motion of their own each time. The size
    // only comes from the frames.
    for (final frames in const [
      [Style(width: 100, height: 100), Style(width: 200, height: 300)],
      [Style(padding: EdgeInsets.zero), Style(padding: EdgeInsets.all(50))],
    ]) {
      Widget build(double value) => page(StyledContainer(
          style: Style(
              color: value > 0.5 ? Colors.red : Colors.blue, motion: linear),
          value: value,
          animations: [
            Keyframes(frames, timeline: const StyleTimeline.value())
          ],
          child: const SizedBox(width: 100, height: 100)));
      await tester.pumpWidget(build(0));
      await tester.pumpAndSettle();
      for (final (value, frame) in [(0.8, 0), (0.3, 5), (1.0, 3), (0.2, 12)]) {
        for (int i = 0; i < frame; i++) {
          await tester.wait(10);
        }
        await tester.pumpWidget(build(value));
        for (int i = 0; i < 3; i++) {
          await tester.wait(10);
          final Style(:width, :height, :padding) = tester.style();
          final room = padding?.horizontal ?? 0;
          expect(tester.box().size.width, near(width ?? 100 + room));
          expect(tester.box().size.height, near(height ?? 100 + room));
        }
      }
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('How much the box is in a state, there and back', (tester) async {
    Widget build({required bool isSelected, bool controlled = false}) {
      const animations = [
        // On the way it does something that is in none of both.
        Keyframes([Style(turns: 0), Style(turns: 0.5), Style(turns: 0)],
            timeline: StyleTimeline.state(WidgetState.selected))
      ];
      const style =
          Style(width: 100, motion: linear, selected: Style(width: 200));
      final states = {if (isSelected) WidgetState.selected};
      return page(controlled
          ? StyledContainer.controlled(
              states: states, style: style, animations: animations)
          : StyledContainer(
              states: states, style: style, animations: animations));
    }

    for (final controlled in [false, true]) {
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(build(isSelected: false, controlled: controlled));
      for (final isSelected in [true, false]) {
        await tester
            .pumpWidget(build(isSelected: isSelected, controlled: controlled));
        for (final expected in [0.0, 0.25, 0.5, 0.25, 0.0]) {
          expect(progress(tester), near(expected));
          await tester.wait(25);
        }
        expect(tester.style().width, isSelected ? 200 : 100);
      }
    }
  });

  testWidgets('That can also be a state that only the box knows',
      (tester) async {
    Widget build(WidgetState state) => page(StyledContainer(
            key: ValueKey(state),
            style: const Style(width: 100, height: 100, motion: linear),
            animations: [
              Keyframes(turning, timeline: StyleTimeline.state(state))
            ]));
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    await tester.pumpWidget(build(WidgetState.hovered));
    await mouse.moveTo(const Offset(400, 300));
    await tester.pump();
    await tester.wait(50);
    expect(progress(tester), near(0.5));
    await tester.pumpAndSettle();
    expect(progress(tester), near(1));
    await mouse.moveTo(Offset.zero);
    await tester.pumpAndSettle();
    expect(progress(tester), 0);

    await tester.pumpWidget(build(WidgetState.pressed));
    final finger = await tester.startGesture(const Offset(400, 300));
    await tester.pumpAndSettle();
    expect(progress(tester), near(1));
    await finger.up();
    await tester.pumpAndSettle();
    expect(progress(tester), 0);
  });

  testWidgets('What follows something can also come and go with a trigger',
      (tester) async {
    controller.dispose();
    controller = ScrollController(initialScrollOffset: 300);
    Widget build({bool isOn = false, int count = 0}) => page(Column(children: [
          StyledContainer(
              states: {if (isOn) WidgetState.selected},
              style: const Style(turns: 0, motion: linear),
              animations: [
                Keyframes(turning,
                    trigger: const StyleTrigger.enter(WidgetState.selected),
                    timeline: StyleTimeline.scroll(controller: controller)),
                Keyframes(const [Style(opacity: 0.4)],
                    trigger: StyleTrigger.change(count),
                    timeline: StyleTimeline.scroll(controller: controller)),
              ]),
          Expanded(
              child: ListView(
                  controller: controller,
                  children: const [SizedBox(height: 1600)])),
        ]));
    await tester.pumpWidget(build());
    await tester.pumpAndSettle();
    expect(progress(tester), 0);
    // It isn't there at once.
    await tester.pumpWidget(build(isOn: true));
    expect(progress(tester), 0);
    await tester.wait(50);
    expect(progress(tester), near(0.15));
    await tester.wait(50);
    expect(progress(tester), near(0.3));
    await scroll(tester, 500);
    expect(progress(tester), near(0.5));
    // On the way back, it doesn't care any more.
    await tester.pumpWidget(build());
    await scroll(tester, 900);
    await tester.wait(50);
    expect(progress(tester), near(0.25));
    await tester.wait(50);
    expect(progress(tester), 0);
    expect(tester.style().opacity ?? 1, 1);
    // Another value is the start of something that has no end.
    await tester.pumpWidget(build(count: 1));
    await tester.wait(50);
    expect(tester.style().opacity, near(0.7));
    await tester.wait(1000);
    expect(tester.style().opacity, near(0.4));
    await tester.pumpWidget(build(count: 2));
    await tester.wait(1000);
    expect(tester.style().opacity, near(0.4));
  });

  testWidgets('What comes back goes on from where it is', (tester) async {
    final wheel = ValueNotifier(0.2);
    addTearDown(wheel.dispose);
    Widget build({required bool isOn}) =>
        page(StyledContainer(style: const Style(motion: linear), states: {
          if (isOn) WidgetState.selected
        }, animations: [
          Keyframes(turning,
              trigger: const StyleTrigger.enter(WidgetState.selected),
              timeline: StyleTimeline.animation(wheel))
        ]));
    await tester.pumpWidget(build(isOn: true));
    await tester.pumpAndSettle();
    await tester.pumpWidget(build(isOn: false));
    await tester.wait(50);
    expect(progress(tester), near(0.1));
    // It doesn't follow it on its way out.
    wheel.value = 0.9;
    await tester.pump();
    expect(progress(tester), near(0.1));
    await tester.pumpWidget(build(isOn: true));
    expect(progress(tester), near(0.1));
    double last = 0.1;
    for (int i = 0; i < 10; i++) {
      await tester.wait(10);
      expect(progress(tester), inInclusiveRange(last, last + 0.2));
      last = progress(tester);
    }
    expect(last, near(0.9));
  });

  testWidgets('What comes and goes moves like a style for a state',
      (tester) async {
    const there = Style(offset: Offset(100, 0));
    const style =
        Style(motion: StyleMotion.spring(bounce: 0.3), selected: there);
    final keyframes = find.byKey(const Key('keyframes'));
    Widget build({required bool isSelected}) {
      final states = {if (isSelected) WidgetState.selected};
      return page(Stack(children: [
        StyledContainer(states: states, style: style),
        StyledContainer(
            key: const Key('keyframes'),
            states: states,
            style: Style(motion: style.motion),
            animations: const [
              Keyframes([there],
                  trigger: StyleTrigger.enter(WidgetState.selected),
                  timeline: StyleTimeline.value())
            ]),
      ]));
    }

    double x([Finder? finder]) => tester.style(finder).offset?.dx ?? 0;
    await tester.pumpWidget(build(isSelected: false));
    double most = 0, least = 0;
    // It has to turn around on the way.
    for (final (isSelected, length) in [
      (true, 9), (false, 5), (true, 12), (false, 60), //
    ]) {
      await tester.pumpWidget(build(isSelected: isSelected));
      for (int i = 0; i < length; i++) {
        await tester.wait(10);
        // A spring is at rest when a thousandth of the way is left.
        expect(x(keyframes), closeTo(x(), 0.1), reason: '$isSelected, $i');
        most = max(most, x());
        least = min(least, x());
      }
    }
    expect(most, greaterThan(60));
    expect(least, lessThan(-1));
  });

  testWidgets('Without motion, only what follows the app is left',
      (tester) async {
    final notifier = ValueNotifier(0.5);
    addTearDown(notifier.dispose);
    Widget build(StyleTimeline timeline,
            {required bool isOff, bool isEssential = false}) =>
        page(
            ListView(children: [
              StyledContainer(
                  style: const Style(height: 600, motion: linear),
                  states: const {WidgetState.selected},
                  value: 0.5,
                  animations: [
                    Keyframes(turning,
                        timeline: timeline, isEssential: isEssential)
                  ])
            ]),
            data: MediaQueryData(disableAnimations: isOff));
    for (final (timeline, expected, isForApp) in [
      (const StyleTimeline.view(), 0.5, false),
      (const StyleTimeline.scroll(), 0.0, false),
      (StyleTimeline.animation(notifier), 0.5, true),
      (StyleTimeline.listenable(notifier, () => notifier.value), 0.5, true),
      (const StyleTimeline.value(), 0.5, true),
      (const StyleTimeline.state(WidgetState.selected), 1.0, true),
    ]) {
      for (final isEssential in [false, true]) {
        await tester.pumpWidget(const SizedBox());
        bool isThere() => tester.style().turns != null;
        await tester
            .pumpWidget(build(timeline, isOff: true, isEssential: isEssential));
        await tester.pumpAndSettle();
        expect(isThere(), isForApp || isEssential, reason: '$timeline');
        await tester.pumpWidget(
            build(timeline, isOff: false, isEssential: isEssential));
        await tester.pumpAndSettle();
        expect(progress(tester), near(expected), reason: '$timeline');
        expect(isThere(), isTrue);
        await tester
            .pumpWidget(build(timeline, isOff: true, isEssential: isEssential));
        await tester.pumpAndSettle();
        expect(isThere(), isForApp || isEssential, reason: '$timeline');
      }
    }
  });
}

/// Tells each time that it is drawn.
class _OnPaint extends CustomPainter {
  _OnPaint(this.onPaint);

  final VoidCallback onPaint;

  @override
  void paint(Canvas canvas, Size size) => onPaint();

  @override
  bool shouldRepaint(_OnPaint oldDelegate) => true;
}

/// Something that plays somewhere else.
class _Song extends ChangeNotifier {
  final double length = 120;

  double get position => _position;
  double _position = 0;
  set position(double position) {
    _position = position;
    notifyListeners();
  }

  int listeners = 0;

  @override
  void addListener(VoidCallback listener) {
    listeners++;
    super.addListener(listener);
  }

  @override
  void removeListener(VoidCallback listener) {
    listeners--;
    super.removeListener(listener);
  }
}
