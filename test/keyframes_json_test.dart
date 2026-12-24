import 'dart:convert';

import 'package:animated_styled_widget/animated_styled_widget.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/all_properties.dart';
import 'support/box.dart';

/// The keyframes after they were saved to a file and read from it again.
Keyframes saved(Keyframes keyframes) =>
    Keyframes.fromJson(jsonDecode(jsonEncode(keyframes.toJson())) as Map);

const frames = [Style(), Style(turns: 1), Style(color: red)];

const triggers = [
  StyleTrigger.visible(),
  StyleTrigger.visible(fraction: 0.5),
  StyleTrigger.visible(once: false),
  StyleTrigger.enter(WidgetState.hovered),
  StyleTrigger.leave(WidgetState.selected),
  StyleTrigger.tap(),
];

const timelines = [
  StyleTimeline.time(Duration(seconds: 1)),
  StyleTimeline.time(Duration(microseconds: 1500),
      delay: Duration(milliseconds: 20)),
  StyleTimeline.time(Duration.zero),
  StyleTimeline.repeat(Duration(milliseconds: 300)),
  StyleTimeline.repeat(Duration(milliseconds: 300),
      reverse: true, delay: Duration(milliseconds: 20)),
  StyleTimeline.repeat(Duration(milliseconds: 300), count: 3),
  StyleTimeline.repeat(Duration(milliseconds: 300), count: 1, reverse: true),
  StyleTimeline.view(),
  StyleTimeline.view(axis: Axis.horizontal),
  StyleTimeline.scroll(),
  StyleTimeline.scroll(distance: 200),
  StyleTimeline.value(),
  StyleTimeline.state(WidgetState.error),
];

