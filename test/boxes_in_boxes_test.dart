import 'dart:math';

import 'package:animated_styled_widget/animated_styled_widget.dart';
import 'package:animated_styled_widget/src/box_geometry.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/box.dart';
import 'support/marker.dart';
import 'support/random_style.dart';

/// How many more stories there are of each kind. More of them find more:
///
/// flutter test test/boxes_in_boxes_test.dart --dart-define=stories=200
const stories = int.fromEnvironment('stories', defaultValue: 2);

/// The seed of the first one of them.
const first = int.fromEnvironment('first', defaultValue: 2000);

const linear = StyleMotion.curve(Duration(milliseconds: 400), Curves.linear);

/// What is between two boxes.
enum Between {
  nothing,
  padding,
  row,
  column,
  expanded,
  fixed;

  Widget around(Widget box) {
    const next = SizedBox(width: 10, height: 10);
    return switch (this) {
      nothing => box,
      padding => Padding(padding: const EdgeInsets.all(6), child: box),
      row => Row(
          mainAxisSize: MainAxisSize.min,
          children: [Flexible(child: box), next]),
      column => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [Flexible(child: box), next]),
      expanded => Column(children: [Expanded(child: box), next]),
      fixed => SizedBox(width: 100, height: 60, child: box),
    };
  }
}

/// Boxes in each other that get any styles, one after the other.
class Story {
  Story(
    this.seed, {
    this.between = Between.nothing,
    this.depth = 2,
    this.hasText = false,
    bool isTogether = false,
    this.isCalm = false,
    this.canClose = true,
  }) : _random = Random(seed) {
    final together = _motion();
    _motions = [
      for (int i = 0; i < depth; i++) isTogether ? together : _motion(),
    ];
    styles = [for (int i = 0; i < depth; i++) _style(i)];
  }

  /// The time between two steps, in milliseconds.
  static const milliseconds = 4;
  static const steps = 1600 ~/ milliseconds;

  final int seed;
  final Between between;
  final int depth;
  final bool hasText;

  /// Whether nothing changes any more until all boxes are there.
  final bool isCalm;

  /// Whether some of the styles close their box.
  final bool canClose;

  /// Another number is for a content of another size.
  int content = 0;

  // Everything always happens in the same order, so that a seed always tells
  // the same story.
  final Random _random;
  late final List<StyleMotion> _motions;
  late List<Style> styles;

  StyleMotion _motion() {
    final duration =
        Duration(milliseconds: [160, 400, 900][_random.nextInt(3)]);
    return switch (_random.nextInt(3)) {
      0 => StyleMotion.spring(duration: duration),
      1 => StyleMotion.spring(duration: duration, bounce: 0.3),
      _ => StyleMotion.curve(duration, Curves.linear),
    };
  }

  /// Any style, with only what has to do with the layout.
  Style _style(int box) {
    final any =
        randomStyle(_random, canClose: _random.nextInt(4) == 0 && canClose);
    return Style(
      width: any.width,
      height: any.height,
      minWidth: any.minWidth,
      margin: any.margin,
      padding: any.padding,
      selfAlignment: any.selfAlignment,
      childAlignment: any.childAlignment,
      color: const Color(0xFF118844),
      motion: _motions[box],
    );
  }

  /// The steps in which some of the boxes get another style.
  late final changes = {
    0,
    if (!isCalm)
      for (int i = _random.nextInt(3); i > 0; i--)
        1 + _random.nextInt(600 ~/ milliseconds),
  };

  /// Gives some of the boxes another style, and tells which ones.
  List<bool> change(int step) {
    final which = [
      for (int i = 0; i < depth; i++) step == 0 || _random.nextBool(),
    ];
    for (final (i, isChanged) in which.indexed) {
      if (isChanged) styles[i] = _style(i);
    }
    return which;
  }

  Key keyOf(int box) => ValueKey((this, box));

