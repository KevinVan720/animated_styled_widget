import 'package:flutter/painting.dart';

/// The text style that a box with its [own] one has, with everything that the
/// text [around] it gives to it.
///
/// So on the way to a box with the [next] one, nothing in it has to start from
/// nowhere.
TextStyle completeTextStyle(TextStyle around, TextStyle? own, TextStyle? next) {
  TextStyle style = around.merge(own);
  final other = around.merge(next);

  // A line fades in and out, instead of being there at once.
  if (!_hasLine(style) && _hasLine(other)) {
    style = style.copyWith(
      decoration: other.decoration,
      decorationStyle: other.decorationStyle,
      decorationThickness: other.decorationThickness,
      decorationColor: _lineColor(other).withValues(alpha: 0),
    );
  } else if (_hasLine(style)) {
    style = style.copyWith(decorationColor: _lineColor(style));
  }

  return style.copyWith(
    inherit: true,
    fontSize: style.fontSize ?? kDefaultFontSize,
    letterSpacing: style.letterSpacing ?? 0,
    wordSpacing: style.wordSpacing ?? 0,
    height: style.height ??
        (other.height == null || other.height == kTextHeightNone
            ? null
            : _naturalHeight(style)),
  );
}

bool _hasLine(TextStyle style) =>
    style.decoration != null && style.decoration != TextDecoration.none;

Color _lineColor(TextStyle style) =>
    style.decorationColor ?? style.color ?? const Color(0xFFFFFFFF);

/// How high a line is without a [TextStyle.height], as a multiple of the font
/// size.
double _naturalHeight(TextStyle style) {
  final painter = TextPainter(
      text: TextSpan(text: ' ', style: style), textDirection: TextDirection.ltr)
    ..layout();
  final height = painter.preferredLineHeight;
  painter.dispose();
  return height / (style.fontSize ?? kDefaultFontSize);
}

/// Whether letters between texts that look like [around] are the same with both
/// styles, except for their size.
bool haveSameFont(TextStyle around, TextStyle? a, TextStyle? b) {
  if (identical(a, b)) return true;
  (String?, FontWeight, FontStyle) fontOf(TextStyle? own) {
    final TextStyle(:fontFamily, :fontWeight, :fontStyle) = around.merge(own);
    return (
      fontFamily,
      fontWeight ?? FontWeight.normal,
      fontStyle ?? FontStyle.normal
    );
  }

  return fontOf(a) == fontOf(b);
}
