import 'dart:io';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// Every frame of a change, to find out whether something jumps.
class Film {
  Film(this.frames, this.images);

  /// The pixels of each frame.
  final List<Uint8List> frames;
  final List<ui.Image> images;

  /// How much is different between two frames, in pixels from black to white.
  static double difference(Uint8List a, Uint8List b) {
    double sum = 0;
    for (int i = 0; i < a.length; i += 4) {
      final red = (a[i] - b[i]).abs(), green = (a[i + 1] - b[i + 1]).abs();
      sum += max(max(red, green), (a[i + 2] - b[i + 2]).abs()) / 255;
    }
    return sum;
  }

  /// How much changes in each frame.
  late final List<double> changes = [
    for (int i = 1; i < frames.length; i++)
      difference(frames[i - 1], frames[i]),
  ];

  /// How much changes in all of them.
  double get change => changes.fold(0, (sum, change) => sum + change);

  /// The share of the whole change that happens in the frame that changes most,
  /// and the number of this frame.
  (double, int) get biggest {
    if (change < 1) return (0, 0);
    final most = changes.reduce(max);
    return (most / change, changes.indexOf(most) + 1);
  }

  /// How much more changes in one frame than in those around it, and the number
  /// of this frame. A box that moves evenly has about 1, and one that snaps
  /// somewhere has more than 3.
  (double, int) get jump {
    double most = 0;
    int at = 0;
    for (int i = 0; i < changes.length; i++) {
      final around = [
        for (final k in [i - 2, i - 1, i + 1, i + 2])
          if (k >= 0 && k < changes.length) changes[k],
      ]..sort();
      final ratio = changes[i] / (around[around.length ~/ 2] + 60);
      if (ratio > most) (most, at) = (ratio, i + 1);
    }
    return (most, at);
  }
}

/// Saves some frames of each film as a row of a picture, to look at them.
Future<void> saveSheet(
        WidgetTester tester, String path, List<(Film, List<int>)> rows) =>
    tester.runAsync(() async {
      final ui.Image(:width, :height) = rows.first.$1.images.first;
      final recorder = ui.PictureRecorder(), canvas = Canvas(recorder);
      int columns = 0;
      for (final (row, (film, at)) in rows.indexed) {
        columns = max(columns, at.length);
        for (final (index, frame) in at.indexed) {
          canvas.drawImage(film.images[frame.clamp(0, film.images.length - 1)],
              Offset(index * (width + 2.0), row * (height + 2.0)), Paint());
        }
      }
      final image = await recorder
          .endRecording()
          .toImage((width + 2) * columns, (height + 2) * rows.length);
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      File(path).writeAsBytesSync(data!.buffer.asUint8List());
    });

const _screen = ValueKey('film');

/// A page with nothing but the [child] in the middle.
Widget _stage(Widget child, {required Size size}) => Directionality(
      textDirection: TextDirection.ltr,
      child: MediaQuery(
        data: const MediaQueryData(),
        child: DefaultTextStyle(
          style: const TextStyle(
              color: Color(0xFF1C1F22), fontSize: 15, fontFamily: 'Roboto'),
          child: Center(
            child: RepaintBoundary(
              key: _screen,
              child: ColoredBox(
                color: const Color(0xFFF6F3EB),
                child: SizedBox.fromSize(
                  size: size,
                  child: Center(child: child),
                ),
              ),
            ),
          ),
        ),
      ),
    );

/// Films what happens if [build] gives a widget for another step.
///
/// The [steps] say in which frame it goes to which one. A frame takes 16 ms.
Future<Film> film(
  WidgetTester tester,
  Widget Function(int step) build, {
  Map<int, int> steps = const {0: 1},
  int frames = 28,
  required Size size,
  double pixelRatio = 1,
}) async {
  final pixels = <Uint8List>[], images = <ui.Image>[];
  Future<void> shoot() => tester.runAsync(() async {
        final boundary =
            tester.renderObject<RenderRepaintBoundary>(find.byKey(_screen));
        final image = await boundary.toImage(pixelRatio: pixelRatio);
        images.add(image);
        pixels.add((await image.toByteData())!.buffer.asUint8List());
      });

  await tester.pumpWidget(_stage(build(0), size: size));
  await tester.pump(const Duration(seconds: 2));
  await tester.pump(const Duration(seconds: 2));
  await shoot();
  for (int i = 0; i < frames; i++) {
    if (steps[i] case final step?) {
      await tester.pumpWidget(_stage(build(step), size: size));
    }
    await tester.pump(const Duration(milliseconds: 16));
    await shoot();
  }
  return Film(pixels, images);
}

/// Loads the fonts that come with Flutter. The one for tests has only boxes, in
/// which nobody could see that a font is bold.
Future<void> loadFonts(WidgetTester tester) => tester.runAsync(() async {
      final root = Platform.environment['FLUTTER_ROOT'];
      final folder = Directory('$root/bin/cache/artifacts/material_fonts');
      if (!folder.existsSync()) return;
      Future<void> load(String family, List<String> files) async {
        final loader = FontLoader(family);
        for (final file in files) {
          loader.addFont(File('${folder.path}/$file.ttf')
              .readAsBytes()
              .then(ByteData.sublistView));
        }
        await loader.load();
      }

      await load('Roboto', ['Roboto-Regular', 'Roboto-Black', 'Roboto-Italic']);
      await load('Condensed', ['RobotoCondensed-Regular']);
    });
