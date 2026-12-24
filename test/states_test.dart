import 'package:animated_styled_widget/animated_styled_widget.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart' show Material, MaterialApp, TextField;
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/all_properties.dart';
import 'support/box.dart';

/// Each state has another width.
const states = Style(
  width: 100,
  height: 100,
  color: red,
  hovered: Style(width: 101),
  focused: Style(width: 102),
  pressed: Style(width: 103),
  selected: Style(width: 104),
  error: Style(width: 105),
  disabled: Style(width: 106),
  hidden: Style(width: 107),
  dragged: Style(width: 108),
  scrolledUnder: Style(width: 109),
  motion: StyleMotion.none,
);

const child = SizedBox(width: 20, height: 20);

void main() {
  testWidgets('A set of states can also change in place', (tester) async {
    final states = <WidgetState>{};
    Widget build() => page(StyledContainer(
        states: states,
        style: const Style(
            width: 50, selected: Style(width: 80), motion: StyleMotion.none)));
    await tester.pumpWidget(build());
    expect(tester.style().width, 50);
    states.add(WidgetState.selected);
    await tester.pumpWidget(build());
    expect(tester.style().width, 80);
    states.clear();
    await tester.pumpWidget(build());
    expect(tester.style().width, 50);
  });
  Future<TestGesture> mouse(WidgetTester tester, Offset position) async {
    final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await gesture.addPointer(location: Offset.zero);
    addTearDown(gesture.removePointer);
    await gesture.moveTo(position);
    await tester.pump();
    return gesture;
  }

  const center = Offset(400, 300);

  group('Hovered', () {
    testWidgets('while a mouse is over the box', (tester) async {
      await tester
          .pumpWidget(page(const StyledContainer(style: states, child: child)));
      expect(tester.style().width, 100);
      final gesture = await mouse(tester, center);
      expect(tester.style().width, 101);
      await gesture.moveTo(const Offset(10, 10));
      await tester.pump();
      expect(tester.style().width, 100);
    });

    testWidgets('not by a finger', (tester) async {
      await tester.pumpWidget(page(StyledContainer(
          style: states.copyWith(pressed: const Style(width: 100)),
          child: child)));
      final gesture = await tester.startGesture(center);
      await tester.pump();
      expect(tester.style().width, 100);
      await gesture.up();
    });

    testWidgets('together with the box that it is in, but not with one below',
        (tester) async {
      await tester.pumpWidget(page(Stack(
        alignment: Alignment.center,
        children: [
          StyledContainer(
              key: const Key('below'),
              style: states.copyWith(
                  width: 300, height: 300, hovered: const Style(width: 301)),
              child: child),
          const StyledContainer(
              key: Key('outer'),
              style: states,
              child: Center(
                  child: StyledContainer(
                      key: Key('inner'),
                      style: Style(
                          width: 50,
                          height: 50,
                          motion: StyleMotion.none,
                          hovered: Style(width: 51)),
                      child: child))),
        ],
      )));
      double width(String key) => tester.style(find.byKey(Key(key))).width!;
      final gesture = await mouse(tester, center);
      expect([width('below'), width('outer'), width('inner')], [300, 101, 51]);
      await gesture.moveTo(center + const Offset(40, 40));
      await tester.pump();
      expect([width('below'), width('outer'), width('inner')], [300, 101, 50]);
      await gesture.moveTo(center + const Offset(120, 0));
      await tester.pump();
      expect([width('below'), width('outer'), width('inner')], [301, 100, 50]);
    });

    testWidgets('A box that moves away stays hovered', (tester) async {
      await tester.pumpWidget(page(const StyledContainer(
          style: Style(
              width: 100,
              height: 100,
              color: red,
              motion: StyleMotion.none,
              hovered: Style(offset: Offset(0, -30))),
          child: child)));
      final gesture = await mouse(tester, center + const Offset(0, 45));
      for (int i = 0; i < 5; i++) {
        expect(tester.style().offset, const Offset(0, -30));
        await tester.pump();
      }
      // It is there where it was, and also where it is now.
      await gesture.moveTo(center + const Offset(0, -75));
      await tester.pump();
      expect(tester.style().offset, const Offset(0, -30));
      await gesture.moveTo(center + const Offset(0, 55));
      await tester.pump();
      expect(tester.style().offset, isNull);
    });

    testWidgets(
        'A box that gets smaller stays hovered, until it is scrolled away',
        (tester) async {
      final controller = ScrollController();
      addTearDown(controller.dispose);
      await tester.pumpWidget(page(SingleChildScrollView(
        controller: controller,
        child: SizedBox(
          height: 2000,
          child: Align(
              alignment: const Alignment(0, -0.6),
              child: StyledContainer(
                  style: states.copyWith(hovered: const Style(height: 20)),
                  child: child)),
        ),
      )));
      final box = tester.getRect(find.byType(StyledContainer));
      final gesture =
          await mouse(tester, box.bottomCenter - const Offset(0, 5));
      for (int i = 0; i < 5; i++) {
        expect(tester.getSize(find.byType(StyledContainer)).height, 20);
        await tester.pump();
      }
      controller.jumpTo(4);
      await tester.pump();
      await tester.pump();
      expect(tester.getSize(find.byType(StyledContainer)).height, 20);
      controller.jumpTo(10);
      await tester.pump();
      await tester.pump();
      expect(tester.getSize(find.byType(StyledContainer)).height, 100);
      await gesture.moveTo(Offset.zero);
    });

    testWidgets('A box stays hovered if its parent gets smaller with it',
        (tester) async {
      const box = StyledContainer(
          key: Key('box'),
          style: Style(
              width: 100,
              height: 100,
              color: red,
              motion: StyleMotion.none,
              hovered: Style(height: 60)),
          child: child);
      double height() => tester.getSize(find.byKey(const Key('box'))).height;
      final gesture = await mouse(tester, Offset.zero);
      for (final parent in [
        box,
        GestureDetector(onTap: () {}, child: box),
        const Padding(padding: EdgeInsets.all(1), child: box),
        const Column(mainAxisSize: MainAxisSize.min, children: [box]),
        const StyledContainer(child: box),
      ]) {
        await tester.pumpWidget(page(parent));
        expect(height(), 100);
        await gesture.moveTo(center + const Offset(0, 45));
        for (int i = 0; i < 5; i++) {
          await tester.pump();
          expect(height(), 60, reason: '$parent');
        }
        // Everywhere where it was.
        await gesture.moveTo(center + const Offset(0, -48));
        await tester.pump();
        await tester.pump();
        expect(height(), 60, reason: '$parent');
        await gesture.moveTo(center);
        await tester.pump();
        expect(height(), 60, reason: '$parent');
        await gesture.moveTo(center + const Offset(0, 48));
        await tester.pump();
        expect(height(), 60, reason: '$parent');
        await gesture.moveTo(center + const Offset(0, 55));
        await tester.pump();
        expect(height(), 100, reason: '$parent');
        await tester.pumpWidget(const SizedBox());
      }

      await tester.pumpWidget(page(box));
      await gesture.moveTo(center + const Offset(0, 45));
      await tester.pump();
      await tester.pump();
      expect(height(), 60);
      await gesture.removePointer();
      await tester.pump();
      expect(height(), 100);
      await gesture.addPointer(location: Offset.zero);
      // It can also be gone while the mouse is still there.
      await gesture.moveTo(center + const Offset(0, 45));
      await tester.pump();
      await tester.pump();
      await tester.pumpWidget(const SizedBox());
      await gesture.moveTo(center);
      await tester.pump();
      expect(tester.takeException(), isNull);
    });

    testWidgets('but not below something that is in front of it',
        (tester) async {
      const menu = Key('menu');
      Widget build({required bool isOpen, bool isBehind = false}) {
        final other = [
          if (isOpen)
            const ColoredBox(
                key: menu, color: red, child: SizedBox(width: 90, height: 90))
        ];
        return page(Stack(alignment: Alignment.center, children: [
          if (isBehind) ...other,
          StyledContainer(
              key: const Key('box'),
              style:
                  states.copyWith(height: 60, hovered: const Style(height: 20)),
              child: child),
          if (!isBehind) ...other,
        ]));
      }

      double height() => tester.getSize(find.byKey(const Key('box'))).height;
      final gesture = await mouse(tester, center);
      for (final place in [const Offset(0, 25), Offset.zero]) {
        for (final isBehind in [false, true]) {
          await tester.pumpWidget(build(isOpen: false));
          await gesture.moveTo(center + place);
          await tester.pump();
          await tester.pump();
          expect(height(), 20);
          await tester.pumpWidget(build(isOpen: true, isBehind: isBehind));
          await tester.pump();
          await tester.pump();
          expect(find.byKey(menu), findsOneWidget);
          expect(height(), isBehind ? 20 : 60, reason: '$place $isBehind');
          await gesture.moveTo(Offset.zero);
          await tester.pump();
        }
      }
    });

    testWidgets('A mouse can also be on the content next to the outline',
        (tester) async {
      await tester.pumpWidget(page(const StyledContainer(
          style: Style(
              width: 100,
              height: 100,
              shape: CircleBorder(),
              color: red,
              childAlignment: Alignment.bottomLeft,
              motion: StyleMotion.none,
              hovered: Style(offset: Offset(0, -40))),
          child: ColoredBox(color: red, child: child))));
      final gesture = await mouse(tester, center + const Offset(-45, 45));
      for (int i = 0; i < 5; i++) {
        expect(tester.style().offset, const Offset(0, -40));
        await tester.pump();
      }
      // If it was on the circle, the corner doesn't count.
      await gesture.moveTo(center + const Offset(0, 60));
      await tester.pump();
      expect(tester.style().offset, isNull);
      await gesture.moveTo(center + const Offset(0, 45));
      await tester.pump();
      await tester.pump();
      expect(tester.style().offset, const Offset(0, -40));
      await gesture.moveTo(center + const Offset(45, 45));
      await tester.pump();
      expect(tester.style().offset, isNull);
    });

    testWidgets('Only the one below the mouse, when something has scrolled',
        (tester) async {
      final gesture = await mouse(tester, center);
      for (final axis in Axis.values) {
        for (final reverse in [false, true]) {
          final controller = ScrollController(initialScrollOffset: 1000);
          addTearDown(controller.dispose);
          await tester.pumpWidget(page(SingleChildScrollView(
            controller: controller,
            scrollDirection: axis,
            reverse: reverse,
            child: Flex(
                direction: axis,
                textDirection: TextDirection.ltr,
                children: [
                  for (int i = 0; i < 60; i++)
                    const StyledContainer(
                        style: Style(
                            width: 50,
                            height: 50,
                            color: red,
                            // They have another size, also while they scroll.
                            hovered: Style(margin: EdgeInsets.all(4)))),
                ]),
          )));
          await tester.pump();
          for (int i = 0; i < 12; i++) {
            controller.jumpTo(controller.offset - 23);
            await tester.wait(16);
          }
          while (tester.binding.hasScheduledFrame) {
            await tester.wait(16);
          }
          final all = find.byType(StyledContainer);
          for (int i = 0; i < 60; i++) {
            final isBelow = tester.getRect(all.at(i)).contains(center);
            expect(tester.style(all.at(i)).margin, isBelow ? isNotNull : isNull,
                reason: '$axis $reverse $i');
          }
        }
      }
      await gesture.moveTo(Offset.zero);
    });

    testWidgets('A box that has moved away covers nothing where it was',
        (tester) async {
      int taps = 0;
      await tester.pumpWidget(page(Stack(
        alignment: Alignment.center,
        children: [
          Positioned.fill(
              child: GestureDetector(
                  behavior: HitTestBehavior.opaque, onTap: () => taps++)),
          StyledContainer(
              style: states
                  .merge(const Style(hovered: Style(offset: Offset(0, -30)))),
              child: child),
        ],
      )));
      final below = center + const Offset(0, 45);
      final gesture = await mouse(tester, below);
      expect(tester.style().offset, const Offset(0, -30));
      await gesture.down(below);
      await tester.pump();
      expect(tester.style().width, 101, reason: 'It is not pressed');
      await gesture.up();
      expect(taps, 1);
    });

    testWidgets('A mouse that is already there counts, too', (tester) async {
      await tester.pumpWidget(page(StyledContainer(
          style: const Style(
              width: 100, height: 100, color: red, motion: StyleMotion.none),
          child: child)));
      await mouse(tester, center);
      await tester
          .pumpWidget(page(const StyledContainer(style: states, child: child)));
      expect(tester.style().width, 101);
    });
  });

  group('Pressed', () {
    testWidgets('while a finger or the first mouse button is down',
        (tester) async {
      await tester
          .pumpWidget(page(const StyledContainer(style: states, child: child)));
      final finger = await tester.startGesture(center);
      await tester.pump();
      expect(tester.style().width, 103);
      // Another finger changes nothing.
      final other =
          await tester.startGesture(center + const Offset(10, 0), pointer: 9);
      await other.up();
      await tester.pump();
      expect(tester.style().width, 103);
      await finger.up();
      await tester.pump();
      expect(tester.style().width, 100);

      for (final (button, width) in [
        (kPrimaryButton, 103), (kSecondaryButton, 101), //
      ]) {
        final mouse = await tester.startGesture(center,
            kind: PointerDeviceKind.mouse, buttons: button);
        await tester.pump();
        expect(tester.style().width, width);
        await mouse.up();
        await tester.pump();
        expect(tester.style().width, 101);
        await mouse.removePointer();
        await tester.pump();
      }
    });

    testWidgets('until the finger starts to scroll, or is taken away',
        (tester) async {
      await tester
          .pumpWidget(page(const StyledContainer(style: states, child: child)));
      final finger = await tester.startGesture(center);
      await finger.moveBy(const Offset(0, kTouchSlop - 1));
      await tester.pump();
      expect(tester.style().width, 103);
      await finger.moveBy(const Offset(0, 2));
      await tester.pump();
      expect(tester.style().width, 100);
      await finger.up();

      final second = await tester.startGesture(center);
      await tester.pump();
      expect(tester.style().width, 103);
      await second.cancel();
      await tester.pump();
      expect(tester.style().width, 100);
    });

    testWidgets('and everything in and around the box can still be tapped',
        (tester) async {
      int around = 0, inside = 0;
      await tester.pumpWidget(page(GestureDetector(
        onTap: () => around++,
        child: StyledContainer(
            style: states,
            child: Align(
                alignment: Alignment.topLeft,
                child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => inside++,
                    child: child))),
      )));
      await tester.tapAt(center);
      expect((around, inside), (1, 0));
      await tester.tapAt(center - const Offset(45, 45));
      expect((around, inside), (1, 1));
    });

    testWidgets('A box that is gone before it is let go of', (tester) async {
      await tester
          .pumpWidget(page(const StyledContainer(style: states, child: child)));
      final finger = await tester.startGesture(center);
      await tester.pump();
      await tester.pumpWidget(const SizedBox());
      await finger.up();
      await tester.pump();
      expect(tester.takeException(), isNull);
    });
  });

  group('Focused', () {
    testWidgets('while something in the box has the focus', (tester) async {
      final node = FocusNode(), other = FocusNode(), scope = FocusScopeNode();
      addTearDown(node.dispose);
      addTearDown(other.dispose);
      addTearDown(scope.dispose);
      Widget build(Style style) => page(Column(children: [
            StyledContainer(
                style: style,
                child: FocusScope(
                    node: scope, child: Focus(focusNode: node, child: child))),
            Focus(focusNode: other, child: child),
          ]));
      await tester.pumpWidget(build(states));
      expect(tester.style().width, 100);
      node.requestFocus();
      await tester.pump();
      await tester.pump();
      expect(tester.style().width, 102);
      other.requestFocus();
      await tester.pump();
      await tester.pump();
      expect(tester.style().width, 100);

      // Nobody can see that a scope has the focus.
      scope.requestFocus();
      node.unfocus();
      await tester.pump();
      await tester.pump();
      expect(tester.style().width, 100);

      // If it is there first, it counts from the start.
      await tester.pumpWidget(build(const Style(motion: StyleMotion.none)));
      node.requestFocus();
      await tester.pump();
      await tester.pump();
      expect(tester.style().width, isNull);
      await tester.pumpWidget(build(states));
      expect(tester.style().width, 102);
    });

    testWidgets('The box is no stop for the tab key', (tester) async {
      await tester
          .pumpWidget(page(const StyledContainer(style: states, child: child)));
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      expect(tester.style().width, 100);
    });

    testWidgets('A text field keeps its focus and its text', (tester) async {
      Widget build(Style style) => MaterialApp(
          home: Material(
              child: Center(
                  child: StyledContainer(
                      style: style, child: const TextField()))));
      await tester.pumpWidget(build(states));
      await tester.enterText(find.byType(TextField), 'Hello');
      await tester.pump();
      expect(tester.style().width, 102);
      await tester.pumpWidget(build(
          states.copyWith(color: blue, opacity: 0.5, clipBehavior: Clip.none)));
      expect(tester.style().width, 102);
      expect(find.text('Hello'), findsOneWidget);
    });
  });

  testWidgets('A disabled box does not react', (tester) async {
    final node = FocusNode();
    addTearDown(node.dispose);
    Widget build(Set<WidgetState> now) => page(StyledContainer(
        style: states,
        states: now,
        child: Focus(focusNode: node, child: child)));
    await tester.pumpWidget(build({WidgetState.disabled}));
    expect(tester.style().width, 106);
    node.requestFocus();
    final gesture = await mouse(tester, center);
    await gesture.down(center);
    await tester.pump();
    const plain = Style(
      width: 100, height: 100, color: red, motion: StyleMotion.none, //
      hovered: Style(width: 101), disabled: Style(height: 106),
    );
    expect(tester.style().width, 106);
    await tester.pumpWidget(page(const StyledContainer(
        style: plain, states: {WidgetState.disabled}, child: child)));
    expect(tester.style().width, 100);
    // It still knows what has happened in the meantime.
    await tester.pumpWidget(build({}));
    expect(tester.style().width, 103);
    await gesture.up();
  });

  testWidgets('The other states come from outside', (tester) async {
    Widget build(Set<WidgetState> now) =>
        page(StyledContainer(style: states, states: now, child: child));
    for (final (now, width) in <(Set<WidgetState>, double)>[
      ({}, 100),
      ({WidgetState.selected}, 104),
      ({WidgetState.error}, 105),
      ({WidgetState.dragged}, 108),
      ({WidgetState.scrolledUnder, WidgetState.dragged}, 109),
      ({WidgetState.selected, WidgetState.disabled}, 106),
      ({WidgetState.hovered}, 101),
    ]) {
      await tester.pumpWidget(build(now));
      expect(tester.style().width, width);
    }
    await tester.pumpWidget(build({WidgetState.selected}));
    await mouse(tester, center);
    expect(tester.style().width, 104);
  });

  testWidgets('A controlled box has no other states', (tester) async {
    Widget build(Set<WidgetState> now) => page(
        StyledContainer.controlled(style: states, states: now, child: child));
    await tester.pumpWidget(build({}));
    final gesture = await mouse(tester, center);
    await gesture.down(center);
    await tester.pump();
    expect(tester.style().width, 100);
    await tester.pumpWidget(build({WidgetState.hovered}));
    expect(tester.style().width, 101);
    await tester.pumpWidget(build({WidgetState.hovered, WidgetState.pressed}));
    expect(tester.style().width, 103);
    await gesture.up();
    await tester.pump();
    expect(tester.style().width, 103);
  });

  group('Hidden', () {
    Widget build({required bool hidden, Style style = states, Widget? child}) =>
        page(StyledContainer(style: style, hidden: hidden, child: child));

    testWidgets('it moves to its hidden style and back', (tester) async {
      final style = states.copyWith(
          motion: const StyleMotion.curve(
              Duration(milliseconds: 100), Curves.linear),
          hidden: const Style(width: 0, opacity: 0));
      await tester.pumpWidget(build(hidden: true, style: style, child: child));
      expect((tester.style().width, tester.style().opacity), (0, 0));
      double width() => tester.getSize(find.byType(StyledContainer)).width;
      await tester.pumpWidget(build(hidden: false, style: style, child: child));
      await tester.wait(50);
      expect((width(), tester.style().opacity), (50, 0.5));
      await tester.wait(50);
      expect((width(), tester.style().opacity ?? 1), (100, 1));
      await tester.pumpWidget(build(hidden: true, style: style, child: child));
      await tester.wait(75);
      expect(width(), closeTo(25, 1e-9));
      expect(tester.style().opacity, closeTo(0.25, 1e-9));
      await tester.wait(25);
      expect((width(), tester.style().opacity), (0, 0));
    });

    testWidgets('it fades if there is no hidden style', (tester) async {
      const style = Style(
          width: 100,
          motion:
              StyleMotion.curve(Duration(milliseconds: 100), Curves.linear));
      await tester.pumpWidget(build(hidden: false, style: style, child: child));
      await tester.pumpWidget(build(hidden: true, style: style, child: child));
      await tester.wait(75);
      expect(tester.style().width, 100);
      expect(tester.style().opacity, closeTo(0.25, 1e-9));
    });

    testWidgets('a box with a hidden style comes from there when it appears',
        (tester) async {
      final style = states.copyWith(
          motion: const StyleMotion.curve(
              Duration(milliseconds: 100), Curves.linear));
      await tester.pumpWidget(build(hidden: false, style: style, child: child));
      expect(tester.style().width, 107);
      await tester.wait(50);
      expect(tester.style().width, 103.5);
      await tester.wait(50);
      expect(tester.style().width, 100);
      // Without one, it is just there.
      await tester.pumpWidget(page(const StyledContainer(
          key: Key('other'), style: Style(width: 100), child: child)));
      expect(tester.style().width, 100);
      await tester.pump();
      expect(tester.binding.hasScheduledFrame, isFalse);
    });

    testWidgets('it can also be there from the start', (tester) async {
      final style = states.copyWith(
          motion: const StyleMotion.curve(
              Duration(milliseconds: 100), Curves.linear));
      Widget build({required bool hidden}) => page(StyledContainer(
          style: style, hidden: hidden, startsHidden: false, child: child));
      await tester.pumpWidget(build(hidden: false));
      expect(tester.style().width, 100);
      await tester.pump();
      expect(tester.binding.hasScheduledFrame, isFalse);
      // This is only about the first time.
      await tester.pumpWidget(build(hidden: true));
      await tester.wait(50);
      expect(tester.style().width, 103.5);
      await tester.pumpAndSettle();
      await tester.pumpWidget(build(hidden: false));
      expect(tester.style().width, 107);
      await tester.wait(50);
      expect(tester.style().width, 103.5);
    });

    testWidgets('whatever else it does, it goes away', (tester) async {
      final song = ValueNotifier(1.0);
      addTearDown(song.dispose);
      const frames = [
        Style(opacity: 0.4, height: 40),
        Style(opacity: 0.9, height: 60),
      ];
      const length = Duration(milliseconds: 300);
      for (final (name, keyframes, before) in <(String, Keyframes, double)>[
        (
          'plays',
          const Keyframes(frames, timeline: StyleTimeline.time(length)),
          0
        ),
        (
          'waits until somebody can see it',
          const Keyframes(frames, timeline: StyleTimeline.time(length)),
          700
        ),
        (
          'pulses',
          const Keyframes(frames,
              timeline: StyleTimeline.repeat(length, reverse: true)),
          0
        ),
        ('follows a value', _following(const StyleTimeline.value()), 0),
        ('follows a song', _following(StyleTimeline.animation(song)), 0),
        ('follows its way', _following(const StyleTimeline.view()), 0),
        (
          'follows the page',
          _following(const StyleTimeline.scroll(distance: 100)),
          0
        ),
      ]) {
        for (final wasThere in [true, false]) {
          int ends = 0;
          Widget build({required bool hidden}) => page(SingleChildScrollView(
                  child: Column(children: [
                SizedBox(height: before),
                StyledContainer(
                    key: ValueKey((name, wasThere)),
                    hidden: hidden,
                    startsHidden: false,
                    style: const Style(
                        height: 50,
                        motion: StyleMotion.curve(
                            Duration(milliseconds: 100), Curves.linear),
                        hidden: Style(height: 0, opacity: 0)),
                    onEnd: () => ends++,
                    animations: [keyframes],
                    child: const SizedBox(width: 50)),
                const SizedBox(height: 1000),
              ])));
          double opacity() => tester.style().opacity ?? 1;
          double height() => tester.box().size.height;

          /// Nothing jumps on the way.
          Future<void> watch() async {
            double lastOpacity = opacity(), lastHeight = height();
            for (int i = 0; i < 60; i++) {
              await tester.wait(10);
              final reason = '$name, $wasThere, $i';
              expect(opacity(), closeTo(lastOpacity, 0.2), reason: reason);
              expect(height(), closeTo(lastHeight, 11), reason: reason);
              (lastOpacity, lastHeight) = (opacity(), height());
            }
          }

          if (wasThere) {
            await tester.pumpWidget(build(hidden: false));
            // Only now it knows where it is on the screen, and is drawn.
            await tester.pump();
            await watch();
          }
          ends = 0;
          await tester.pumpWidget(build(hidden: true));
          await watch();
          expect((opacity(), height()), (0, 0), reason: name);
          expect(ends, wasThere ? 1 : 0, reason: name);
          expect(tester.binding.hasScheduledFrame, isFalse, reason: name);
          await tester.pumpWidget(build(hidden: false));
          await watch();
          expect(opacity(), greaterThan(0.3), reason: name);
          expect(height(), greaterThan(35), reason: name);
          await tester.pumpWidget(const SizedBox());
        }
      }
    });

    testWidgets('nobody can reach what is in it', (tester) async {
      final semantics = tester.ensureSemantics();
      final node = FocusNode();
      addTearDown(node.dispose);
      int taps = 0, behind = 0;
      Widget build({required bool hidden}) => page(Stack(
            alignment: Alignment.center,
            children: [
              Positioned.fill(
                  child: GestureDetector(
                      behavior: HitTestBehavior.opaque, onTap: () => behind++)),
              StyledContainer(
                style: const Style(
                    motion: StyleMotion.curve(Duration(milliseconds: 100))),
                hidden: hidden,
                child: GestureDetector(
                    onTap: () => taps++,
                    child: Focus(focusNode: node, child: const Text('Hello'))),
              ),
            ],
          ));
      await tester.pumpWidget(build(hidden: false));
      node.requestFocus();
      await tester.pump();
      await tester.pump();
      expect(node.hasFocus, isTrue);
      await tester.tapAt(center);
      expect((taps, behind), (1, 0));
      expect(find.semantics.byLabel('Hello'), findsOne);

      // Also while it still fades.
      await tester.pumpWidget(build(hidden: true));
      await tester.wait(20);
      expect(tester.style().opacity, inExclusiveRange(0, 1));
      expect(node.hasFocus, isFalse);
      node.requestFocus();
      await tester.pump();
      await tester.pump();
      expect(node.hasFocus, isFalse);
      await tester.tapAt(center);
      expect((taps, behind), (1, 1));
      expect(find.semantics.byLabel('Hello'), findsNothing);

      await tester.pumpWidget(build(hidden: false));
      await tester.pumpAndSettle();
      await tester.tapAt(center);
      expect((taps, behind), (2, 1));
      expect(find.semantics.byLabel('Hello'), findsOne);
      semantics.dispose();
    });
  });

  testWidgets('Nobody can reach what is in a box with a size of 0, either',
      (tester) async {
    final semantics = tester.ensureSemantics();
    final node = FocusNode(), after = FocusNode();
    addTearDown(node.dispose);
    addTearDown(after.dispose);
    Widget build(Style style, {List<Keyframes> animations = const []}) =>
        MaterialApp(
          home: Column(children: [
            StyledContainer(
                style: const Style(
                        motion: StyleMotion.curve(Duration(milliseconds: 100)))
                    .merge(style),
                animations: animations,
                child: Focus(
                    focusNode: node,
                    child: Semantics(
                        label: 'Hello',
                        child: const SizedBox(width: 50, height: 20)))),
            Focus(focusNode: after, child: child),
          ]),
        );
    Future<bool> canGetFocus() async {
      node.requestFocus();
      await tester.pump();
      final hasIt = node.hasFocus;
      after.requestFocus();
      await tester.pump();
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.pump();
      expect(node.hasFocus, hasIt);
      return hasIt;
    }

    for (final closed in const [
      Style(height: 0), Style(width: 0), Style(maxHeight: 0), //
      Style(maxWidth: 0, padding: EdgeInsets.all(8)),
    ]) {
      await tester.pumpWidget(build(const Style()));
      await tester.pumpAndSettle();
      expect(await canGetFocus(), isTrue);
      expect(find.semantics.byLabel('Hello'), findsOne);
      node.requestFocus();
      await tester.pump();

      // It lets go of the focus as soon as it starts to close.
      await tester.pumpWidget(build(closed));
      await tester.wait(20);
      expect(node.hasFocus, isFalse, reason: '$closed');
      expect(await canGetFocus(), isFalse);
      await tester.pumpAndSettle();
      expect(await canGetFocus(), isFalse);
      expect(find.semantics.byLabel('Hello'), findsNothing, reason: '$closed');

      // And somebody can already type while it opens.
      await tester.pumpWidget(build(const Style()));
      expect(await canGetFocus(), isTrue);
      await tester.pumpAndSettle();
      expect(find.semantics.byLabel('Hello'), findsOne);
    }

    // It can also be closed from the start, or never really be closed.
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(build(const Style(height: 0)));
    expect(await canGetFocus(), isFalse);
    await tester.pumpWidget(build(const Style(height: 0, minHeight: 20)));
    expect(await canGetFocus(), isTrue);

    // This is about the box itself, and not about what keyframes do with it.
    const pulse = [
      Keyframes([Style(height: 0), Style(height: 40)],
          timeline: StyleTimeline.repeat(Duration(milliseconds: 100)))
    ];
    for (final (style, isOpen) in const [
      (Style(), true), (Style(height: 0), false), (Style(), true), //
    ]) {
      await tester.pumpWidget(build(style, animations: pulse));
      for (int i = 0; i < 10; i++) {
        await tester.wait(20);
        expect(await canGetFocus(), isOpen, reason: '$style, $i');
      }
    }
    await tester.pumpWidget(const SizedBox());
    semantics.dispose();
  });

  group('A tap', () {
    Future<(int, int)> tap(WidgetTester tester, Offset position, Style style,
        {bool isFull = false}) async {
      int inside = 0, behind = 0;
      await tester.pumpWidget(page(Stack(
        alignment: Alignment.center,
        children: [
          // This also makes sure that the box can be found outside of its
          // place.
          SizedBox.expand(
              child: GestureDetector(
                  behavior: HitTestBehavior.opaque, onTap: () => behind++)),
          StyledContainer(
            style:
                const Style(width: 100, height: 100, motion: StyleMotion.none)
                    .merge(style),
            child: GestureDetector(
                behavior: isFull ? HitTestBehavior.opaque : null,
                onTap: () => inside++,
                child: const SizedBox.expand()),
          ),
        ],
      )));
      await tester.tapAt(center + position);
      return (inside, behind);
    }

    const corner = Offset(47, 47), middle = Offset.zero;

    testWidgets('goes through a box without anything to see', (tester) async {
      expect(await tap(tester, middle, const Style()), (0, 1));
      for (final style in const [
        Style(color: red),
        Style(gradient: lines),
        Style(overlayColor: red),
        Style(side: BorderSide()),
        Style(shadows: [BoxShadow()]),
        Style(insetShadows: [BoxShadow()]),
        Style(outline: BorderSide()),
        Style(painter: Dots(1)),
        Style(hovered: Style(color: red)),
        Style(mouseCursor: SystemMouseCursors.click),
      ]) {
        expect(await tap(tester, middle, style), (0, 0), reason: '$style');
      }
    });

    testWidgets('only counts inside of the outline', (tester) async {
      const circle = Style(color: red, shape: CircleBorder());
      expect(await tap(tester, middle, circle), (0, 0));
      expect(await tap(tester, corner, circle), (0, 1));
      // The content can be there, unless it is cut off.
      expect(await tap(tester, corner, circle, isFull: true), (1, 0));
      expect(
          await tap(
              tester, corner, circle.copyWith(clipBehavior: Clip.antiAlias),
              isFull: true),
          (0, 1));
    });

    testWidgets('finds a box that is moved, scaled and turned', (tester) async {
      Future<bool> hits(Offset position, Style style) async =>
          (await tap(tester, position, style, isFull: true)).$1 == 1;
      const moved = Style(offset: Offset(100, 0));
      expect(await hits(const Offset(140, 0), moved), isTrue);
      expect(await hits(const Offset(40, 0), moved), isFalse);
      const byItsSize = Style(
          offset: Offset(20, 0), offsetFraction: Offset(-0.5, 1), scale: 0.5);
      expect(await hits(const Offset(-50, 80), byItsSize), isTrue);
      expect(await hits(const Offset(-10, 120), byItsSize), isTrue);
      expect(await hits(const Offset(0, 100), byItsSize), isFalse);
      const scaled = Style(scale: 2);
      expect(await hits(const Offset(90, 90), scaled), isTrue);
      expect(await hits(const Offset(110, 90), scaled), isFalse);
      const corner = Style(scale: 2, transformAlignment: Alignment.topLeft);
      expect(await hits(const Offset(140, 140), corner), isTrue);
      expect(await hits(const Offset(-60, -60), corner), isFalse);
      const turned = Style(turns: 1 / 8);
      expect(await hits(const Offset(65, 0), turned), isTrue);
      expect(await hits(const Offset(45, 45), turned), isFalse);
      expect(await hits(middle, const Style(scale: 0)), isFalse);
    });
  });

  testWidgets('The mouse cursor is that of the style', (tester) async {
    MouseCursor? cursor() =>
        RendererBinding.instance.mouseTracker.debugDeviceActiveCursor(1);
    await tester.pumpWidget(page(const StyledContainer(
        style: Style(
            width: 100,
            height: 100,
            mouseCursor: SystemMouseCursors.click,
            disabled: Style(mouseCursor: SystemMouseCursors.forbidden)),
        child: child)));
    final gesture =
        await tester.createGesture(kind: PointerDeviceKind.mouse, pointer: 1);
    await gesture.addPointer(location: center);
    addTearDown(gesture.removePointer);
    await tester.pump();
    expect(cursor(), SystemMouseCursors.click);
    await tester.pumpWidget(page(const StyledContainer(
        states: {WidgetState.disabled},
        style: Style(
            width: 100,
            height: 100,
            mouseCursor: SystemMouseCursors.click,
            disabled: Style(mouseCursor: SystemMouseCursors.forbidden)),
        child: child)));
    await tester.pump();
    expect(cursor(), SystemMouseCursors.forbidden);
    await gesture.moveTo(const Offset(5, 5));
    await tester.pump();
    expect(cursor(), SystemMouseCursors.basic);
  });

  testWidgets('A screen reader finds the box where it is drawn',
      (tester) async {
    final semantics = tester.ensureSemantics();
    final song = ValueNotifier(0.0);
    addTearDown(song.dispose);
    const label = Key('label');
    final child = Semantics(
        container: true,
        label: 'Hello',
        child: const SizedBox(key: label, width: 60, height: 20));

    /// Where the screen reader thinks that it is, in pixels of the screen.
    Rect found() {
      final node = tester.getSemantics(find.bySemanticsLabel('Hello'));
      Rect rect = node.rect;
      for (SemanticsNode up = node; up.parent != null; up = up.parent!) {
        if (up.transform case final matrix?) {
          rect = MatrixUtils.transformRect(matrix, rect);
        }
      }
      final ratio = tester.view.devicePixelRatio;
      return Rect.fromPoints(rect.topLeft / ratio, rect.bottomRight / ratio);
    }

    Rect drawn() {
      final box = tester.renderObject<RenderBox>(find.byKey(label));
      return MatrixUtils.transformRect(
          box.getTransformTo(null), Offset.zero & box.size);
    }

    void check(String reason) {
      for (final (a, b) in [
        (found().topLeft, drawn().topLeft),
        (found().bottomRight, drawn().bottomRight),
      ]) {
        expect((a - b).distance, lessThan(0.01), reason: reason);
      }
    }

    await tester.pumpWidget(page(StyledContainer(
        style: const Style(
            offset: Offset(50, 0), scale: 2, motion: StyleMotion.none),
        child: child)));
    expect(
        found(),
        Rect.fromCenter(
            center: center + const Offset(50, 0), width: 120, height: 40));

    // It also has to find it after it has moved there, and nothing else has
    // changed then.
    for (final (index, there) in const [
      Style(offset: Offset(0, 100)),
      Style(offsetFraction: Offset(2, 0)),
      Style(scale: 3),
      Style(turns: 0.25),
      Style(turns: 0.25, transformAlignment: Alignment.topLeft),
      Style(width: 100, offset: Offset(0, 100)),
    ].indexed) {
      Widget build(Style style, [Keyframes? keyframes]) => page(StyledContainer(
          key: ValueKey(index),
          style: style,
          animations: [if (keyframes != null) keyframes],
          child: child));
      await tester.pumpWidget(build(const Style()));
      await tester.pumpWidget(build(there));
      await tester.pumpAndSettle();
      check('$there, there');
      await tester.pumpWidget(build(const Style()));
      await tester.pumpAndSettle();
      check('$there, back');

      await tester.pumpWidget(const SizedBox());
      await tester
          .pumpWidget(build(const Style(), Keyframes([there, const Style()])));
      await tester.pumpAndSettle();
      check('$there, first frame');

      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(build(Style(hidden: there)));
      await tester.pumpAndSettle();
      check('$there, hidden style');

      await tester.pumpWidget(const SizedBox());
      for (final progress in [0.0, 1.0, 0.3]) {
        song.value = progress;
        await tester.pumpWidget(build(
            const Style(),
            Keyframes([const Style(), there],
                timeline: StyleTimeline.animation(song))));
        await tester.pump();
        check('$there, $progress');
      }
      await tester.pumpWidget(const SizedBox());
    }
    semantics.dispose();
  });
}

/// What follows something, and says itself how high the box is.
Keyframes _following(StyleTimeline timeline) => Keyframes(const [
      Style(opacity: 0.4, height: 40),
      Style(opacity: 0.9, height: 60),
    ], timeline: timeline);
