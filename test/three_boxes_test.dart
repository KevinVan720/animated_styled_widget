import 'dart:math';

import 'package:animated_styled_widget/animated_styled_widget.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'boxes_in_menus_test.dart' show Around, along, jumpIn;
import 'support/box.dart';
import 'support/marker.dart';

/// How many films there are in each direction. More of them find more:
///
/// flutter test test/three_boxes_test.dart --dart-define=films=2000
const films = int.fromEnvironment('films', defaultValue: 100);

/// The seed of the first film.
const first = int.fromEnvironment('first');

/// Films in which a box has once jumped, although none did in the first 100, and
/// how many boxes there are in them.
const known = [
  // The innermost box starts to move. For the others, that isn't new content.
  (842, 3),
  // A box is where it moves to, but its style isn't there yet.
  (969, 3),
  // There was no space for the height of the content before.
  (1038, 3),
  // An answer to the parent has to start from another place.
  (1390, 3),
  // A parent had given a box less than it asked for.
  (2662, 3),
  // A box has to say how much larger it still gets, with what is in it.
  (2049, 3),
  // It also has to say that what is in it still moves, if it doesn't.
  (2858, 3),
  // The box around one lays it out more than once, each time in another room.
  (1795, 5),
  // It is laid out once more in the end, but doesn't go on from there.
  (5028, 5),
  // In the first frame, a box doesn't know yet how large it will be.
  (3457, 5),
  // What is in it can still get smaller, but not from where it already is.
  (3620, 5),
];

/// Films so many [boxes] in each other that get other styles, also while they
/// still move, and says which of them jumps by more than 3 pixels, and in which
/// frame. It is always the same film for a [seed].
Future<List<String>> findJumps(
    WidgetTester tester, int seed, int boxes, Axis axis) async {
  final random = Random(seed);
  T any<T>(List<T> values) => values[random.nextInt(values.length)];
  List<T> each<T>(T Function() make) => List.generate(boxes, (_) => make());

  // From the outside to the inside, and what is around each of them. A parent
  // with a limit isn't one of these, because a box can reach that in a single
  // frame.
  final around = each(() => any(const [
        Around.nothing, Around.padding, Around.menu, Around.column, //
        Around.asks, Around.asks,
      ]));
  final motions = each(() => any(const [400, 240]));
  final alignments = each(() => any(const [null, Alignment.topLeft]));
  final next = any(const [0.0, 60.0]);
  final content = Marker(Size.square(any(const [30, 80])));

  double? anyLength() => any(const [null, 40, 100, 170, double.infinity]);
  double anyPadding() => any(const [0, 0, 10]);
  final lengths = each(anyLength), paddings = each(anyPadding);

  Widget box(int index, Widget child) => StyledContainer(
      key: ValueKey(index),
      style: Style(
          width: axis == Axis.horizontal ? lengths[index] : null,
          height: axis == Axis.vertical ? lengths[index] : null,
          padding: along(axis, paddings[index]),
          childAlignment: alignments[index],
          motion: StyleMotion.curve(
              Duration(milliseconds: motions[index]), Curves.linear)),
      child: child);
  Widget build() {
    Widget all = content;
    for (int i = boxes - 1; i > 0; i--) {
      all = around[i].build(box(i, all), axis: axis, next: next);
    }
    return page(ConstrainedBox(
        constraints: BoxConstraints.loose(const Size.square(300)),
        child: box(0, all)));
  }

  final frames = each(() => <double>[]);
  await tester.pumpWidget(const SizedBox());
  for (int scene = 0; scene < 4; scene++) {
    for (int i = 0; scene > 0 && i < boxes; i++) {
      if (random.nextInt(2) == 0) lengths[i] = anyLength();
      if (random.nextInt(4) == 0) paddings[i] = anyPadding();
    }
    // This takes no time, so it doesn't move anything.
    await tester.pumpWidget(build(), duration: Duration.zero);
    final count = switch (scene) {
      0 => 1,
      3 => 56,
      _ => any(const [5, 16, 33, 57]),
    };
    for (int frame = 0; frame < count; frame++) {
      if (frame > 0) await tester.wait(8);
      for (int i = 0; i < boxes; i++) {
        final size = tester.box(find.byKey(ValueKey(i))).geometry.box.size;
        frames[i].add(axis == Axis.horizontal ? size.width : size.height);
      }
    }
  }
  // Content that had no width gets all of it at once. It would break into
  // single letters on the way.
  Set<int> cutsIn(List<double> lengths) => {
        if (axis == Axis.horizontal)
          for (final (frame, length) in lengths.indexed)
            if (length == 0) frame,
      };
  return [
    for (final (i, lengths) in frames.indexed)
      if (jumpIn(lengths,
              around: i == 0 ? null : frames[i - 1], cuts: cutsIn(lengths))
          case (final jump, final frame) when jump > 3)
        '$seed: ${jump.toStringAsFixed(1)}, frame $frame, box $i',
  ];
}

void main() {
  for (final axis in Axis.values) {
    testWidgets('Three boxes in each other never jump ($axis)', (tester) async {
      final all = [for (int i = 0; i < films; i++) (first + i, 3), ...known];
      final jumps = <String>[];
      // If a box gets very narrow, a column in it can be too low for its
      // content. That is as it should be.
      final report = FlutterError.onError!;
      FlutterError.onError = (details) {
        if (!'${details.exception}'.contains('overflowed')) report(details);
      };
      for (final (seed, boxes) in all) {
        jumps.addAll(await findJumps(tester, seed, boxes, axis));
      }
      FlutterError.onError = report;
      expect(jumps.join('\n'), isEmpty, reason: '${jumps.length} jumps');
    });
  }
}
