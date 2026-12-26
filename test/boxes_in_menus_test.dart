import 'dart:math';

import 'package:animated_styled_widget/animated_styled_widget.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/box.dart';
import 'support/marker.dart';

/// How many films there are in each direction. More of them find more:
///
/// flutter test test/boxes_in_menus_test.dart --dart-define=films=2000
const films = int.fromEnvironment('films', defaultValue: 100);

/// The seed of the first film.
const first = int.fromEnvironment('first');

/// What is around a box. Most of these widgets first ask how large it wants to
/// be, and then give it that.
enum Around {
  nothing,
  asks,
  padding,
  limit,
  menu,
  column;

  /// The [box] in there, with something next to it that is as long as [next].
  Widget build(Widget box, {required Axis axis, required double next}) {
    final isWide = axis == Axis.horizontal;
    Widget ask(Widget child) =>
        isWide ? IntrinsicWidth(child: child) : IntrinsicHeight(child: child);
    Widget line(CrossAxisAlignment alignment) => Flex(
          direction: flipAxis(axis),
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: alignment,
          children: [
            box,
            SizedBox(width: isWide ? next : 20, height: isWide ? 20 : next),
          ],
        );
    return switch (this) {
      nothing => box,
      asks => ask(box),
      padding =>
        ask(Padding(padding: along(axis, next == 0 ? 4 : 12), child: box)),
      limit => ConstrainedBox(
          constraints: isWide
              ? BoxConstraints(maxWidth: next == 0 ? 70 : 90)
              : BoxConstraints(maxHeight: next == 0 ? 70 : 90),
          child: ask(box)),
      menu => ask(line(CrossAxisAlignment.stretch)),
      column => line(CrossAxisAlignment.start),
    };
  }
}

EdgeInsets along(Axis axis, double padding) => axis == Axis.horizontal
    ? EdgeInsets.symmetric(horizontal: padding)
    : EdgeInsets.symmetric(vertical: padding);

/// What everything is like for some frames. All other numbers are lengths in
/// the direction that a film is about.
class Scene {
  const Scene(
    this.frames, {
    this.room,
    this.around = 0,
    this.length,
    this.padding = 0,
    this.inner,
    this.next = 0,
    this.content = 30,
  });

  final int frames;

  /// How large the box around everything is, if there is one, and its padding.
  final double? room;
  final double around;

  /// How large the outer box is, and its padding.
  final double? length;
  final double padding;

  /// How large the inner box is.
  final double? inner;

  /// How large what is next to a box is, and what is in the inner one.
  final double next, content;
}

/// Boxes in each other that get another style several times, also while they
/// still move.
class Film {
  const Film({
    required this.outside,
    required this.inside,
    required this.motions,
    this.isAligned = true,
    this.hasRoom = true,
    required this.scenes,
  });

  /// Any film. It is always the same one for a [seed]. The content stays as it
  /// is, unless it [isRenewed].
  factory Film.any(int seed, {bool isRenewed = false}) {
    final random = Random(seed);
    T any<T>(List<T> values) => values[random.nextInt(values.length)];

    final outside = any(Around.values), inside = any(Around.values);
    final motions = [
      for (int i = 0; i < 3; i++) any(const [400, 400, 240]),
    ];
    double next = any(const [0, 60]), content = any(const [30, 80]);
    final isAligned = random.nextInt(3) > 0, hasRoom = random.nextInt(4) > 0;

    double around = 0, padding = 0;
    double? length, inner = 50;
    // Only some of this changes at a time.
    Scene nextScene(int index) {
      if (random.nextInt(3) == 0) around = any(const [0, 20]);
      if (random.nextInt(2) == 0) {
        length = any(const [null, null, 170, 240, double.infinity]);
      }
      if (random.nextInt(3) == 0) padding = any(const [0, 10]);
      if (random.nextInt(2) == 0) {
        inner = any(const [null, 50, 120, double.infinity]);
      }
      if (isRenewed && random.nextInt(2) == 0) {
        content = any(const [30, 60, 80]);
        next = any(const [0, 60]);
      }
      return Scene(
          switch (index) {
            0 => 1,
            3 => 56,
            _ => any(const [5, 16, 33, 57]),
          },
          around: around,
          length: length,
          padding: padding,
          inner: inner,
          next: next,
          content: content);
    }

    return Film(
      outside: outside,
      inside: inside,
      motions: motions,
      isAligned: isAligned,
      hasRoom: hasRoom,
      scenes: [for (int i = 0; i < 4; i++) nextScene(i)],
    );
  }

  /// What is around the outer box, and around the inner one.
  final Around outside, inside;

  /// How many milliseconds each box takes, from the outside to the inside.
  final List<int> motions;

  /// Whether what is in the outer box can be smaller than that.
  final bool isAligned;

