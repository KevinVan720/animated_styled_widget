import 'dart:ui' as ui;

import 'package:animated_styled_widget/animated_styled_widget.dart';
import 'package:animated_styled_widget_example/animations_page.dart';
import 'package:animated_styled_widget_example/buttons_page.dart';
import 'package:animated_styled_widget_example/drag_page.dart';
import 'package:animated_styled_widget_example/drawings_page.dart';
import 'package:animated_styled_widget_example/layout_page.dart';
import 'package:animated_styled_widget_example/main.dart';
import 'package:animated_styled_widget_example/mix_page.dart';
import 'package:animated_styled_widget_example/random_page.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

/// Lets all motions end. Some animations never do.
Future<void> settle(WidgetTester tester) async {
  await tester.pump();
  for (int i = 0; i < 20; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// Shows a [page] on a phone that is high enough for all of it.
Future<void> show(WidgetTester tester, Widget page) async {
  tester.view.physicalSize = const Size(390, 1200);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester
      .pumpWidget(RepaintBoundary(key: _page, child: MaterialApp(home: page)));
  await settle(tester);
}

const _page = ValueKey('page');

/// The color of the [page] at a place on the screen, and what it says.
Future<Color> colorAt(WidgetTester tester, Offset place) async {
  final page = tester.renderObject<RenderRepaintBoundary>(find.byKey(_page));
  final color = await tester.runAsync(() async {
    final image = await page.toImage();
    final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    final at = (place.dy.floor() * image.width + place.dx.floor()) * 4;
    image.dispose();
    final [red, green, blue, alpha] = data!.buffer.asUint8List(at, 4);
    return Color.fromARGB(alpha, red, green, blue);
  });
  return color!;
}

/// Finds the box of an example by something that only its style has.
Finder boxWith(bool Function(Style style) test) => find.byWidgetPredicate(
    (widget) => widget is StyledContainer && test(widget.style),
    skipOffstage: false);

Style styleOf(WidgetTester tester, Finder finder) =>
    tester.widget<StyledContainer>(finder).style;

void main() {
  const pages = {
    'Buttons': ButtonsPage(),
    'Open and close': LayoutPage(),
    'Animations': AnimationsPage(),
    'Mix and match': MixPage(),
    'Drag': DragPage(),
    'Drawings': DrawingsPage(),
    'Any style': RandomPage(),
  };

  testWidgets('The box on the home page has five styles', (tester) async {
    await tester.pumpWidget(const ExampleApp());
    final box = find.byType(StyledContainer);
    final sizes = <Size>[];
    for (int i = 0; i < 6; i++) {
      await settle(tester);
      sizes.add(tester.getSize(box));
      await tester.tap(find.text('Tap me'));
    }
    expect(sizes.last, sizes.first);
    expect(sizes.toSet(), hasLength(5));
  });

  for (final MapEntry(key: name, value: page) in pages.entries) {
    testWidgets('$name opens from the home page', (tester) async {
      await tester.pumpWidget(const ExampleApp());
      await tester.scrollUntilVisible(find.text(name), 100);
      await tester.tap(find.text(name));
      await settle(tester);
      expect(find.byType(page.runtimeType), findsOneWidget);
      await tester.pageBack();
      await settle(tester);
      expect(find.byType(HomePage), findsOneWidget);
    });

    testWidgets('$name fits on small screens and with large texts',
        (tester) async {
      for (final (size, scale) in const [
        (Size(320, 568), 1.0), (Size(390, 844), 2.0), (Size(390, 844), 3.0), //
        (Size(1200, 800), 1.0),
      ]) {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(MaterialApp(
          theme: ThemeData.dark(),
          home: MediaQuery(
            data: MediaQueryData(
                size: size, textScaler: TextScaler.linear(scale)),
            child: page,
          ),
        ));
        await settle(tester);
        expect(tester.takeException(), isNull, reason: '$size $scale');
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('$name can be used with a screen reader', (tester) async {
      final semantics = tester.ensureSemantics();
      await show(tester, page);
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      await tester.pumpWidget(const SizedBox());
      semantics.dispose();
    });
  }

  testWidgets('Buttons count taps and can be disabled', (tester) async {
    await show(tester, const ButtonsPage());
    for (final name in ['Raised', 'Soft', 'Neon']) {
      await tester.tap(find.text(name));
    }
    await settle(tester);
    expect(find.textContaining('Tapped 3 times'), findsOneWidget);
    await tester.tap(find.byType(Switch));
    await settle(tester);
    await tester.tap(find.text('Raised'));
    await settle(tester);
    expect(find.textContaining('Tapped 3 times'), findsOneWidget);
  });

  testWidgets('Answers open and close', (tester) async {
    await show(tester, const LayoutPage());
    double heightOf(String start) => tester
        .getSize(find
            .ancestor(
                of: find.textContaining(start),
                matching: find.byType(StyledContainer))
            .first)
        .height;
    expect(heightOf('Yes, until'), greaterThan(30));
    expect(heightOf('With a card'), 0);
    await tester.tap(find.text('How do I pay?'));
    await settle(tester);
    expect(heightOf('Yes, until'), 0);
    expect(heightOf('With a card'), greaterThan(30));
  });

  testWidgets('The basket can be emptied and filled again', (tester) async {
    await show(tester, const LayoutPage());
    final back = find.text('Put everything back');
    final bottom = tester.getTopLeft(back).dy;
    await tester.tap(find.byTooltip('Remove Lemonade'));
    await settle(tester);
    expect(tester.getTopLeft(back).dy, lessThan(bottom - 40));
    await tester.tap(back);
    await settle(tester);
    expect(tester.getTopLeft(back).dy, bottom);
  });

  testWidgets('A wrong password shakes, and the right one does not',
      (tester) async {
    await show(tester, const AnimationsPage());
    final field = find.byType(TextField);
    final place = tester.getTopLeft(field);
    Future<double> shake(String password) async {
      await tester.enterText(field, password);
      await tester.tap(find.text('Sign in'));
      await tester.pump();
      double most = 0;
      for (int i = 0; i < 60; i++) {
        await tester.pump(const Duration(milliseconds: 16));
        final moved = (tester.getTopLeft(field) - place).dx.abs();
        if (moved > most) most = moved;
      }
      return most;
    }

    expect(await shake('1234'), greaterThan(5));
    expect(find.textContaining('That is wrong'), findsOneWidget);
    expect(await shake('flutter'), 0);
    expect(find.text('Welcome back!'), findsOneWidget);
    // It is still right while it goes away.
    await tester.enterText(field, 'flutter1');
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('Welcome back!'), findsOneWidget);
  });

  testWidgets('The sky and the line at the top follow the scrolling',
      (tester) async {
    await show(tester, const AnimationsPage());
    final sky = boxWith((style) => style.height == 160);
    final line = boxWith((style) => style.height == 4);
    Future<Color> skyColor() =>
        colorAt(tester, tester.getBottomLeft(sky) + const Offset(100, -4));
    Future<Color> lineColor(double x) =>
        colorAt(tester, tester.getTopLeft(line) + Offset(x, 2));
    final day = await skyColor(), empty = await lineColor(20);

    await tester.drag(find.byType(ListView), const Offset(0, -120));
    await tester.pump();
    final night = await skyColor();
    expect(night, isNot(day));
    final full = await lineColor(20);
    expect(full, isNot(empty));
    expect(await lineColor(380), isNot(full));
    // Nothing goes on when nobody scrolls.
    await tester.pump(const Duration(seconds: 1));
    expect(await skyColor(), night);

    await tester.drag(find.byType(ListView), const Offset(0, 300));
    await settle(tester);
    expect(await skyColor(), day);
    expect(await lineColor(20), empty);
    await tester.drag(find.byType(ListView), const Offset(0, -3000));
    await tester.pump();
    expect(await lineColor(380), full);
  });

  testWidgets('The bell rings with each tap, and waits for a tap with a mouse',
      (tester) async {
    await show(tester, const AnimationsPage());
    final bell = find.byIcon(Icons.notifications);
    final place = tester.getRect(bell);
    double angle() => tester.getBottomLeft(bell).dy - place.bottom;
    for (int i = 0; i < 2; i++) {
      await tester.tap(bell);
      await tester.pump();
      double most = 0;
      for (int i = 0; i < 50; i++) {
        await tester.pump(const Duration(milliseconds: 16));
        if (angle().abs() > most) most = angle().abs();
      }
      expect(most, greaterThan(4));
      expect(tester.getRect(bell), place);
    }

    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    await mouse.moveTo(place.center);
    await tester.pump();
    final sizes = <double>{};
    for (int i = 0; i < 100; i++) {
      await tester.pump(const Duration(milliseconds: 16));
      final corners = tester.getBottomRight(bell) - tester.getTopLeft(bell);
      sizes.add(corners.dx.roundToDouble());
    }
    expect(sizes, containsAll(<double>[33, 35, 37]));
    await mouse.moveTo(Offset.zero);
    await settle(tester);
    expect(tester.getRect(bell), place);
  });

  testWidgets('The record follows the song, no matter who moves it',
      (tester) async {
    await show(tester, const AnimationsPage());
    double progress() => tester.widget<Slider>(find.byType(Slider)).value;
    // A color of the record that is only on two sides of it.
    final record = tester.getRect(boxWith((style) => style.width == 96));
    Future<Color> color() =>
        colorAt(tester, record.centerLeft + const Offset(9, 0));
    final still = await color();
    await tester.tap(find.byTooltip('Play'));
    final colors = <Color>{};
    for (int i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
      colors.add(await color());
    }
    expect(colors.length, greaterThan(4));
    expect(progress(), closeTo(0.05, 0.01));

    await tester.tap(find.byTooltip('Pause'));
    await tester.pump();
    final paused = await color();
    await settle(tester);
    expect(await color(), paused);
    await tester
        .tapAt(tester.getTopLeft(find.byType(Slider)) + const Offset(24, 24));
    await settle(tester);
    expect(progress(), 0);
    expect(await color(), still);

    // It stops at the end, and starts again.
    await tester
        .tapAt(tester.getTopRight(find.byType(Slider)) + const Offset(-26, 24));
    await tester.tap(find.byTooltip('Play'));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    expect(progress(), 1);
    await tester.tap(find.byTooltip('Play'));
    await settle(tester);
    expect(progress(), closeTo(0.1, 0.02));
  });

  testWidgets('Bars appear one by one each time that they are seen',
      (tester) async {
    await show(tester, const AnimationsPage());
    final bars = boxWith((style) => style.height == 72 && style.width == null);
    Future<List<bool>> areThere() async {
      final page = await colorAt(tester, const Offset(4, 1190));
      return [
        for (int i = 0; i < 5; i++)
          await colorAt(tester, tester.getCenter(bars.at(i))) != page,
      ];
    }

    for (int i = 0; i < 2; i++) {
      await tester.drag(find.byType(ListView), const Offset(0, -3000));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 16));
      expect(await areThere(), everyElement(isFalse));
      await tester.pump(const Duration(milliseconds: 200));
      expect(await areThere(), [true, true, false, false, false]);
      await settle(tester);
      expect(await areThere(), everyElement(isTrue));
      await tester.drag(find.byType(ListView), const Offset(0, 3000));
      await settle(tester);
    }
  });

  testWidgets('Every trigger goes together with every timeline',
      (tester) async {
    await show(tester, const MixPage());
    tester.view.physicalSize = const Size(390, 844);
    await settle(tester);
    final box = boxWith((style) => style.color == Colors.indigo);
    final page =
        tester.state<ScrollableState>(find.byType(Scrollable).first).position;
    expect(page.maxScrollExtent, greaterThan(400));
    Future<void> tap(Type type) async {
      final below = tester.getRect(find.byType(type)).bottom - 834;
      if (below > 0) page.jumpTo(page.pixels + below);
      await tester.pump();
      await tester.tap(find.byType(type));
    }

    for (final trigger in [
      'You see it', 'You hold it', 'You tap it', 'A number changes', //
    ]) {
      for (final timeline in [
        'The time', 'The time, again and again', 'The page', 'A slider', //
      ]) {
        page.jumpTo(0);
        await tester.pump();
        await tester.tap(find.text(trigger));
        await tester.tap(find.text(timeline));
        await tester.pump();
        // It doesn't matter for as long as the animation hasn't started.
        if (timeline == 'A slider') await tap(Slider);
        final reason = '$trigger, $timeline';
        Future<double> red() async =>
            (await colorAt(tester, tester.getCenter(box))).r;
        if (trigger != 'You see it') {
          await settle(tester);
          expect(await red(), closeTo(Colors.indigo.r, 0.01), reason: reason);
        }

        final finger = trigger == 'You hold it'
            ? await tester.startGesture(tester.getCenter(box))
            : null;
        if (trigger == 'You tap it') await tester.tap(box);
        if (trigger == 'A number changes') await tap(FilledButton);
        await tester.pump();
        if (timeline == 'The page') page.jumpTo(page.pixels + 100);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        expect(await red(), greaterThan(Colors.indigo.r + 0.1), reason: reason);
        await finger?.up();
      }
    }
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('The window goes into the corner that it is thrown to',
      (tester) async {
    await show(tester, const DragPage());
    final window = find.byIcon(Icons.face);
    final area = tester.getRect(find.byType(StyledContainer).first);
    Offset place() => tester.getCenter(window);
    final start = place();
    expect(start.dx > area.center.dx && start.dy > area.center.dy, isTrue);

    // As soon as Flutter knows that this is no tap, it follows the finger.
    final gesture = await tester.startGesture(start);
    await gesture.moveBy(const Offset(-40, 0));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    final from = place().dx;
    for (int i = 1; i <= 6; i++) {
      await gesture.moveBy(const Offset(-10, 0));
      await tester.pump(const Duration(milliseconds: 16));
      expect(place().dx,
          inExclusiveRange(from - 10 * i - 0.1, from - 10 * (i - 2) + 0.1));
    }
    // It was slow, and is still nearer to the corner that it comes from.
    await tester.pump(const Duration(milliseconds: 200));
    await gesture.up();
    await settle(tester);
    expect(place(), offsetMoreOrLessEquals(start, epsilon: 0.1));

    await tester.fling(window, const Offset(-60, -60), 2000);
    await settle(tester);
    expect(place().dx, lessThan(area.center.dx));
    expect(place().dy, lessThan(area.center.dy));

    // There is another way, too.
    await tester.tap(window);
    await settle(tester);
    expect(place().dx, greaterThan(area.center.dx));
    expect(place().dy, lessThan(area.center.dy));
  });

  testWidgets('Tasks, the switch and the gauge react', (tester) async {
    final semantics = tester.ensureSemantics();
    await show(tester, const DrawingsPage());
    await tester.tap(find.text('Heat the oven'));
    await tester.tap(find.bySemanticsLabel('Night'));
    await tester.tap(find.text('75'));
    await settle(tester);
    expect(
        tester.getSemantics(find.text('Heat the oven')),
        matchesSemantics(
            label: 'Heat the oven',
            hasCheckedState: true,
            isChecked: true,
            hasTapAction: true));
    expect(find.text('75'), findsNWidgets(2));
    semantics.dispose();
  });

  testWidgets('Random styles play until they are paused', (tester) async {
    await show(tester, const RandomPage());
    final box = find.byType(StyledContainer).first;
    final first = styleOf(tester, box);
    await tester.tap(find.text('Bouncy'));
    await tester.tap(find.text('Play'));
    await settle(tester);
    final second = styleOf(tester, box);
    expect(second, isNot(first));
    await tester.tap(find.text('Pause'));
    await settle(tester);
    final third = styleOf(tester, box);
    await settle(tester);
    expect(styleOf(tester, box), third);
  });
}
