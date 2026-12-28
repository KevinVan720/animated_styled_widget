# animated_styled_widget

A container that moves smoothly from any style to any other one: its size, shape,
colors, gradients, pictures, borders, shadows and texts. It has styles for hover
and press, and animations that follow the time, your scrolling, or anything else.

<img src="https://raw.githubusercontent.com/KevinVan720/animated_styled_widget/main/screenshots/demo.webp" width="760" alt="A box turns from a button into a card with a gradient, a speech bubble, a star and a ring. Next to it, buttons react to a mouse, and answers open below their questions.">

Version 1 is still a beta, so you have to ask for it:

```sh
flutter pub add "animated_styled_widget:^1.0.0-beta.6"
```

Do you come from version 0.5? See
[Moving from version 0.5](#moving-from-version-05).

## Usage

```dart
import 'package:animated_styled_widget/animated_styled_widget.dart';

StyledContainer(
  style: isOpen
      ? const Style(
          width: 280,
          padding: EdgeInsets.fromLTRB(24, 24, 24, 36), // The arrow is 12 high.
          gradient: LinearGradient(colors: [Colors.pink, Colors.orange]),
          shape: BubbleShapeBorder(cornerRadius: 20),
        )
      : const Style(
          padding: EdgeInsets.symmetric(horizontal: 24, vertical: 12),
          color: Colors.indigo,
          shape: StadiumBorder(),
        ),
  child: const Text('Hello'),
)
```

Each time that the box gets another style, it moves there. Two styles don't need
to have anything in common. Here, one box is 280 pixels wide and the other one as
wide as its text, a color turns into a gradient, and a button into a speech
bubble. If the style changes again while the box is still on its way, it goes on
from what you see.

A `Style` can be constant, and `merge` puts one on top of another one. All sizes
are in pixels.

## Hover, press and other states

A style can have other ones for its states. They only need what is different:

```dart
const button = Style(
  padding: EdgeInsets.symmetric(horizontal: 24, vertical: 12),
  color: Colors.indigo,
  shape: StadiumBorder(),
  textStyle: TextStyle(color: Colors.white),
  hovered: Style(color: Colors.indigoAccent),
  focused: Style(outline: BorderSide(color: Colors.indigo, width: 2)),
  pressed: Style(scale: 0.95),
  disabled: Style(opacity: 0.4),
);
```

The box knows itself whether a mouse is over it, whether it is held down, and
whether something in it has the focus. You tell it the other states:

```dart
const tile = Style(
  padding: EdgeInsets.all(16),
  side: BorderSide(color: Colors.grey),
  selected: Style(side: BorderSide(color: Colors.indigo, width: 3)),
);

StyledContainer(
  style: tile,
  states: {if (isChosen) WidgetState.selected},
  child: const Text('Express delivery'),
)
```

A box that is in several states at once gets all of their styles, one on top of the
other: `hovered`, `focused`, `pressed`, `dragged`, `selected`, `scrolledUnder`,
`error`, `disabled`, `hidden`. So if two of them have a color, the later one wins.
What only happens in two states together belongs into the later one:
`selected: Style(hovered: Style(…))`.

### Buttons

A box only looks like a button. To make it do something, put it into a
`GestureDetector`. Or let a button of Flutter do the work, also for the keyboard
and for screen readers. It tells the box its states:

```dart
TextButton(
  onPressed: save,
  clipBehavior: Clip.none, // Otherwise it would cut off the shadows.
  style: ButtonStyle(
    padding: const WidgetStatePropertyAll(EdgeInsets.zero),
    minimumSize: const WidgetStatePropertyAll(Size.zero),
    overlayColor: const WidgetStatePropertyAll(Colors.transparent),
    splashFactory: NoSplash.splashFactory,
    backgroundBuilder: (context, states, child) => StyledContainer.controlled(
      states: states,
      style: button,
      child: child,
    ),
  ),
  child: const Text('Save'),
)
```

## Sizes

Without a `width` or a `height`, a box is as large as its content. If it has no
content, or a `childAlignment`, it fills its parent, like a `Container`.

With 0, it is closed: the content is cut off and not squeezed. So this answer opens
smoothly, no matter how long it is:

```dart
StyledContainer(
  style: Style(height: isOpen ? null : 0),
  child: const Text('Yes, until it leaves our kitchen.'),
)
```

If a text in the box breaks into other lines on the way, its words are at their new
places at once. But the box itself still gets higher or lower smoothly.

With `double.infinity`, a box is as large as its parent lets it be. There are also
`minWidth`, `maxWidth`, `minHeight` and `maxHeight`.

`childAlignment` is what `alignment` is in a `Container`. `selfAlignment` is where
the box itself is in the space of its parent.

## How it moves

```dart
const key = Style(
  motion: StyleMotion.spring(bounce: 0.5),
  pressed: Style(
    offset: Offset(0, 6),
    motion: StyleMotion.curve(Duration(milliseconds: 60)),
  ),
);
```

| Motion | |
| --- | --- |
| `StyleMotion.spring()` | What a box does if you don't say anything. It takes about 300 ms. If the style changes on the way, the box takes its speed into the new direction |
| `StyleMotion.spring(bounce: 0.5)` | Goes a little too far, and comes back |
| `StyleMotion.curve(duration, curve)` | Takes exactly this time. If the box turns back on the way, it takes less |
| `StyleMotion.none` | Changes at once |

The style that a box moves to decides. So this key goes down quickly and jumps
back up.

If a finger drags a box, put it into the state `dragged` as long as it does. Then
each change of its `offset` is there at once, and when you let go of it, it goes on
with the speed of the finger. The [example](example/lib/drag_page.dart) shows how to
do that. The `value` for a [drawing of your own](#your-own-drawings) also follows
the finger, for example in a slider.

If somebody has asked their device for less motion, nothing bounces, or everything
changes at once.

## Appear and disappear

```dart
StyledContainer(
  hidden: isRemoved,
  style: const Style(
    hidden: Style(height: 0, opacity: 0, offsetFraction: Offset(1, 0)),
  ),
  onEnd: isRemoved ? remove : null, // It has come to rest, so it is gone.
  child: const Text('Lemonade'),
)
```

A hidden box can't be tapped, and a screen reader doesn't find it. If you don't
give it a style for that, it fades out, and its space stays free.

A box also comes from its `hidden` style as soon as somebody can see it for the first
time, unless you turn that off with `startsHidden: false`. In a `ListView.builder`,
this happens again when you scroll back, because the list has built a new box then.

If the rows of a long list are hidden with a height of 0, turn it off for all that
are there from the start. Without a height, every one of them has room on the
screen, so the list would build all of them at once. The same goes for animations
with a height of 0 in their first frame.

## Animations

Everything that isn't a change from one state to another one is an animation. The
box goes through a list of styles, on top of its own:

```dart
StyledContainer(
  style: const Style(padding: EdgeInsets.all(12), side: BorderSide()),
  animations: [
    Keyframes(
      const [
        Style(),
        Style(offset: Offset(-8, 0)),
        Style(offset: Offset(8, 0)),
        Style(),
      ],
      trigger: StyleTrigger.change(mistakes),
      timeline: const StyleTimeline.time(Duration(milliseconds: 300)),
    ),
  ],
  child: const Text('Wrong password'),
)
```

The frames say what happens, the trigger says when it starts, and the timeline says
what it follows. That can be the time, but also your scrolling, a finger, or a song.
Every trigger goes together with every timeline.

<img src="https://raw.githubusercontent.com/KevinVan720/animated_styled_widget/main/screenshots/animations.webp" width="760" alt="A page is scrolled. The sun in it goes down, and cards come in from both sides. A password shakes because it is wrong, a bell rings, a record turns while a song plays, and a ring and a few shapes turn while something loads.">

| Trigger | It starts |
| --- | --- |
| `StyleTrigger.visible()` | As soon as the box can be seen. In a list, it waits until you have scrolled there. This is what happens without a trigger. With `once: false`, it starts again each time that the box comes back |
| `StyleTrigger.enter(state)`, `leave(state)` | When the box gets into a state or out of it, such as `WidgetState.hovered` |
| `StyleTrigger.tap()` | With each tap |
| `StyleTrigger.change(value)` | Each time that this is another value |
| `StyleTrigger.listenable(listenable)` | Each time that a `ChangeNotifier`, or anything else with listeners, tells them something |

| Timeline | It follows |
| --- | --- |
| `StyleTimeline.time(duration)` | The time, once. Without a timeline, that takes 400 ms. With a `delay`, it waits first |
| `StyleTimeline.repeat(duration)` | The time, again and again, or `count` times. With `reverse: true`, it goes back and forth |
| `StyleTimeline.view()` | The box on its way through the list, from one edge to the other one |
| `StyleTimeline.scroll()` | How far the list is scrolled, from its start to its end or for the first `distance` pixels. With a `controller`, this can be any other list |
| `StyleTimeline.animation(animation)` | An `AnimationController`, a route, or any other number from 0 to 1 with listeners |
| `StyleTimeline.listenable(player, () => player.progress)` | Anything else that has listeners, for example something that plays a song |
| `StyleTimeline.value()`, `state(state)` | The `value` of the box, or how much it is in a state on its way there |

A box can do any number of these at the same time:

```dart
StyledContainer(
  style: const Style(padding: EdgeInsets.all(24), color: Colors.amber),
  animations: const [
    // Fades in as soon as somebody sees it.
    Keyframes([Style(opacity: 0), Style()]),
    // Pulses for as long as a mouse is over it.
    Keyframes(
      [Style(), Style(scale: 1.05)],
      trigger: StyleTrigger.enter(WidgetState.hovered),
      timeline:
          StyleTimeline.repeat(Duration(milliseconds: 500), reverse: true),
    ),
    // Turns a little while the list is scrolled.
    Keyframes(
      [Style(turns: -0.01), Style(turns: 0.01)],
      timeline: StyleTimeline.view(),
    ),
  ],
  child: const Text('Hello'),
)
```

- One that comes to an end always plays to its end. All others go on for as long as
  their trigger is true, for example while the mouse is there, or until you take them
  away. Then the box moves back to its style.
- The style can change at the same time, for example to a red border. If both are
  about the same property, the animation wins until it is over. Between two
  animations, the later one wins. Only the `hidden` style wins against everything
  that has no end, so a box that pulses can still go away.
- `stops` say when each frame is reached, and `curve` or `curves` how the box gets
  there.
- If somebody has asked their device for less motion, only those play that follow
  something of your app, or that are `isEssential`. All others are over at once. Use
  this for a ring that turns while something loads, or if `onEnd` should only be
  called after a certain time.

## Your own drawings

A `StylePainter` draws what a style can't describe. It isn't told that a box is
selected, only how selected it is right now, from 0 to 1. So what it draws moves
together with everything else:

```dart
class Underline extends StylePainter {
  const Underline();

  @override
  void paintOver(Canvas canvas, StyledBox box) {
    super.paintOver(canvas, box);
    final Size(:width, :height) = box.size;
    canvas.drawRect(
      Rect.fromLTWH(0, height - 2, width * box.selected, 2),
      Paint()..color = Colors.indigo,
    );
  }
}

const tab = Style(padding: EdgeInsets.all(12), painter: Underline());
```

<img src="https://raw.githubusercontent.com/KevinVan720/animated_styled_widget/main/screenshots/drawings.webp" width="760" alt="Check marks and lines that go through what is done, a switch whose sun turns into a moon, and a gauge.">

There are also `box.hovered`, `box.pressed` and so on, and `box.value`. This is
the `value` of the `StyledContainer`: any number, such as the speed that a gauge
shows. And `box.side` is the border at that moment, if you want to draw it in
your own way.

If two styles have different painters, one of them fades into the other, unless
its `lerpTo` knows something better.

A painter that has properties needs an `==`, like a `CustomPainter` needs a
`shouldRepaint`.

## All properties

<img src="https://raw.githubusercontent.com/KevinVan720/animated_styled_widget/main/screenshots/styles.webp" width="760" alt="Ten boxes: one with a gradient, a picture in a speech bubble, a star, a ring with a gradient, an outline, a colorful shadow, a shadow on the inside, blurred glass, a text that is cut off at a hexagon, and a box that is turned a bit.">

| | |
| --- | --- |
| **Size** | `width`, `height`, `minWidth`, `maxWidth`, `minHeight`, `maxHeight`, `margin`, `padding` |
| **Place** | `selfAlignment`, `childAlignment` |
| **Fill** | `color`, `gradient`, `image`, and `overlayColor` on top of them, for example to make a box a little darker while it is pressed |
| **Shape** | `shape`: any shape of Flutter, or a star, a speech bubble, your own path and more from [morphable_shape](https://pub.dev/packages/morphable_shape). `clipBehavior` cuts the content off at its edge |
| **Lines** | `side` is the border. With a `DynamicBorderSide`, it can have a gradient or go only a part of the way around. `outline` is a second line, 2 pixels away from the shape |
| **Shadows** | `shadows` behind the box and `insetShadows` in it. A `ShapeShadow` can have a gradient |
| **Glass** | `backdropBlur` blurs what is behind the box |
| **Movement** | `offset` in pixels, `offsetFraction` as a part of the box's own size, `scale`, `turns`, `transformAlignment`. Nothing around the box moves |
| **Content** | `textStyle`, whose color is also for icons, `textAlign`, `opacity` |
| **Behavior** | `motion`, `mouseCursor`, `painter` |
| **States** | `hovered`, `focused`, `pressed`, `dragged`, `selected`, `scrolledUnder`, `error`, `disabled`, `hidden` |

## Saving styles

```dart
final json = jsonEncode(style.toJson());
final loaded = Style.fromJson(jsonDecode(json) as Map);
```

`Keyframes` can do the same. Everything is saved except for what is only there while
the app runs, such as a `painter`, a shape of your own, a picture from the memory, or
a controller. In debug mode, a message tells you what has been left out.

## Good to know

- A box moves when its style changes. If only its content changes, for example a
  text gets longer, the box has its new size at once. For that, put an
  `AnimatedSize` or an `AnimatedSwitcher` around the content.
- Don't change the size of texts in an animation. Each time that a line breaks at
  another word, the text jumps.
- While a box moves, its content is drawn again in each frame, unless only its
  `opacity`, `offset`, `scale` or `turns` change. If that takes long, for example for
  a chart, put a `RepaintBoundary` around the content.
- While texts fade to another color, `DefaultTextStyle.of(context)` changes in each
  frame, and so whatever uses it is built again. `RestingTextStyle.of(context)` is
  what they look like in the end. Use it for a widget that moves to that by itself,
  such as a box with a border in their color.
- When a box starts to move, it first finds out how large it will be. If a
  `LayoutBuilder` in it shows other widgets for that size, those that were there
  start anew. With a `GlobalKey`, they stay as they are, for example where a list is
  scrolled to.
- Put a `GestureDetector` into the box, if the box moves. An `offset` or a `scale`
  doesn't change where the widgets around it get their taps.
- A border doesn't make a box larger. If it is wide, add it to the `padding`.
- A style can only add something to the one below it, or replace it. For example, a
  state can't take an `image` away. Then choose the style with a condition.
- While a box opens, its content can stick out of a round shape. With a
  `clipBehavior`, it doesn't.

## Moving from version 0.5

Version 1 is a new start: one widget instead of three, plain numbers, and Flutter's
own classes. It needs neither `dimension` nor `provider` nor `simple_animations`.

1. Run `dart fix --apply`. This renames properties and widgets, takes the color out
   of `backgroundDecoration`, and moves `duration` and `curve` into the style.
2. Remove every `.toPXLength`.
3. Change what is left:

| Version 0.5 | Version 1 |
| --- | --- |
| `StyledContainer(style: style)`, which didn't move | The same, with `motion: StyleMotion.none` in the style |
| `AnimatedStyledContainer(duration: …, curve: …)` | `StyledContainer` with `motion: StyleMotion.curve(duration, curve)` in the style. Without a curve, it was `Curves.linear` |
| `ExplicitAnimatedStyledContainer(localAnimations: {trigger: …})` | `StyledContainer(animations: [Keyframes(…, trigger: …)])`, see [Animations](#animations) |
| `AnimationSequence()..add(…)..add(…)` | One `Keyframes` with all of the styles, all of the time together, and `stops` |
| `MultiAnimationSequence` | One `Keyframes` for all properties that move at the same time, and more of them for the others |
| `Control.loop`, `Control.mirror` | `StyleTimeline.repeat(duration)`, with `reverse: true` for the second one |
| `AnimationTrigger.mouseEnter`, `mouseExit` | A style for `hovered`, or `StyleTrigger.enter(WidgetState.hovered)` and `leave` |
| `AnimationTrigger.tap`, `visible` | `StyleTrigger.tap()`, `visible()` |
| `AnimationTrigger.scroll` | `StyleTimeline.scroll()`, or `view()` for where the box is on the screen |
| `globalAnimationIds` with a `GlobalAnimation` | One controller for all boxes that belong together, in a `StyleTimeline.animation(controller)` |
| `FadeInAnimation()`, `WobbleAnimation()` … | The frames themselves, such as `Keyframes([Style(opacity: 0), Style()])` |
| `width: 100.toPXLength` | `width: 100` |
| `width: 50.toVWLength` | `width: MediaQuery.sizeOf(context).width * 0.5`, so in a `build` method |
| `width: 100.toPercentLength` | `width: double.infinity` |
| `width: 50.toPercentLength` | Put a `FractionallySizedBox` around it |
| `Dimension.min(a, b)`, `max`, `clamp` | `min`, `max` and `clamp` of Dart |
| `alignment` | `selfAlignment` |
| `backgroundDecoration: BoxDecoration(color: …)` | `color`, `gradient` and `image` |
| `foregroundDecoration` | `overlayColor`, or a `painter` if it has to be in front of the content |
| `shapeBorder` | `shape`. See also [Moving from version 2](https://pub.dev/packages/morphable_shape#moving-from-version-2) of morphable_shape. A border doesn't make the box larger any more |
| `transform: SmoothMatrix4()..translate(…)` | `offset`, `scale`, and `turns: angle / (2 * pi)` |
| `textStyle: DynamicTextStyle(…)` | `textStyle: TextStyle(…)` |
| `backdropFilter: ImageFilter.blur(sigmaX: 5, sigmaY: 5)` | `backdropBlur: 5` |
| `visible: false` | `StyledContainer(hidden: true)`, with a `hidden: Style(width: 0, height: 0)` in the style |
| `shaderGradient`, `imageFilter` | Put a `ShaderMask` or an `ImageFiltered` around it |
| `onMouseEnter`, `onMouseExit` | Put a `MouseRegion` around it |
| A map with a style for each screen size | Choose the style yourself, for example with `MediaQuery.sizeOf(context)` |

`StyledButton`, `StyledSwitch` and the other components are now in
[animated_styled_ui](https://pub.dev/packages/animated_styled_ui), which needs
Flutter 3.47. Until your app has that, stay on 0.5, or use Flutter's with a style as
their background, as in [Buttons](#buttons).

Styles that were saved by version 0.5 still load, except for what version 1 doesn't
have. If one of them has a size in percent or in units of the screen,
`Style.fromJson` throws a `FormatException`. Only a width or a height of 100%
becomes `double.infinity`.