  /// Whether there is one more box around everything.
  final bool hasRoom;

  final List<Scene> scenes;

  static const outer = Key('outer'), inner = Key('inner');

  Widget build(Scene now, Axis axis) {
    Style style(double? length, double padding, int time) => Style(
        width: axis == Axis.horizontal ? length : null,
        height: axis == Axis.vertical ? length : null,
        padding: along(axis, padding),
        motion: time == 0
            ? StyleMotion.none
            : StyleMotion.curve(Duration(milliseconds: time), Curves.linear));
    const topLeft = Style(childAlignment: Alignment.topLeft);
    Widget box = StyledContainer(
        key: inner,
        style: style(now.inner, 0, motions[2]),
        child: Marker(Size.square(now.content)));
    box = StyledContainer(
        key: outer,
        style: style(now.length, now.padding, motions[1])
            .merge(isAligned ? topLeft : const Style()),
        child: inside.build(box, axis: axis, next: now.next));
    box = outside.build(box, axis: axis, next: now.next);
    if (hasRoom) {
      box = StyledContainer(
          style: style(now.room, now.around, motions[0]).merge(topLeft),
          child: box);
    }
    return page(ConstrainedBox(
        constraints: BoxConstraints.loose(const Size.square(300)), child: box));
  }

  /// How long both boxes are in each frame.
  Future<(List<double> outer, List<double> inner)> watch(
      WidgetTester tester, Axis axis) async {
    await tester.pumpWidget(const SizedBox());
    final frames = (<double>[], <double>[]);
    double of(Key key) {
      final size = tester.box(find.byKey(key)).geometry.box.size;
      return axis == Axis.horizontal ? size.width : size.height;
    }

    for (final now in scenes) {
      // This takes no time, so it doesn't move anything.
      await tester.pumpWidget(build(now, axis), duration: Duration.zero);
      for (int i = 0; i < now.frames; i++) {
        if (i > 0) await tester.wait(8);
        frames.$1.add(of(outer));
        frames.$2.add(of(inner));
      }
    }
    return frames;
  }

  /// Every box that jumps, how far it does that, and the frame before it.
  Future<List<String>> findMistakes(WidgetTester tester, Axis axis) async {
    final (outer, inner) = await watch(tester, axis);
    // Other content appears in its own size at once. If a box doesn't move, it
    // is as large as that needs at once, too.
    final cuts = <int>{};
    int frame = 0;
    for (final (index, Scene(:next, :content, :frames)) in scenes.indexed) {
      frame += frames;
      final after = scenes.elementAtOrNull(index + 1);
      if (after?.next != next || after?.content != content) cuts.add(frame - 1);
    }
    // If a parent limits a box, it can reach that limit in a single frame. This
    // is as far as the fastest one gets then.
    final most = outside == Around.limit || inside == Around.limit ? 8.0 : 2.0;
    return [
      for (final (name, (jump, frame)) in [
        ('outer', jumpIn(outer, cuts: cuts)),
        ('inner', jumpIn(inner, around: outer, cuts: cuts)),
      ])
        if (jump > most) '${jump.toStringAsFixed(1)}, frame $frame, $name',
    ];
  }
}

/// The largest jump in these [lengths], and the frame before it. This is how
/// much more a box moves than in the frame before and in the one after that,
/// and more than the box [around] it. It doesn't count after a frame in [cuts].
(double jump, int frame) jumpIn(List<double> lengths,
    {List<double>? around, required Set<int> cuts}) {
  List<double> steps(List<double> lengths) =>
      [for (int i = 1; i < lengths.length; i++) lengths[i] - lengths[i - 1]];
  final own = steps(lengths);
  final others = around == null ? null : steps(around);
  (double, int) largest = (0, 0);
  for (final (frame, step) in own.indexed) {
    if (cuts.contains(frame)) continue;
    double usual = 0;
    for (int i = max(0, frame - 1); i <= frame + 1 && i < own.length; i++) {
      if (i != frame && own[i] * step > 0) usual = max(usual, own[i].abs());
      if (others != null) usual = max(usual, others[i].abs());
    }
    if (step.abs() - usual > largest.$1) largest = (step.abs() - usual, frame);
  }
  return largest;
}

