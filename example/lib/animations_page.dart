import 'package:animated_styled_widget/animated_styled_widget.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import 'layout.dart';

/// Animations that aren't a change from one state to another one. Each of them
/// has something that starts it, and something that it follows.
class AnimationsPage extends StatefulWidget {
  const AnimationsPage({super.key});

  @override
  State<AnimationsPage> createState() => _AnimationsPageState();
}

class _AnimationsPageState extends State<AnimationsPage> {
  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ExamplePage(
        title: 'Animations',
        controller: _scroll,
        bottom: _Progress(controller: _scroll),
        children: const [
          _Sky(),
          SectionTitle('When something is wrong'),
          _Password(),
          SectionTitle('While something loads'),
          _Loading(),
          SectionTitle('When a number changes, and with each tap'),
          Row(children: [_Like(), SizedBox(width: 48), _Bell()]),
          SectionTitle('Along with a song'),
          _Player(),
          SectionTitle('On the way through the screen'),
          _Cards(),
          SectionTitle('Each time that you see them'),
          _OneByOne(),
        ],
      );
}

/// A line that shows how far the page is scrolled.
class _Progress extends StatelessWidget implements PreferredSizeWidget {
  const _Progress({required this.controller});

  final ScrollController controller;

  @override
  Size get preferredSize => const Size.fromHeight(4);

  @override
  Widget build(BuildContext context) => ClipRect(
        child: StyledContainer(
          style: Style(height: 4, color: Theme.of(context).colorScheme.primary),
          animations: [
            Keyframes(
              const [Style(offsetFraction: Offset(-1, 0)), Style()],
              timeline: StyleTimeline.scroll(controller: controller),
              // It isn't only nice to look at.
              isEssential: true,
            ),
          ],
        ),
      );
}

/// The sun goes down while the first 200 pixels are scrolled.
class _Sky extends StatelessWidget {
  const _Sky();

  static const _scrolling = StyleTimeline.scroll(distance: 200);

  @override
  Widget build(BuildContext context) => const StyledContainer(
        style: Style(
          height: 160,
          childAlignment: Alignment.center,
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF4FC3F7), Color(0xFFE1F5FE)],
          ),
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.all(Radius.circular(20))),
          clipBehavior: Clip.antiAlias,
        ),
        animations: [
          Keyframes([
            Style(),
            Style(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0xFF311B92), Color(0xFFFF7043)],
              ),
            ),
          ], timeline: _scrolling),
        ],
        child: StyledContainer(
          style: Style(
            width: 72,
            height: 72,
            color: Color(0xFFFFEB3B),
            shape: CircleBorder(),
            shadows: [BoxShadow(color: Color(0xFFFFF59D), blurRadius: 32)],
          ),
          animations: [
            Keyframes([
              Style(offset: Offset(0, -20)),
              Style(
                offset: Offset(0, 90),
                scale: 1.4,
                color: Color(0xFFFF5722),
                shadows: [BoxShadow(color: Color(0xFFFF7043), blurRadius: 48)],
              ),
            ], timeline: _scrolling),
          ],
        ),
      );
}

class _Password extends StatefulWidget {
  const _Password();

  @override
  State<_Password> createState() => _PasswordState();
}

class _PasswordState extends State<_Password> {
  static const _shake = [
    Style(),
    Style(offset: Offset(-10, 0)),
    Style(offset: Offset(8, 0)),
    Style(offset: Offset(-5, 0)),
    Style(),
  ];

  final _text = TextEditingController();
  int _mistakes = 0;
  bool _isRight = false, _hasAnswer = false;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _check() => setState(() {
        _hasAnswer = true;
        _isRight = _text.text == 'flutter';
        if (!_isRight) _mistakes++;
      });

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        StyledContainer(
          states: {if (_hasAnswer && !_isRight) WidgetState.error},
          animations: [
            Keyframes(_shake, trigger: StyleTrigger.change(_mistakes)),
          ],
          style: Style(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            color: colors.surfaceContainer,
            shape: const RoundedRectangleBorder(
                borderRadius: BorderRadius.all(Radius.circular(12))),
            side: BorderSide(color: colors.outlineVariant),
            focused: Style(side: BorderSide(color: colors.primary, width: 2)),
            error: Style(
              color: colors.errorContainer,
              side: BorderSide(color: colors.error, width: 2),
            ),
          ),
          child: TextField(
            controller: _text,
            obscureText: true,
            decoration: const InputDecoration.collapsed(hintText: 'Password'),
            onChanged: (_) => setState(() => _hasAnswer = false),
            onSubmitted: (_) => _check(),
          ),
        ),
        const SizedBox(height: 8),
        FilledButton(onPressed: _check, child: const Text('Sign in')),
        StyledContainer(
          hidden: !_hasAnswer,
          style: const Style(
            padding: EdgeInsets.only(top: 8),
            hidden: Style(height: 0, opacity: 0),
          ),
          child: Text(
              _isRight ? 'Welcome back!' : 'That is wrong. Try "flutter".'),
        ),
      ],
    );
  }
}