void main() {
  // Whoever has saved some today wants to load them in any later version, too.
  test('This is how they are saved', () {
    for (final (keyframes, expected) in const [
      (
        Keyframes([Style(), Style(turns: 1)]),
        {
          'frames': [
            <String, dynamic>{},
            {'turns': 1.0}
          ],
          'trigger': {'type': 'visible'},
          'timeline': {'type': 'time', 'duration': 400},
        }
      ),
      (
        Keyframes([Style(width: 5), Style(width: 7)],
            stops: [0.25, 1],
            curve: Curves.easeIn,
            curves: [Curves.easeOut],
            trigger: StyleTrigger.enter(WidgetState.hovered),
            timeline: StyleTimeline.repeat(Duration(milliseconds: 300),
                delay: Duration(milliseconds: 20), reverse: true),
            isEssential: true),
        {
          'frames': [
            {'width': 5.0},
            {'width': 7.0}
          ],
          'stops': [0.25, 1.0],
          'curve': 'easeIn',
          'curves': ['easeOut'],
          'trigger': {'type': 'enter', 'state': 'hovered'},
          'timeline': {
            'type': 'repeat',
            'duration': 300,
            'delay': 20,
            'reverse': true
          },
          'isEssential': true,
        }
      ),
      (
        Keyframes([Style()],
            trigger: StyleTrigger.visible(fraction: 0.5, once: false),
            timeline: StyleTimeline.repeat(Duration(seconds: 1), count: 2)),
        {
          'frames': [<String, dynamic>{}],
          'trigger': {'type': 'visible', 'fraction': 0.5, 'once': false},
          'timeline': {'type': 'repeat', 'duration': 1000, 'count': 2},
        }
      ),
    ]) {
      expect(jsonDecode(jsonEncode(keyframes.toJson())), expected);
      expect(Keyframes.fromJson(expected), keyframes);
    }
  });

  test('Saved keyframes are the same as before', () {
    for (final keyframes in [
      const Keyframes(frames),
      const Keyframes([Style()]),
      Keyframes([everything(hasImage: false).copyWith(painter: null)]),
      const Keyframes(frames, stops: [0, 0.25, 1]),
      const Keyframes(frames, curve: Curves.easeInOutCubic),
      const Keyframes(frames, curves: [Curves.easeIn, Cubic(0, 0.5, 0.5, 2)]),
      const Keyframes(frames, isEssential: true),
      for (final trigger in triggers) Keyframes(frames, trigger: trigger),
      for (final timeline in timelines) Keyframes(frames, timeline: timeline),
    ]) {
      final again = saved(keyframes);
      expect(again.toJson(), keyframes.toJson());
      if (keyframes.frames.first.painter == null) expect(again, keyframes);
    }
  });

  test('Each trigger and timeline says what it is', () {
    for (final all in <List<Object>>[triggers, timelines]) {
      // No two of them say the same.
      expect({for (final it in all) '$it'}, hasLength(all.length));
    }
    expect('${const StyleTrigger.enter(WidgetState.hovered)}',
        'StyleTrigger.enter(WidgetState.hovered)');
    expect('${const StyleTimeline.time(Duration(seconds: 1))}',
        startsWith('StyleTimeline.time(0:00:01'));
    expect('${const StyleTimeline.repeat(Duration(seconds: 1))}',
        startsWith('StyleTimeline.repeat(0:00:01'));
  });

  test('What belongs to a running app is left out, with a message', () {
    final messages = <String?>[];
    final print = debugPrint;
    debugPrint = (message, {wrapWidth}) => messages.add(message);
    addTearDown(() => debugPrint = print);
    final notifier = ValueNotifier(0.5);
    addTearDown(notifier.dispose);
    final controller = ScrollController();
    addTearDown(controller.dispose);

    for (final (keyframes, expected, words) in [
      (
        const Keyframes(frames, trigger: StyleTrigger.change('secret')),
        const Keyframes(frames, trigger: StyleTrigger.change(null)),
        ['value', 'trigger']
      ),
      (
        Keyframes(frames, trigger: StyleTrigger.listenable(notifier)),
        const Keyframes(frames, trigger: StyleTrigger.change(null)),
        ['listenable', 'trigger', 'ValueNotifier']
      ),
      (
        Keyframes(frames, timeline: StyleTimeline.animation(notifier)),
        const Keyframes(frames,
            timeline: StyleTimeline.animation(kAlwaysDismissedAnimation)),
        ['animation', 'timeline', 'ValueNotifier']
      ),
      (
        Keyframes(frames,
            timeline: StyleTimeline.listenable(notifier, () => 1)),
        const Keyframes(frames,
            timeline: StyleTimeline.animation(kAlwaysDismissedAnimation)),
        ['listenable', 'timeline', 'ValueNotifier']
      ),
      (
        Keyframes(frames,
            timeline:
                StyleTimeline.scroll(controller: controller, distance: 20)),
        const Keyframes(frames, timeline: StyleTimeline.scroll(distance: 20)),
        ['controller', 'timeline']
      ),
      (
        const Keyframes(frames, curve: Interval(0, 0.5)),
        const Keyframes(frames),
        ['curve', 'Interval']
      ),
      (
        const Keyframes(frames, curves: [Curves.easeIn, Threshold(0.5)]),
        const Keyframes(frames),
        ['curve', 'Threshold']
      ),
    ]) {
      messages.clear();
      expect(saved(keyframes), expected);
      expect(messages, hasLength(1), reason: '$words');
      expect(messages.single, stringContainsInOrder(words));
      expect(messages.single, isNot(contains('secret')));
      expect('${keyframes.toJson()}', isNot(contains('secret')));
    }
  });

  testWidgets('Whatever is missing does no harm', (tester) async {
    final notifier = ValueNotifier(0.5);
    addTearDown(notifier.dispose);
    final print = debugPrint;
    debugPrint = (_, {wrapWidth}) {};
    addTearDown(() => debugPrint = print);
    final starts =
        saved(Keyframes(frames, trigger: StyleTrigger.listenable(notifier)));
    final follows =
        saved(Keyframes(frames, timeline: StyleTimeline.animation(notifier)));
    debugPrint = print;
    Widget build(List<Keyframes> animations) =>
        page(StyledContainer(animations: animations));
    await tester.pumpWidget(build([starts, follows]));
    await tester.pumpAndSettle();
    expect(tester.style().turns ?? 0, 0);
    expect(tester.style().color, isNull);
    // Until somebody gives them something.
    await tester.pumpWidget(build([
      starts,
      follows.copyWith(timeline: StyleTimeline.animation(notifier)),
    ]));
    await tester.pumpAndSettle();
    expect(tester.style().turns, 1);
  });

  test('A mistake does not keep the rest from loading', () {
    final all = [
      for (final trigger in triggers)
        for (final timeline in timelines)
          Keyframes(frames,
              stops: const [0, 0.5, 1],
              curve: Curves.easeIn,
              curves: const [Curves.easeIn, Curves.easeOut],
              trigger: trigger,
              timeline: timeline),
    ];
    const mistakes = [
      null, 'nonsense', '', '-1', 3, -7.5, true, <dynamic>[], //
      ['nonsense', 4], [null, null], <String, dynamic>{},
      {'type': 'nonsense'}, {'type': 'visible', 'fraction': 'x'},
      {'type': 'visible', 'fraction': 7}, {'type': 'enter'},
      {'type': 'leave', 'state': 'nonsense'}, {'type': 'time'},
      {'type': 'time', 'duration': -5, 'delay': 'x'},
      {'type': 'repeat', 'duration': 100, 'count': -5},
      {'type': 'repeat', 'duration': 100, 'count': 0},
      {'type': 'scroll', 'distance': 0}, {'type': 'view', 'axis': 4},
      {'type': 'state', 'state': 4}, {'type': 'state'},
    ];
    for (final keyframes in all) {
      final json = keyframes.toJson();
      for (final name in json.keys) {
        for (final mistake in mistakes) {
          final read = Keyframes.fromJson({...json, name: mistake});
          // Everything else is still there, and it can play.
          final again = read.toJson();
          for (final other in json.keys) {
            // The number of stops and curves depends on the frames.
            if (other == name || name == 'frames') continue;
            expect(again[other], json[other], reason: '$name: $mistake');
          }
          expect(read.frames, isNotEmpty);
          expect(() => saved(read), returnsNormally);
        }
      }
    }
    expect(Keyframes.fromJson(const {}), const Keyframes([Style()]));
    expect(
        Keyframes.fromJson(const {
          'frames': [
            {'width': 5},
            'nonsense',
            {'width': 'nonsense', 'height': 7},
          ],
        }),
        const Keyframes([Style(width: 5), Style(), Style(height: 7)]));
  });
}
