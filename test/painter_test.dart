import 'dart:math' show Random, max;
import 'dart:ui' as ui;

import 'package:animated_styled_widget/animated_styled_widget.dart';
import 'package:animated_styled_widget/src/style.dart';
import 'package:animated_styled_widget/src/style_painter.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/all_properties.dart';
import 'support/box.dart';
import 'support/painters.dart';

const linear = StyleMotion.curve(Duration(milliseconds: 100), Curves.linear);

/// Tells what it is asked to draw.
class Notes extends StylePainter {
  Notes();
  final List<StyledBox> boxes = [];
  final List<String> order = [];
  final List<Map<String, double>> amounts = [];

  @override
  void paint(Canvas canvas, StyledBox box) {
    super.paint(canvas, box);
    order.add('behind');
    amounts.add({
      'hovered': box.hovered,
      'focused': box.focused,
      'pressed': box.pressed,
      'dragged': box.dragged,
      'selected': box.selected,
      'scrolledUnder': box.scrolledUnder,
      'error': box.error,
      'disabled': box.disabled,
      'hidden': box.hidden,
      'value': box.value,
    });
    boxes.add(box);
  }

  @override
  void paintOver(Canvas canvas, StyledBox box) {
    super.paintOver(canvas, box);
    order.add('in front');
  }
}

/// Fills the box with one color.
class Fill extends StylePainter {
  const Fill(this.color);
  final Color color;
  @override
  void paint(Canvas canvas, StyledBox box) =>
      canvas.drawPath(box.path, Paint()..color = color);
  @override
  bool operator ==(Object other) => other is Fill && other.color == color;
  @override
  int get hashCode => color.hashCode;
}

/// Counts how often it draws. Each number is another one.
class Counting extends StylePainter {
  const Counting(this.painter, this.number, {required this.onPaint});
  final StylePainter painter;
  final int number;
  final VoidCallback onPaint;
  @override
  void paint(Canvas canvas, StyledBox box) {
    onPaint();
    painter.paint(canvas, box);
  }

  @override
  bool operator ==(Object other) => other is Counting && other.number == number;
  @override
  int get hashCode => number;
}

/// Knows what is between two of them.
class Bar extends StylePainter {
  const Bar(this.length);
  final double length;
  @override
  StylePainter? lerpTo(StylePainter next, double t) =>
      next is Bar ? Bar(ui.lerpDouble(length, next.length, t)!) : null;
  @override
  bool operator ==(Object other) => other is Bar && other.length == length;
  @override
  int get hashCode => length.hashCode;
}

/// A box of an app that draws a style on its own.
///
/// If it doesn't compile, the interface has something new. Then other packages
/// don't compile either, so that should be an extension instead.
class OwnBox implements StyledBox {
  OwnBox(this.style);
  @override
  final Style style;
  @override
  Size get size => const Size(20, 10);
  @override
  Path get path => Path()..addRect(Offset.zero & size);
  @override
  TextDirection? get textDirection => null;
  @override
  final double hovered = 0, focused = 0, pressed = 0, dragged = 0;
  @override
  final double selected = 0, scrolledUnder = 0, error = 0, disabled = 0;
  @override
  final double hidden = 0, value = 0;
  @override
  void paintBackground(Canvas canvas) {}
  @override
  void paintLines(Canvas canvas) {}
}

/// Only wants to hear about others of its own kind.
class Picky extends StylePainter {
  const Picky(this.name);
  final String name;
  @override
  StylePainter? lerpTo(StylePainter next, double t) {
    expect(next, isA<Picky>());
    return null;
  }
}

