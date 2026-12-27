import 'package:animated_styled_widget/animated_styled_widget.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/box.dart';

/// What a screen reader has been told: the label of each node, and what is in
/// it. Flutter would sort the nodes again if somebody asked it for them.
final _told = <int, (String, List<int>)>{};

/// Flutter gives this everything that it tells a screen reader.
class _Listener implements SemanticsUpdateBuilder {
  final _builder = SemanticsUpdateBuilder();

  // This way, it can listen to every version of Flutter.
  @override
  dynamic noSuchMethod(Invocation call) {
    final sent = call.namedArguments;
    switch (call.memberName) {
      case #updateNode:
        _told[sent[#id] as int] = (
          sent[#label] as String,
          sent[#childrenInTraversalOrder] as List<int>
        );
        return Function.apply(_builder.updateNode, const [], sent);
      case #updateCustomAction:
        return Function.apply(_builder.updateCustomAction, const [], sent);
      case _:
        return _builder.build();
    }
  }
}

class _Binding extends AutomatedTestWidgetsFlutterBinding {
  @override
  SemanticsUpdateBuilder createSemanticsUpdateBuilder() => _Listener();
}

/// The labels of all nodes that a screen reader knows, in its order.
List<String> _labels() {
  final labels = <String>[];
  void visit(int id) {
    final (label, children) = _told[id]!;
    labels.add(label);
    children.forEach(visit);
  }

  visit(0);
  return labels;
}

/// Everything that it can read.
List<String> _texts() => _labels().where((label) => label != '').toList();

const _motion = StyleMotion.curve(Duration(milliseconds: 300));

/// A line of text that a screen reader can go to.
Widget _line(String text, {double width = 60, double height = 20}) => Semantics(
    container: true,
    label: text,
    child: SizedBox(width: width, height: height));

/// Without a text direction, Flutter wouldn't sort anything. An app has one.
Widget _app(Widget child) => Semantics(
    textDirection: TextDirection.ltr,
    explicitChildNodes: true,
    child: page(child));

Widget _page(Widget box) => _app(Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [_line('before'), box, _line('after'), _line('end')],
    ));

void main() {
  _Binding();
  late SemanticsHandle semantics;

  void test(String description, Future<void> Function(WidgetTester) body) =>
      testWidgets(description, semanticsEnabled: false, (tester) async {
        _told.clear();
        semantics = tester.ensureSemantics();
        await body(tester);
        semantics.dispose();
      });

  // Only the page has no label.
  void expectNothingElse() =>
      expect(_labels().where((label) => label == ''), hasLength(2));

  group('A screen reader finds a box between its neighbours when it comes', () {
    const below = Style(offset: Offset(0, 25));
    final wide = _line('box', width: 300);
    Widget comes(bool isThere, Style from, {Widget? child}) => StyledContainer(
        style: Style(motion: _motion, hidden: from),
        hidden: !isThere,
        child: child ?? wide);
    Widget adds(bool isThere, Style from) => isThere
        ? StyledContainer(
            startsHidden: true,
            style: Style(motion: _motion, hidden: from),
            child: wide)
        : const SizedBox();
    for (final (name, build) in <(String, Widget Function(bool isThere))>[
      ('from below', (isThere) => comes(isThere, below)),
      ('from above', (is_) => comes(is_, const Style(offset: Offset(0, -45)))),
      ('from close by', (is_) => comes(is_, const Style(offset: Offset(0, 6)))),
      (
        'from one height below',
        (is_) => comes(is_, const Style(offsetFraction: Offset(0, 1)))
      ),
      (
        'with more than one line',
        (isThere) => comes(isThere, below,
            child: Column(children: [_line('box'), _line('and more')]))
      ),
      ('when somebody adds it', (isThere) => adds(isThere, below)),
      (
        'when somebody adds it close by',
        (is_) => adds(is_, const Style(offsetFraction: Offset(0, 0.3)))
      ),
      (
        'with keyframes',
        (isThere) => isThere
            ? StyledContainer(animations: const [
                Keyframes([below, Style()],
                    timeline: StyleTimeline.time(Duration(milliseconds: 300)))
              ], child: wide)
            : const SizedBox()
      ),
    ]) {
      test(name, (tester) async {
        Future<void> expectOrder(bool isThere) async {
          await tester.pumpWidget(_page(build(isThere)));
          await tester.pumpAndSettle();
          expect(_texts(), [
            'before',
            if (isThere) 'box',
            if (isThere && name == 'with more than one line') 'and more',
            'after',
            'end',
          ]);
          expectNothingElse();
        }

        await expectOrder(false);
        await expectOrder(true);
        await expectOrder(false);
        await expectOrder(true);
      });
    }
  });

  const all = ['before', 'box', 'after', 'end'];
  Widget comes(bool isThere, Style from, {Widget? child}) =>
      _page(StyledContainer(
          style: Style(motion: _motion, hidden: from),
          hidden: !isThere,
          child: child ?? _line('box', width: 300)));

  test('Also if it turns back on the way', (tester) async {
    const from = Style(offset: Offset(0, 25));
    for (final isThere in [false, true, false, true]) {
      await tester.pumpWidget(comes(isThere, from));
      await tester.wait(0);
      await tester.wait(150);
    }
    await tester.pumpAndSettle();
    expect(_texts(), all);
  });

  test('Also if somebody closes and opens it at once', (tester) async {
    const from = Style(offset: Offset(0, 25));
    await tester.pumpWidget(comes(true, from));
    await tester.pumpWidget(comes(false, from));
    await tester.wait(100);
    await tester.wait(100);
    await tester.pumpWidget(comes(true, from));
    await tester.wait(0);
    await tester.pumpAndSettle();
    expect(_texts(), all);
    expectNothingElse();
  });

  for (final (name, way, isNew) in const [
    ('all of the way', 25.0, false),
    ('a short way', 6.0, false),
    ('all of the way of a new box', 25.0, true),
  ]) {
    test('Also if a slow phone skips $name', (tester) async {
      Widget build(bool isThere) => _page(StyledContainer(
          key: ValueKey(isNew && isThere),
          startsHidden: isThere,
          style: Style(motion: _motion, hidden: Style(offset: Offset(0, way))),
          hidden: !isThere,
          child: _line('box', width: 300)));
      await tester.pumpWidget(build(false));
      await tester.pumpWidget(build(true));
      await tester.wait(0);
      await tester.wait(1000);
      expect(_texts(), all);
      await tester.pumpAndSettle();
      expect(_texts(), all);
      expectNothingElse();
    });
  }

  test('Also if it skips all of the way back', (tester) async {
    const from = Style(offset: Offset(0, 25));
    await tester.pumpWidget(comes(true, from));
    await tester.pumpWidget(comes(false, from));
    await tester.wait(0);
    await tester.wait(200);
    expect(_texts(), ['before', 'after', 'end']);
    await tester.pumpWidget(comes(true, from));
    expect(_texts(), hasLength(4));
    expect(_texts(), isNot(all));
    await tester.wait(1000);
    await tester.pumpAndSettle();
    expect(_texts(), all);
    expectNothingElse();
  });

  test('The page is still as soon as the box is there, or gone',
      (tester) async {
    const from = Style(offset: Offset(0, 25));
    for (final isThere in [false, true, false, true]) {
      await tester.pumpWidget(comes(isThere, from));
      while (tester.hasRunningAnimations) {
        await tester.wait(16);
      }
      expect(tester.binding.hasScheduledFrame, isFalse);
    }
    expect(_texts(), all);
  });

  test('Also if a spring goes further than its end', (tester) async {
    Widget build({required bool isThere}) => _page(StyledContainer(
        style: const Style(
            motion: StyleMotion.spring(bounce: 0.6),
            hidden: Style(turns: 0.25, transformAlignment: Alignment.topLeft)),
        hidden: !isThere,
        child: _line('box', width: 300)));
    await tester.pumpWidget(build(isThere: false));
    await tester.pumpWidget(build(isThere: true));
    await tester.pumpAndSettle();
    expect(_texts(), all);
    expectNothingElse();
  });

  for (final (name, motion) in [
    ('Also if it moves away and comes back later', _motion),
    ('Also if it does that at once', StyleMotion.none),
  ]) {
    test(name, (tester) async {
      Widget build(Offset offset) => _page(StyledContainer(
          style: Style(motion: motion, offset: offset), child: _line('box')));
      await tester.pumpWidget(build(Offset.zero));
      expect(_texts(), all);
      await tester.pumpWidget(build(const Offset(0, 45)));
      await tester.pumpAndSettle();
      expect(_texts(), ['before', 'after', 'end', 'box']);
      await tester.pumpWidget(build(Offset.zero));
      await tester.pumpAndSettle();
      expect(_texts(), all);
      expectNothingElse();
    });
  }

  for (final (name, from) in const [
    ('Also if it gets larger next to a lower one', Style(scale: 0)),
    ('Also if it is upside down first', Style(turns: 0.5)),
  ]) {
    test(name, (tester) async {
      Widget build({required bool isThere}) => _app(Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              StyledContainer(
                  style: Style(motion: _motion, hidden: from),
                  hidden: !isThere,
                  child: _line('box', height: 100)),
              _line('after'),
            ],
          ));
      await tester.pumpWidget(build(isThere: false));
      expect(_texts(), ['after']);
      await tester.pumpWidget(build(isThere: true));
      await tester.pumpAndSettle();
      expect(_texts(), ['box', 'after']);
    });
  }

