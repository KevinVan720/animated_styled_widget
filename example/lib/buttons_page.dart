import 'package:animated_styled_widget/animated_styled_widget.dart';
import 'package:flutter/material.dart';

import 'layout.dart';

/// Buttons that look different in each state. All of that is in their [Style].
class ButtonsPage extends StatefulWidget {
  const ButtonsPage({super.key});

  @override
  State<ButtonsPage> createState() => _ButtonsPageState();
}

class _ButtonsPageState extends State<ButtonsPage> {
  bool _isEnabled = true;
  int _taps = 0;

  @override
  Widget build(BuildContext context) => ExamplePage(
        title: 'Buttons',
        children: [
          Text(
              'Hold them down, or move a mouse over them. Tapped $_taps times.'),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Enabled'),
            value: _isEnabled,
            onChanged: (value) => setState(() => _isEnabled = value),
          ),
          for (final (name, background, style) in _buttons)
            Container(
              height: 132,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                gradient: background,
                borderRadius: BorderRadius.circular(16),
              ),
              child: MyButton(
                style: _base.merge(style),
                onPressed: _isEnabled ? () => setState(() => _taps++) : null,
                child: Text(name),
              ),
            ),
        ],
      );
}

/// Flutter's button does the work, also for the keyboard and for screen
/// readers. The style does the looks.
class MyButton extends StatelessWidget {
  const MyButton({
    super.key,
    required this.style,
    required this.onPressed,
    required this.child,
  });

  final Style style;
  final VoidCallback? onPressed;
  final Widget child;

  @override
  Widget build(BuildContext context) => TextButton(
        onPressed: onPressed,
        // Otherwise the button would cut off the shadows.
        clipBehavior: Clip.none,
        style: ButtonStyle(
          padding: const WidgetStatePropertyAll(EdgeInsets.zero),
          minimumSize: const WidgetStatePropertyAll(Size.zero),
          overlayColor: const WidgetStatePropertyAll(Colors.transparent),
          splashFactory: NoSplash.splashFactory,
          backgroundBuilder: (context, states, child) =>
              StyledContainer.controlled(
                  states: states, style: style, child: child),
        ),
        child: child,
      );
}

/// What all of them have in common.
const _base = Style(
  padding: EdgeInsets.symmetric(horizontal: 28, vertical: 14),
  textStyle: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
  focused: Style(outline: BorderSide(color: Color(0xFF448AFF), width: 2)),
  disabled: Style(opacity: 0.4),
);

const _purple = Color(0xFF6C4CF1), _paper = Color(0xFFE6EAF2);

LinearGradient _plain(Color color) => LinearGradient(colors: [color, color]);

final _buttons = <(String, Gradient, Style)>[
  (
    'Raised',
    _plain(const Color(0xFFF3F1FF)),
    const Style(
      color: _purple,
      shape: StadiumBorder(),
      textStyle: TextStyle(color: Colors.white),
      shadows: [
        BoxShadow(
            color: Color(0x596C4CF1), offset: Offset(0, 4), blurRadius: 10),
      ],
      hovered: Style(
        offset: Offset(0, -3),
        shadows: [
          BoxShadow(
              color: Color(0x736C4CF1), offset: Offset(0, 12), blurRadius: 24),
        ],
      ),
      pressed: Style(
        offset: Offset(0, 1),
        scale: 0.97,
        shadows: [
          BoxShadow(
              color: Color(0x736C4CF1), offset: Offset(0, 1), blurRadius: 3),
        ],
      ),
    ),
  ),
  (
    'Soft',
    _plain(_paper),
    const Style(
      color: _paper,
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(16))),
      textStyle: TextStyle(color: Color(0xFF55607A)),
      shadows: [
        BoxShadow(color: Colors.white, offset: Offset(-6, -6), blurRadius: 12),
        BoxShadow(
            color: Color(0xFFB8C2D8), offset: Offset(6, 6), blurRadius: 12),
      ],
      hovered: Style(textStyle: TextStyle(color: _purple)),
      pressed: Style(
        shadows: [],
        insetShadows: [
          BoxShadow(color: Colors.white, offset: Offset(-4, -4), blurRadius: 8),
          BoxShadow(
              color: Color(0xFFB8C2D8), offset: Offset(4, 4), blurRadius: 8),
        ],
      ),
    ),
  ),
  (
    'Neon',
    _plain(const Color(0xFF0B0B1E)),
    const Style(
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(8))),
      side: BorderSide(color: Color(0xFF00E5FF), width: 2),
      textStyle: TextStyle(color: Color(0xFF00E5FF), letterSpacing: 3),
      hovered: Style(
        color: Color(0xFF00E5FF),
        textStyle: TextStyle(color: Color(0xFF0B0B1E)),
        shadows: [
          BoxShadow(color: Color(0xCC00E5FF), blurRadius: 24),
          BoxShadow(color: Color(0x8000E5FF), blurRadius: 48),
        ],
      ),
      pressed: Style(
        color: Color(0xFFFF2BD6),
        side: BorderSide(color: Color(0xFFFF2BD6), width: 2),
        textStyle: TextStyle(color: Color(0xFF0B0B1E)),
        shadows: [
          BoxShadow(color: Color(0xCCFF2BD6), blurRadius: 24),
          BoxShadow(color: Color(0x80FF2BD6), blurRadius: 48),
        ],
      ),
    ),
  ),
  (
    'Glass',
    const LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [Color(0xFFFF8A65), Color(0xFFBA68C8), Color(0xFF4FC3F7)],
    ),
    const Style(
      color: Color(0x33FFFFFF),
      backdropBlur: 8,
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(20))),
      side: BorderSide(color: Color(0x80FFFFFF)),
      textStyle: TextStyle(color: Colors.white),
      hovered: Style(color: Color(0x59FFFFFF)),
      pressed: Style(color: Color(0x99FFFFFF), scale: 0.95),
    ),
  ),
  (
    'Key',
    _plain(const Color(0xFFFFF8E1)),
    const Style(
      color: Color(0xFFFFCA28),
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(12))),
      textStyle: TextStyle(color: Color(0xFF5D4037)),
      shadows: [BoxShadow(color: Color(0xFFC49000), offset: Offset(0, 8))],
      hovered: Style(color: Color(0xFFFFD54F)),
      pressed: Style(
        offset: Offset(0, 7),
        shadows: [BoxShadow(color: Color(0xFFC49000), offset: Offset(0, 1))],
        // It goes down at once, and comes back with a spring.
        motion: StyleMotion.curve(Duration(milliseconds: 60)),
      ),
      motion: StyleMotion.spring(bounce: 0.5),
    ),
  ),
  (
    'Burst',
    _plain(const Color(0xFFE8F5E9)),
    const Style(
      width: 132,
      height: 56,
      childAlignment: Alignment.center,
      padding: EdgeInsets.zero,
      color: Color(0xFF00897B),
      shape: StadiumBorder(),
      textStyle: TextStyle(color: Colors.white),
      hovered: Style(
        shape: PolygonShapeBorder(sides: 6, cornerRadius: 12),
      ),
      pressed: Style(
        width: 100,
        height: 100,
        gradient:
            RadialGradient(colors: [Color(0xFFFFC107), Color(0xFFF4511E)]),
        shape: StarShapeBorder(
            corners: 10, insetFraction: 0.25, cornerRadius: 6, insetRadius: 4),
      ),
      motion: StyleMotion.spring(
          duration: Duration(milliseconds: 400), bounce: 0.3),
    ),
  ),
];
