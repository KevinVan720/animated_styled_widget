import 'dart:math';

import 'package:animated_styled_widget/animated_styled_widget.dart';
import 'package:flutter/material.dart';

import 'layout.dart';

/// Things that no style can describe. A [StylePainter] draws them, and is only
/// told how selected the box is at this moment, from 0 to 1.
class DrawingsPage extends StatefulWidget {
  const DrawingsPage({super.key});

  @override
  State<DrawingsPage> createState() => _DrawingsPageState();
}

class _DrawingsPageState extends State<DrawingsPage> {
  final _done = {'Buy flour'};
  bool _isDark = false;
  double _speed = 40;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return ExamplePage(
      title: 'Drawings',
      children: [
        const SectionTitle('A check mark'),
        for (final task in ['Buy flour', 'Knead the dough', 'Heat the oven'])
          _Task(
            name: task,
            isDone: _done.contains(task),
            onTap: () => setState(() =>
                _done.contains(task) ? _done.remove(task) : _done.add(task)),
          ),
        const SectionTitle('A switch'),
        Center(
          child: Semantics(
            label: 'Night',
            toggled: _isDark,
            child: GestureDetector(
              onTap: () => setState(() => _isDark = !_isDark),
              child: StyledContainer(
                states: {if (_isDark) WidgetState.selected},
                style: const Style(
                  width: 120,
                  height: 60,
                  color: Color(0xFF81D4FA),
                  shape: StadiumBorder(),
                  insetShadows: [
                    BoxShadow(
                        color: Color(0x40000000),
                        offset: Offset(0, 3),
                        blurRadius: 6),
                  ],
                  painter: SunAndMoon(),
                  selected: Style(color: Color(0xFF1A237E)),
                  motion: StyleMotion.spring(
                      duration: Duration(milliseconds: 500), bounce: 0.2),
                ),
              ),
            ),
          ),
        ),
        const SectionTitle('A gauge'),
        Center(
          child: StyledContainer(
            value: _speed,
            style: Style(
              width: 180,
              height: 180,
              childAlignment: Alignment.center,
              painter: Gauge(colors.primary, colors.surfaceContainerHighest),
              motion: const StyleMotion.spring(
                  duration: Duration(milliseconds: 600), bounce: 0.35),
            ),
            child: Text('${_speed.round()}',
                style: Theme.of(context).textTheme.headlineMedium),
          ),
        ),
        Wrap(
          alignment: WrapAlignment.center,
          children: [
            for (final speed in [0.0, 40.0, 75.0, 100.0])
              TextButton(
                onPressed: () => setState(() => _speed = speed),
                child: Text('${speed.round()}'),
              ),
          ],
        ),
      ],
    );
  }
}

class _Task extends StatelessWidget {
  const _Task({required this.name, required this.isDone, required this.onTap});

  final String name;
  final bool isDone;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Semantics(
      checked: isDone,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Row(
          children: [
            StyledContainer(
              states: {if (isDone) WidgetState.selected},
              style: Style(
                width: 28,
                height: 28,
                shape: const RoundedRectangleBorder(
                    borderRadius: BorderRadius.all(Radius.circular(8))),
                side: BorderSide(color: colors.outline, width: 2),
                painter: CheckMark(colors.onPrimary),
                selected: Style(
                  color: colors.primary,
                  side: BorderSide(color: colors.primary, width: 2),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Flexible(
              child: StyledContainer(
                states: {if (isDone) WidgetState.selected},
                style: Style(
                  painter: Strike(colors.outline),
                  selected: Style(textStyle: TextStyle(color: colors.outline)),
                ),
                child: Text(name),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A check mark that draws itself.
class CheckMark extends StylePainter {
  const CheckMark(this.color);

  final Color color;

  @override
  void paintOver(Canvas canvas, StyledBox box) {
    super.paintOver(canvas, box);
    final Size(:width, :height) = box.size;
    final line = Path()
      ..moveTo(width * 0.25, height * 0.52)
      ..lineTo(width * 0.44, height * 0.7)
      ..lineTo(width * 0.76, height * 0.32);
    final metric = line.computeMetrics().single;
    canvas.drawPath(
        metric.extractPath(0, metric.length * box.selected),
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = width / 9);
  }

  @override
  bool operator ==(Object other) => other is CheckMark && other.color == color;

  @override
  int get hashCode => color.hashCode;
}

/// A line through a text.
class Strike extends StylePainter {
  const Strike(this.color);

  final Color color;

  @override
  void paintOver(Canvas canvas, StyledBox box) {
    super.paintOver(canvas, box);
    final Size(:width, :height) = box.size;
    canvas.drawLine(Offset(0, height / 2),
        Offset(width * box.selected, height / 2), Paint()..color = color);
  }

  @override
  bool operator ==(Object other) => other is Strike && other.color == color;

  @override
  int get hashCode => color.hashCode;
}

/// The thumb of a switch: a sun that turns into a moon. It gets wider while it
/// is held down.
class SunAndMoon extends StylePainter {
  const SunAndMoon();

  @override
  void paint(Canvas canvas, StyledBox box) {
    super.paint(canvas, box);
    const gap = 6.0;
    final length = box.size.height - 2 * gap;
    final width = length * (1 + 0.25 * box.pressed);
    final left = gap + (box.size.width - 2 * gap - width) * box.selected;
    final thumb = RRect.fromRectAndRadius(
        Rect.fromLTWH(left, gap, width, length), Radius.circular(length / 2));
    canvas
      ..drawRRect(
          thumb,
          Paint()
            ..color = Color.lerp(const Color(0xFFFFEB3B),
                const Color(0xFFECEFF1), box.selected.clamp(0, 1))!)
      ..save()
      ..clipPath(Path()..addRRect(thumb))
      // The shadow that makes it a moon.
      ..drawCircle(
          thumb.center + Offset(length * (1.1 - 0.8 * box.selected), -4),
          length * 0.45,
          Paint()..color = box.style.color!)
      ..restore();
  }
}

/// Shows a number from 0 to 100.
class Gauge extends StylePainter {
  const Gauge(this.color, this.background);

  final Color color, background;

  @override
  void paint(Canvas canvas, StyledBox box) {
    super.paint(canvas, box);
    final circle = (Offset.zero & box.size).deflate(12);
    const start = pi * 0.75, all = pi * 1.5;
    final line = Paint()
      ..color = background
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 16;
    canvas
      ..drawArc(circle, start, all, false, line)
      ..drawArc(circle, start, all * (box.value / 100).clamp(0, 1), false,
          line..color = color);
  }

  @override
  bool operator ==(Object other) =>
      other is Gauge && other.color == color && other.background == background;

  @override
  int get hashCode => Object.hash(color, background);
}
