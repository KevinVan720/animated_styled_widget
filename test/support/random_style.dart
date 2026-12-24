import 'dart:math';

import 'package:animated_styled_widget/animated_styled_widget.dart';
import 'package:flutter/widgets.dart';

import 'painters.dart';

const _colors = [
  Color(0xFFCC2200), Color(0xFF0044CC), Color(0xFFFFCC00), Color(0xFF118844), //
  Color(0x80AA00AA), Color(0xFFFFFFFF),
];

/// Any style. It leaves out each property about half of the time.
Style randomStyle(Random random, {bool canClose = false}) {
  T? maybe<T>(List<T> values) =>
      random.nextBool() ? null : values[random.nextInt(values.length)];
  Color color() => _colors[random.nextInt(_colors.length)];
  return Style(
    width: maybe([
      60,
      90,
      130,
      if (canClose) ...[0, double.infinity]
    ]),
    height: maybe([
      36,
      50,
      64,
      if (canClose) ...[0, double.infinity]
    ]),
    minWidth: maybe([80]),
    margin: maybe(const [EdgeInsets.only(left: 12), EdgeInsets.all(5)]),
    padding: maybe(const [
      EdgeInsets.all(4), EdgeInsets.all(12), //
      EdgeInsetsDirectional.only(start: 16, end: 4),
    ]),
    selfAlignment: random.nextInt(4) != 0
        ? null
        : const [Alignment.center, Alignment.topRight][random.nextInt(2)],
    childAlignment: maybe(const [
      Alignment.center, Alignment.bottomRight, AlignmentDirectional.topStart, //
    ]),
    color: random.nextBool() ? null : color(),
    gradient: maybe([
      LinearGradient(colors: [color(), color()]),
      RadialGradient(colors: [color(), color()]),
      SweepGradient(colors: [color(), color(), color()]),
    ]),
    shape: maybe(const [
      StadiumBorder(),
      CircleBorder(),
      RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(12))),
      StarBorder(points: 6),
      BeveledRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(10))),
      BubbleShapeBorder(cornerRadius: 6),
      // Shapes that draw other lines than a side.
      Border(left: BorderSide(color: Color(0xFFCC2200), width: 5)),
      LinearBorder(
          side: BorderSide(color: Color(0xFF118844), width: 4),
          bottom: LinearBorderEdge()),
    ]),
    side: random.nextBool()
        ? null
        : BorderSide(
            color: color(),
            width: 1.0 + random.nextInt(5),
            strokeAlign: [-1.0, 0.0, 1.0][random.nextInt(3)]),
    shadows: maybe([
      [
        BoxShadow(
            color: const Color(0x99000000),
            offset: Offset(random.nextInt(8).toDouble(), 5),
            blurRadius: 4),
      ],
      const [
        BoxShadow(color: Color(0x660044CC), spreadRadius: 4),
        BoxShadow(color: Color(0x44000000), blurRadius: 9),
      ],
    ]),
    insetShadows: maybe(const [
      [BoxShadow(color: Color(0x66000000), offset: Offset(3, 3))],
    ]),
    outline: maybe(const [BorderSide(color: Color(0xFF0044CC), width: 3)]),
    overlayColor: maybe(const [Color(0x33000000)]),
    clipBehavior: maybe(const [Clip.antiAlias, Clip.none]),
    opacity: maybe([0.4, 0.8]),
    scale: maybe([0.8, 1.15]),
    turns: maybe([0.03, -0.05]),
    offset: maybe(const [Offset(8, 0), Offset(-6, 5)]),
    offsetFraction: maybe(const [Offset(0.1, 0), Offset(-0.05, 0.2)]),
    textStyle: maybe(const [
      TextStyle(fontSize: 11),
      TextStyle(color: Color(0xFFFFFFFF), letterSpacing: 2),
      TextStyle(fontSize: 18, height: 1.5, color: Color(0xFFCC2200)),
    ]),
    painter: maybe(const [Brackets(), Stripes(3), Stripes(5)]),
  );
}
