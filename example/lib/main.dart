import 'package:animated_styled_widget/animated_styled_widget.dart';
import 'package:flutter/material.dart';

import 'animations_page.dart';
import 'buttons_page.dart';
import 'drag_page.dart';
import 'drawings_page.dart';
import 'layout_page.dart';
import 'mix_page.dart';
import 'random_page.dart';

void main() => runApp(const ExampleApp());

class ExampleApp extends StatelessWidget {
  const ExampleApp({super.key});

  @override
  Widget build(BuildContext context) {
    const seed = Colors.indigo;
    return MaterialApp(
      title: 'animated_styled_widget',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(colorSchemeSeed: seed),
      darkTheme: ThemeData(colorSchemeSeed: seed, brightness: Brightness.dark),
      home: const HomePage(),
    );
  }
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  /// They have nothing in common, not even whether they have a size of their
  /// own.
  static const _styles = <Style>[
    Style(
      padding: EdgeInsets.symmetric(horizontal: 32, vertical: 16),
      color: Colors.indigo,
      shape: StadiumBorder(),
      textStyle: TextStyle(color: Colors.white, fontSize: 16),
    ),
    Style(
      width: 260,
      height: 140,
      childAlignment: Alignment.bottomLeft,
      padding: EdgeInsets.all(20),
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFFFF5F6D), Color(0xFFFFC371)],
      ),
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(24))),
      shadows: [
        BoxShadow(
            color: Color(0x66FF5F6D), offset: Offset(0, 12), blurRadius: 24),
      ],
      textStyle: TextStyle(
          color: Colors.white, fontSize: 28, fontWeight: FontWeight.bold),
    ),
    Style(
      padding: EdgeInsets.fromLTRB(24, 18, 24, 34),
      color: Color(0xFFB9F6CA),
      shape:
          BubbleShapeBorder(cornerRadius: 20, arrowHeight: 16, arrowWidth: 28),
      textStyle: TextStyle(color: Color(0xFF00695C), fontSize: 20),
    ),
    Style(
      width: 200,
      height: 200,
      childAlignment: Alignment.center,
      gradient: SweepGradient(colors: [
        Color(0xFF7F00FF), Color(0xFF00C6FF), Color(0xFF7F00FF), //
      ]),
      shape: StarShapeBorder(corners: 6, cornerRadius: 24, insetRadius: 12),
      turns: 1,
      textStyle: TextStyle(color: Colors.white, fontSize: 18),
    ),
    Style(
      width: 180,
      height: 180,
      childAlignment: Alignment.center,
      color: Color(0xFF101426),
      shape: CircleBorder(),
      side: DynamicBorderSide(
        width: 10,
        strokeCap: StrokeCap.round,
        beginFraction: 0.1,
        endFraction: 0.85,
        gradient:
            SweepGradient(colors: [Colors.amber, Colors.pink, Colors.amber]),
      ),
      textStyle: TextStyle(color: Colors.amber, fontSize: 24, letterSpacing: 2),
    ),
  ];

  static const _pages = [
    ('Buttons', 'Styles for hover, press and focus', ButtonsPage()),
    (
      'Open and close',
      'Boxes that are as large as their content',
      LayoutPage()
    ),
    (
      'Animations',
      'Shake, spin, and follow the scrolling or a song',
      AnimationsPage()
    ),
    ('Mix and match', 'Anything that starts, following anything', MixPage()),
    ('Drag', 'A window that you can throw into any corner', DragPage()),
    ('Drawings', 'A check mark, a switch and a gauge', DrawingsPage()),
    ('Any style', 'Random styles, to see that they all fit', RandomPage()),
  ];

  int _index = 0;

  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Column(
                  children: [
                    SizedBox(
                      height: 240,
                      child: Center(
                        child: GestureDetector(
                          onTap: () => setState(
                              () => _index = (_index + 1) % _styles.length),
                          child: StyledContainer(
                            style: _styles[_index].copyWith(
                              motion: const StyleMotion.spring(
                                  duration: Duration(milliseconds: 600),
                                  bounce: 0.25),
                            ),
                            child: const Text('Tap me'),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 24),
                    for (final (title, subtitle, page) in _pages)
                      ListTile(
                        title: Text(title),
                        subtitle: Text(subtitle),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => Navigator.push(context,
                            MaterialPageRoute<void>(builder: (_) => page)),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
}
