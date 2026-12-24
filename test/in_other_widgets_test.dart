import 'dart:math';

import 'package:animated_styled_widget/animated_styled_widget.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/box.dart';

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
