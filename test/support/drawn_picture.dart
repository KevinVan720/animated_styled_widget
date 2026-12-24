import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// A picture that doesn't come from a file.
class DrawnPicture extends ImageProvider<DrawnPicture> {
  const DrawnPicture._(this._image);

  final ui.Image _image;

  /// Draws a picture that is there until the test ends.
  static Future<DrawnPicture> create(WidgetTester tester, int width, int height,
      void Function(Canvas canvas) draw) async {
    final recorder = ui.PictureRecorder();
    draw(Canvas(recorder));
    final picture = recorder.endRecording();
    final image = await tester.runAsync(() => picture.toImage(width, height));
    picture.dispose();
    addTearDown(image!.dispose);
    addTearDown(forgetPictures);
    return DrawnPicture._(image);
  }

  /// Flutter would keep them for the next test.
  static void forgetPictures() => imageCache
    ..clear()
    ..clearLiveImages();

  @override
  Future<DrawnPicture> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(
          DrawnPicture key, ImageDecoderCallback decode) =>
      OneFrameImageStreamCompleter(
          Future.value(ImageInfo(image: _image.clone())));
}
