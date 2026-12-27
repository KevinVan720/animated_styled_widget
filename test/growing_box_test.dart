import 'dart:math' show Random;

import 'package:animated_styled_widget/animated_styled_widget.dart';
import 'package:animated_styled_widget/src/render_styled_box.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/box.dart';

const _box = Key('box');

/// Puts a widget into one of the parents that can move it when its size
/// changes.
class _Parents {
  _Parents(this._random);

  final Random _random;
  final names = <String>[];

  T _one<T>(List<T> values) => values[_random.nextInt(values.length)];
  double _length(int least, int most) =>
      least + _random.nextInt(most - least) + _one([0, 0.5]);
  Alignment _alignment() => Alignment(
      _one([-1, 0, 1, 0.3]).toDouble(), _one([-1, 0, 1, -0.4]).toDouble());

  /// A place of a certain size, one with a limit, or one that is only as large
  /// as the [child].
  Widget _slot(Widget child, {bool isGiven = false}) {
    // There is enough room in it for everything that is inside already.
    final least = const [130, 340, 700][names.length - 1];
    final size = Size(_length(least, least + 60), _length(least, least + 60));
    return switch (_random.nextInt(isGiven ? 2 : 4)) {
      0 => SizedBox.fromSize(size: size, child: child),
      1 =>
        ConstrainedBox(constraints: BoxConstraints.loose(size), child: child),
      _ => child,
    };
  }

  Widget _some() => SizedBox(width: _length(1, 90), height: _length(1, 90));

  Widget _row(Widget child, Axis direction, {bool isShared = false}) {
    Widget sibling() {
      final flex = isShared ? _random.nextInt(4) : 0;
      final box = SizedBox(width: _length(1, 10), height: _length(1, 10));
      return switch (_random.nextInt(3)) {
        _ when flex == 0 => box,
        0 => Flexible(flex: flex, child: box),
        _ => Expanded(flex: flex, child: const SizedBox()),
      };
    }

    final before = _random.nextInt(3), after = _random.nextInt(3);
    return Flex(
      direction: direction,
      mainAxisAlignment: _one(MainAxisAlignment.values),
      crossAxisAlignment: _one(const [
        CrossAxisAlignment.start,
        CrossAxisAlignment.center,
        CrossAxisAlignment.end,
      ]),
      mainAxisSize: _one(MainAxisSize.values),
      textDirection: _one(TextDirection.values),
      verticalDirection: _one(VerticalDirection.values),
      spacing: _one([0, 3]),
      children: [
        for (int i = 0; i < before; i++) sibling(),
        isShared && _random.nextInt(3) == 0
            // It takes at least what is inside it.
            ? Flexible(flex: 90, child: child)
            : child,
        for (int i = 0; i < after; i++) sibling(),
      ],
    );
  }

  Widget around(Widget child) {
    final name = _one([
      'center', 'align', 'padding', 'row', 'column', 'shared', 'stack', //
      'positioned', 'box', 'limits', 'free',
    ]);
    names.add(name);
    switch (name) {
      case 'center':
        return _slot(Center(child: child));
      case 'align':
        return _slot(Align(
            alignment: _one([_alignment(), AlignmentDirectional.bottomEnd]),
            widthFactor: _one([null, 1.0, 1.5]),
            heightFactor: _one([null, 1.0, 1.5]),
            child: child));
      case 'padding':
        return Padding(
            padding: EdgeInsets.fromLTRB(
                _length(0, 20), _length(0, 20), _length(0, 20), _length(0, 20)),
            child: child);
      case 'row':
        return _slot(_row(child, Axis.horizontal));
      case 'column':
        return _slot(_row(child, Axis.vertical));
      case 'shared':
        return _slot(_row(child, _one(Axis.values), isShared: true),
            isGiven: true);
      case 'stack':
        return _slot(Stack(alignment: _alignment(), children: [
          if (_random.nextBool()) _some(),
          child,
          if (_random.nextBool()) _some(),
          Positioned(left: 0, top: 0, child: _some()),
        ]));
      case 'positioned':
        final isLeft = _random.nextBool(), isTop = _random.nextBool();
        return _slot(
            Stack(alignment: _alignment(), children: [
              Positioned(
                  left: isLeft ? 5 : null,
                  right: !isLeft && _random.nextBool() ? 7 : null,
                  top: isTop ? 5 : null,
                  bottom: !isTop && _random.nextBool() ? 7 : null,
                  child: child),
            ]),
            isGiven: true);
      case 'box':
        return StyledContainer(
            style: Style(
              width: _one([null, null, 200]),
              height: _one([null, null, 200]),
              margin: EdgeInsets.all(_length(0, 9)),
              padding: EdgeInsets.all(_length(0, 9)),
              selfAlignment: _one([null, _alignment()]),
              childAlignment: _one([null, _alignment()]),
            ),
            child: child);
      case 'limits':
        // The box can be larger than that now, and smaller at rest.
        return ConstrainedBox(
            constraints: BoxConstraints(
                minWidth: _length(20, 90), minHeight: _length(20, 90)),
            child: switch (_random.nextInt(4)) {
              0 => child,
              1 => Center(child: child),
              _ => _row(child, _one(Axis.values)),
            });
      default:
        return _slot(UnconstrainedBox(alignment: _alignment(), child: child));
    }
  }
}

