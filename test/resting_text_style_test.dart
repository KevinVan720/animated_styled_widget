import 'package:animated_styled_widget/animated_styled_widget.dart';
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/all_properties.dart';
import 'support/box.dart';

const linear = StyleMotion.curve(Duration(milliseconds: 100), Curves.linear);

/// Only knows where the texts around it are going.
class _Reader extends StatelessWidget {
  const _Reader(this.seen);

  final List<TextStyle> seen;

  @override
  Widget build(BuildContext context) {
    seen.add(RestingTextStyle.of(context));
    return const SizedBox();
  }
}

void main() {
  late List<TextStyle> seen;
  setUp(() => seen = []);

  /// A box that moves to these [texts] in 100 ms.
  Widget box(TextStyle texts, Widget child, {Style? hovered}) =>
      StyledContainer(
          style: Style(textStyle: texts, motion: linear, hovered: hovered),
          child: child);

  testWidgets('It is where the texts in a box are going', (tester) async {
    final reader = _Reader(seen);
    Widget build(Color color, double size) => page(DefaultTextStyle(
        style: const TextStyle(height: 1.5),
        child: box(TextStyle(color: color, fontSize: size), reader)));
    await tester.pumpWidget(build(red, 10));
    await tester.pumpWidget(build(blue, 30));
    for (int i = 0; i < 12; i++) {
      await tester.wait(10);
    }
    // So whoever only needs that is built once, and not in every frame.
    const at = TextStyle(height: 1.5);
    expect(seen, [
      at.copyWith(color: red, fontSize: 10),
      at.copyWith(color: blue, fontSize: 30),
    ]);
  });

  testWidgets('It also comes through other boxes', (tester) async {
    final reader = _Reader(seen);
    Widget build(Color color) => page(box(
        TextStyle(color: color),
        box(const TextStyle(fontSize: 20),
            StyledContainer(child: Column(children: [reader])))));
    await tester.pumpWidget(build(red));
    await tester.pumpWidget(build(blue));
    for (int i = 0; i < 12; i++) {
      await tester.wait(10);
    }
    expect(seen, const [
      TextStyle(color: red, fontSize: 20),
      TextStyle(color: blue, fontSize: 20),
    ]);
  });

  testWidgets('It changes along with the states of the box', (tester) async {
    final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
    addTearDown(gesture.removePointer);
    await gesture.addPointer(location: Offset.zero);
    await tester.pumpWidget(page(box(
      const TextStyle(color: red),
      SizedBox.square(dimension: 50, child: _Reader(seen)),
      hovered: const Style(textStyle: TextStyle(color: blue)),
    )));
    await gesture.moveTo(tester.getCenter(find.byType(StyledContainer)));
    await tester.pumpAndSettle();
    await gesture.moveTo(Offset.zero);
    await tester.pumpAndSettle();
    expect(seen, const [
      TextStyle(color: red),
      TextStyle(color: blue),
      TextStyle(color: red),
    ]);
  });

  testWidgets('Without a box, it is what the texts look like now',
      (tester) async {
    await tester.pumpWidget(page(DefaultTextStyle(
        style: const TextStyle(color: red), child: _Reader(seen))));
    // The style of a text in between is not known to the box.
    await tester.pumpWidget(page(box(
        const TextStyle(color: red),
        DefaultTextStyle.merge(
            style: const TextStyle(color: blue, fontSize: 9),
            child: _Reader(seen)))));
    expect(seen, const [
      TextStyle(color: red),
      TextStyle(color: blue, fontSize: 9),
    ]);
  });

  testWidgets('It can also be around texts that move by themselves',
      (tester) async {
    final reader = _Reader(seen);
    const last = TextStyle(color: blue);
    Widget build(TextStyle now) => page(DefaultTextStyle(
        style: now, child: RestingTextStyle(style: last, child: reader)));
    await tester.pumpWidget(build(const TextStyle(color: red)));
    await tester.pumpWidget(build(const TextStyle(color: Color(0xFF882266))));
    await tester.pumpWidget(build(last));
    expect(seen, [last]);
  });

  testWidgets('It comes along to another route', (tester) async {
    late BuildContext inBox;
    await tester.pumpWidget(
        page(box(const TextStyle(color: red), Builder(builder: (context) {
      inBox = context;
      return const SizedBox();
    }))));
    final themes = InheritedTheme.capture(from: inBox, to: null);
    await tester.pumpWidget(page(themes.wrap(_Reader(seen))));
    expect(seen.single.color, red);
  });
}
