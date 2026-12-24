import 'package:animated_styled_widget/animated_styled_widget.dart';
import 'package:flutter/widgets.dart';

const red = Color(0xFFCC2200), blue = Color(0xFF0044CC);
const lines = LinearGradient(colors: [red, blue]);
const rings = RadialGradient(colors: [blue, red]);

/// A painter that is only equal to the same one.
class Dots extends StylePainter {
  const Dots(this.count);
  final int count;

  @override
  bool operator ==(Object other) => other is Dots && other.count == count;
  @override
  int get hashCode => count;
}

/// Two styles for each property that only have this one, with other values. No
/// other property has the same ones, so that it is noticed if they are mixed
/// up.
const allProperties = <String, (Style, Style)>{
  'width': (Style(width: 10), Style(width: 30)),
  'height': (Style(height: 11), Style(height: 31)),
  'minWidth': (Style(minWidth: 12), Style(minWidth: 32)),
  'maxWidth': (Style(maxWidth: 13), Style(maxWidth: 33)),
  'minHeight': (Style(minHeight: 14), Style(minHeight: 34)),
  'maxHeight': (Style(maxHeight: 15), Style(maxHeight: 35)),
  'margin': (
    Style(margin: EdgeInsets.all(4)),
    Style(margin: EdgeInsets.fromLTRB(1, 2, 3, 4))
  ),
  'padding': (
    Style(padding: EdgeInsets.all(6)),
    Style(padding: EdgeInsets.fromLTRB(5, 6, 7, 8))
  ),
  'selfAlignment': (
    Style(selfAlignment: Alignment.topLeft),
    Style(selfAlignment: Alignment.center)
  ),
  'childAlignment': (
    Style(childAlignment: Alignment.topRight),
    Style(childAlignment: Alignment.bottomLeft)
  ),
  'color': (Style(color: red), Style(color: blue)),
  'gradient': (Style(gradient: lines), Style(gradient: rings)),
  'image': (
    Style(image: DecorationImage(image: AssetImage('a.png'))),
    Style(image: DecorationImage(image: AssetImage('b.png'), fit: BoxFit.cover))
  ),
  'overlayColor': (
    Style(overlayColor: Color(0x33000000)),
    Style(overlayColor: Color(0x33FFFFFF))
  ),
  'shape': (
    Style(
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.all(Radius.circular(5)))),
    Style(shape: PolygonShapeBorder(sides: 6))
  ),
  'side': (
    Style(side: BorderSide(color: red, width: 2)),
    Style(side: DynamicBorderSide(color: blue, width: 6))
  ),
  'shadows': (
    Style(shadows: [BoxShadow(color: red, blurRadius: 2)]),
    Style(shadows: [
      BoxShadow(color: blue, offset: Offset(1, 2)),
      ShapeShadow(gradient: lines, spreadRadius: 3),
    ])
  ),
  'insetShadows': (
    Style(insetShadows: [BoxShadow(color: red, blurRadius: 4)]),
    Style(insetShadows: [BoxShadow(color: blue, offset: Offset(3, 4))])
  ),
  'outline': (
    Style(outline: BorderSide(color: red, width: 3)),
    Style(outline: BorderSide(color: blue, width: 7, strokeAlign: 0))
  ),
  'clipBehavior': (
    Style(clipBehavior: Clip.antiAlias),
    Style(clipBehavior: Clip.hardEdge)
  ),
  'opacity': (Style(opacity: 0.25), Style(opacity: 0.75)),
  'backdropBlur': (Style(backdropBlur: 2), Style(backdropBlur: 6)),
  'offset': (Style(offset: Offset(1, 2)), Style(offset: Offset(5, 10))),
  'offsetFraction': (
    Style(offsetFraction: Offset(0.25, 0.5)),
    Style(offsetFraction: Offset(-0.5, 1))
  ),
  'scale': (Style(scale: 0.5), Style(scale: 1.5)),
  'turns': (Style(turns: 0.125), Style(turns: 0.375)),
  'transformAlignment': (
    Style(transformAlignment: Alignment.bottomLeft),
    Style(transformAlignment: Alignment.bottomRight)
  ),
  'textStyle': (
    Style(textStyle: TextStyle(color: red, fontSize: 10)),
    Style(textStyle: TextStyle(color: blue, fontSize: 30))
  ),
  'textAlign': (
    Style(textAlign: TextAlign.left),
    Style(textAlign: TextAlign.center)
  ),
  'mouseCursor': (
    Style(mouseCursor: SystemMouseCursors.click),
    Style(mouseCursor: SystemMouseCursors.wait)
  ),
  'motion': (
    Style(
        motion: StyleMotion.curve(Duration(milliseconds: 200), Curves.linear)),
    Style(motion: StyleMotion.spring(bounce: 0.25))
  ),
  'painter': (Style(painter: Dots(1)), Style(painter: Dots(2))),
};

/// The same for the styles that a style has for its states.
const allStates = <String, (Style, Style)>{
  'hovered': (
    Style(hovered: Style(opacity: 0.1)),
    Style(hovered: Style(width: 1))
  ),
  'focused': (
    Style(focused: Style(opacity: 0.2)),
    Style(focused: Style(width: 2))
  ),
  'pressed': (
    Style(pressed: Style(opacity: 0.3)),
    Style(pressed: Style(width: 3))
  ),
  'dragged': (
    Style(dragged: Style(opacity: 0.4)),
    Style(dragged: Style(width: 4))
  ),
  'selected': (
    Style(selected: Style(opacity: 0.5)),
    Style(selected: Style(width: 5))
  ),
  'scrolledUnder': (
    Style(scrolledUnder: Style(opacity: 0.6)),
    Style(scrolledUnder: Style(width: 6))
  ),
  'error': (Style(error: Style(opacity: 0.7)), Style(error: Style(width: 7))),
  'disabled': (
    Style(disabled: Style(opacity: 0.8)),
    Style(disabled: Style(width: 8))
  ),
  'hidden': (
    Style(hidden: Style(opacity: 0.9)),
    Style(hidden: Style(width: 9))
  ),
};

/// A style that has every property and every state, always the first or always
/// the second of both.
Style everything({bool second = false, bool hasImage = true}) => [
      for (final MapEntry(key: name, value: pair) in allProperties.entries)
        if (hasImage || name != 'image') pair,
      ...allStates.values,
    ].fold(const Style(), (all, pair) => all.merge(second ? pair.$2 : pair.$1));