class _Loading extends StatelessWidget {
  const _Loading();

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return SizedBox(
      height: 64,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          StyledContainer(
            style: Style(
              width: 40,
              height: 40,
              shape: const CircleBorder(),
              side: DynamicBorderSide(
                color: colors.primary,
                width: 5,
                endFraction: 0.7,
                strokeCap: StrokeCap.round,
              ),
            ),
            animations: const [
              Keyframes(
                [Style(), Style(turns: 1)],
                timeline: StyleTimeline.repeat(Duration(milliseconds: 900)),
                curve: Curves.linear,
                // Without it, nobody would know that something is loading.
                isEssential: true,
              ),
            ],
          ),
          Row(
            children: [
              for (int i = 0; i < 3; i++)
                StyledContainer(
                  style: Style(
                    width: 14,
                    height: 14,
                    margin: const EdgeInsets.all(4),
                    color: colors.primary,
                    shape: const CircleBorder(),
                  ),
                  animations: [
                    Keyframes(
                      const [
                        Style(), Style(offset: Offset(0, -16)), Style(),
                        Style(), //
                      ],
                      curve: Curves.easeInOut,
                      timeline: StyleTimeline.repeat(const Duration(seconds: 1),
                          delay: Duration(milliseconds: 150 * i)),
                    ),
                  ],
                ),
            ],
          ),
          StyledContainer(
            style: Style(width: 40, height: 40, color: colors.primary),
            animations: const [
              Keyframes([
                Style(),
                Style(shape: CircleBorder(), turns: 0.5, scale: 0.8),
                Style(shape: StarShapeBorder(corners: 4), turns: 1),
                Style(turns: 1.5),
              ], timeline: StyleTimeline.repeat(Duration(milliseconds: 2400))),
            ],
          ),
        ],
      ),
    );
  }
}

class _Like extends StatefulWidget {
  const _Like();

  @override
  State<_Like> createState() => _LikeState();
}

class _LikeState extends State<_Like> {
  int _likes = 12;

  @override
  Widget build(BuildContext context) => Row(
        children: [
          IconButton.filledTonal(
            tooltip: 'Like',
            icon: const Icon(Icons.favorite),
            onPressed: () => setState(() => _likes++),
          ),
          const SizedBox(width: 12),
          StyledContainer(
            animations: [
              Keyframes(
                const [
                  Style(),
                  Style(
                    scale: 1.8,
                    textStyle: TextStyle(
                        color: Colors.pink, fontWeight: FontWeight.bold),
                  ),
                  Style(),
                ],
                stops: const [0, 0.3, 1],
                trigger: StyleTrigger.change(_likes),
              ),
            ],
            child: Text('$_likes'),
          ),
        ],
      );
}

/// Rings with each tap, and gets impatient while a mouse is over it.
class _Bell extends StatelessWidget {
  const _Bell();

  @override
  Widget build(BuildContext context) => const StyledContainer(
        style: Style(
          padding: EdgeInsets.all(8),
          transformAlignment: Alignment.topCenter,
          mouseCursor: SystemMouseCursors.click,
        ),
        animations: [
          Keyframes(
            [
              Style(),
              Style(turns: 0.08),
              Style(turns: -0.07),
              Style(turns: 0.04),
              Style(turns: -0.02),
              Style(),
            ],
            trigger: StyleTrigger.tap(),
            timeline: StyleTimeline.time(Duration(milliseconds: 700)),
          ),
          Keyframes(
            [Style(), Style(scale: 1.2)],
            trigger: StyleTrigger.enter(WidgetState.hovered),
            timeline: StyleTimeline.repeat(Duration(milliseconds: 400),
                reverse: true),
          ),
        ],
        child: Icon(Icons.notifications, size: 32, semanticLabel: 'Bell'),
      );
}

/// Anything can tell keyframes how far they are. This only pretends to play.
class _Song extends ChangeNotifier {
  _Song(TickerProvider vsync) {
    _ticker = vsync.createTicker((time) => _moveTo(_start + time));
  }

  static const length = Duration(seconds: 20);

  late final Ticker _ticker;
  Duration _start = Duration.zero, _position = Duration.zero;

  bool get isPlaying => _ticker.isActive;

  /// How much of the song has been played, from 0 to 1.
  double get progress => _position.inMicroseconds / length.inMicroseconds;

  set progress(double progress) {
    final wasPlaying = isPlaying;
    _ticker.stop();
    _moveTo(length * progress);
    if (wasPlaying) play();
  }

  void _moveTo(Duration position) {
    _position = position < length ? position : length;
    if (_position == length) _ticker.stop();
    notifyListeners();
  }

