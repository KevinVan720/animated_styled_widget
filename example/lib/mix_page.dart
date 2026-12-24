import 'package:animated_styled_widget/animated_styled_widget.dart';
import 'package:flutter/material.dart';

import 'layout.dart';

/// Any trigger goes together with any timeline. This is the place to try them
/// all.
class MixPage extends StatefulWidget {
  const MixPage({super.key});

  @override
  State<MixPage> createState() => _MixPageState();
}

class _MixPageState extends State<MixPage> {
  static const _frames = [
    Style(),
    Style(
      turns: 0.5,
      scale: 1.4,
      color: Colors.pink,
      shape: StarShapeBorder(corners: 5, cornerRadius: 10),
    ),
    Style(turns: 1),
  ];

  static const _triggers = [
    ('You see it', 'Scroll the box away and back.', 'visible(once: false)'),
    ('You hold it', 'Hold the box.', 'enter(WidgetState.pressed)'),
    ('You tap it', 'Tap the box.', 'tap()'),
    ('A number changes', 'Change the number.', 'change(number)'),
  ];
  static const _timelines = [
    ('The time', '', 'time(Duration(seconds: 1))'),
    ('The time, again and again', '', 'repeat(Duration(seconds: 2))'),
    ('The page', 'Scroll the page.', 'view()'),
    ('A slider', 'Move the slider.', 'value()'),
  ];

  int _trigger = 0, _timeline = 0, _number = 0;
  double _value = 0;

  /// Each choice is a new box, which starts at the beginning.
  int _box = 0;

  void _choose({int? trigger, int? timeline}) => setState(() {
        _trigger = trigger ?? _trigger;
        _timeline = timeline ?? _timeline;
        _box++;
      });

  StyleTrigger get _anyTrigger => switch (_trigger) {
        0 => const StyleTrigger.visible(once: false),
        1 => const StyleTrigger.enter(WidgetState.pressed),
        2 => const StyleTrigger.tap(),
        _ => StyleTrigger.change(_number),
      };

  StyleTimeline get _anyTimeline => switch (_timeline) {
        0 => const StyleTimeline.time(Duration(seconds: 1)),
        1 => const StyleTimeline.repeat(Duration(seconds: 2)),
        2 => const StyleTimeline.view(),
        _ => const StyleTimeline.value(),
      };

  @override
  Widget build(BuildContext context) {
    final (_, start, trigger) = _triggers[_trigger];
    final (_, follow, timeline) = _timelines[_timeline];
    return ExamplePage(
      title: 'Mix and match',
      children: [
        const SectionTitle('It starts when'),
        _Choices(
          [for (final (name, _, _) in _triggers) name],
          chosen: _trigger,
          onChosen: (index) => _choose(trigger: index),
        ),
        const SectionTitle('It follows'),
        _Choices(
          [for (final (name, _, _) in _timelines) name],
          chosen: _timeline,
          onChosen: (index) => _choose(timeline: index),
        ),
        Text([start, follow].join(' '), textAlign: TextAlign.center),
        SizedBox(
          height: 160,
          child: Center(
            child: StyledContainer(
              key: ValueKey(_box),
              value: _value,
              style: const Style(
                width: 88,
                height: 88,
                color: Colors.indigo,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.all(Radius.circular(16))),
                mouseCursor: SystemMouseCursors.click,
              ),
              animations: [
                Keyframes(_frames,
                    trigger: _anyTrigger, timeline: _anyTimeline),
              ],
            ),
          ),
        ),
        if (_trigger == 3)
          Center(
            child: FilledButton(
              onPressed: () => setState(() => _number++),
              child: Text('$_number + 1'),
            ),
          ),
        if (_timeline == 3)
          Slider(
            value: _value,
            onChanged: (value) => setState(() => _value = value),
            semanticFormatterCallback: (value) => '${(value * 100).round()}%',
          ),
        _Code('''
StyledContainer(
  style: square,
  animations: [
    Keyframes(
      const [Style(), star, Style(turns: 1)],
      trigger: StyleTrigger.$trigger,
      timeline: StyleTimeline.$timeline,
    ),
  ],
)'''),
        // So that there is something to scroll.
        const SizedBox(height: 600),
      ],
    );
  }
}

class _Choices extends StatelessWidget {
  const _Choices(this.names, {required this.chosen, required this.onChosen});

  final List<String> names;
  final int chosen;
  final ValueChanged<int> onChosen;

  @override
  Widget build(BuildContext context) => Wrap(
        spacing: 8,
        runSpacing: 4,
        children: [
          for (final (index, name) in names.indexed)
            ChoiceChip(
              label: Text(name),
              selected: index == chosen,
              onSelected: (_) => onChosen(index),
            ),
        ],
      );
}

class _Code extends StatelessWidget {
  const _Code(this.code);

  final String code;

  @override
  Widget build(BuildContext context) => StyledContainer(
        style: Style(
          padding: const EdgeInsets.all(12),
          color: Theme.of(context).colorScheme.surfaceContainerHigh,
          shape: const RoundedRectangleBorder(
              borderRadius: BorderRadius.all(Radius.circular(12))),
        ),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Text(code,
              style: const TextStyle(fontFamily: 'monospace', fontSize: 12)),
        ),
      );
}
