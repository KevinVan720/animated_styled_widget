import 'package:animated_styled_widget/animated_styled_widget.dart';
import 'package:flutter/material.dart';

/// A box that follows a finger, and takes its speed along when it is let go of.
class DragPage extends StatelessWidget {
  const DragPage({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Drag')),
        // This page can't scroll. Otherwise that would win against the window.
        body: const SafeArea(
          minimum: EdgeInsets.fromLTRB(16, 8, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Throw the small window into another corner.'),
              SizedBox(height: 16),
              Expanded(child: _VideoCall()),
            ],
          ),
        ),
      );
}

class _VideoCall extends StatefulWidget {
  const _VideoCall();

  @override
  State<_VideoCall> createState() => _VideoCallState();
}

class _VideoCallState extends State<_VideoCall> {
  static const _corners = [
    Alignment.bottomRight, Alignment.bottomLeft, Alignment.topLeft, //
    Alignment.topRight,
  ];
  Alignment _corner = _corners.first;

  /// How far the window is away from its corner, while a finger moves it.
  Offset? _moved;

  void _letGo(Size area, Velocity velocity) {
    // About here, the window would come to rest if it slowed down like a list.
    final Offset(:dx, :dy) =
        _corner.alongSize(area) + _moved! + velocity.pixelsPerSecond * 0.5;
    setState(() {
      _corner = Alignment(
          dx < area.width / 2 ? -1 : 1, dy < area.height / 2 ? -1 : 1);
      _moved = null;
    });
  }

  void _goOn() => setState(() =>
      _corner = _corners[(_corners.indexOf(_corner) + 1) % _corners.length]);

  @override
  Widget build(BuildContext context) => StyledContainer(
        style: const Style(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF283593), Color(0xFF00838F)],
          ),
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.all(Radius.circular(24))),
        ),
        child: LayoutBuilder(
          builder: (context, constraints) => StyledContainer(
            states: {if (_moved != null) WidgetState.dragged},
            style: Style(
              width: 96,
              height: 132,
              margin: const EdgeInsets.all(16),
              selfAlignment: _corner,
              offset: _moved ?? Offset.zero,
              color: const Color(0xFFFFCA28),
              shape: const RoundedRectangleBorder(
                  borderRadius: BorderRadius.all(Radius.circular(16))),
              shadows: const [
                BoxShadow(
                    color: Color(0x66000000),
                    offset: Offset(0, 2),
                    blurRadius: 6),
              ],
              textStyle: const TextStyle(color: Color(0xFF5D4037)),
              motion: const StyleMotion.spring(
                  duration: Duration(milliseconds: 500), bounce: 0.2),
              dragged: const Style(
                scale: 1.08,
                shadows: [
                  BoxShadow(
                      color: Color(0x66000000),
                      offset: Offset(0, 12),
                      blurRadius: 24),
                ],
              ),
            ),
            // The detector is in the box, so that it moves along.
            child: Semantics(
              label: 'You',
              button: true,
              onTapHint: 'move to the next corner',
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: _goOn,
                onPanStart: (_) => setState(() => _moved = Offset.zero),
                onPanUpdate: (details) =>
                    setState(() => _moved = _moved! + details.delta),
                onPanEnd: (details) =>
                    _letGo(constraints.biggest, details.velocity),
                child: const Icon(Icons.face, size: 48),
              ),
            ),
          ),
        ),
      );
}
