import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// What a widget looks like.
class Pixels {
  Pixels(this.data, this.width);

  final Uint8List data;
  final int width;

  int get height => data.length ~/ 4 ~/ width;

  /// The color of the pixel at this place.
  Color at(int x, int y) {
    final i = (y * width + x) * 4;
    return Color.fromARGB(data[i + 3], data[i], data[i + 1], data[i + 2]);
  }

  /// Puts another [image] on top of this one.
  void draw(Pixels image, (int, int) corner) {
    final (left, top) = corner;
    for (int y = 0; y < image.height; y++) {
      final start = ((top + y) * width + left) * 4;
      data.setRange(
          start, start + image.width * 4, image.data, y * image.width * 4);
    }
  }

  /// How many pixels are visibly different from those of [other], and by how
  /// much the worst one is, from 0 to 255.
  (int, int) differenceTo(Pixels other) {
    expect((width, height), (other.width, other.height));
    int count = 0, worst = 0;
    for (int i = 0; i < data.length; i++) {
      final difference = (data[i] - other.data[i]).abs();
      if (difference > 10) count++;
      worst = max(worst, difference);
    }
    return (count, worst);
  }
}

const _screen = ValueKey('screen');

/// A page with a [child] in the middle, and with stripes behind it, so that
/// something translucent or blurred shows.
Widget _page(Widget child, Size size, TextDirection direction) =>
    Directionality(
      textDirection: direction,
      child: MediaQuery(
        data: const MediaQueryData(),
        child: Center(
          child: RepaintBoundary(
            key: _screen,
            child: SizedBox.fromSize(
              size: size,
              child: CustomPaint(
                painter: const _StripedPage(),
                child: Center(child: child),
              ),
            ),
          ),
        ),
      ),
    );

class _StripedPage extends CustomPainter {
  const _StripedPage();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(
        Offset.zero & size, Paint()..color = const Color(0xFFF6F3EB));
    for (double x = 0; x < size.width; x += 16) {
      canvas.drawRect(Rect.fromLTWH(x, 0, 8, size.height),
          Paint()..color = const Color(0xFF88BBAA));
    }
  }

  @override
  bool shouldRepaint(_StripedPage oldDelegate) => false;
}

/// Shows a [widget] and looks at it.
Future<Pixels> pixelsOf(WidgetTester tester, Widget widget,
    {Size size = const Size(160, 120),
    TextDirection direction = TextDirection.ltr}) async {
  await tester.pumpWidget(_page(widget, size, direction));
  // Pictures are there one frame later.
  await tester.pump();
  return pixelsNow(tester);
}

/// Looks at the last widget again.
Future<Pixels> pixelsNow(WidgetTester tester) async {
  final boundary =
      tester.renderObject<RenderRepaintBoundary>(find.byKey(_screen));
  final data = await tester.runAsync(() async {
    final image = await boundary.toImage();
    final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    image.dispose();
    return data;
  });
  return Pixels(data!.buffer.asUint8List(), boundary.size.width.toInt());
}
