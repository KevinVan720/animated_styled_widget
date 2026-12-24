@TestOn('vm')
library;

import 'package:animated_styled_widget/animated_styled_widget.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/all_properties.dart';
import 'support/drawn_picture.dart';
import 'support/drawn_text.dart';
import 'support/painters.dart';
import 'support/pictures.dart';
import 'support/pixels.dart';

const yellow = Color(0xFFFFCC00), white = Color(0xFFFFFFFF);
const size = Size(110, 90);

/// Six steps to the next style.
const motion =
    StyleMotion.curve(Duration(milliseconds: 600), Curves.easeInOutCubic);

const words = DrawnText('Two lines of text');

/// Seven moments of a box: with its first style, and on the way through the
/// others.
///
/// It gets the next style each time it has arrived, or after [steps].
Future<Map<String, Pixels>> film(
    WidgetTester tester, String name, List<Style> styles,
    {Widget? child = words, int steps = 6}) async {
  final images = <String, Pixels>{};
  Widget box(Style style) => StyledContainer(
      style: const Style(motion: motion).merge(style), child: child);

  await tester.pumpWidget(const SizedBox());
  images['$name, 0'] = await pixelsOf(tester, box(styles.first), size: size);
  for (int i = 1; i <= 6; i++) {
    if ((i - 1) % steps == 0) {
      await pixelsOf(tester, box(styles[(i - 1) ~/ steps + 1]), size: size);
    }
    await tester.pump(const Duration(milliseconds: 100));
    images['$name, $i'] = await pixelsNow(tester);
  }
  return images;
}