  Widget build() {
    Widget child = hasText
        ? const Text('Style')
        : Marker(Size(20.0 + (seed + content) % 5 * 12,
            14.0 + (seed + content) % 3 * 10));
    for (int i = depth - 1; i >= 0; i--) {
      child = StyledContainer(key: keyOf(i), style: styles[i], child: child);
      if (i > 0) child = between.around(child);
    }
    return page(SizedBox(width: 210, height: 130, child: Center(child: child)));
  }

  @override
  String toString() => 'Seed $seed, ${between.name}, $depth boxes';
}

/// Where the boxes of a story are, and which of them are on the way.
class Scene {
  Scene(WidgetTester tester, Story story)
      : rects = [
          for (int i = 0; i < story.depth; i++)
            if (tester.box(find.byKey(story.keyOf(i))) case final box)
              box.geometry.box.shift(box.localToGlobal(Offset.zero)),
        ],
        isMoving = [
          for (int i = 0; i < story.depth; i++)
            if (tester.box(find.byKey(story.keyOf(i))).animation
                case final animation)
              animation.goal != null &&
                  !haveSameLayout(animation.now, animation.goal!),
        ];

  final List<Rect> rects;
  final List<bool> isMoving;

  /// Whether nobody can see this [box], because it is closed, or one around it.
  bool isHidden(int box) =>
      rects.take(box + 1).any((rect) => rect.width < 0.5 || rect.height < 0.5);

  /// How far a side of this [box] is from where it is in the [other] scene.
  double changeOf(int box, Scene other) {
    final a = rects[box], b = other.rects[box];
    return [
      a.left - b.left, a.top - b.top, a.right - b.right, a.bottom - b.bottom, //
    ].map((change) => change.abs()).reduce(max);
  }
}

