import 'dart:convert';
import 'dart:math';

import 'package:animated_styled_widget/animated_styled_widget.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/all_properties.dart';
import 'support/saved_by_0.5.dart';

/// The style after it was saved to a file and read from it again.
Style saved(Style style) =>
    Style.fromJson(jsonDecode(jsonEncode(style.toJson())) as Map);

Matcher throwsNoPixels(String text) => throwsA(isFormatException.having(
    (error) => error.message,
    'message',
    allOf(contains(text), contains('only knows pixels'))));

/// Every copy of the [json] in which one number is the [mistake] instead.
Iterable<Object?> damaged(Object? json, Object mistake) sync* {
  switch (json) {
    case num():
      yield mistake;
    case Map():
      for (final key in json.keys) {
        for (final value in damaged(json[key], mistake)) {
          yield {...json, key: value};
        }
      }
    case List():
      for (final (index, item) in json.indexed) {
        for (final value in damaged(item, mistake)) {
          yield [...json]..[index] = value;
        }
      }
  }
}

void main() {
  group('A saved style is the same as before', () {
    for (final MapEntry(key: name, value: (a, b))
        in {...allProperties, ...allStates}.entries) {
      test(name, () {
        for (final style in [a, b]) {
          expect(saved(style), name == 'painter' ? const Style() : style);
        }
      });
    }

    test('with everything', () {
      for (final second in [false, true]) {
        final all = everything(second: second);
        final json = all.toJson();
        // Everything but the painter.
        expect(json, hasLength(allProperties.length + allStates.length - 1));
        expect(saved(all).copyWith(painter: all.painter), all);
      }
      // What a shape leaves out is what Flutter would take.
      for (final (type, shape) in const [
        ('RoundedRectangleBorder', RoundedRectangleBorder()),
        ('BeveledRectangleBorder', BeveledRectangleBorder()),
        ('ContinuousRectangleBorder', ContinuousRectangleBorder()),
        ('StadiumBorder', StadiumBorder()),
        ('CircleBorder', CircleBorder()),
        ('StarBorder', StarBorder()),
      ]) {
        expect(
            Style.fromJson({
              'shape': {'type': type},
            }).shape,
            shape);
      }
      expect(const Style().toJson(), isEmpty);
      expect(Style.fromJson(const {}), const Style());
    });

    test('with other values', () {
      const none = BorderSide.none, thin = BorderSide(width: 0.5, color: red);
      const corners = BorderRadius.only(topLeft: Radius.elliptical(2, 3));
      for (final style in const [
        Style(width: double.infinity, height: 0),
        Style(padding: EdgeInsetsDirectional.fromSTEB(1, 2, 3, 4)),
        Style(selfAlignment: AlignmentDirectional.topEnd),
        Style(childAlignment: AlignmentDirectional(0.25, -0.5)),
        Style(gradient: SweepGradient(colors: [red, blue], stops: [0.5, 1])),
        Style(side: none),
        Style(side: BorderSide(width: 3, strokeAlign: 1)),
        Style(side: DynamicBorderSide(gradient: lines, endFraction: 0.5)),
        Style(motion: StyleMotion.none),
        Style(motion: StyleMotion.spring()),
        Style(
            motion:
                StyleMotion.curve(Duration(milliseconds: 1), Curves.easeOut)),
        Style(mouseCursor: MouseCursor.defer),
        Style(mouseCursor: MouseCursor.uncontrolled),
        Style(selected: Style(hovered: Style(color: red), width: 1)),
        // Flutter's own shapes.
        Style(shape: StadiumBorder(side: thin)),
        Style(shape: RoundedRectangleBorder(borderRadius: corners)),
        Style(shape: BeveledRectangleBorder(borderRadius: corners, side: thin)),
        Style(shape: ContinuousRectangleBorder(borderRadius: corners)),
        Style(
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadiusDirectional.only(
                    topStart: Radius.circular(4)))),
        Style(shape: CircleBorder(side: thin)),
        Style(shape: CircleBorder(eccentricity: 0.5)),
        Style(shape: StarBorder(points: 7, side: thin, rotation: 30)),
        Style(shape: StarBorder(points: 3)),
        Style(
            shape: StarBorder(
                innerRadiusRatio: 0.6,
                pointRounding: 0.2,
                valleyRounding: 0.7,
                squash: 0.1)),
        Style(shape: OvalBorder(side: thin)),
        Style(shape: Border(left: thin, bottom: BorderSide(width: 4))),
        Style(shape: BorderDirectional(start: thin)),
        Style(
            shape: LinearBorder(
                side: thin,
                start: LinearBorderEdge(),
                bottom: LinearBorderEdge(size: 0.5, alignment: -0.5))),
        // Those of morphable_shape.
        Style(shape: BubbleShapeBorder(cornerRadius: 3, side: thin)),
        Style(shape: CircleShapeBorder()),
      ]) {
        expect(saved(style), style);
      }
    });

    test('with a curve of your own', () {
      const style = Style(
          motion: StyleMotion.curve(
              Duration(milliseconds: 1), Cubic(0.1, 0.2, 0.3, 1.4)));
      // It has no `==`.
      expect('${saved(style).motion}', '${style.motion}');
      expect('${style.motion}', contains('Cubic(0.10, 0.20, 0.30, 1.40)'));
    });

    test('with a polygon, which becomes a star that looks the same', () {
      const polygon = StarBorder.polygon(sides: 6, pointRounding: 0.3);
      final star = saved(const Style(shape: polygon)).shape! as StarBorder;
      const rect = Rect.fromLTWH(0, 0, 120, 80);
      final a = polygon.getOuterPath(rect), b = star.getOuterPath(rect);
      expect(b.getBounds(), a.getBounds());
      for (double x = 1; x < 120; x += 3) {
        for (double y = 1; y < 80; y += 3) {
          expect(b.contains(Offset(x, y)), a.contains(Offset(x, y)));
        }
      }
    });
  });

  test('What can not be saved is left out, with a message', () {
    final messages = <String?>[];
    final print = debugPrint;
    debugPrint = (message, {wrapWidth}) => messages.add(message);
    addTearDown(() => debugPrint = print);

    const color = Style(color: red);
    const text = TextStyle(fontSize: 12);
    const slow = Duration(milliseconds: 100);
    void check(Style style, Style expected, List<String> words) {
      expect(saved(style), expected);
      expect(messages, hasLength(1), reason: '$words');
      expect(messages.single, stringContainsInOrder(words));
      messages.clear();
      // Once is enough.
      saved(style);
      expect(messages, isEmpty);
    }

    check(color.copyWith(shape: const _House()), color, ['shape', '_House']);
    check(
        color.copyWith(
            shape: MorphShapeBorder.lerp(
                const StadiumBorder(), const CircleBorder(), 0.5)),
        color,
        ['shape', 'MorphShapeBorder']);
    check(color.copyWith(mouseCursor: WidgetStateMouseCursor.clickable), color,
        ['mouseCursor', 'Cursor']);
    check(color.copyWith(painter: const _Nothing()), color,
        ['painter', '_Nothing']);
    // An empty picture would hide what is below it.
    check(
        color.copyWith(
            image: const DecorationImage(image: ExactAssetImage('a.png'))),
        color,
        ['image', 'ExactAssetImage']);
    check(color.copyWith(gradient: const _Stripes()), color,
        ['gradient', '_Stripes']);
    // Only a part of these.
    check(color.copyWith(textStyle: text.copyWith(foreground: Paint())),
        color.copyWith(textStyle: text), ['foreground', 'textStyle']);
    check(color.copyWith(textStyle: text.copyWith(background: Paint())),
        color.copyWith(textStyle: text), ['background', 'textStyle']);
    check(color.copyWith(textStyle: text.copyWith(locale: const Locale('de'))),
        color.copyWith(textStyle: text), ['locale', 'textStyle']);
    check(const Style(motion: StyleMotion.curve(slow, Interval(0, 0.5))),
        const Style(motion: StyleMotion.curve(slow)), ['curve', 'Interval']);
    // Nobody should find these in a file. They can be a secret.
    expect(
        jsonEncode(const Style(
            image: DecorationImage(
                image: NetworkImage('https://example.com/a.png',
                    headers: {'Authorization': 'secret'}))).toJson()),
        isNot(contains('secret')));
    expect(messages, isEmpty);
  });

  test('A mistake does not keep the rest from loading', () {
    final json = everything().toJson();
    const mistakes = [
      'nonsense', '', '-1', 3, -7.5, true, <dynamic>[], ['nonsense', 4], //
      <String, dynamic>{}, {'type': 'nonsense'}, {'type': 'StarBorder'},
      {'color': 'nonsense', 'duration': 'x', 'type': 'spring', 'bounce': 'x'},
      {'type': 'curve', 'duration': -5}, null,
    ];
    for (final name in json.keys) {
      // Without the one with the mistake, it is the same.
      final rest = Style.fromJson({...json}..remove(name));
      for (final mistake in mistakes) {
        final read = Style.fromJson({...json, name: mistake});
        if (read == rest) continue;
        // It could be read as something.
        final now = read.toJson()..remove(name);
        expect(now, {...json}..remove(name), reason: '$name: $mistake');
      }
    }
    expect(
        Style.fromJson(const {
          'color': 'ff0000ff', 'width': 'wide', 'unknown': 5, //
        }),
        const Style(color: Color(0xFF0000FF)));
    // All of this has to be within limits.
    final star = Style.fromJson(const {
      'shape': {
        'type': 'StarBorder', 'points': 0, 'innerRadiusRatio': 3, //
        'pointRounding': 0.8, 'valleyRounding': 0.8, 'squash': -1,
      },
      'motion': {'type': 'spring', 'bounce': 1, 'duration': 100},
    });
    expect((star.shape! as StarBorder).valleyRounding, closeTo(0.2, 1e-9));
    expect(
        star.motion,
        const StyleMotion.spring(
            duration: Duration(milliseconds: 100), bounce: 0.99));
  });

  test('A number that nothing can have counts as missing', () {
    Style read(Map<String, Object?> json) => Style.fromJson(json);
    for (final mistake in [-3, '-3', 'NaN', '-Infinity']) {
      expect(
          read({
            'width': mistake, 'maxHeight': mistake, //
            'padding': {'left': mistake, 'top': 4},
            'margin': {'start': mistake, 'top': 4},
            'side': {'width': mistake, 'color': '#FF0000'},
            'shadows': [
              {'blurRadius': mistake, 'spreadRadius': 2},
            ],
            'textStyle': {'fontSize': mistake, 'letterSpacing': -1},
          }),
          const Style(
              padding: EdgeInsets.only(top: 4),
              margin: EdgeInsetsDirectional.only(top: 4),
              side: BorderSide(color: Color(0xFFFF0000)),
              shadows: [BoxShadow(spreadRadius: 2)],
              textStyle: TextStyle(letterSpacing: -1)));
    }
    // Only a size can be infinite.
    expect(
        read({
          'width': 'Infinity', 'scale': 'Infinity', 'turns': -0.5, //
          'textStyle': {'fontFamily': 'Infinity', 'fontSize': 'Infinity'},
        }),
        const Style(
            width: double.infinity,
            turns: -0.5,
            textStyle: TextStyle(fontFamily: 'Infinity')));
    // The second one has to be larger.
    expect(
        read({
          'gradient': {
            'type': 'SweepGradient', 'startAngle': 3, 'endAngle': 1, //
            'colors': ['#FF0000', '#0000FF'],
          },
        }).gradient,
        const SweepGradient(colors: [Color(0xFFFF0000), Color(0xFF0000FF)]));
  });

  testWidgets('No number in a saved style breaks a box', (tester) async {
    const line = BorderSide(width: 2);
    const colors = [red, blue];
    final styles = [
      for (final MapEntry(key: name, value: (a, b)) in allProperties.entries)
        // There is no picture here.
        if (name != 'image') ...[a, b],
      for (final shape in const <ShapeBorder>[
        RoundedRectangleBorder(
            side: line, borderRadius: BorderRadius.all(Radius.circular(3))),
        RectangleShapeBorder(
            side: line, borderRadius: BorderRadius.all(Radius.circular(3))),
        LinearBorder(side: line, bottom: LinearBorderEdge(size: 0.5)),
        Border(top: line, left: line),
        BorderDirectional(start: line),
        CircleBorder(side: line, eccentricity: 0.5),
        StarBorder(side: line, rotation: 20),
      ])
        Style(shape: shape, color: red),
      const Style(
          side: DynamicBorderSide(
              width: 3, gradient: LinearGradient(colors: colors)),
          insetShadows: [
            ShapeShadow(
                blurRadius: 4,
                spreadRadius: 3,
                gradient: LinearGradient(colors: colors)),
          ]),
      const Style(
          gradient: RadialGradient(
              colors: colors,
              stops: [0.1, 0.4],
              focal: Alignment.topLeft,
              focalRadius: 0.1)),
      const Style(gradient: SweepGradient(colors: colors, startAngle: 1)),
      const Style(
          textStyle: TextStyle(
              fontSize: 12,
              height: 1.2,
              letterSpacing: 1,
              shadows: [Shadow(blurRadius: 3, offset: Offset(1, 2))])),
    ];
    var count = 0;
    for (final style in styles) {
      for (final mistake in [-3, 'NaN', 'Infinity', '-Infinity']) {
        for (final json in damaged(style.toJson(), mistake)) {
          await tester.pumpWidget(Directionality(
              textDirection: TextDirection.ltr,
              child: Center(
                  child: StyledContainer(
                      key: UniqueKey(),
                      style: Style.fromJson(json! as Map),
                      child: const Text('Text')))));
          expect(tester.takeException(), isNull, reason: '$json');
          count++;
        }
      }
    }
    expect(count, greaterThan(400));
  });

  group('A style from version 0.5', () {
    test('has the same values', () {
      final style = Style.fromJson(jsonDecode(savedBy05) as Map);
      final expected = Style(
        selfAlignment: Alignment.topRight,
        width: 120,
        height: 50,
        margin: const EdgeInsets.fromLTRB(1, 2, 3, 4),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        opacity: 0.8,
        gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFFF44336), Color(0xFF2196F3)],
            stops: [0.25, 0.75]),
        overlayColor: const Color(0x33000000),
        shape: style.shape,
        shadows: const [
          BoxShadow(
              color: Color(0x80000000),
              offset: Offset(2, 3),
              blurRadius: 4,
              spreadRadius: 1),
          ShapeShadow(
              offset: Offset(-1, -1),
              blurRadius: 2,
              gradient: LinearGradient(
                  colors: [Color(0xFFF44336), Color(0xFF4CAF50)])),
        ],
        insetShadows: const [
          BoxShadow(color: Color(0xFF123456), offset: Offset(1, 1)),
        ],
        scale: 2,
        turns: 1 / 8,
        transformAlignment: Alignment.bottomLeft,
        childAlignment: Alignment.center,
        textAlign: TextAlign.center,
        textStyle: const TextStyle(
          color: Color(0xFFF44336),
          backgroundColor: Color(0x11223344),
          fontSize: 16,
          fontFamily: 'Roboto',
          fontWeight: FontWeight.w700,
          fontStyle: FontStyle.italic,
          height: 1.5,
          letterSpacing: 2,
          wordSpacing: 1,
          decoration: TextDecoration.underline,
          decorationColor: Color(0xFF2196F3),
          decorationStyle: TextDecorationStyle.dashed,
          decorationThickness: 2,
          shadows: [
            Shadow(
                color: Color(0xFF4CAF50), offset: Offset(1, 2), blurRadius: 3),
          ],
        ),
        backdropBlur: 5,
        mouseCursor: SystemMouseCursors.click,
      );
      // The translation came last, so it was turned and scaled, too.
      final offset = style.offset!;
      expect(offset.dx, closeTo(2 * (10 - 5) * sqrt1_2, 1e-9));
      expect(offset.dy, closeTo(2 * (10 + 5) * sqrt1_2, 1e-9));
      expect(style.copyWith(offset: Offset.zero),
          expected.copyWith(offset: Offset.zero));

      final shape = style.shape! as RoundedRectangleShapeBorder;
      expect(shape.borderRadius, BorderRadius.circular(12));
      expect(shape.side.width, 2);
      expect(shape.side.color, const Color(0xFF4CAF50));
      // It can be saved again.
      expect(saved(style), style);
    });

    test('can have sizes that are made of others', () {
      Style read(Object width) => Style.fromJson({'width': width});
      expect(read('12.0px').width, 12);
      expect(read('12').width, 12);
      expect(read(12).width, 12);
      expect(read(['10.0px', '5.5px']).width, 15.5);
      Map<String, Object> pick(String method) => {
            'method': method,
            'value1': '10.0px',
            'value2': ['20px', '5px']
          };
      expect(read(pick('min')).width, 10);
      expect(read(pick('max')).width, 25);
      // A part that is no size counts as nothing.
      expect(read(['10.0px', 'nonsense']).width, 10);
      expect(read({'method': 'max', 'value1': '4px'}).width, 4);
      expect(
          Style.fromJson(const {
            'transform': [
              {'translateX': 'nonsense', 'translateY': '3px'},
              'nonsense',
            ],
          }),
          const Style(offset: Offset(0, 3)));
    });

    test('can fill all of the space', () {
      for (final size in ['100.0%', '100%', '100.00 %']) {
        expect(Style.fromJson({'width': size, 'height': size}),
            const Style(width: double.infinity, height: double.infinity));
      }
      for (final size in ['1100%', '100.1%', '-100%', '10.0%']) {
        expect(() => Style.fromJson({'width': size}), throwsNoPixels(size));
      }
      // For anything else, it isn't clear what this would be.
      expect(
          () => Style.fromJson(const {
                'textStyle': {'fontSize': '100.0%'}
              }),
          throwsNoPixels('100.0%'));
    });

    test('with a size in percent or of the screen can not be read', () {
      for (final size in ['50.0%', '10.0vw', '10.0vh', '1vmin', '1vmax']) {
        for (final json in [
          {'width': size},
          {
            'height': ['10px', size]
          },
          {
            'width': {'method': 'min', 'value1': '1px', 'value2': size}
          },
          {
            'textStyle': {'fontSize': size}
          },
          {
            'transform': [
              {'operation': 'translate', 'translateX': size},
            ],
          },
        ]) {
          expect(() => Style.fromJson(json), throwsNoPixels(size));
        }
      }
      expect(
          () => Style.fromJson(const {
                'shapeBorder': {
                  'type': 'RoundedRectangle',
                  'borderRadius': {
                    'topLeft': {'x': '50.0%', 'y': '50.0%'},
                  },
                },
              }),
          throwsNoPixels('percentage'));
    });

    test('was scaled in both directions with only one of them', () {
      Style read(List<Map<String, Object>> transform) =>
          Style.fromJson({'transform': transform});
      expect(
          read([
            {'scaleX': 2.0}
          ]),
          const Style(scale: 2));
      expect(
          read([
            {'scaleX': 2.0, 'scaleY': 2.0},
            {'scaleX': 2.0}
          ]),
          const Style(scale: 4));
      // This is something else.
      expect(
          read([
            {'scaleX': 2.0, 'scaleY': 1.0},
            {'scaleY': 2.0}
          ]),
          const Style());
      // What comes after it is larger, too.
      expect(
          read([
            {'scaleX': 2.0},
            {'translateX': '10px'}
          ]),
          const Style(scale: 2, offset: Offset(20, 0)));
      expect(
          read([
            {'translateX': '10px'},
            {'scaleX': 2.0}
          ]),
          const Style(scale: 2, offset: Offset(10, 0)));
    });

    test('took no space if it was not visible', () {
      expect(
          Style.fromJson(const {
            'visible': false, 'margin': {'left': 5}, 'width': '10px', //
          }),
          const Style(width: 0, height: 0, opacity: 0));
      expect(Style.fromJson(const {'visible': true}), const Style());
    });
  });
}

class _Nothing extends StylePainter {
  const _Nothing();
}

class _Stripes extends LinearGradient {
  const _Stripes() : super(colors: const [red, blue]);
  @override
  Shader createShader(Rect rect, {TextDirection? textDirection}) =>
      super.createShader(rect.topLeft & const Size(2, 0));
}

class _House extends ShapeBorder {
  const _House();
  @override
  EdgeInsetsGeometry get dimensions => EdgeInsets.zero;
  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) => Path();
  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) => Path();
  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) {}
  @override
  ShapeBorder scale(double t) => this;
}
