// Code for version 0.5. `dart fix` has to turn it into version_0_5.dart.expect.
import 'package:animated_styled_widget/animated_styled_widget.dart';
import 'package:flutter/widgets.dart';

const red = Color(0xFFFF0000);
const lines = LinearGradient(colors: [red, Color(0xFF0000FF)]);
const time = Duration(seconds: 1);
const child = SizedBox();

final style = Style(
  width: 100,
  alignment: Alignment.center,
  shapeBorder: const RectangleShapeBorder(),
);

final styles = [
  Style(alignment: Alignment.topLeft),
  Style(shapeBorder: const CircleShapeBorder(), height: 20),
  style.copyWith(alignment: Alignment.topLeft, shapeBorder: null),
];

final values = [style.alignment, style.shapeBorder];

final fills = [
  Style(backgroundDecoration: const BoxDecoration(color: red)),
  Style(backgroundDecoration: BoxDecoration(gradient: lines), height: 20),
  Style(
    alignment: Alignment.topLeft,
    backgroundDecoration: BoxDecoration(color: red, gradient: lines),
    shapeBorder: const CircleShapeBorder(),
  ),
  style.copyWith(backgroundDecoration: BoxDecoration(color: red), width: 5),
  // The style has no other place for these.
  Style(backgroundDecoration: BoxDecoration(color: red, border: Border())),
  Style(backgroundDecoration: null),
];

final boxes = [
  StyledContainer(style: style, child: child),
  AnimatedStyledContainer(
    duration: time,
    curve: Curves.easeOut,
    style: style,
    child: child,
  ),
  AnimatedStyledContainer(
    style: Style(width: 100, alignment: Alignment.center),
    duration: const Duration(milliseconds: 300),
    onEnd: () {},
    child: child,
  ),
  // The motion is for both styles.
  for (final isOn in [true, false])
    AnimatedStyledContainer(
      style: isOn ? style : styles.first,
      duration: time,
      child: child,
    ),
];

final text = Style(textStyle: DynamicTextStyle(color: red, height: 1.5));