void main() {
  testWidgets('each property', (tester) async {
    final photo = await _photo(tester);
    const base = Style(
        width: 66,
        height: 46,
        padding: EdgeInsets.all(5),
        color: yellow,
        textStyle: TextStyle(fontSize: 9, color: red),
        motion: StyleMotion.none);
    final styles = {
      ...allProperties,
      'image': (
        Style(image: DecorationImage(image: photo)),
        Style(image: DecorationImage(image: photo, fit: BoxFit.cover)),
      ),
      'painter': const (Style(painter: Brackets()), Style(painter: Stripes(4))),
      'backdropBlur': const (
        Style(color: Color(0x44FFFFFF), backdropBlur: 2),
        Style(color: Color(0x44FFFFFF), backdropBlur: 6)
      ),
      'clipBehavior': const (
        Style(shape: StadiumBorder(), padding: EdgeInsets.zero),
        Style(
            shape: StadiumBorder(),
            padding: EdgeInsets.zero,
            clipBehavior: Clip.antiAlias)
      ),
    }
      ..remove('mouseCursor')
      ..remove('motion');
    const isSize = {'width', 'height', 'maxWidth', 'maxHeight'};
    await expectPicture(
        tester,
        'properties',
        {
          for (final MapEntry(key: name, value: (first, second))
              in styles.entries)
            for (final (i, style) in [first, second].indexed)
              '$name ${i + 1}': await pixelsOf(
                  tester,
                  StyledContainer(
                    key: UniqueKey(),
                    style: isSize.contains(name)
                        ? base.merge(style).copyWith(padding: EdgeInsets.zero)
                        : base.merge(style),
                    child: words,
                  ),
                  size: size),
        },
        columns: 8);
  });

  testWidgets('changes', (tester) async {
    final photo = await _photo(tester);
    const card = Style(
      padding: EdgeInsets.all(8),
      color: yellow,
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(8))),
      textStyle: TextStyle(fontSize: 10, color: blue),
    );
    const square = Style(width: 60, height: 60);
    const lift = [
      BoxShadow(color: Color(0x66000000), offset: Offset(0, 5), blurRadius: 5)
    ];
    await expectPicture(tester, 'changes', {
      ...await film(tester, 'the size of the content', [
        card,
        card.copyWith(
            maxWidth: 60, padding: const EdgeInsets.fromLTRB(4, 16, 4, 4))
      ]),
      ...await film(
          tester,
          'to a fixed size and back',
          [
            card,
            card.copyWith(
                width: 90, height: 70, childAlignment: Alignment.center),
            card,
          ],
          steps: 3),
      ...await film(tester, 'larger text', [
        card,
        card.copyWith(
            textStyle: const TextStyle(
                fontSize: 13, color: red, letterSpacing: 1, height: 1.3))
      ]),
      ...await film(
          tester,
          'another shape',
          [
            square.copyWith(color: yellow, shape: const CircleBorder()),
            square.copyWith(
                color: red, shape: const StarShapeBorder(corners: 5))
          ],
          child: null),
      ...await film(
          tester,
          'borders and shadows',
          [
            square.copyWith(
                color: white,
                side: const BorderSide(color: blue, width: 2),
                shadows: lift),
            square.copyWith(
                color: white,
                shape: const BubbleShapeBorder(cornerRadius: 12),
                side: const BorderSide(color: red, width: 8),
                insetShadows: const [
                  BoxShadow(color: Color(0x88000000), blurRadius: 9)
                ],
                outline: const BorderSide(color: yellow, width: 4))
          ],
          child: null),
      ...await film(
          tester,
          'fills',
          [
            square.copyWith(color: blue),
            square.copyWith(gradient: lines),
            square.copyWith(
                gradient: const SweepGradient(colors: [yellow, red, yellow])),
          ],
          steps: 3,
          child: null),
      ...await film(
          tester,
          'pictures',
          [
            square.copyWith(image: DecorationImage(image: photo)),
            square.copyWith(color: yellow, shape: const StadiumBorder()),
          ],
          child: null),
      ...await film(tester, 'moved', [
        card,
        card.copyWith(offset: const Offset(-10, 14), turns: -0.1, scale: 0.7)
      ]),
      ...await film(
          tester,
          'cut off',
          [
            square.copyWith(color: yellow, shape: const CircleBorder()),
            square.copyWith(
                color: yellow,
                shape: const CircleBorder(),
                clipBehavior: Clip.antiAlias)
          ],
          child: _tooLarge),
      ...await film(tester, 'closed', [
        card.copyWith(shadows: lift),
        card.copyWith(shadows: lift, height: 0),
      ]),
      ...await film(
          tester,
          'other drawings',
          [
            square.copyWith(painter: const Brackets()),
            square.copyWith(color: yellow, painter: const Stripes(6)),
          ],
          child: null),
      ...await film(
          tester,
          'glass',
          [
            square.copyWith(shape: const CircleBorder(), backdropBlur: 0),
            square.copyWith(
                shape: const CircleBorder(),
                backdropBlur: 5,
                color: const Color(0x44FFFFFF)),
          ],
          child: null),
      ...await film(
          tester,
          'springs',
          [
            square.copyWith(color: yellow, width: 20),
            square.copyWith(
                color: red,
                width: 80,
                motion: const StyleMotion.spring(
                    duration: Duration(milliseconds: 250), bounce: 0.6)),
          ],
          child: null),
    });
  });
}

const _tooLarge = OverflowBox(
    minWidth: 0,
    minHeight: 0,
    maxWidth: 80,
    maxHeight: 20,
    child: SizedBox(
        width: 80, height: 20, child: ColoredBox(color: Color(0xAA0044CC))));

/// Mountains and the sun.
Future<DrawnPicture> _photo(WidgetTester tester) => DrawnPicture.create(
    tester,
    40,
    30,
    (canvas) => canvas
      ..drawPaint(Paint()..color = const Color(0xFF99CCEE))
      ..drawCircle(const Offset(30, 10), 5, Paint()..color = yellow)
      ..drawPath(
          Path()
            ..moveTo(0, 30)
            ..lineTo(16, 8)
            ..lineTo(28, 24)
            ..lineTo(34, 18)
            ..lineTo(40, 30),
          Paint()..color = const Color(0xFF118844)));
