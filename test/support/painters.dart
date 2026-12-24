import 'package:animated_styled_widget/animated_styled_widget.dart';
import 'package:flutter/widgets.dart';

/// Draws brackets over the content of a box.
class Brackets extends StylePainter {
  const Brackets([this.color = const Color(0xFFCC2200)]);
  final Color color;

  @override
  void paintOver(Canvas canvas, StyledBox box) {
    super.paintOver(canvas, box);
    final Size(:width, :height) = box.size;
    canvas.drawPath(
        Path()
          ..moveTo(8, 2)
          ..lineTo(2, 2)
          ..lineTo(2, height - 2)
          ..lineTo(8, height - 2)
          ..moveTo(width - 8, 2)
          ..lineTo(width - 2, 2)
          ..lineTo(width - 2, height - 2)
          ..lineTo(width - 8, height - 2),
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3);
  }

  @override
  bool operator ==(Object other) => other is Brackets && other.color == color;
  @override
  int get hashCode => color.hashCode;
}

/// Draws some stripes below the content of a box.
class Stripes extends StylePainter {
  const Stripes(this.count);
  final int count;

  @override
  void paint(Canvas canvas, StyledBox box) {
    super.paint(canvas, box);
    canvas
      ..save()
      ..clipPath(box.path);
    for (int i = 0; i < count; i++) {
      canvas.drawRect(Rect.fromLTWH(i * 10, 0, 4, box.size.height),
          Paint()..color = const Color(0xFF0044CC));
    }
    canvas.restore();
  }

  @override
  bool operator ==(Object other) => other is Stripes && other.count == count;
  @override
  int get hashCode => count;
}