  void play() {
    _start = _position < length ? _position : Duration.zero;
    _ticker.start();
    notifyListeners();
  }

  void pause() {
    _ticker.stop();
    notifyListeners();
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }
}

class _Player extends StatefulWidget {
  const _Player();

  @override
  State<_Player> createState() => _PlayerState();
}

class _PlayerState extends State<_Player> with SingleTickerProviderStateMixin {
  late final _song = _Song(this);
  late final _timeline = StyleTimeline.listenable(_song, () => _song.progress);

  @override
  void dispose() {
    _song.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Row(
        children: [
          SizedBox(
            width: 112,
            height: 96,
            child: Stack(
              children: [
                // The record turns.
                StyledContainer(
                  style: const Style(
                    width: 96,
                    height: 96,
                    childAlignment: Alignment.center,
                    shape: CircleBorder(),
                    gradient: SweepGradient(colors: [
                      Color(0xFF212121), Color(0xFF616161), Color(0xFF212121),
                      Color(0xFF616161), Color(0xFF212121), //
                    ]),
                  ),
                  animations: [
                    Keyframes(const [Style(), Style(turns: 12)],
                        timeline: _timeline),
                  ],
                  child: const StyledContainer(
                    style: Style(
                      width: 36,
                      height: 36,
                      shape: CircleBorder(),
                      gradient: LinearGradient(
                          colors: [Colors.deepOrange, Colors.amber]),
                    ),
                  ),
                ),
                // The arm goes to the middle.
                Positioned(
                  right: 4,
                  top: 0,
                  child: StyledContainer(
                    style: Style(
                      width: 5,
                      height: 72,
                      color: Theme.of(context).colorScheme.outline,
                      shape: const StadiumBorder(),
                      transformAlignment: Alignment.topCenter,
                    ),
                    animations: [
                      Keyframes(const [Style(turns: 0.05), Style(turns: 0.12)],
                          timeline: _timeline),
                    ],
                  ),
                ),
              ],
            ),
          ),
          ListenableBuilder(
            listenable: _song,
            builder: (context, _) => Expanded(
              child: Row(
                children: [
                  IconButton(
                    tooltip: _song.isPlaying ? 'Pause' : 'Play',
                    icon:
                        Icon(_song.isPlaying ? Icons.pause : Icons.play_arrow),
                    onPressed: _song.isPlaying ? _song.pause : _song.play,
                  ),
                  Expanded(
                    child: Slider(
                      value: _song.progress,
                      onChanged: (progress) => _song.progress = progress,
                      semanticFormatterCallback: (progress) =>
                          '${(progress * 100).round()}% of the song',
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      );
}

/// They come in from both sides, and go away at the top.
class _Cards extends StatelessWidget {
  const _Cards();

  static const _steps = [
    (Icons.search, 'Find a recipe'),
    (Icons.shopping_basket_outlined, 'Buy what is missing'),
    (Icons.soup_kitchen_outlined, 'Cook it'),
    (Icons.restaurant, 'Enjoy it with friends'),
  ];

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Column(
      children: [
        for (final (i, (icon, text)) in _steps.indexed)
          StyledContainer(
            style: Style(
              margin: const EdgeInsets.symmetric(vertical: 8),
              padding: const EdgeInsets.all(24),
              color: colors.secondaryContainer,
              shape: const RoundedRectangleBorder(
                  borderRadius: BorderRadius.all(Radius.circular(20))),
              textStyle: TextStyle(color: colors.onSecondaryContainer),
            ),
            animations: [
              Keyframes(
                [
                  Style(opacity: 0, offset: Offset(i.isEven ? -80 : 80, 0)),
                  const Style(),
                  const Style(),
                  const Style(opacity: 0, scale: 0.8),
                ],
                stops: const [0, 0.4, 0.8, 1],
                timeline: const StyleTimeline.view(),
              ),
            ],
            child: Row(
              children: [
                Icon(icon),
                const SizedBox(width: 16),
                Expanded(child: Text(text)),
              ],
            ),
          ),
      ],
    );
  }
}

class _OneByOne extends StatelessWidget {
  const _OneByOne();

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Row(
      children: [
        for (int i = 0; i < 5; i++)
          Expanded(
            child: StyledContainer(
              style: Style(
                height: 72,
                margin: const EdgeInsets.all(4),
                color: Color.lerp(colors.primary, colors.tertiary, i / 4),
                shape: const RoundedRectangleBorder(
                    borderRadius: BorderRadius.all(Radius.circular(12))),
              ),
              animations: [
                Keyframes(
                  const [
                    Style(opacity: 0, offset: Offset(0, 40), scale: 0.6),
                    Style(),
                  ],
                  curve: Curves.easeOutBack,
                  trigger: const StyleTrigger.visible(once: false),
                  timeline: StyleTimeline.time(
                      const Duration(milliseconds: 400),
                      delay: Duration(milliseconds: 100 * i)),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
