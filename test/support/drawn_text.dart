import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// A [Text] that looks the same on every computer.
///
/// Its letters are blocks, like those of Flutter's font for tests. But the font
/// has soft edges on a Mac and hard ones on Linux, so a picture of it only fits
/// one of them.
class DrawnText extends StatelessWidget {
  const DrawnText(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    final DefaultTextStyle(:style, :textAlign) = DefaultTextStyle.of(context);
    return _Letters(
        TextSpan(text: text, style: style), textAlign ?? TextAlign.start);
  }
}

class _Letters extends RichText {
  _Letters(TextSpan text, TextAlign textAlign)
      : super(text: text, textAlign: textAlign);

  @override
  RenderParagraph createRenderObject(BuildContext context) =>
      _RenderLetters(text,
          textAlign: textAlign, textDirection: Directionality.of(context));
}

class _RenderLetters extends RenderParagraph {
  _RenderLetters(super.text, {super.textAlign, required super.textDirection});

  @override
  void paint(PaintingContext context, Offset offset) {
    final letters = text.toPlainText();
    final paint = Paint()..color = text.style!.color!;
    // Like any other text, it cuts off what doesn't fit.
    final canvas = context.canvas
      ..save()
      ..clipRect(offset & size);
    for (int i = 0; i < letters.length; i++) {
      if (letters[i] == ' ') continue;
      final letter = TextSelection(baseOffset: i, extentOffset: i + 1);
      for (final box in getBoxesForSelection(letter)) {
        canvas.drawRect(box.toRect().shift(offset), paint);
      }
    }
    canvas.restore();
  }
}
