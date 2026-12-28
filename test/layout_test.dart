import 'dart:math';

import 'package:animated_styled_widget/animated_styled_widget.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/box.dart';
import 'support/marker.dart';
import 'support/random_style.dart';

/// A style, and the [Container] that has to look the same.
typedef Pair = (Style style, Widget Function(Widget? child) container);

void main() {
  T? maybe<T>(Random random, T Function() make) =>
      random.nextInt(3) == 0 ? make() : null;

  Pair pair(Random random) {
    double size() => switch (random.nextInt(8)) {
          0 => double.infinity,
          1 => 0,
          _ => (random.nextInt(24) * 10).toDouble(),
        };
    double some(int max) => random.nextInt(max).toDouble();
    AlignmentGeometry alignment() => random.nextBool()
        ? AlignmentDirectional(random.nextInt(3) - 1, random.nextInt(3) - 1)
        : Alignment(random.nextDouble() * 2 - 1, random.nextDouble() * 2 - 1);
    EdgeInsetsGeometry insets() => random.nextBool()
        ? EdgeInsetsDirectional.fromSTEB(some(20), some(20), some(20), some(20))
        : EdgeInsets.fromLTRB(some(20), some(20), some(20), some(20));

    final width = maybe(random, size), height = maybe(random, size);
    final minWidth = maybe(random, () => some(150)),
        minHeight = maybe(random, () => some(150));
    final maxWidth = maybe(random, () => (minWidth ?? 0) + some(150) + 1);
    final maxHeight = maybe(random, () => (minHeight ?? 0) + some(150) + 1);
    final margin = maybe(random, insets), padding = maybe(random, insets);
    final self = maybe(random, alignment), inner = maybe(random, alignment);
    final color = maybe(random, () => const Color(0xFF00897B));

    final style = Style(
      width: width,
      height: height,
      minWidth: minWidth,
      maxWidth: maxWidth,
      minHeight: minHeight,
      maxHeight: maxHeight,
      margin: margin,
      padding: padding,
      selfAlignment: self,
      childAlignment: inner,
      color: color,
    );
    return (
      style,
      (child) {
        final container = Container(
          width: width,
          height: height,
          constraints: BoxConstraints(
              minWidth: minWidth ?? 0,
              maxWidth: maxWidth ?? double.infinity,
              minHeight: minHeight ?? 0,
              maxHeight: maxHeight ?? double.infinity),
          margin: margin,
          padding: padding,
          alignment: inner,
          color: color,
          child: child,
        );
        return self == null
            ? container
            : Align(alignment: self, child: container);
      }
    );
  }

  // Constraints that a parent can have.
  final parents = <String, Widget Function(Widget)>{
    'tight': (child) => SizedBox(width: 200, height: 150, child: child),
    'loose': (child) => Center(child: child),
    'row': (child) =>
        Row(mainAxisSize: MainAxisSize.min, children: [Flexible(child: child)]),
    'free row': (child) => OverflowBox(
        maxWidth: double.infinity,
        maxHeight: 200,
        minWidth: 0,
        minHeight: 0,
        child: Row(mainAxisSize: MainAxisSize.min, children: [child])),
    'column': (child) => Column(
        mainAxisSize: MainAxisSize.min, children: [Flexible(child: child)]),
    'intrinsic width': (child) => Center(child: IntrinsicWidth(child: child)),
    'intrinsic height': (child) => Center(child: IntrinsicHeight(child: child)),
    'at least': (child) => Center(
        child: ConstrainedBox(
            constraints: const BoxConstraints(
                minWidth: 80, minHeight: 60, maxWidth: 260, maxHeight: 240),
            child: child)),
  };

  testWidgets('A box is laid out like a Container', (tester) async {
    final random = Random(1);
    int count = 0;
    for (int i = 0; i < 1500; i++) {
      final (style, container) = pair(random);
      final parent = parents.entries.elementAt(random.nextInt(parents.length));
      final direction =
          random.nextBool() ? TextDirection.ltr : TextDirection.rtl;
      final marker = random.nextInt(5) == 0
          ? null
          : Marker(Size(10.0 + random.nextInt(200), 10.0 + random.nextInt(60)),
              key: const Key('child'));

      Future<(Size, Offset, Size?, Offset?, Object?)> measure(
          Widget box) async {
        await tester.pumpWidget(Directionality(
            key: UniqueKey(),
            textDirection: direction,
            child: Center(
                child: SizedBox(
                    width: 400,
                    height: 300,
                    child: parent.value(
                        KeyedSubtree(key: const Key('box'), child: box))))));
        final error = tester.takeException();
        if (error != null) return (Size.zero, Offset.zero, null, null, error);
        final box_ =
            tester.renderObject<RenderBox>(find.byKey(const Key('box')));
        final child = marker == null
            ? null
            : tester.renderObject<RenderBox>(find.byKey(const Key('child')));
        return (
          box_.size,
          box_.localToGlobal(Offset.zero),
          child?.size,
          child?.localToGlobal(Offset.zero),
          null
        );
      }

      final mine = await measure(StyledContainer(style: style, child: marker));
      expect(mine.$5, isNull, reason: '$i ${parent.key} $style');
      // A closed box doesn't squeeze its content, unlike a Container. But a
      // minimum or its parent can keep it open.
      final isKeptOpen = style.selfAlignment == null &&
          const ['tight', 'at least'].contains(parent.key);
      bool closes(double? size, double? min) =>
          size == 0 && (min ?? 0) == 0 && !isKeptOpen;
      if (closes(style.width, style.minWidth) ||
          closes(style.height, style.minHeight)) {
        continue;
      }
      // Here, a Container forgets its own size, and then its content doesn't
      // fit.
      final hasLimit = [
        style.width, style.height, style.minWidth, style.maxWidth, //
        style.minHeight, style.maxHeight,
      ].any((size) => size != null);
      if (parent.key.startsWith('intrinsic') && hasLimit) continue;
      // It also can't be as large as a place without an end.
      if (parent.key == 'free row' && style.width == double.infinity) continue;

      final theirs = await measure(container(marker));
      expect(theirs.$5, isNull);
      count++;
      final reason = '$i ${parent.key} $direction $style '
          'child ${marker?.natural}\nmine $mine\ntheirs $theirs';
      expect((mine.$1 - theirs.$1 as Offset).distance, lessThan(1e-6),
          reason: reason);
      expect((mine.$2 - theirs.$2).distance, lessThan(1e-6), reason: reason);
      if (marker != null) {
        expect((mine.$3! - theirs.$3! as Offset).distance, lessThan(1e-6),
            reason: reason);
        // If there is no space for it, it doesn't matter where it is.
        if (mine.$3!.isEmpty) continue;
        expect((mine.$4! - theirs.$4!).distance, lessThan(1e-6),
            reason: reason);
      }
    }
    expect(count, greaterThan(1000));
  });

  testWidgets('What a box says before it is laid out is right', (tester) async {
    final random = Random(2);
    debugCheckIntrinsicSizes = true;
    for (int i = 0; i < 600; i++) {
      final (style, _) = pair(random);
      final marker =
          Marker(Size(10.0 + random.nextInt(200), 10.0 + random.nextInt(60)));
      final reason = '$i $style child ${marker.natural}';
      // This also compares it with the dry layout.
      await tester.pumpWidget(Directionality(
          key: UniqueKey(),
          textDirection: TextDirection.ltr,
          child: Center(child: StyledContainer(style: style, child: marker))));
      expect(tester.takeException(), null, reason: reason);
      final box = tester.renderObject<RenderBox>(find.byType(StyledContainer));
      final size = box.size;
      // With an alignment, a box is larger than it has to be.
      if (style.selfAlignment != null || style.childAlignment != null) continue;
      final Style(:width, :height) = style;
      if ([0.0, double.infinity]
          .any((size) => size == width || size == height)) {
        continue;
      }
      expect(
          box.getMaxIntrinsicWidth(double.infinity), closeTo(size.width, 1e-6),
          reason: reason);
      expect(box.getMaxIntrinsicHeight(800), closeTo(size.height, 1e-6),
          reason: reason);
      expect(box.getMinIntrinsicWidth(double.infinity),
          lessThanOrEqualTo(size.width + 1e-6),
          reason: reason);
      expect(
          box.getDryBaseline(
              const BoxConstraints(maxWidth: 800, maxHeight: 600),
              TextBaseline.alphabetic),
          isNotNull,
          reason: reason);
    }
    debugCheckIntrinsicSizes = false;
  });

  testWidgets('It can also say how high it is with an endless width',
      (tester) async {
    Widget boxes(double padding) {
      final style = Style(
          padding: EdgeInsets.all(padding),
          motion: const StyleMotion.curve(
              Duration(milliseconds: 100), Curves.linear));
      return page(StyledContainer(
        style: style,
        child: StyledContainer(style: style, child: const Marker(Size(80, 20))),
      ));
    }

    await tester.pumpWidget(boxes(0));
    await tester.pumpWidget(boxes(10));
    await tester.wait(50);
    final box = tester.box(find.byType(StyledContainer).first);
    // Nothing can be on the way from one of these to the next one.
    const endless = double.infinity;
    for (final (constraints, size, baseline) in const [
      (BoxConstraints.tightFor(width: endless), Size(endless, 40), 25),
      (BoxConstraints.tightFor(height: endless), Size(100, endless), 25),
      (BoxConstraints.tightFor(width: 200), Size(200, 40), 25),
    ]) {
      expect(box.getDryLayout(constraints), size);
      expect(
          box.getDryBaseline(constraints, TextBaseline.alphabetic), baseline);
    }
  });

  group('A box with a size of 0', () {
    Future<(Size, Rect)> measure(WidgetTester tester, Style style,
        {Size content = const Size(80, 30)}) async {
      await tester.pumpWidget(Directionality(
        textDirection: TextDirection.ltr,
        child: Center(
          child: StyledContainer(
              key: UniqueKey(),
              style: style.copyWith(motion: StyleMotion.none),
              child: Marker(content, key: const Key('child'))),
        ),
      ));
      final box = find.byType(StyledContainer);
      return (
        tester.getSize(box),
        tester
            .getRect(find.byKey(const Key('child')))
            .shift(-tester.getTopLeft(box)),
      );
    }

    testWidgets('cuts its content off instead of squeezing it', (tester) async {
      expect(await measure(tester, const Style(width: 0)),
          (const Size(0, 30), const Rect.fromLTWH(0, 0, 80, 30)));
      expect(await measure(tester, const Style(height: 0)),
          (const Size(80, 0), const Rect.fromLTWH(0, 0, 80, 30)));
      expect(await measure(tester, const Style(maxHeight: 0)),
          (const Size(80, 0), const Rect.fromLTWH(0, 0, 80, 30)));
      // The alignment says which part of it stays where it is.
      expect(
          await measure(tester,
              const Style(height: 0, childAlignment: Alignment.bottomLeft)),
          (const Size(800, 0), const Rect.fromLTWH(0, -30, 80, 30)));
      // The padding of a closed box doesn't squeeze it, either.
      expect(
          await measure(
              tester, const Style(height: 0, padding: EdgeInsets.all(5))),
          (const Size(90, 0), const Rect.fromLTWH(5, 5, 80, 30)));
    });

    testWidgets('is as large as something keeps it open', (tester) async {
      // Then its content has to do with that, like in a Container. This one
      // gets higher if it is narrow, like a text.
      expect(await measure(tester, const Style(width: 0, minWidth: 50)),
          (const Size(50, 48), const Rect.fromLTWH(0, 0, 50, 48)));
      expect(await measure(tester, const Style(height: 0, minHeight: 20)),
          (const Size(80, 20), const Rect.fromLTWH(0, 0, 80, 20)));
      expect(
          await measure(
              tester,
              const Style(
                  width: 0,
                  minWidth: 50,
                  padding: EdgeInsets.all(5),
                  childAlignment: Alignment.bottomRight),
              content: const Size(20, 10)),
          (const Size(50, 600), const Rect.fromLTWH(25, 585, 20, 10)));
    });

    testWidgets('can contain a list on a page that scrolls', (tester) async {
      // The page has no end, but a list has to know how much space it has.
      for (final axis in Axis.values) {
        Style style(double size) => axis == Axis.horizontal
            ? Style(width: size, height: 50)
            : Style(width: 50, height: size);
        for (final size in [0.0, 200.0, 0.0]) {
          await tester.pumpWidget(Directionality(
            textDirection: TextDirection.ltr,
            child: SingleChildScrollView(
              key: ValueKey(axis),
              scrollDirection: axis,
              child: Align(
                child: StyledContainer(
                  style: style(size),
                  child: ListView.builder(
                    scrollDirection: axis,
                    itemBuilder: (context, index) =>
                        SizedBox(width: 50, height: 50, child: Text('$index')),
                  ),
                ),
              ),
            ),
          ));
          while (tester.binding.hasScheduledFrame) {
            await tester.pump(const Duration(milliseconds: 16));
          }
          expect(tester.takeException(), isNull, reason: '$axis, $size');
          expect(tester.getSize(find.byType(StyledContainer)),
              axis == Axis.horizontal ? Size(size, 50) : Size(50, size));
          // Not all of its endless items are built.
          expect(find.byType(Text).evaluate().length, lessThan(40));
        }
      }
    });

    testWidgets('is never more solid than it should be when it opens or closes',
        (tester) async {
      const motion =
          StyleMotion.curve(Duration(milliseconds: 200), Curves.linear);
      const closed = Style(width: 0, height: 0);
      const frames = [closed, Style(), closed];
      Widget box({double? size, bool hasFrames = false}) => page(
            StyledContainer(
              key: ValueKey(hasFrames),
              style: Style(
                  width: size,
                  height: size,
                  opacity: 0.4,
                  color: const Color(0xFF000000),
                  motion: motion),
              animations: [
                if (hasFrames)
                  const Keyframes(frames,
                      timeline: StyleTimeline.time(Duration(milliseconds: 400)),
                      curve: Curves.linear),
              ],
              child: const Marker(Size(100, 100)),
            ),
          );
      Future<void> watch() async {
        final alphas = <int>[];
        while (tester.binding.hasScheduledFrame) {
          await tester.wait(10);
          alphas.addAll([
            for (final layer in tester.layers)
              if (layer is OpacityLayer) layer.alpha!
          ]);
        }
        expect(alphas.length, greaterThan(15));
        expect(alphas.reduce(max), (0.4 * 255).round());
        // Only its last pixels fade.
        expect(alphas.reduce(min), lessThan(80));
        expect(alphas.where((alpha) => alpha == (0.4 * 255).round()).length,
            greaterThan(0.75 * alphas.length));
      }

      await tester.pumpWidget(box(size: 0));
      await tester.pumpWidget(box(size: 100));
      await watch();
      await tester.pumpWidget(box(size: 0));
      await watch();
      await tester.pumpWidget(box(hasFrames: true));
      await watch();
    });

    testWidgets('stays closed if its parent opens it by a few pixels',
        (tester) async {
      Future<double> visibilityIn(
          BoxConstraints constraints, Style style) async {
        await tester.pumpWidget(page(ConstrainedBox(
          constraints: constraints,
          child: StyledContainer(
              key: UniqueKey(),
              style: style.copyWith(motion: StyleMotion.none),
              child: const Marker(Size(80, 30))),
        )));
        expect(tester.box().closes, tester.box().visibility < 1);
        return tester.box().visibility;
      }

      for (final (least, visibility) in [
        (0.0, 0.0), (0.4, 0.05), (2.0, 0.25), (8.0, 1.0), (100.0, 1.0), //
      ]) {
        for (final style in const [Style(width: 0), Style(maxWidth: 0)]) {
          expect(await visibilityIn(BoxConstraints(minWidth: least), style),
              closeTo(visibility, 1e-9));
        }
        for (final style in const [Style(height: 0), Style(maxHeight: 0)]) {
          expect(await visibilityIn(BoxConstraints(minHeight: least), style),
              closeTo(visibility, 1e-9));
        }
      }
      // This is what the style wants, or what only the parent can decide.
      expect(
          await visibilityIn(
              const BoxConstraints(), const Style(width: 0, minWidth: 2)),
          1);
      expect(
          await visibilityIn(
              const BoxConstraints.tightFor(width: 2), const Style(width: 0)),
          1);
    });

    testWidgets('does not flash when a box around it bounces', (tester) async {
      const motion = StyleMotion.spring(bounce: 0.5);
      const inner = Key('inner');
      Widget build({required bool isOpen}) => page(StyledContainer(
            style: Style(
                width: isOpen ? 200 : 90,
                height: 100,
                childAlignment: Alignment.center,
                motion: motion),
            child: StyledContainer(
              key: inner,
              style: Style(
                  width: isOpen ? 80 : 0,
                  side: const BorderSide(width: 4),
                  motion: motion),
              child: const Marker(Size(50, 30)),
            ),
          ));
      await tester.pumpWidget(build(isOpen: true));
      await tester.pumpWidget(build(isOpen: false));
      bool wasClosed = false;
      double most = 0;
      do {
        await tester.wait(8);
        final box = tester.box(find.byKey(inner));
        final width = box.geometry.box.width;
        if (width == 0) wasClosed = true;
        if (!wasClosed) continue;
        most = max(most, width);
        expect(box.visibility, closeTo(width / 8, 1e-9));
        expect(box.closes, isTrue);
      } while (tester.binding.hasScheduledFrame);
      // Otherwise there would have been nothing to see.
      expect(most, inExclusiveRange(0.2, 8));
    });

    testWidgets('has room for its content if it has a minimum', (tester) async {
      expect((await measure(tester, const Style(height: 0, minHeight: 10))).$1,
          const Size(80, 10));
    });
  });

  testWidgets('The content is not laid out more often than it has to',
      (tester) async {
    int layouts = 0;
    final content = _OnLayout(() => layouts++);
    Widget box(Style style) => Center(
        child: StyledContainer(
            style: style.copyWith(
                motion: const StyleMotion.curve(
                    Duration(milliseconds: 100), Curves.linear)),
            child: content));
    Future<List<int>> count(Style a, Style b) async {
      await tester.pumpWidget(const SizedBox());
      final counts = <int>[];
      for (final (style, time) in [(a, 0), (a, 0), (b, 0), (b, 50), (b, 90)]) {
        layouts = 0;
        await tester.pumpWidget(box(style),
            duration: Duration(milliseconds: time));
        counts.add(layouts);
      }
      return counts;
    }

    // A tap or another color: not at all.
    expect(
        await count(const Style(width: 50), const Style(width: 50, scale: 2)),
        [1, 0, 0, 0, 0]);
    // With two numbers, each frame is as large as they say.
    final sized = await count(const Style(width: 50, height: 40),
        const Style(width: 100, height: 80));
    expect(sized.first, 1);
    expect(sized.reduce(max), 1);
    // The size of the content has to be measured with both styles.
    final open = await count(const Style(), const Style(width: 100));
    expect(open.reduce(max), lessThanOrEqualTo(3));
  });

  testWidgets('On the way, the content is as large as it will be',
      (tester) async {
    // So nothing in it is too small for its own content in the meantime.
    const content = Marker(Size(80, 60), key: Key('content'));
    const natural = Style(
        motion: StyleMotion.curve(Duration(milliseconds: 400), Curves.linear));
    // Only if the box had cut it off, there is more and more of it to see.
    for (final (small, isCut: isCut) in const [
      (Style(height: 0), isCut: false),
      (Style(width: 0), isCut: false),
      (Style(height: 40), isCut: true),
      (Style(maxHeight: 40), isCut: true),
      (Style(height: 40, childAlignment: Alignment.center), isCut: true),
    ]) {
      Widget build(Style style) =>
          page(StyledContainer(style: style, child: content));
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(build(small));
      await tester.pumpWidget(build(natural));
      int frames = 0;
      while (tester.binding.hasScheduledFrame) {
        final Size(:width, :height) =
            tester.getSize(find.byKey(const Key('content')));
        final box = tester.box().geometry.box;
        final reason = '$small, frame $frames';
        expect(width, closeTo(80, 1e-6), reason: reason);
        expect(height, closeTo(isCut ? box.height : 60, 0.02), reason: reason);
        await tester.wait(16);
        frames++;
      }
      expect(frames, greaterThan(20));
    }
  });

  testWidgets('A short text is in one line as soon as it can stay there',
      (tester) async {
    const text = Text('Two words', style: TextStyle(fontSize: 10, height: 1));
    Widget build(double most) =>
        page(StyledContainer(style: Style(maxWidth: most), child: text));
    await tester.pumpWidget(build(60));
    expect(tester.getSize(find.byWidget(text)), const Size(60, 20));
    await tester.pumpWidget(build(double.infinity));
    final widths = <double>[];
    while (tester.binding.hasScheduledFrame) {
      await tester.wait(8);
      final reason = 'frame ${widths.length}';
      expect(tester.getSize(find.byWidget(text)).width, 90, reason: reason);
      widths.add(tester.box().geometry.box.width);
    }
    // The box still gets there little by little.
    expect(widths.first, lessThan(65));
    expect(widths.last, 90);
    // But if it will have more than one line, it always fills the box.
    const long = Text('More words than there is space for in one line',
        style: TextStyle(fontSize: 10, height: 1));
    Widget within(double most) => page(SizedBox(
        width: 200,
        child: Align(
            child:
                StyledContainer(style: Style(maxWidth: most), child: long))));
    await tester.pumpWidget(within(60));
    await tester.pumpWidget(within(double.infinity));
    final lines = <double>{};
    while (tester.binding.hasScheduledFrame) {
      await tester.wait(8);
      lines.add(tester.getSize(find.byWidget(long)).height / 10);
    }
    expect(lines.length, greaterThan(3));
  });

  testWidgets('If a text needs more lines, there is enough space for them',
      (tester) async {
    // The box has that height in the end. But a Column with a text in it would
    // overflow if it was too low for a few frames.
    const content = Column(
        mainAxisSize: MainAxisSize.min,
        children: [Text('Some words that need lines')]);
    Widget build(Style style) =>
        page(StyledContainer(style: style, child: content));
    const textStyle = TextStyle(fontSize: 14, height: 1);
    await tester.pumpWidget(
        build(const Style(width: 400, height: 14, textStyle: textStyle)));
    await tester.pumpWidget(build(const Style(
        width: 200,
        textStyle: textStyle,
        motion:
            StyleMotion.curve(Duration(milliseconds: 400), Curves.linear))));
    final heights = <double>{};
    while (tester.binding.hasScheduledFrame) {
      await tester.wait(16);
      final height = tester.getSize(find.byType(Text)).height;
      expect(tester.getSize(find.byWidget(content)).height,
          greaterThanOrEqualTo(height));
      heights.add(height);
    }
    expect(heights, {14.0, 28.0, 42.0});
  });

  testWidgets('Content that was cut off is uncovered together with its box',
      (tester) async {
    // This is what "Show more" does. It can also be interrupted.
    const words =
        'Some words that need a few lines in a narrow card. There are '
        'so many of them that nobody can read them all before it is open.';
    const contents = <String, Widget>{
      'a text': Text(words),
      'a box': StyledContainer(child: Text(words)),
      'a row': Row(children: [Expanded(child: Text(words))]),
      'a list': SizedBox(height: 200, child: SingleChildScrollView()),
    };
    for (final MapEntry(key: name, value: content) in contents.entries) {
      for (final width in [120.0, 200.0]) {
        Widget build({required bool isOpen}) => page(SizedBox(
              width: 200,
              child: Align(
                child: StyledContainer(
                  style: Style(
                    width: isOpen ? 200 : width,
                    height: isOpen ? null : 60,
                    padding: const EdgeInsets.all(10),
                    motion: const StyleMotion.curve(
                        Duration(milliseconds: 200), Curves.linear),
                  ),
                  child: content,
                ),
              ),
            ));
        await tester.pumpWidget(const SizedBox());
        await tester.pumpWidget(build(isOpen: false));
        double last = 60;
        for (final (isOpen, frames) in const [
          (true, 12),
          (false, 6),
          (true, 16),
          (false, 14),
        ]) {
          await tester.pumpWidget(build(isOpen: isOpen));
          for (int i = 0; i < frames; i++) {
            final reason = '$name in $width, $isOpen, frame $i';
            final Rect(:height) = tester.box().geometry.box;
            // The height of the text depends on the width that it has then.
            final most = width < 200 ? 60 : 22;
            expect(height - last, inInclusiveRange(-most, most),
                reason: reason);
            expect(tester.getSize(find.byWidget(content)).height,
                closeTo(height - 20, 0.1),
                reason: reason);
            last = height;
            await tester.wait(16);
          }
        }
        expect(tester.takeException(), isNull);
      }
    }
  });

  group('While a box changes its size, everything in it is in its place', () {
    /// Shows two pages, and calls [check] in each frame after the first one.
    Future<void> film(WidgetTester tester, Widget before, Widget after,
        void Function(String frame) check) async {
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(before);
      await tester.pumpWidget(after);
      int frames = 0;
      do {
        check('$after, frame ${frames++}');
        await tester.wait(16);
      } while (tester.binding.hasScheduledFrame);
      expect(frames, greaterThan(10));
      expect(tester.takeException(), isNull);
    }

    const inner = Key('inner');
    final box = find.byType(StyledContainer).first;

    testWidgets('and new content appears there', (tester) async {
      // Before, the box is empty, because something still has to be loaded.
      const content = Row(children: [Marker(Size(20, 20), key: inner)]);
      for (final (before, after) in const [
        (Style(height: 160), Style(height: 220)),
        (Style(height: 220), Style(height: 160)),
        (Style(width: 90, height: 160), Style(width: 240, height: 160)),
      ]) {
        await film(tester, page(StyledContainer(style: before)),
            page(StyledContainer(style: after, child: content)), (frame) {
          final middle = tester.getCenter(find.byKey(inner)).dy;
          expect(middle - tester.getTopLeft(box).dy,
              closeTo(after.height! / 2, 0.01),
              reason: frame);
        });
      }
    });

    testWidgets('also if something in it gets smaller', (tester) async {
      for (final axis in Axis.values) {
        final isWide = axis == Axis.horizontal;
        Widget build(double length, double padding) => page(StyledContainer(
              style: Style(
                  width: isWide ? length : null,
                  height: isWide ? null : length),
              child: Flex(direction: axis, children: [
                StyledContainer(
                    style: Style(padding: EdgeInsets.all(padding)),
                    child: const Marker(Size(50, 50))),
                const Spacer(),
                const Marker(Size(20, 20), key: inner),
              ]),
            ));
        await film(tester, build(180, 30), build(210, 8), (frame) {
          final rest = tester.getBottomRight(box) -
              tester.getBottomRight(find.byKey(inner));
          expect(isWide ? rest.dx : rest.dy, closeTo(0, 0.01),
              reason: '$axis, $frame');
        });
      }
    });

    testWidgets('also if they share its height', (tester) async {
      // The first one needs more than half of what they need together.
      const content = Column(mainAxisSize: MainAxisSize.min, children: [
        Flexible(child: Marker(Size(50, 60))),
        Flexible(child: Marker(Size(50, 10), key: inner)),
      ]);
      for (final height in [120.0, 400.0, double.infinity]) {
        Widget build(double? height) =>
            page(StyledContainer(style: Style(height: height), child: content));
        await film(tester, build(height), build(null), (frame) {
          final Offset(:dy) = tester.getTopLeft(find.byKey(inner));
          expect(dy - tester.getTopLeft(box).dy, closeTo(60, 0.01),
              reason: 'from $height, $frame');
        });
      }
    });

    testWidgets('also if one of them needs less than its share',
        (tester) async {
      Widget build({required double padding, required bool isLoading}) =>
          page(SizedBox(
            height: 300,
            child: Align(
              child: StyledContainer(
                style: Style(padding: EdgeInsets.only(top: padding)),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Flexible(
                      child: StyledContainer(
                          child: isLoading ? null : const Text('Loaded'))),
                  const Flexible(child: Center(key: inner)),
                ]),
              ),
            ),
          ));
      await tester.pumpWidget(build(padding: 20, isLoading: true));
      await tester.pumpWidget(build(padding: 0, isLoading: true));
      for (int i = 0; i < 10; i++) {
        await tester.wait(16);
      }
      await tester.pumpWidget(build(padding: 0, isLoading: false));
      int frames = 0;
      while (tester.binding.hasScheduledFrame) {
        // The second one can always have half of the space.
        expect(tester.getSize(find.byKey(inner)).height, closeTo(150, 4),
            reason: 'frame ${frames++}');
        await tester.wait(16);
      }
      expect(frames, greaterThan(10));
    });

    testWidgets('also if one box in it gets smaller and another one appears',
        (tester) async {
      Widget build({required bool isOpen}) => page(StyledContainer(
            style: Style(maxHeight: isOpen ? null : 200),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Flexible(
                  child: StyledContainer(
                      style: Style(padding: EdgeInsets.all(isOpen ? 4 : 0)),
                      child: isOpen ? const Text('Loaded') : null)),
              Flexible(
                  child: StyledContainer(
                      hidden: !isOpen,
                      style: const Style(selfAlignment: Alignment.bottomCenter),
                      child: const Marker(Size(20, 10)))),
            ]),
          ));
      double place() => tester.getTopLeft(find.byType(Marker)).dy;
      await tester.pumpWidget(build(isOpen: false));
      double last = place();
      final first = last;
      await tester.pumpWidget(build(isOpen: true));
      int frames = 0;
      while (tester.binding.hasScheduledFrame) {
        await tester.wait(8);
        // It is at the bottom of its half, and that gets higher and higher.
        expect(place() - last, inInclusiveRange(-0.01, 20),
            reason: 'frame ${frames++}');
        last = place();
      }
      expect(frames, greaterThan(20));
      expect(last - first, greaterThan(50));
    });

    testWidgets('also if a line in it breaks', (tester) async {
      Widget build({required bool isOpen}) => page(SizedBox(
            width: 300,
            child: ListView(children: [
              StyledContainer(
                style: Style(
                    height: isOpen ? null : 220,
                    margin: EdgeInsets.symmetric(horizontal: isOpen ? 85 : 90),
                    textStyle: const TextStyle(fontSize: 14, height: 1.4)),
                child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                          child: StyledContainer(
                              key: inner,
                              style: Style(
                                  padding: EdgeInsets.all(isOpen ? 6 : 0)),
                              child: const Text('Words that can break here'))),
                    ]),
              ),
            ]),
          ));
      double? last;
      await film(tester, build(isOpen: false), build(isOpen: true), (frame) {
        final Size(:height) = tester.getSize(find.byKey(inner));
        expect(height, closeTo(last ?? height, 8), reason: frame);
        last = height;
      });
    });
  });

  testWidgets('Boxes in each other share the work', (tester) async {
    int layouts = 0, all = 0;
    final content = _OnLayout(() => layouts++);
    const linear =
        StyleMotion.curve(Duration(milliseconds: 100), Curves.linear);

    /// How often the content is laid out in a frame, at most, and how often
    /// that happens to anything in one of the boxes.
    Future<(int, int)> count(int depth, Style a, Style b,
        {bool isFrames = false}) async {
      Widget build({required bool isOn}) {
        Widget box = content;
        for (int i = 0; i < depth; i++) {
          box = StyledContainer(
              style: (isOn && !isFrames ? b : a).copyWith(motion: linear),
              animations: [
                if (isOn && isFrames)
                  Keyframes([const Style(), b, const Style()],
                      timeline:
                          const StyleTimeline.time(Duration(milliseconds: 200)))
              ],
              child: _OnLayout(
                () => all++,
                // Something between them that has no size of its own.
                child: i.isEven ? box : Center(widthFactor: 1, child: box),
              ));
        }
        return Directionality(
            textDirection: TextDirection.ltr, child: Center(child: box));
      }

      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(build(isOn: false));
      int most = 0, mostOfAll = 0;
      layouts = all = 0;
      await tester.pumpWidget(build(isOn: true));
      do {
        most = max(most, layouts);
        mostOfAll = max(mostOfAll, all);
        layouts = all = 0;
        await tester.pump(const Duration(milliseconds: 10));
      } while (tester.binding.hasScheduledFrame);
      return (most, mostOfAll);
    }

    const small = Style(padding: EdgeInsets.all(1));
    const large = Style(padding: EdgeInsets.all(9));
    for (final isFrames in [false, true]) {
      for (final (a, b) in const [
        (small, large), (large, small), //
        (Style(), Style(height: 0)), (Style(height: 0), Style()),
        (Style(width: 80), Style()), (Style(), Style(maxWidth: 20)),
        (small, Style(width: 80, padding: EdgeInsets.all(9))),
        (Style(height: 90, padding: EdgeInsets.all(3)), large),
        (small, Style(childAlignment: Alignment.center)),
      ]) {
        for (final depth in [1, 2, 4, 8, 12]) {
          final (layouts, all) = await count(depth, a, b, isFrames: isFrames);
          expect(layouts, lessThanOrEqualTo(depth * depth + 3),
              reason: '$depth boxes from $a to $b');
          expect(all, lessThanOrEqualTo(3.2 * depth * depth + 3),
              reason: '$depth boxes from $a to $b');
        }
      }
    }
  });

  testWidgets('Boxes in each other share the work if they are interrupted',
      (tester) async {
    // Then each of them has come from somewhere else, and has other answers.
    const depth = 10;
    int layouts = 0;
    for (int seed = 0; seed < 8; seed++) {
      final random = Random(seed);
      final styles = List.filled(depth, const Style());
      Widget build() {
        Widget box = const Marker(Size(30, 20));
        for (int i = 0; i < depth; i++) {
          if (random.nextBool()) {
            styles[i] = randomStyle(random).copyWith(
                motion: StyleMotion.curve(
                    Duration(milliseconds: 100 + random.nextInt(300)),
                    Curves.linear));
          }
          box = StyledContainer(
              style: styles[i], child: _OnLayout(() => layouts++, child: box));
        }
        return Directionality(
            textDirection: TextDirection.ltr, child: Center(child: box));
      }

      await tester.pumpWidget(const SizedBox());
      for (int step = 0; step < 60; step++) {
        layouts = 0;
        if (step % 7 == 0) await tester.pumpWidget(build());
        await tester.pump(const Duration(milliseconds: 16));
        expect(layouts, lessThan(6 * depth * depth), reason: '$seed, $step');
      }
    }
  });

  testWidgets('Boxes in each other get there together', (tester) async {
    Style padding(double all) => Style(padding: EdgeInsets.all(all));
    const marker = Marker(Size(60, 60));
    final insides = <String, Widget Function({required bool isOn})>{
      'an answer that opens': ({required isOn}) => StyledContainer(
          style: Style(height: isOn ? null : 0),
          child: const Marker(Size(200, 200))),
      'a larger padding': ({required isOn}) =>
          StyledContainer(style: padding(isOn ? 40 : 8), child: marker),
      'a smaller padding': ({required isOn}) =>
          StyledContainer(style: padding(isOn ? 8 : 40), child: marker),
      'two of them': ({required isOn}) => Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (int i = 0; i < 2; i++)
                  StyledContainer(style: padding(isOn ? 40 : 8), child: marker),
              ]),
      'three in each other': ({required isOn}) => StyledContainer(
          style: padding(isOn ? 30 : 0),
          child: StyledContainer(
              style: padding(isOn ? 40 : 8),
              child: StyledContainer(
                  style: Style(height: isOn ? 160 : 40), child: marker))),
      // This one fills all of the space that there is.
      'one that is as high as it can be': ({required isOn}) => StyledContainer(
          style: padding(isOn ? 40 : 8).copyWith(height: double.infinity),
          child: marker),
    };
    const key = Key('outer'), clock = Key('clock');
    for (final MapEntry(key: name, value: inside) in insides.entries) {
      for (final hertz in [60, 120]) {
        Widget build({required bool isOn}) => Directionality(
              textDirection: TextDirection.ltr,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  StyledContainer(
                      key: key,
                      style: padding(isOn ? 24 : 12),
                      child: inside(isOn: isOn)),
                  // This one doesn't depend on anything else.
                  StyledContainer(
                      key: clock, style: Style(width: isOn ? 200 : 100)),
                ],
              ),
            );
        double share() => tester.getSize(find.byKey(clock)).width / 100 - 1;
        double height() => tester.getSize(find.byKey(key)).height;
        await tester.pumpWidget(const SizedBox());
        await tester.pumpWidget(build(isOn: false));
        final shares = [share()], heights = [height()];
        await tester.pumpWidget(build(isOn: true));
        while (tester.binding.hasScheduledFrame) {
          await tester.pump(Duration(microseconds: 1000000 ~/ hertz));
          shares.add(share());
          heights.add(height());
        }
        for (final (i, share) in shares.indexed) {
          final height = heights.first + (heights.last - heights.first) * share;
          expect(heights[i], closeTo(height, 0.1),
              reason: '$name, $hertz Hz, frame $i');
        }
      }
    }
  });

  testWidgets('A box does not jump if another one in it does', (tester) async {
    const linear =
        StyleMotion.curve(Duration(milliseconds: 400), Curves.linear);
    Widget build({required bool isOn, required double width}) => Directionality(
        textDirection: TextDirection.ltr,
        child: Center(
            child: StyledContainer(
                style: Style(
                    padding: EdgeInsets.all(isOn ? 30 : 10), motion: linear),
                child: StyledContainer(
                    style: const Style(padding: EdgeInsets.all(5)),
                    child: Marker(Size(width, 20))))));
    double width(int index) =>
        tester.getSize(find.byType(StyledContainer).at(index)).width;
    await tester.pumpWidget(build(isOn: false, width: 100));
    await tester.pumpWidget(build(isOn: true, width: 100));
    for (int i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 10));
    }
    expect(width(0), closeTo(140, 1e-6));
    double last = width(0);
    await tester.pumpWidget(build(isOn: true, width: 200));
    // Its style is still the same one, so this one is there at once.
    expect(width(1), 210);
    while (tester.binding.hasScheduledFrame) {
      expect(width(0) - last, inInclusiveRange(0, 12));
      last = width(0);
      await tester.pump(const Duration(milliseconds: 10));
    }
    expect(width(0), 270);
  });

  testWidgets('A box does not jump if a limit goes away', (tester) async {
    for (final axis in Axis.values) {
      final isWide = axis == Axis.horizontal;
      // It can be smaller than its space, or has a place of its own in there.
      for (final (place, margin) in const [
        (null, 0.0),
        (null, 4.0),
        (Alignment.bottomRight, 4.0),
      ]) {
        final what = '$axis, $place, $margin';
        // It only needs the additional space in the end.
        Widget build({required bool isOpen}) => page(StyledContainer(
              style: Style(
                  maxWidth: isWide && !isOpen ? 60 : null,
                  maxHeight: isWide || isOpen ? null : 60,
                  childAlignment: place == null ? Alignment.topLeft : null),
              child: StyledContainer(
                  key: const Key('inner'),
                  style: Style(
                      width: isWide && isOpen ? 90 : (isWide ? null : 20),
                      height: isWide ? 20 : (isOpen ? 90 : null),
                      margin: EdgeInsets.all(margin),
                      selfAlignment: place),
                  child: const Marker(Size(10, 10))),
            ));
        await tester.pumpWidget(const SizedBox());
        await tester.pumpWidget(build(isOpen: false));
        await tester.pumpWidget(build(isOpen: true));
        double last = 10;
        int frames = 0;
        while (tester.binding.hasScheduledFrame) {
          final geometry = tester.box(find.byKey(const Key('inner'))).geometry;
          final box = geometry.box;
          final length = isWide ? box.width : box.height;
          expect(length - last, inInclusiveRange(-1, 8),
              reason: '$what, frame $frames');
          last = length;
          if (place != null) {
            // It takes all of the space, and stays at its place in there.
            final outer = tester.getSize(find.byType(StyledContainer).first);
            expect(geometry.space, within(distance: 0.01, from: outer),
                reason: '$what, frame $frames');
            expect(isWide ? outer.width - box.right : outer.height - box.bottom,
                closeTo(margin, 0.01),
                reason: '$what, frame $frames');
          }
          await tester.wait(8);
          frames++;
        }
        expect(last, closeTo(90, 0.01), reason: what);
        expect(frames, greaterThan(20), reason: what);
      }
    }
  });

  testWidgets('The content stays in its box if the parent gets larger',
      (tester) async {
    // The first one fills its parent, and the second one wants more than that.
    for (final end in const [null, 90.0]) {
      for (final axis in Axis.values) {
        final isWide = axis == Axis.horizontal;
        Widget build(double room, double? length) => page(SizedBox(
              width: isWide ? room : 100,
              height: isWide ? 100 : room,
              child: Align(
                child: StyledContainer(
                    style: Style(
                        width: isWide ? length : 40,
                        height: isWide ? 40 : length,
                        padding: const EdgeInsets.all(4),
                        childAlignment: Alignment.bottomRight),
                    child: const Marker(Size(10, 10))),
              ),
            ));
        await tester.pumpWidget(const SizedBox());
        await tester.pumpWidget(build(60, 20));
        await tester.pumpWidget(build(60, end));
        for (int i = 0; i < 8; i++) {
          await tester.wait(16);
        }
        double length() {
          final Size(:width, :height) = tester.box().geometry.box.size;
          return isWide ? width : height;
        }

        final before = length();
        await tester.pumpWidget(build(100, end));
        if (end == null) expect(length(), closeTo(before + 40, 1));
        int frames = 0;
        while (tester.binding.hasScheduledFrame) {
          final box = tester.box().geometry.box;
          final content = tester.box().geometry.content;
          final gap =
              isWide ? box.width - content.right : box.height - content.bottom;
          expect(gap, closeTo(4, 0.01), reason: '$end, $axis, frame $frames');
          await tester.wait(16);
          frames++;
        }
        expect(frames, greaterThan(5));
        expect(length(), end ?? 100);
      }
    }
  });

  testWidgets('A box that will fill its parent does not move on the way there',
      (tester) async {
    Widget build({required bool isOpen}) => page(SizedBox(
          width: 300,
          height: 600,
          child: Align(
            alignment: Alignment.topLeft,
            child: StyledContainer(
              style: isOpen
                  ? const Style(
                      padding: EdgeInsets.only(bottom: 24),
                      selfAlignment: Alignment.bottomRight)
                  : const Style(),
              child: StyledContainer(
                  style:
                      Style(childAlignment: isOpen ? Alignment.topLeft : null),
                  child: const Marker(Size(20, 10))),
            ),
          ),
        ));
    await tester.pumpWidget(build(isOpen: false));
    final place = tester.getTopLeft(find.byType(Marker));
    await tester.pumpWidget(build(isOpen: true));
    int frames = 0;
    while (tester.binding.hasScheduledFrame) {
      await tester.wait(16);
      expect((tester.getTopLeft(find.byType(Marker)) - place).distance,
          lessThan(1),
          reason: 'frame ${frames++}');
    }
    expect(frames, greaterThan(10));
    expect(tester.box(find.byType(StyledContainer).first).geometry.box.size,
        const Size(300, 600));
  });

  testWidgets('A FractionalOffset is as good as an Alignment', (tester) async {
    // It counts from the top left corner instead of the middle.
    FractionalOffset fractional(double x, double y) =>
        FractionalOffset((x + 1) / 2, (y + 1) / 2);

    Future<List<Rect>> film(
        List<Alignment Function(double x, double y)> kinds) async {
      Widget build(Alignment alignment, double size) => page(StyledContainer(
            // It keeps its speed if something new comes in between.
            style: Style(
                minWidth: 120,
                minHeight: 90,
                childAlignment: alignment,
                motion: const StyleMotion.spring()),
            // It isn't where the outer box thinks it is, because it is slower.
            child: StyledContainer(
                style: Style(
                    width: size,
                    height: size / 2,
                    motion: const StyleMotion.spring(
                        duration: Duration(milliseconds: 900)))),
          ));
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(build(kinds.first(-1, -1), 20));
      final places = <Rect>[];
      const goals = [(1.0, 1.0, 80.0), (0.0, -1.0, 30.0), (-1.0, 1.0, 60.0)];
      for (final (index, (x, y, size)) in goals.indexed) {
        await tester.pumpWidget(build(kinds[index % kinds.length](x, y), size));
        for (int i = 0; i < 6; i++) {
          await tester.wait(20);
          places.add(tester.getRect(find.byType(StyledContainer).last));
        }
      }
      return places;
    }

    final places = await film([Alignment.new]);
    for (final kinds in [
      [fractional],
      [Alignment.new, fractional],
      [fractional, Alignment.new],
    ]) {
      for (final (index, place) in (await film(kinds)).indexed) {
        expect(place, rectMoreOrLessEquals(places[index]), reason: '$index');
      }
    }
  });

  testWidgets('A box that lies on its side moves in the same way',
      (tester) async {
    final random = Random(9);
    double some(int most) => random.nextInt(most).toDouble();
    EdgeInsets insets() =>
        EdgeInsets.fromLTRB(some(20), some(20), some(20), some(20));
    Alignment alignment() =>
        Alignment(random.nextInt(3) - 1, random.nextInt(3) - 1);
    Style style(StyleMotion motion) => Style(
          width: maybe(random, () => some(120)),
          height: maybe(random, () => some(120)),
          minWidth: maybe(random, () => some(60)),
          minHeight: maybe(random, () => some(60)),
          maxWidth: maybe(random, () => 60 + some(90)),
          maxHeight: maybe(random, () => 60 + some(90)),
          margin: maybe(random, insets),
          padding: maybe(random, insets),
          childAlignment: maybe(random, alignment),
          motion: motion,
        );

    EdgeInsetsGeometry? turnedInsets(EdgeInsetsGeometry? insets) =>
        switch (insets) {
          EdgeInsets(:final left, :final top, :final right, :final bottom) =>
            EdgeInsets.fromLTRB(top, left, bottom, right),
          _ => null,
        };
    Style turned(Style style) => Style(
          width: style.height,
          height: style.width,
          minWidth: style.minHeight,
          minHeight: style.minWidth,
          maxWidth: style.maxHeight,
          maxHeight: style.maxWidth,
          margin: turnedInsets(style.margin),
          padding: turnedInsets(style.padding),
          childAlignment: switch (style.childAlignment) {
            Alignment(:final x, :final y) => Alignment(y, x),
            _ => null,
          },
          motion: style.motion,
        );
    Rect turnedRect(Rect rect) =>
        Rect.fromLTWH(rect.top, rect.left, rect.height, rect.width);

    const next = Key('next');
    const names = ['the box with its margin', 'the box', 'what is next to it'];
    Widget build(Style style, Size content,
            {Keyframes? keyframes, required bool isTurned}) =>
        Directionality(
          textDirection: TextDirection.ltr,
          child: Align(
            alignment: Alignment.topLeft,
            child: SizedBox(
              width: 300,
              height: 300,
              child: Flex(
                direction: isTurned ? Axis.horizontal : Axis.vertical,
                children: [
                  StyledContainer(
                      style: isTurned ? turned(style) : style,
                      animations: [
                        if (keyframes != null)
                          isTurned
                              ? keyframes.copyWith(frames: [
                                  for (final frame in keyframes.frames)
                                    turned(frame)
                                ])
                              : keyframes
                      ],
                      child: SizedBox.fromSize(
                          size: isTurned ? content.flipped : content)),
                  SizedBox(key: next, width: 10, height: 10),
                ],
              ),
            ),
          ),
        );

    for (int story = 0; story < 80; story++) {
      final motion = random.nextBool()
          ? const StyleMotion.spring(bounce: 0.3)
          : const StyleMotion.curve(Duration(milliseconds: 200), Curves.ease);
      final styles = [for (int i = 0; i < 4; i++) style(motion)];
      final keyframes = random.nextBool()
          ? Keyframes([for (int i = 0; i < 3; i++) style(motion)],
              timeline: const StyleTimeline.time(Duration(milliseconds: 250)))
          : null;
      final content = Size(10 + some(100), 10 + some(100));
      final frames = 4 + random.nextInt(10);

      Future<List<List<Rect>>> film({required bool isTurned}) async {
        await tester.pumpWidget(const SizedBox());
        final film = <List<Rect>>[];
        for (final (i, style) in styles.indexed) {
          await tester.pumpWidget(build(style, content,
              keyframes: i > 0 ? keyframes : null, isTurned: isTurned));
          for (int frame = 0; frame < frames; frame++) {
            film.add([
              tester.getRect(find.byType(StyledContainer)),
              tester.rectOnScreen(),
              tester.getRect(find.byKey(next)),
            ]);
            await tester.pump(const Duration(milliseconds: 16));
          }
        }
        return film;
      }

      final upright = await film(isTurned: false);
      final onItsSide = await film(isTurned: true);
      for (final (frame, rects) in upright.indexed) {
        for (final (i, rect) in rects.indexed) {
          expect(turnedRect(onItsSide[frame][i]),
              rectMoreOrLessEquals(rect, epsilon: 1e-6),
              reason: 'story $story, frame $frame, ${names[i]}');
        }
      }
    }
  });

  testWidgets('What fills it stays in the middle on the way', (tester) async {
    const linear =
        StyleMotion.curve(Duration(milliseconds: 200), Curves.linear);
    const content = Key('content');
    Widget box(Style style) => Align(
        alignment: Alignment.topLeft,
        child: StyledContainer(
            style: style.copyWith(motion: linear),
            child: const Center(child: Marker(Size(20, 20), key: content))));
    const small = Style(width: 120, height: 60);
    for (final large in const [
      Style(), Style(height: 60), Style(width: 120), Style(minWidth: 300), //
    ]) {
      for (final (a, b) in [(small, large), (large, small)]) {
        await tester.pumpWidget(const SizedBox());
        await tester.pumpWidget(box(a));
        await tester.pumpWidget(box(b));
        for (int i = 0; i < 50; i++) {
          // It can also turn back on the way.
          if (i == 13) await tester.pumpWidget(box(a));
          if (i == 26) await tester.pumpWidget(box(b));
          expect(
              tester.getCenter(find.byKey(content)),
              within(
                  distance: 0.01,
                  from: tester.getCenter(find.byType(StyledContainer))),
              reason: 'From $a to $b, frame $i');
          await tester.pump(const Duration(milliseconds: 10));
        }
        expect(tester.binding.hasScheduledFrame, isFalse);
      }
    }
  });

  testWidgets('It says which part of its content can be seen', (tester) async {
    Future<Rect?> clip(Style style) async {
      await tester.pumpWidget(Align(
          alignment: Alignment.topLeft,
          child: StyledContainer(
              key: UniqueKey(),
              style: style,
              child: const OverflowBox(
                  maxWidth: 200,
                  alignment: Alignment.topLeft,
                  child: SizedBox(width: 200, height: 20)))));
      final box =
          tester.renderObject<RenderBox>(find.byType(StyledContainer).first);
      RenderObject? child;
      box.visitChildren((only) => child = only);
      return box.describeApproximatePaintClip(child!);
    }

    const size = Style(width: 60, height: 20);
    expect(await clip(size), isNull);
    expect(await clip(size.copyWith(clipBehavior: Clip.none)), isNull);
    expect(
        await clip(size.copyWith(
            clipBehavior: Clip.hardEdge, margin: const EdgeInsets.all(5))),
        const Rect.fromLTWH(5, 5, 60, 20));
    expect(
        await clip(size.copyWith(
            clipBehavior: Clip.hardEdge,
            offset: const Offset(10, 0),
            scale: 2)),
        const Rect.fromLTWH(-20, -10, 120, 40));
  });

  testWidgets('A box in one that gets lower keeps what it can still fill',
      (tester) async {
    Widget boxes({required bool isLow}) => Directionality(
          textDirection: TextDirection.ltr,
          child: Center(
            child: StyledContainer(
              style: Style(
                  width: 200,
                  height: isLow ? 50 : null,
                  maxHeight: 200,
                  childAlignment: Alignment.center,
                  motion: const StyleMotion.curve(
                      Duration(milliseconds: 400), Curves.linear)),
              child: const StyledContainer(
                  key: Key('inner'),
                  style: Style(childAlignment: Alignment.center),
                  child: Marker(Size(20, 20))),
            ),
          ),
        );
    await tester.pumpWidget(boxes(isLow: false));
    final inner = find.byKey(const Key('inner'));
    expect(tester.getSize(inner).height, 200);
    await tester.pumpWidget(boxes(isLow: true));
    for (final height in [200, 162.5, 125, 87.5, 50, 50]) {
      expect(tester.getSize(inner).height, closeTo(height, 1e-6));
      await tester.pump(const Duration(milliseconds: 100));
    }
  });

  for (final direction in TextDirection.values) {
    testWidgets(
        'A box stays where it is if something in it gets a box of its own, '
        '${direction.name}', (tester) async {
      Widget boxes({required bool hasNew}) {
        const content = Center(child: Marker(Size(20, 20)));
        return Directionality(
          textDirection: direction,
          child: StyledContainer(
            // The new one isn't laid out yet when this one is, because nothing
            // between them has another size.
            style: Style(textStyle: TextStyle(fontSize: hasNew ? 20 : 14)),
            child: IgnorePointer(
              ignoring: false,
              child: RepaintBoundary(
                child: hasNew
                    ? const StyledContainer(
                        style: Style(color: Color(0xFFFFFFFF)), child: content)
                    : content,
              ),
            ),
          ),
        );
      }

      await tester.pumpWidget(boxes(hasNew: false));
      await tester.pumpWidget(boxes(hasNew: true));
      for (int i = 0; i < 5; i++) {
        expect(tester.getCenter(find.byType(Marker)), const Offset(400, 300));
        await tester.wait(100);
      }
    });
  }
}

/// Counts how often it is laid out.
class _OnLayout extends SingleChildRenderObjectWidget {
  const _OnLayout(this.onLayout, {super.child});
  final VoidCallback onLayout;
  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderOnLayout(onLayout);
}

class _RenderOnLayout extends RenderProxyBox {
  _RenderOnLayout(this.onLayout);
  final VoidCallback onLayout;
  @override
  Size computeSizeForNoChild(BoxConstraints constraints) =>
      constraints.constrain(const Size(30, 20));
  @override
  void performLayout() {
    onLayout();
    super.performLayout();
  }
}
