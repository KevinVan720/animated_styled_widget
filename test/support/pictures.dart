import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';

import 'pixels.dart';

/// Compares [images] of the same size with a picture in the folder
/// `test/pictures` that has all of them.
///
/// Each of them is compared on its own, and the names of those that have
/// changed are in the message. Edges may be a little smoother or harder than in
/// the picture, because this depends on the computer and the version of
/// Flutter. But if something has moved by half a pixel, it is noticed.
///
/// If something has to look different, run `flutter test --update-goldens`, and
/// look at the pictures before you commit them.
Future<void> expectPicture(
    WidgetTester tester, String name, Map<String, Pixels> images,
    {int columns = 7}) async {
  final Pixels(:width, :height) = images.values.first;
  final rows = (images.length / columns).ceil();
  final all =
      Pixels(Uint8List(columns * width * rows * height * 4), columns * width);
  (int, int) placeOf(int i) => (i % columns * width, i ~/ columns * height);
  for (final (i, image) in images.values.indexed) {
    expect((image.width, image.height), (width, height));
    all.draw(image, placeOf(i));
  }

  final file = File('test/pictures/$name.png');
  Future<void> save(File file) => tester.runAsync(() async {
        final image = await _imageOf(all);
        final png = await image.toByteData(format: ui.ImageByteFormat.png);
        image.dispose();
        file
          ..createSync(recursive: true)
          ..writeAsBytesSync(png!.buffer.asUint8List());
      });

  if (autoUpdateGoldenFiles) return save(file);
  expect(file.existsSync(), isTrue, reason: '${file.path} is missing.');
  final expected = (await tester.runAsync(() => _read(file)))!;
  expect((all.width, all.height), (expected.width, expected.height),
      reason: 'The number of images in ${file.path} has changed.');
  final changed = [
    for (final (i, name) in images.keys.indexed)
      if (_changedPixels(all, expected, placeOf(i), width, height)
          case final pixels when pixels > 12)
        '$name ($pixels pixels)',
  ];
  if (changed.isEmpty) return;
  final now = File('test/failures/$name.png');
  await save(now);
  fail('These look different in ${now.path} than in ${file.path}:\n'
      '${changed.join('\n')}');
}

/// How many pixels have changed by more than a quarter.
int _changedPixels(
    Pixels a, Pixels b, (int, int) corner, int width, int height) {
  final (left, top) = corner;
  int count = 0;
  for (int y = top; y < top + height; y++) {
    for (int x = left; x < left + width; x++) {
      for (int i = (y * a.width + x) * 4, k = 0; k < 3; k++) {
        if ((a.data[i + k] - b.data[i + k]).abs() > 64) {
          count++;
          break;
        }
      }
    }
  }
  return count;
}

Future<ui.Image> _imageOf(Pixels pixels) async {
  final buffer = await ui.ImmutableBuffer.fromUint8List(pixels.data);
  final codec = await ui.ImageDescriptor.raw(buffer,
          width: pixels.width,
          height: pixels.height,
          pixelFormat: ui.PixelFormat.rgba8888)
      .instantiateCodec();
  final frame = await codec.getNextFrame();
  codec.dispose();
  return frame.image;
}

Future<Pixels> _read(File file) async {
  final codec = await ui.instantiateImageCodec(file.readAsBytesSync());
  final image = (await codec.getNextFrame()).image;
  final data = await image.toByteData();
  final pixels = Pixels(data!.buffer.asUint8List(), image.width);
  image.dispose();
  codec.dispose();
  return pixels;
}
