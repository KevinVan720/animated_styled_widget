import 'dart:async';
import 'dart:math';

import 'package:animated_styled_widget/animated_styled_widget.dart';
import 'package:flutter/material.dart';

/// Boxes that get one random style after the other. If there are two styles
/// that don't fit together, this is where to find them.
class RandomPage extends StatefulWidget {
  const RandomPage({super.key});

  @override
  State<RandomPage> createState() => _RandomPageState();
}

class _RandomPageState extends State<RandomPage> {
  static const _motions = {
    'Spring': StyleMotion.spring(duration: Duration(milliseconds: 600)),
    'Bouncy':
        StyleMotion.spring(duration: Duration(milliseconds: 600), bounce: 0.4),
    'Curve': StyleMotion.curve(Duration(milliseconds: 600), Curves.easeInOut),
  };
  String _motion = 'Spring';

  final _random = Random();
  late List<Style> _styles;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _next();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _next() => _styles = [for (int i = 0; i < 12; i++) _anyStyle(_random)];

  void _toggle() => setState(() {
        if (_timer case final timer?) {
          timer.cancel();
          _timer = null;
          return;
        }
        // Some of the motions aren't over yet when the next one starts.
        _timer = Timer.periodic(
            const Duration(milliseconds: 550), (_) => setState(() => _next()));
      });

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Any style')),
        body: SafeArea(
          child: Column(
            children: [
              Expanded(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => setState(_next),
                  child: Padding(
                    padding: const EdgeInsets.all(8),
                    child: Column(
                      children: [
                        for (int row = 0; row < 4; row++)
                          Expanded(
                            child: Row(
                              children: [
                                for (int column = 0; column < 3; column++)
                                  Expanded(
                                    child: Center(
                                      child: StyledContainer(
                                        style: _styles[row * 3 + column]
                                            .copyWith(
                                                motion: _motions[_motion]),
                                        child: const Text('Any style'),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(16),
                child: Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 12,
                  runSpacing: 12,
                  children: [
                    SegmentedButton<String>(
                      segments: [
                        for (final name in _motions.keys)
                          ButtonSegment(value: name, label: Text(name)),
                      ],
                      selected: {_motion},
                      onSelectionChanged: (names) =>
                          setState(() => _motion = names.first),
                    ),
                    FilledButton.icon(
                      onPressed: _toggle,
                      icon:
                          Icon(_timer == null ? Icons.play_arrow : Icons.pause),
                      label: Text(_timer == null ? 'Play' : 'Pause'),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
}

const _colors = [
  Color(0xFFEF5350), Color(0xFFFFCA28), Color(0xFF26A69A), Color(0xFF42A5F5), //
  Color(0xFF7E57C2), Color(0xFFEC407A), Color(0xFF263238), Color(0xFFFFFFFF),
];

/// Leaves out about half of all properties.
Style _anyStyle(Random random) {
  T any<T>(List<T> values) => values[random.nextInt(values.length)];
  T? maybe<T>(List<T> values) => random.nextBool() ? null : any(values);
  final color = any(_colors), other = any(_colors);
  final isLight = color.computeLuminance() > 0.4;
  // The others are as large as the text.
  final hasSize = random.nextBool();
  return Style(
    width: hasSize ? any([70, 85, 100]) : null,
    height: hasSize ? any([60, 80, 100]) : null,
    childAlignment: hasSize ? Alignment.center : null,
    padding: hasSize
        ? null
        : any(const [
            EdgeInsets.all(12), EdgeInsets.all(20), //
            EdgeInsets.symmetric(horizontal: 18, vertical: 8),
          ]),
    color: color,
    gradient: maybe([
      LinearGradient(colors: [color, other]),
      RadialGradient(colors: [other, color]),
      SweepGradient(colors: [color, other, color]),
    ]),
    shape: any([
      const RoundedRectangleBorder(),
      const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(20))),
      const StadiumBorder(),
      const BeveledRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(16))),
      const BubbleShapeBorder(cornerRadius: 14),
      if (hasSize) ...const [
        CircleBorder(),
        StarShapeBorder(corners: 5, cornerRadius: 8),
        StarShapeBorder(corners: 9, cornerRadius: 6, insetFraction: 0.25),
        PolygonShapeBorder(sides: 6, cornerRadius: 10),
      ],
    ]),
    side: maybe([
      BorderSide(color: other, width: 2),
      BorderSide(color: other, width: 6),
      DynamicBorderSide(
          width: 5, gradient: LinearGradient(colors: [other, any(_colors)])),
    ]),
    shadows: maybe([
      [
        const BoxShadow(
            color: Color(0x66000000), offset: Offset(0, 6), blurRadius: 12),
      ],
      [BoxShadow(color: color.withValues(alpha: 0.6), blurRadius: 20)],
    ]),
    insetShadows: maybe(const [
      [BoxShadow(color: Color(0x66000000), blurRadius: 10)],
    ]),
    opacity: maybe([0.6]),
    scale: maybe([0.8, 1.15]),
    turns: maybe([0.05, -0.08]),
    offset: maybe(const [Offset(0, 10), Offset(-8, -8)]),
    textStyle: TextStyle(
      color: isLight ? const Color(0xFF263238) : const Color(0xFFFFFFFF),
      fontSize: hasSize ? 12 : any([12, 15, 18]),
      fontWeight: any([FontWeight.w400, FontWeight.w700]),
    ),
  );
}
