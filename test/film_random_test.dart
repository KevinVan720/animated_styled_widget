@TestOn('vm')
library;

import 'dart:math';

import 'package:animated_styled_widget/animated_styled_widget.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/film.dart';
import 'support/random_style.dart';

/// How many films there are of each kind. More of them find more:
///
/// flutter test test/film_random_test.dart --dart-define=films=200
const films = int.fromEnvironment('films', defaultValue: 6);

/// The seed of the first film.
const first = int.fromEnvironment('first');

/// If this is a folder, the frames around the largest step of each film are
/// saved there.
const pictures = String.fromEnvironment('pictures');

const even = StyleMotion.curve(Duration(milliseconds: 400), Curves.linear);
const spring =
    StyleMotion.spring(duration: Duration(milliseconds: 400), bounce: 0.3);

/// Another thing next to the box, which must not jump either.
const neighbor = ColoredBox(
    color: Color(0xFF118844), child: SizedBox(width: 12, height: 12));

/// Words that break into lines. They can't move smoothly from one line to
/// another, so nobody sees them. This is about the box around them.
const words =
    Opacity(opacity: 0, child: Text('Some words that break into lines'));

/// A style for a box that is as high as the [words] in it.
Style styleAroundWords(Random random) {
  T any<T>(List<T> values) => values[random.nextInt(values.length)];
  return Style(
    width: any([90, 130, 170, 200]),
    padding: EdgeInsets.all(any([0, 8, 20])),
    color: any(const [Color(0xFFCC2200), Color(0xFF0044CC)]),
    textStyle: any(const [
      TextStyle(fontSize: 11, color: Color(0xFFFFFFFF)),
      TextStyle(fontSize: 18, color: Color(0xFFFFFFFF)),
      TextStyle(fontWeight: FontWeight.w900),
      TextStyle(fontStyle: FontStyle.italic, letterSpacing: 1),
    ]),
  );
}

/// Any styles and keyframes for one film.
class Script {
  Script(this.kind, this.seed) {
    final random = Random(seed);
    Style any() => randomStyle(random, canClose: random.nextInt(4) == 0);
    final motion = Style(motion: seed % 3 == 2 ? spring : even);
    // Always in the same order, so that a seed always gives the same film.
    interruption = 4 + random.nextInt(16);
    isTall = random.nextBool();
    outer = [for (int i = 0; i < 3; i++) motion.merge(any())];
    inner = [for (int i = 0; i < 3; i++) motion.merge(any())];
    keyframes = Keyframes([
      const Style(),
      for (int i = 0; i < 1 + seed % 3; i++) any(),
      const Style(),
    ],
        timeline: const StyleTimeline.time(Duration(milliseconds: 480)),
        curve: Curves.linear);
    innermost = [for (int i = 0; i < 3; i++) motion.merge(any())];
    several = [
      for (int i = 0; i < 3; i++)
        Keyframes([
          const Style(),
          for (int j = 0; j < 1 + random.nextInt(2); j++) any(),
          const Style(),
        ], curve: Curves.linear)
    ];
    aroundWords = [
      for (int i = 0; i < 3; i++) motion.merge(styleAroundWords(random)),
    ];
  }

  final String kind;
  final int seed;

  /// Whether the box gets the third style while it still moves to the second,
  /// and in which frame.
  bool get isInterrupted => seed.isOdd || kind.contains('again');
  late final int interruption;

  late final bool isTall;
  late final List<Style> outer, inner, innermost;
  late final Keyframes keyframes;
  late final List<Keyframes> several;
  late final List<Style> aroundWords;

  Widget build(int step) => KeyedSubtree(
        key: ValueKey('$kind $seed'),
        child: _build(step),
      );