  test('A button stays the same while it moves a bit', (tester) async {
    Widget build({required bool isPressed}) => _page(Semantics(
          container: true,
          button: true,
          label: 'box',
          child: StyledContainer(
              states: {if (isPressed) WidgetState.pressed},
              style: const Style(
                  motion: _motion,
                  width: 300,
                  height: 40,
                  pressed: Style(offset: Offset(0, 4), scale: 0.9))),
        ));
    await tester.pumpWidget(build(isPressed: false));
    final labels = _labels();
    for (final isPressed in [true, false]) {
      await tester.pumpWidget(build(isPressed: isPressed));
      do {
        expect(_labels(), labels);
        await tester.wait(16);
      } while (tester.hasRunningAnimations);
      expect(_labels(), labels);
    }
  });

  // A browser takes the focus away from what gets another place in its page.
  group('What has the focus', () {
    final focus = FocusNode();
    tearDownAll(focus.dispose);

    /// Lets a box come, and checks where a screen reader finds it if something
    /// gets the focus on its way.
    Future<void> comeWithFocus(
      WidgetTester tester,
      Widget Function(bool isThere) build,
      List<String> right, {
      required bool canSort,
    }) async {
      await tester.pumpWidget(build(false));
      await tester.pumpWidget(build(true));
      for (int i = 0; i < 4; i++) {
        await tester.wait(16);
      }
      focus.requestFocus();
      final before = _texts();
      expect(before, isNot(right));
      await tester.pumpAndSettle();
      expect(focus.hasFocus, isTrue);
      expect(_texts(), canSort ? right : before);
    }

    test('keeps its place in a browser', (tester) async {
      Widget build(bool isThere) =>
          comes(isThere, const Style(offset: Offset(0, 25)),
              child: Focus(focusNode: focus, child: _line('box', width: 300)));
      await comeWithFocus(tester, build, all, canSort: !kIsWeb);

      // The next time, it doesn't have it any more.
      await tester.pumpWidget(build(false));
      await tester.pumpAndSettle();
      expect(focus.hasFocus, isFalse);
      await tester.pumpWidget(build(true));
      await tester.pumpAndSettle();
      expect(_texts(), all);
    });

    test('also keeps it if the box comes over it', (tester) async {
      await comeWithFocus(
          tester,
          (isThere) => _app(Column(children: [
                Focus(focusNode: focus, child: _line('before')),
                StyledContainer(
                    style: const Style(
                        motion: _motion, hidden: Style(offset: Offset(0, -45))),
                    hidden: !isThere,
                    child: _line('box')),
              ])),
          ['before', 'box'],
          canSort: !kIsWeb);
    });

    test("doesn't matter if it is somewhere else", (tester) async {
      await comeWithFocus(
          tester,
          (isThere) => Column(children: [
                Focus(
                    focusNode: focus,
                    child: const SizedBox(width: 9, height: 9)),
                Expanded(
                    child: comes(isThere, const Style(offset: Offset(0, 25)))),
              ]),
          all,
          canSort: true);
    });
  });
}