/// Films in which a box has once jumped, although none did in the first 100
/// films. Each of them needs something else.
const known = [
  // The padding of a box gets smaller while its content gets larger.
  Film(
    outside: Around.asks,
    inside: Around.nothing,
    motions: [200, 200, 200],
    scenes: [
      Scene(1, padding: 10, inner: 50, next: 60),
      Scene(4, padding: 10, inner: double.infinity, next: 60),
      Scene(65, around: 20, inner: 120, next: 60),
    ],
  ),
  // A box is at its goal, but has to be larger because it has asked for that.
  Film(
    outside: Around.menu,
    inside: Around.padding,
    motions: [200, 200, 60],
    isAligned: false,
    scenes: [
      Scene(1, length: 40, inner: double.infinity, next: 60),
      Scene(31, length: 100, inner: 120, next: 60),
      Scene(16, around: 20, next: 60),
      Scene(34, around: 20, inner: 50),
    ],
  ),
  // A menu asks only once, for the least width and for the largest one.
  Film(
    outside: Around.menu,
    inside: Around.padding,
    motions: [200, 200, 200],
    isAligned: false,
    scenes: [
      Scene(1, around: 20, next: 60),
      Scene(4, around: 20, length: 170, next: 60),
      Scene(9, around: 20, next: 60),
      Scene(56, around: 20, inner: double.infinity, next: 60),
    ],
  ),
  // A box takes all that it should have in the end, but there is more yet.
  Film(
    outside: Around.padding,
    inside: Around.column,
    motions: [200, 200, 60],
    scenes: [
      Scene(1, length: 240, inner: 50, content: 80),
      Scene(9,
          around: 20,
          length: double.infinity,
          padding: 10,
          inner: double.infinity,
          content: 80),
      Scene(4, around: 20, inner: double.infinity, content: 80),
      Scene(34, length: 170, inner: double.infinity, content: 80),
    ],
  ),
  // A box is there, so the one in it is asked for another reason.
  Film(
    outside: Around.limit,
    inside: Around.nothing,
    motions: [200, 60, 60],
    hasRoom: false,
    scenes: [
      Scene(1, length: 40, inner: 120, next: 60),
      Scene(16, length: double.infinity, padding: 10, inner: 120),
      Scene(9, padding: 10, inner: 120, next: 60),
      Scene(34, padding: 10, inner: double.infinity, next: 60),
    ],
  ),
  // A box fills everything, and gets smaller when there is less of it.
  Film(
    outside: Around.nothing,
    inside: Around.column,
    motions: [60, 200, 200],
    isAligned: false,
    scenes: [
      Scene(1, padding: 10, content: 80),
      Scene(66, padding: 10, inner: double.infinity, content: 80),
      Scene(56, room: 170, padding: 10, content: 80),
    ],
  ),
  // A box has a limit, and what is in it wants to get larger than that.
  Film(
    outside: Around.nothing,
    inside: Around.menu,
    motions: [60, 200, 60],
    isAligned: false,
    scenes: [
      Scene(1, room: 240, around: 20, padding: 10, inner: 50),
      Scene(16, room: 240, around: 20, padding: 10, inner: double.infinity),
      Scene(57,
          room: double.infinity,
          around: 20,
          padding: 10,
          inner: double.infinity),
      Scene(56, room: 170, around: 20, padding: 10, inner: 120),
    ],
  ),
];

/// This one is only about the width. Something that needs to be higher is so at
/// once.
const knownWide = Film(
  outside: Around.column,
  inside: Around.padding,
  motions: [0, 200, 60],
  isAligned: false,
  scenes: [
    Scene(1, padding: 10, inner: double.infinity, next: 60),
    Scene(31, length: 40, padding: 10, inner: 50, next: 60),
    Scene(9, padding: 10, inner: 50, next: 60),
    Scene(34, padding: 10, next: 60),
  ],
);

void main() {
  for (final axis in Axis.values) {
    Future<void> expectNoJumps(
        WidgetTester tester, Map<Object, Film> films) async {
      final mistakes = [
        for (final MapEntry(key: name, value: film) in films.entries)
          for (final mistake in await film.findMistakes(tester, axis))
            '$name: $mistake',
      ];
      expect(mistakes.join('\n'), isEmpty,
          reason: '${mistakes.length} mistakes');
    }

    final seeds = [for (int i = 0; i < films; i++) first + i];

    testWidgets(
        'Boxes in menus never jump, whatever style they get ($axis)',
        (tester) => expectNoJumps(
            tester, {for (final seed in seeds) seed: Film.any(seed)}));

    testWidgets(
        'They only jump when their content does ($axis)',
        (tester) => expectNoJumps(tester, {
              for (final seed in seeds) seed: Film.any(seed, isRenewed: true),
            }));

    testWidgets(
        'They did in some of these films before ($axis)',
        (tester) => expectNoJumps(tester, {
              for (final seed in [5, 940, 980, 1509, 1627, 2136, 8343, 8750])
                seed: Film.any(seed),
              for (final seed in [560, 5716, 6326, 8126, 31411])
                'new $seed': Film.any(seed, isRenewed: true),
              for (final (index, film) in known.indexed) 'known $index': film,
              if (axis == Axis.horizontal) 'known wide': knownWide,
            }));
  }
}