void main() {
  /// A box that is as large as [now] because of its keyframes. Without them, it
  /// has the size of its [style].
  Widget box(Style style, Size? now) =>
      StyledContainer(key: _box, style: style, animations: [
        if (now != null)
          Keyframes([Style(width: now.width, height: now.height)],
              timeline: const StyleTimeline.value()),
      ]);

  RenderStyledBox boxOf(WidgetTester tester) => tester.box(find.byKey(_box));

  final views = <String, Widget Function(ScrollController, Widget)>{
    'a list': (controller, child) =>
        ListView(controller: controller, children: [
          const SizedBox(height: 2000),
          child,
          const SizedBox(height: 2000),
        ]),
    'a list that starts at its end': (controller, child) =>
        ListView(controller: controller, reverse: true, children: [
          const SizedBox(height: 2000),
          child,
          const SizedBox(height: 2000),
        ]),
    'a list to the side': (controller, child) => ListView(
            controller: controller,
            scrollDirection: Axis.horizontal,
            children: [
              const SizedBox(width: 2000),
              child,
              const SizedBox(width: 2000),
            ]),
    'a page': (controller, child) => SingleChildScrollView(
        controller: controller,
        child: Column(children: [
          const SizedBox(height: 2000),
          child,
          const SizedBox(height: 2000),
        ])),
    'a page that starts at its end': (controller, child) =>
        SingleChildScrollView(
            controller: controller,
            reverse: true,
            child: Column(children: [
              const SizedBox(height: 2000),
              child,
              const SizedBox(height: 2000),
            ])),
    'slivers that go up': (controller, child) => CustomScrollView(
            controller: controller,
            center: const Key('middle'),
            slivers: [
              const SliverToBoxAdapter(child: SizedBox(height: 2000)),
              SliverToBoxAdapter(child: child),
              const SliverToBoxAdapter(child: SizedBox(height: 1700)),
              const SliverToBoxAdapter(
                  key: Key('middle'), child: SizedBox(height: 2000)),
            ]),
  };

  for (final MapEntry(key: name, value: view) in views.entries) {
    testWidgets('A box in $name knows where it is without its keyframes',
        (tester) async {
      tester.view
        ..physicalSize = const Size.square(1000)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final random = Random(name.length);
      for (int i = 0; i < 800; i++) {
        final seed = random.nextInt(1 << 20), sizes = Random(seed);
        double length() => sizes.nextInt(60) + 1.0;
        final style = Style(
          width: length(),
          height: length(),
          margin: EdgeInsets.all(sizes.nextInt(5) * 1.0),
          selfAlignment: sizes.nextInt(4) == 0 ? Alignment.bottomRight : null,
        );
        final now = Size(length(), length());
        final controller = ScrollController(
            initialScrollOffset: name == 'slivers that go up' ? -2300 : 1600);
        late List<String> names;
        Widget build({required bool isPlaying}) {
          final parents = _Parents(Random(seed));
          Widget child = box(style, isPlaying ? now : null);
          for (int depth = seed % 4; depth > 0; depth--) {
            child = parents.around(child);
          }
          names = parents.names;
          return page(SizedBox(
              width: 1000,
              height: 1000,
              child: view(
                  controller,
                  name == 'a list to the side'
                      ? Center(child: child)
                      : child)));
        }

        await tester.pumpWidget(const SizedBox());
        await tester.pumpWidget(build(isPlaying: true));
        await tester.pump();
        final playing = boxOf(tester);
        final expected =
            playing.restingPlace.shift(playing.localToGlobal(Offset.zero));
        await tester.pumpWidget(const SizedBox());
        await tester.pumpWidget(build(isPlaying: false));
        final resting = boxOf(tester);
        final rest =
            resting.geometry.box.shift(resting.localToGlobal(Offset.zero));
        expect(expected, rectMoreOrLessEquals(rest, epsilon: 1e-3),
            reason: '$i, seed $seed: $style as large as $now in $names');
        controller.dispose();
      }
    });
  }
}