void main() {
  /// The color in the middle of the box.
  Future<Color> colorOnScreen(WidgetTester tester) async {
    final boundary = tester
        .renderObject<RenderRepaintBoundary>(find.byKey(const Key('screen')));
    final data = (await tester.runAsync(() async {
      final image = await boundary.toImage();
      final data = await image.toByteData();
      image.dispose();
      return data;
    }))!;
    final Size(:width, :height) = boundary.size;
    final at = (height ~/ 2 * width.toInt() + width ~/ 2) * 4;
    return Color.fromARGB(data.getUint8(at + 3), data.getUint8(at),
        data.getUint8(at + 1), data.getUint8(at + 2));
  }

  Widget screen(Widget child) => page(RepaintBoundary(
      key: const Key('screen'),
      child: ColoredBox(
          color: const Color(0xFFFFFFFF),
          child:
              SizedBox(width: 40, height: 40, child: Center(child: child)))));

  testWidgets('It hears how much the box is in each state', (tester) async {
    final painter = Notes();
    Widget box(Set<WidgetState> states,
            {bool hidden = false, double value = 0}) =>
        page(StyledContainer.controlled(
            style:
                Style(width: 10, height: 10, motion: linear, painter: painter),
            states: states,
            hidden: hidden,
            value: value));
    await tester.pumpWidget(page(StyledContainer.controlled(
        states: const {},
        style: Style(motion: StyleMotion.none, painter: painter))));
    expect(painter.amounts.last.values, everyElement(0));
    await tester.pumpWidget(box({}));
    expect(painter.amounts.last.values, everyElement(0));
    final states = {
      'hovered': WidgetState.hovered,
      'focused': WidgetState.focused,
      'pressed': WidgetState.pressed,
      'dragged': WidgetState.dragged,
      'selected': WidgetState.selected,
      'scrolledUnder': WidgetState.scrolledUnder,
      'error': WidgetState.error,
      'disabled': WidgetState.disabled,
    };
    for (final MapEntry(key: name, value: state) in states.entries) {
      await tester.pumpWidget(box({state}));
      for (final amount in [0.25, 0.5, 1.0]) {
        await tester.wait(amount == 1 ? 50 : 25);
        painter.amounts.last.forEach((other, now) =>
            expect(now, closeTo(other == name ? amount : 0, 1e-9)));
      }
      // If it changes its mind, only these two still move.
      await tester.pumpWidget(box({}));
      await tester.wait(40);
      await tester.pumpWidget(box({state}));
      for (int i = 0; i < 11; i++) {
        await tester.wait(10);
        painter.amounts.last.forEach((other, now) => expect(
            now, other == name ? inInclusiveRange(0.3, 1) : closeTo(0, 1e-9)));
      }
      await tester.pumpWidget(box({}));
      await tester.wait(110);
      expect(painter.amounts.last.values, everyElement(0));
    }
    await tester.pumpWidget(box({}, value: 8));
    await tester.wait(50);
    expect(painter.amounts.last['value'], closeTo(4, 1e-9));
    await tester.pumpWidget(box({}, value: 8, hidden: true));
    await tester.wait(75);
    expect(painter.amounts.last['hidden'], closeTo(0.75, 1e-9));
  });

  testWidgets('What it hears moves like everything else, also with a spring',
      (tester) async {
    const turned = Style(turns: 1);
    final random = Random(1);
    for (final (name, state) in [
      for (final state in WidgetState.values) (state.name, state),
      ('hidden', null),
      ('value', null),
    ]) {
      final painter = Notes();
      // The color only makes sure that there are more than two places to go to.
      bool isOn = false, isRed = false;
      Widget build() => page(StyledContainer.controlled(
            key: ValueKey(name),
            style: Style(
              width: 10,
              height: 10,
              painter: painter,
              motion: const StyleMotion.spring(),
              color: isRed ? red : blue,
              turns: name == 'value' && isOn ? 1 : 0,
              hovered: turned,
              focused: turned,
              pressed: turned,
              dragged: turned,
              selected: turned,
              scrolledUnder: turned,
              error: turned,
              disabled: turned,
              hidden: turned,
            ),
            states: {if (isOn && state != null) state},
            hidden: name == 'hidden' && isOn,
            startsHidden: false,
            value: name == 'value' && isOn ? 1 : 0,
          ));
      await tester.pumpWidget(build());
      double most = 0;
      for (int i = 0; i < 100; i++) {
        // It changes its mind again and again.
        if (random.nextInt(5) == 0) {
          random.nextBool() ? isOn = !isOn : isRed = !isRed;
          await tester.pumpWidget(build());
        }
        await tester.wait(10);
        final turns = tester.style().turns!;
        expect(painter.amounts.last[name], closeTo(turns.clamp(0, 1), 1e-9),
            reason: '$name, frame $i');
        most = max(most, turns);
      }
      expect(most, greaterThan(0.3));
    }
  });

  testWidgets('Its value is up to the finger while the box is dragged',
      (tester) async {
    final painter = Notes();
    Widget box(double value, {bool isDragged = true}) => page(StyledContainer(
        style: Style(
            width: 10,
            height: 10,
            motion: isDragged ? linear : const StyleMotion.spring(),
            painter: painter),
        states: {if (isDragged) WidgetState.dragged},
        value: value));
    double value() => painter.amounts.last['value']!;
    await tester.pumpWidget(box(0, isDragged: false));
    for (int i = 1; i <= 5; i++) {
      await tester.pumpWidget(box(i / 10),
          duration: const Duration(milliseconds: 10));
      expect(value(), closeTo(i / 10, 1e-9));
      expect(painter.amounts.last['dragged'], closeTo((i - 1) / 10, 1e-9));
    }
    // It goes to the next step, but is still as fast as the finger.
    await tester.pumpWidget(box(0.75, isDragged: false),
        duration: const Duration(milliseconds: 10));
    expect(value(), closeTo(0.5, 1e-9));
    await tester.wait(2);
    expect((value() - 0.5) / 0.002, closeTo(10, 1));
    await tester.pumpAndSettle();
    expect(value(), 0.75);
    expect(painter.amounts.last['dragged'], 0);
  });

  testWidgets('It hears about the states that the box knows itself',
      (tester) async {
    final painter = Notes();
    await tester.pumpWidget(page(StyledContainer(
        style:
            Style(width: 10, height: 10, motion: linear, painter: painter))));
    final gesture = await tester.startGesture(const Offset(400, 300));
    await tester.wait(0);
    await tester.wait(50);
    expect(painter.amounts.last['pressed'], closeTo(0.5, 1e-9));
    await gesture.up();
  });

  testWidgets('If it comes later, it only hears about what is there',
      (tester) async {
    final painter = Notes();
    Widget box({bool hasPainter = false, double? value}) =>
        page(StyledContainer.controlled(
          style: Style(
              width: 10,
              height: 10,
              motion: linear,
              painter: hasPainter ? painter : null),
          states: const {WidgetState.selected},
          value: value ?? 0,
        ));
    await tester.pumpWidget(box());
    expect(tester.style().amounts.selected, 0, reason: 'Nobody asks for it');
    await tester.pumpWidget(box(hasPainter: true, value: 4));
    for (final time in [0.25, 0.5, 0.75]) {
      await tester.wait(25);
      painter.amounts.last.forEach((name, now) => expect(
          now,
          closeTo(
              switch (name) { 'selected' => time, 'value' => 4 * time, _ => 0 },
              1e-9),
          reason: name));
    }
  });

  testWidgets('It knows the box', (tester) async {
    final painter = Notes();
    final style = Style(
        width: 60,
        height: 40,
        color: red,
        shape: const CircleBorder(),
        painter: painter);
    await tester.pumpWidget(page(StyledContainer(style: style)));
    final box = painter.boxes.last;
    expect(box.size, const Size(60, 40));
    expect((box.style.color, box.style.shape), (red, const CircleBorder()));
    expect(box.textDirection, TextDirection.ltr);
    expect(box.path.getBounds(), const Rect.fromLTWH(10, 0, 40, 40));
  });

  testWidgets('It knows the border, even if that belongs to the shape',
      (tester) async {
    const line = BorderSide(width: 2), other = BorderSide(width: 5);
    for (final (style, expected) in const [
      (Style(), BorderSide.none),
      (Style(side: line), line),
      (Style(shape: StadiumBorder()), BorderSide.none),
      (Style(shape: StadiumBorder(side: line)), line),
      (Style(shape: StadiumBorder(side: line), side: other), other),
      (Style(shape: Border.fromBorderSide(line)), line),
      // This isn't all around the box.
      (Style(shape: Border(bottom: line)), BorderSide.none),
    ]) {
      final painter = Notes();
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(
          page(StyledContainer(style: style.copyWith(painter: painter))));
      expect(painter.boxes.last.side, expected, reason: '$style');
      expect(OwnBox(style).side, expected, reason: '$style');
    }
  });

  testWidgets('The border also belongs to the style if the shape never rests',
      (tester) async {
    final painter = Notes();
    double corner = 5;
    Future<void> showFrame({BorderSide? side}) async {
      corner += 0.01;
      await tester.pumpWidget(page(StyledContainer(
          style: Style(
              width: 100,
              height: 20,
              side: side,
              shape: RectangleShapeBorder(
                  borderRadius: BorderRadius.circular(corner)),
              painter: painter))));
      await tester.wait(10);
    }

    for (int i = 0; i < 20; i++) {
      await showFrame();
    }
    double last = 0;
    for (int i = 0; i < 100; i++) {
      await showFrame(side: const BorderSide(width: 2));
      final box = painter.boxes.last, width = box.side.width;
      expect(box.style.side, box.side, reason: 'Frame $i');
      expect(width, inInclusiveRange(last, last + 0.2), reason: 'Frame $i');
      last = width;
    }
    expect(last, greaterThan(1.5));
  });

  testWidgets('It draws behind and in front of the content', (tester) async {
    final painter = Notes();
    await tester.pumpWidget(page(StyledContainer(
        style: Style(painter: painter),
        child: CustomPaint(
            size: const Size(10, 10),
            painter: _OnPaint(() => painter.order.add('content'))))));
    expect(painter.order, ['behind', 'content', 'in front']);
  });

  testWidgets('Two of them fade, and what is opaque stays opaque',
      (tester) async {
    Widget box(Color color) => screen(StyledContainer(
        style: Style(
            width: 20, height: 20, motion: linear, painter: Fill(color))));
    await tester.pumpWidget(box(const Color(0xFFFF0000)));
    expect(await colorOnScreen(tester), const Color(0xFFFF0000));
    await tester.pumpWidget(box(const Color(0xFF0000FF)));
    await tester.wait(40);
    // Nothing of the white page shines through.
    expect(await colorOnScreen(tester),
        isSameColorAs(const Color(0xFF990066), threshold: 0.01));

    // From there to a third one.
    await tester.pumpWidget(box(const Color(0xFF00FF00)));
    await tester.wait(50);
    expect(await colorOnScreen(tester),
        isSameColorAs(const Color(0xFF4D8033), threshold: 0.01));
    await tester.wait(60);
    expect(await colorOnScreen(tester), const Color(0xFF00FF00));
  });

  testWidgets('One that always changes leaves no old ones behind',
      (tester) async {
    int paints = 0;
    Widget box(int i) => screen(StyledContainer(
        style: Style(
            width: 20,
            height: 20,
            painter: Counting(Fill(Color.fromARGB(255, 0, i, 0)), i,
                onPaint: () => paints++))));
    for (final milliseconds in [16, 100]) {
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(box(0));
      for (int i = 1; i < 60; i++) {
        paints = 0;
        await tester.pumpWidget(box(i));
        await tester.wait(milliseconds);
        // Once for the new widget, and once for the next frame.
        expect(paints, lessThanOrEqualTo(2 * 8));
      }
      // The box is still opaque, and not far behind.
      final color = await colorOnScreen(tester);
      expect(color.g * 255, inInclusiveRange(59 - 300 / milliseconds, 59));
      expect(color.a * 255, 255);
      while (tester.binding.hasScheduledFrame) {
        await tester.wait(16);
      }
      expect((await colorOnScreen(tester)).g * 255, closeTo(59, 1e-6));
    }
  });

  test('It can say what is between two of them', () {
    expect(const Bar(10).lerpTo(const Brackets(), 0.5), isNull);
    expect(lerpPainters(const Bar(10), const Bar(20), 0.25), const Bar(12.5));
    final mix = lerpPainters(const Bar(10), const Brackets(), 0.25);
    expect(mix, isNot(isA<Bar>()));
    expect(mix, lerpPainters(const Bar(10), const Brackets(), 0.25));
    expect(mix.hashCode,
        lerpPainters(const Bar(10), const Brackets(), 0.25).hashCode);
    expect(mix, isNot(lerpPainters(const Bar(10), const Brackets(), 0.5)));
    // A mix of the same ones is one of them.
    expect(lerpPainters(mix, mix, 0.5), mix);
    expect(lerpPainters(const Stripes(1), const Stripes(1), 0.5),
        const Stripes(1));
    expect(lerpPainters(mix, const Brackets(), 1), const Brackets());

    // None of them has to know what a mix is.
    const a = Picky('a'), b = Picky('b');
    final both = lerpPainters(a, b, 0.5);
    lerpPainters(a, both, 0.5);
    lerpPainters(both, a, 0.5);
    lerpPainters(both, lerpPainters(b, a, 0.2), 0.5);
  });

  testWidgets('It only draws again if it has changed', (tester) async {
    final painter = Notes();
    Widget box(double value) => page(StyledContainer(
        style: Style(
            width: 10, height: 10, motion: StyleMotion.none, painter: painter),
        value: value));
    await tester.pumpWidget(box(1));
    expect(painter.amounts, hasLength(1));
    await tester.pumpWidget(box(1));
    expect(painter.amounts, hasLength(1));
    await tester.pumpWidget(box(2));
    expect(painter.amounts, hasLength(2));
  });

  testWidgets('A plain one draws what a style without one does',
      (tester) async {
    Widget box(StylePainter? painter) => screen(StyledContainer(
        style: Style(
            width: 20,
            height: 20,
            color: red,
            motion: StyleMotion.none,
            painter: painter)));
    await tester.pumpWidget(box(const StylePainter()));
    expect(await colorOnScreen(tester), red);
    await tester.pumpWidget(box(null));
    expect(await colorOnScreen(tester), red);
  });
}

class _OnPaint extends CustomPainter {
  _OnPaint(this.onPaint);
  final VoidCallback onPaint;
  @override
  void paint(Canvas canvas, Size size) => onPaint();
  @override
  bool shouldRepaint(_OnPaint oldDelegate) => false;
}