  Widget _build(int step) {
    final style = outer[step];
    const text = Text('Style');
    final box = StyledContainer(style: style, child: text);
    return switch (kind) {
      'on its own' => box,
      'in another one' => StyledContainer(
          style: style,
          child: StyledContainer(style: inner[step], child: text)),
      'in two others' => StyledContainer(
          style: style,
          child: StyledContainer(
              style: inner[step],
              child: StyledContainer(style: innermost[step], child: text))),
      'with another text' => StyledContainer(
          style: style,
          child: Text(const ['Style', 'A longer text', 'Ok'][step])),
      'that appears' => step == 0
          ? const Text('')
          : StyledContainer(
              style: outer[0].copyWith(hidden: outer[1]),
              hidden: step == 2,
              child: text),
      'with keyframes' => StyledContainer(
          style: outer[step ~/ 2],
          animations: [
            keyframes.copyWith(trigger: StyleTrigger.change(step == 0))
          ],
          child: text),
      'with keyframes that start again' => StyledContainer(
          style: outer[0],
          animations: [keyframes.copyWith(trigger: StyleTrigger.change(step))],
          child: text),
      'with lines that break' =>
        StyledContainer(style: aroundWords[step], child: words),
      'with lines that break and keyframes' => StyledContainer(
          style: aroundWords[step ~/ 2],
          animations: [
            Keyframes([const Style(), aroundWords[1], const Style()],
                trigger: StyleTrigger.change(step == 0),
                timeline: keyframes.timeline,
                curve: Curves.linear),
          ],
          child: words),
      'with several animations' => StyledContainer(
          style: outer[step ~/ 2],
          value: step == 0 ? 0 : 1,
          animations: [
            several[0].copyWith(
                trigger: StyleTrigger.change(step == 0),
                timeline:
                    const StyleTimeline.time(Duration(milliseconds: 480))),
            several[1].copyWith(
                trigger: StyleTrigger.change(step),
                timeline: const StyleTimeline.repeat(
                    Duration(milliseconds: 640),
                    reverse: true)),
            several[2].copyWith(timeline: const StyleTimeline.value()),
          ],
          child: text),
      'with other animations' => StyledContainer(
          style: outer[0],
          animations: [
            for (final (i, keyframes) in several.indexed)
              // One comes, one goes, and one changes.
              if (step > 0 && i != step % 3)
                keyframes.copyWith(
                    frames: i == 0 && step == 2 ? several[1].frames : null,
                    timeline: StyleTimeline.repeat(
                        Duration(milliseconds: 480 + 160 * i))),
          ],
          child: text),
      'from right to left' =>
        Directionality(textDirection: TextDirection.rtl, child: box),
      'next to others' => Flex(
          direction: isTall ? Axis.vertical : Axis.horizontal,
          mainAxisSize: MainAxisSize.min,
          children: [
            box,
            neighbor,
            Flexible(
                child: StyledContainer(
                    style: inner[step], child: const Text('Ok'))),
          ],
        ),
      // It asks the box how large it wants to be.
      'in IntrinsicWidth or IntrinsicHeight' => isTall
          ? OverflowBox(
              maxHeight: 400,
              child: IntrinsicWidth(
                child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [box, neighbor]),
              ))
          : IntrinsicHeight(
              child: Row(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [box, neighbor]),
            ),
      _ => throw ArgumentError(kind),
    };
  }
}

void main() {
  for (final kind in const [
    'on its own', 'in another one', 'in two others', 'with another text', //
    'that appears', 'with keyframes', 'with keyframes that start again',
    'with lines that break', 'with lines that break and keyframes', //
    'with several animations', 'with other animations', 'from right to left',
    'next to others', 'in IntrinsicWidth or IntrinsicHeight',
  ]) {
    testWidgets('A box $kind never jumps', (tester) async {
      await loadFonts(tester);
      final rows = <(Film, List<int>)>[], jumps = <String>[];
      for (int seed = first; seed < first + films; seed++) {
        final script = Script(kind, seed);
        Film result = await film(
          tester,
          script.build,
          steps: {0: 1, if (script.isInterrupted) script.interruption: 2},
          frames: script.isInterrupted ? 46 : 34,
          size: const Size(210, 130),
        );
        expect(tester.takeException(), isNull, reason: 'Seed $seed');
        if (kind == 'that appears') {
          // It isn't there in the first picture.
          result = Film(result.frames.sublist(1), result.images.sublist(1));
        }
        final (jump, at) = result.jump;
        if (jump > 3) {
          jumps
              .add('Seed $seed, frame $at: ${jump.toStringAsFixed(1)} times as '
                  'much as in the frames around it');
        }
        rows.add((result, [0, for (int i = -3; i < 3; i++) at + i, 99]));
      }
      if (pictures.isNotEmpty) {
        await saveSheet(tester, '$pictures/$kind $first.png', rows);
      }
      expect(jumps, isEmpty);
    });
  }
}