void main() {
  /// Tells a [story] and says what went wrong in it.
  Future<List<String>> tell(WidgetTester tester, Story story) async {
    final mistakes = <String>[];
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(story.build());
    await tester.pump(const Duration(seconds: 2));
    final scenes = [Scene(tester, story)];
    for (int step = 0; step < Story.steps; step++) {
      if (story.changes.contains(step)) {
        final which = story.change(step);
        await tester.pumpWidget(story.build());
        // Until now, no time has passed.
        final before = scenes.last, now = Scene(tester, story);
        for (int box = 0; box < story.depth; box++) {
          if (before.isHidden(box) || now.isHidden(box)) continue;
          // A box at rest does what the others tell it, like any widget.
          if (!before.isMoving[box] && !which[box]) continue;
          final change = now.changeOf(box, before);
          if (change > 0.5) {
            mistakes.add('Box $box jumps by $change with its style in $step');
          }
        }
        scenes.last = now;
      }
      await tester.pump(const Duration(milliseconds: Story.milliseconds));
      if (tester.takeException() case final error?) {
        mistakes.add('$error in $step'.split('\n').first);
      }
      scenes.add(Scene(tester, story));
      if (!tester.binding.hasScheduledFrame && step > 700 ~/ 4) break;
    }

    // Each step has to be about as large as those next to it.
    for (int box = 0; box < story.depth; box++) {
      double step(int i) => i < 0 || i >= scenes.length - 1
          ? 0
          : scenes[i + 1].changeOf(box, scenes[i]);
      for (int i = 0; i < scenes.length - 1; i++) {
        final scene = scenes[i], next = scenes[i + 1];
        if (scene.isHidden(box) || next.isHidden(box)) continue;
        if (!scene.isMoving[box] && !next.isMoving[box]) continue;
        if (step(i) > max(6, 3 * max(step(i - 1), step(i + 1)))) {
          mistakes.add('Box $box jumps by ${step(i)} in $i');
        }
      }
    }

    // In the end, everything is where it would be without a way there.
    await tester.pump(const Duration(seconds: 2));
    await tester.pump(const Duration(seconds: 2));
    final end = Scene(tester, story);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(story.build());
    final fresh = Scene(tester, story);
    for (int box = 0; box < story.depth; box++) {
      if (!fresh.isHidden(box) && end.changeOf(box, fresh) > 0.02) {
        mistakes.add('Box $box is at ${end.rects[box]} in the end, and not at '
            '${fresh.rects[box]}');
      }
    }
    return mistakes;
  }

  final more = [for (int i = 0; i < stories; i++) first + i];
  // The first seeds of each kind are stories in which something once went
  // wrong.
  final all = <String, List<Story>>{
    'Boxes in each other never jump': [
      for (final seed in [11, 16, 50, 83, 99, 114, 162, ...more])
        Story(seed, isTogether: true),
      for (final seed in [320, 531, ...more]) Story(seed),
    ],
    'Boxes around a text never jump': [
      for (final seed in [180, 831, ...more])
        Story(seed, hasText: true, isTogether: true),
      for (final seed in more) Story(seed, hasText: true),
    ],
    'Boxes with something between them never jump': [
      for (final seed in [375, 718])
        Story(seed, between: Between.padding, isTogether: true),
      for (final seed in [46, 194, 232, 878])
        Story(seed, between: Between.padding),
      Story(101, between: Between.row, isTogether: true),
      for (final seed in [201, 268, 344])
        Story(seed, between: Between.column, isTogether: true),
      for (final seed in [465, 515]) Story(seed, between: Between.expanded),
      Story(83, between: Between.fixed, isTogether: true),
      for (final seed in [34, 63]) Story(seed, between: Between.fixed),
      for (final between in Between.values)
        for (final seed in more) Story(seed, between: between, isCalm: true),
    ],
    'Three boxes in each other never jump': [
      for (final seed in [114, 780]) Story(seed, depth: 3, isTogether: true),
      for (final seed in [147, 948, ...more])
        Story(seed, depth: 3, isTogether: true, isCalm: true),
      for (final seed in [7, 63, 89, ...more])
        Story(seed, depth: 3, isCalm: true),
    ],
  };
  for (final MapEntry(key: name, value: stories) in all.entries) {
    testWidgets(name, (tester) async {
      for (final story in stories) {
        expect(await tell(tester, story), isEmpty, reason: '$story');
      }
    });
  }

  // A box remembers where it was for each reason that somebody asks it for. That
  // can be long ago, and the box has got other room since then.
  for (final isAskedFirst in [false, true]) {
    testWidgets(
        'A box starts from where it is, not from where it was long ago'
        '${isAskedFirst ? ', if its parent asks first' : ''}', (tester) async {
      const inner = ValueKey('inner'), motion = StyleMotion.spring();
      Future<void> show(double room, {required double around, double? inside}) {
        final box = StyledContainer(
            key: inner,
            style: Style(padding: EdgeInsets.all(inside ?? 0), motion: motion));
        return tester.pumpWidget(page(StyledContainer(
            style: Style(padding: EdgeInsets.all(around), motion: motion),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              if (isAskedFirst)
                _AsksFirst(
                    child: ConstrainedBox(
                        constraints: BoxConstraints.loose(Size(room, 40)),
                        child: box))
              else
                SizedBox(width: room, height: 40, child: box),
            ]))));
      }

      double width() => tester.box(find.byKey(inner)).geometry.box.width;

      // The room gets wider while the box around it is on the way, and also
      // after that.
      await show(100, around: 5);
      for (double room = 100; room <= 280; room += 3) {
        await show(room, around: 9);
        await tester.wait(16);
      }
      await tester.pumpAndSettle();
      expect(width(), 280);

      // Then both boxes get another style.
      await show(280, around: 5, inside: 4);
      for (int i = 0; i < 40; i++) {
        expect(width(), 280, reason: '$i');
        await tester.wait(16);
      }
    });
  }

  // This used to stop everything for a frame each time, for example when a mouse
  // left a card that was just closing.
  testWidgets('If its color changes, a box still goes along with others in it',
      (tester) async {
    const spring = StyleMotion.spring();
    const colors = [Color(0xFF101010), Color(0xFF00AA00), Color(0xFFAA0000)];

    /// How high the box around the others is in each frame. It gets the next
    /// color in the frames of these [changes].
    Future<List<double>> heights(Set<int> changes,
        {bool isDeep = false}) async {
      int color = 0;
      bool isOpen = true;
      Widget page() {
        Style look([double space = 0]) => Style(
            width: 120,
            padding: EdgeInsets.all(space),
            color: colors[color % colors.length],
            textStyle: TextStyle(color: colors[(color + 1) % colors.length]),
            motion: spring);
        const content = StyledContainer(child: Text('Hello'));
        final closing = Column(mainAxisSize: MainAxisSize.min, children: [
          const SizedBox(width: 80, height: 40),
          StyledContainer(
            style: const Style(
                height: 160, motion: spring, hidden: Style(height: 0)),
            startsHidden: false,
            hidden: !isOpen,
            child: content,
          ),
        ]);
        return Directionality(
          textDirection: TextDirection.ltr,
          child: Align(
            alignment: Alignment.topLeft,
            child: StyledContainer(
              key: const ValueKey('around'),
              style: look(8),
              child: isDeep
                  ? StyledContainer(style: look(), child: closing)
                  : closing,
            ),
          ),
        );
      }

      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(page());
      final all = <double>[];
      for (int frame = 0; frame < 40; frame++) {
        if (frame == 6) isOpen = false;
        if (changes.contains(frame)) color++;
        await tester.pumpWidget(page(),
            duration: const Duration(milliseconds: 16));
        all.add(tester
            .box(find.byKey(const ValueKey('around')))
            .geometry
            .space
            .height);
      }
      return all;
    }

    for (final isDeep in [false, true]) {
      final calm = await heights(const {}, isDeep: isDeep);
      expect(calm.first, 216);
      expect(calm.last, closeTo(56, 1));
      for (final changes in const [
        {6},
        {10},
        {3, 6, 11},
        {9, 10, 11, 12, 20},
      ]) {
        final all = await heights(changes, isDeep: isDeep);
        for (final (frame, height) in all.indexed) {
          expect(height, closeTo(calm[frame], 0.01),
              reason: 'frame $frame, changes in $changes, isDeep: $isDeep');
        }
      }
    }
  });

  testWidgets('A box that appears without a motion can have others in it',
      (tester) async {
    await tester.pumpWidget(page(const StyledContainer(
      style: Style(
          width: 100,
          hidden: Style(width: 50, opacity: 0),
          motion: StyleMotion.none),
      child: StyledContainer(
        style: Style(padding: EdgeInsets.all(8)),
        child: StyledContainer(
            style: Style(height: 20), child: SizedBox(width: 10)),
      ),
    )));
    expect(tester.takeException(), isNull);
    expect(tester.getSize(find.byType(StyledContainer).first),
        const Size(100, 36));
  });

  testWidgets('They keep to the rules of Flutter in any widgets',
      (tester) async {
    const next = SizedBox(width: 10, height: 10);
    Widget line(Widget box) => Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [Flexible(child: box), const Text('kg')],
        );
    final parents = <Widget Function(Widget box)>[
      for (final between in Between.values.take(4)) between.around,
      line,
      (box) => IntrinsicHeight(child: line(box)),
      (box) => IntrinsicWidth(
          child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [box, next])),
      Between.fixed.around,
      (box) => ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 80, minHeight: 40),
          child: box),
    ];

    final mistakes = <String>{};
    late String story;
    final onError = FlutterError.onError;
    FlutterError.onError = (details) {
      final error = '${details.exception}';
      if (!error.contains('overflowed')) mistakes.add('$story: $error');
    };
    // A box that breaks a rule can also break everything after it.
    for (final seed in [
      // These were wrong once.
      ...[6058, 10407, 41884, 50997, 54568, 66714],
      for (int i = 0; i < 30 * stories; i++) first + i,
    ]) {
      if (mistakes.isNotEmpty) break;
      final random = Random(seed);
      Style style() => randomStyle(random, canClose: random.nextInt(4) == 0);
      Style styleWithStates() => style().copyWith(
            hidden: random.nextInt(3) == 0 ? style() : null,
            selected: random.nextInt(3) == 0 ? style() : null,
            motion: switch (random.nextInt(3)) {
              0 => StyleMotion.none,
              1 => const StyleMotion.spring(),
              _ => linear,
            },
          );
      final depth = 2 + random.nextInt(4);
      final around = [
        for (int i = 0; i < depth; i++) parents[random.nextInt(parents.length)],
      ];
      final styles = [for (int i = 0; i < depth; i++) styleWithStates()];
      final isInList = random.nextBool();
      bool isSelected = false;
      Widget build() {
        Widget child = const Text('Style');
        for (int i = depth - 1; i >= 0; i--) {
          child = around[i](StyledContainer(
              style: styles[i],
              states: {if (isSelected) WidgetState.selected},
              child: child));
        }
        return page(SizedBox(
            width: 210,
            height: 130,
            child: isInList ? SingleChildScrollView(child: child) : child));
      }

      for (int frame = 0; frame < 24; frame++) {
        story = 'Seed $seed, frame $frame';
        if (frame % 8 == 0) {
          if (frame > 0) styles[random.nextInt(depth)] = styleWithStates();
          isSelected = random.nextBool();
          await tester.pumpWidget(build());
        }
        await tester.pump(const Duration(milliseconds: 16));
      }
      await tester.pumpWidget(const SizedBox());
    }
    FlutterError.onError = onError;
    expect(mistakes, isEmpty);
  });

  testWidgets('Once they are at rest, it does not matter what was before',
      (tester) async {
    /// The boxes go from these styles to those of the [story].
    Future<List<Scene>> watch(Story story, List<Style> from) async {
      final to = story.styles;
      story.styles = from;
      await tester.pumpWidget(story.build());
      await tester.pump(const Duration(seconds: 2));
      await tester.pump(const Duration(seconds: 2));
      story.styles = to;
      await tester.pumpWidget(story.build());
      final scenes = [Scene(tester, story)];
      for (int i = 0; i < 40; i++) {
        await tester.pump(const Duration(milliseconds: 10));
        tester.takeException();
        scenes.add(Scene(tester, story));
      }
      return scenes;
    }

    for (final between in [Between.nothing, Between.padding, Between.column]) {
      for (int seed = first; seed < first + 4 * stories; seed++) {
        // A closed box remembers how large its content was.
        final story = Story(seed, between: between, depth: 3, canClose: false);
        await tester.pumpWidget(const SizedBox());
        await tester.pumpWidget(story.build());
        story.change(0);
        // They were somewhere else before, with something else in them.
        await tester.pumpWidget(story.build());
        await tester.pump(const Duration(seconds: 2));
        await tester.pump(const Duration(seconds: 2));
        story.content++;
        final from = [...story.styles];
        story.change(0);
        final after = await watch(story, from);
        await tester.pumpWidget(const SizedBox());
        final alone = await watch(story, from);
        for (final (i, scene) in after.indexed) {
          for (int box = 0; box < story.depth; box++) {
            expect(scene.changeOf(box, alone[i]), lessThan(0.02),
                reason: '$story, box $box, frame $i');
          }
        }
      }
    }
  });
}

/// Asks its child for a size, and then gives it exactly that.
class _AsksFirst extends SingleChildRenderObjectWidget {
  const _AsksFirst({super.child});

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderAsksFirst();
}

class _RenderAsksFirst extends RenderProxyBox {
  @override
  void performLayout() {
    size = child!.getDryLayout(constraints);
    child!.layout(BoxConstraints.tight(size));
  }
}
