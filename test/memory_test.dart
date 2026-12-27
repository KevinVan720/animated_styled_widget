@TestOn('vm')
library;

import 'dart:developer';

import 'package:animated_styled_widget/animated_styled_widget.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/box.dart';

/// Lets Dart clean up its memory.
Future<void> cleanUp() async {
  final start = reachabilityBarrier, garbage = <List<int>>[];
  while (reachabilityBarrier < start + 2) {
    garbage.add(List.generate(30000, (n) => n));
    if (garbage.length > 100) garbage.removeAt(0);
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  for (final isCovered in [false, true]) {
    testWidgets(
        'Nothing holds on to boxes that have gone away '
        '${isCovered ? 'below a page' : 'on their way'}', (tester) async {
      Widget build(double width, {bool isCovered = false}) => page(TickerMode(
            enabled: !isCovered,
            child: StyledContainer(
              style: const Style(
                  width: 300, height: 50, childAlignment: Alignment.center),
              child: StyledContainer(
                style: Style(width: width),
                child: const StyledContainer(child: Text('Hello')),
              ),
            ),
          ));
      await tester.pumpWidget(build(100));
      await tester.pumpWidget(build(200));
      await tester.wait(50);
      await tester.pumpWidget(build(200, isCovered: isCovered));
      await tester.wait(50);
      final boxes = [
        for (final element in find.byType(StyledContainer).evaluate())
          WeakReference(element.renderObject!),
      ];
      expect(boxes, hasLength(3));
      final width = tester.getSize(find.byType(StyledContainer).at(1)).width;
      expect(width, inExclusiveRange(100, 200));

      await tester.pumpWidget(const SizedBox());
      await tester.wait(50);
      await tester.runAsync(cleanUp);
      expect(boxes.map((box) => box.target), everyElement(isNull));
    });
  }
}
