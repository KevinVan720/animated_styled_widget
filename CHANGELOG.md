## [1.0.1] - 12/28/2026

- In an app that is read from right to left, a box could suddenly move its content out of
  sight. With [animated_styled_ui](https://pub.dev/packages/animated_styled_ui), this
  happened to the whole page when such an app changed to its dark theme.
- If a box and the one around it changed at the same time, the inner one could start from a
  size that it had long ago.
- A box that changes its color while something in it opens or closes goes along with that at
  once. It used to wait for a frame each time.

## [1.0.0] - 12/27/2026

A new start, now stable: there is one widget, `StyledContainer`, and it moves smoothly from
any style to any other one. The README tells you
[how to move from version 0.5](https://github.com/KevinVan720/animated_styled_widget#moving-from-version-05),
and `dart fix --apply` does a part of it for you.

```dart
// Version 0.5
AnimatedStyledContainer(
  duration: const Duration(milliseconds: 300),
  style: Style(
    width: 200.toPXLength,
    alignment: Alignment.center,
    backgroundDecoration: BoxDecoration(color: isOn ? Colors.teal : Colors.grey),
    shapeBorder: RectangleShapeBorder(
      borderRadius: DynamicBorderRadius.all(DynamicRadius.circular(8.toPXLength)),
    ),
  ),
  child: const Text('Hello'),
)

// Version 1
StyledContainer(
  style: Style(
    width: 200,
    selfAlignment: Alignment.center,
    color: isOn ? Colors.teal : Colors.grey,
    shape: RectangleShapeBorder(borderRadius: BorderRadius.circular(8)),
  ),
  child: const Text('Hello'),
)
```

**New**

- A box can move between sizes that depend on its content. For example, an answer opens smoothly if its `height` goes from 0 to nothing.
- If the style changes again while the box is still on its way, it goes on from what you see, and takes its speed along. A box that you drag and let go of has the speed of your finger.
- Styles for `hovered`, `focused`, `pressed`, `dragged`, `selected`, `scrolledUnder`, `error`, `disabled` and `hidden`. The box notices the first three itself, and other widgets can tell it their states with `StyledContainer.controlled`.
- Springs, which can also bounce. Every style can have its own `motion`.
- `Keyframes` for everything that isn't a change from one state to another one. A trigger starts them: that somebody can see the box, a state, a tap, another value, or anything with listeners. Then they follow a timeline: the time, once or again and again, the way of the box through a list, a scroll position, an animation of your own, or anything with listeners. A box can play any number of them at the same time.
- A `StylePainter` draws what a style can't describe, and moves together with everything else.
- `RestingTextStyle.of(context)` tells a widget where the texts around it are going, so that it doesn't have to be built again in every frame while they fade to another color.
- Every shape of Flutter, and every one of your own, morphs into every other one.
- `minWidth`, `maxWidth`, `minHeight`, `maxHeight`, `gradient`, `image`, `overlayColor`, `side`, `outline`, `clipBehavior`, `backdropBlur`, `offsetFraction`, and paddings, margins and alignments that depend on the text direction.
- A `Style` can be constant.
- Boxes move less if somebody has asked their device for that.
- `Keyframes` can be saved as JSON, like a `Style`. In debug mode, `toJson` says what it can't save.

**Breaking**

- Sizes are plain numbers. There is no `dimension` any more, so there are no percentages and no screen units. Calculate them where you know the size.
- `AnimatedStyledContainer` is called `StyledContainer`. What was a `StyledContainer` is one with `StyleMotion.none`.
- `Keyframes` in the `animations` of a `StyledContainer` replace the `ExplicitAnimatedStyledContainer` with its sequences, global animations and presets.
- `alignment` is called `selfAlignment`, and `shapeBorder` is called `shape`. The `color`, `gradient` and `image` of a `backgroundDecoration` belong to the style itself.
- `offset`, `turns` and `scale` replace `SmoothMatrix4`, and a `TextStyle` replaces the `DynamicTextStyle`.
- `shaderGradient` and `imageFilter` are gone. Put a `ShaderMask` or an `ImageFiltered` around the box.
- The buttons, switches, sliders and other components are gone. A new package, [animated_styled_ui](https://pub.dev/packages/animated_styled_ui), has more than 100 of them. It needs Flutter 3.47.
- A border doesn't make the box larger any more.
- Styles that were saved by version 0.5 still load, but not those with sizes in percent or in screen units. Only a width or a height of 100% does.

Nothing has changed since 1.0.0-beta.6.

## [1.0.0-beta.6] - 12/27/2026

- `RestingTextStyle.of(context)` is the style that the texts around a widget have once their box has come to rest. While they fade to another color, a widget that uses `DefaultTextStyle.of(context)` is built again in every frame. One that only has to know where the texts are going, for example a button that moves to their color by itself, is built just once with this.
- Boxes in a box whose texts change take less time in every frame.
- If the clock of the device is set back while a box moves, the box waits and goes on from where it is. Before, a spring could run backwards then and shoot far away.

## [1.0.0-beta.5] - 12/27/2026

- A `StylePainter` can ask for the border of the box with `box.side`. Before, it only had `box.style.side`, and that lost the border if the shape of the box changed again and again on its way.
- `StyleTimeline.view()` and `StyleTrigger.visible()` know where a box is without its keyframes, also if those change its size and the parent keeps the middle or the end of the box in its place. A `Center` does that, for example, and so does a chat that starts at its end. Before, such a box was up to half of its growth ahead or behind.
- A screen reader finds a box in the right order after it has moved. If one came in from below, it was read after what is below it for as long as it was there, because Flutter only sorts what is new on a page. In a browser, the order stays as it is if the box or what it has moved over has the focus. It would lose that otherwise.

## [1.0.0-beta.4] - 12/26/2026

- If a page covers a box that is on its way in another one, the app no longer goes on drawing until the page is gone. That used the battery without anything to see.
- A box with a `hidden` style always appears. If its space changed before somebody saw it, it could stay invisible.
- What is around a box that appears grows along with it, also a menu or an `IntrinsicWidth`. Before, that had its full size at once. A text in there has all of its lines from the start.
- A box that has faded in follows its space at once, like every other box that rests. Before, it glided for a moment when a phone was turned, and cut off its text until then.
- If a box opens in a menu that can't be as wide as its text, that breaks into lines from the start. Before, some of it was outside of the menu for a few frames.

## [1.0.0-beta.3] - 12/25/2026

- If keyframes follow an animation that bounces, so do sizes and positions. Before, they stopped at the last frame.
- `SpringMotion` and `CurveMotion`, the two kinds of a `StyleMotion`, are public. So your own animations can move in the same way as a style.
- If a parent asks a box for its size in several cases at once, such as how high it is with two different widths, every answer is right. Before, all of them could become the last one.
- If boxes in a menu change their size while it is open, short texts in them stay in one line. Before, they could break for some frames. The same goes for a menu that moves with its button at that time.
- A style that changes only a little in every frame, for example because its color comes from a text that fades to another color, no longer starts the motion of everything else again.
- If a saved style has a number that nothing can have, such as a negative width of a border, that counts as missing. Before, it threw an error, or later while the box was drawn.

## [1.0.0-beta.2] - 12/25/2026

**Faster**

- If only one of many boxes changes, the others are no longer drawn again.
- A box that is moved, turned, scaled or faded isn't drawn again either.
- Boxes in each other, sizes that come from the content, keyframes, boxes that follow a scroll position, inner shadows, and shapes that get another color or border all take less time in every frame.
- The package adds about half as much to the size of an app, unless that loads styles from JSON: 300 KB of download instead of 570 KB.

**Fixed**

- Boxes in an `IntrinsicWidth` or `IntrinsicHeight`, such as in most menus, move as smoothly as everywhere else. If they got less space than they asked for, came to a limit, or got another style while they moved, they could jump by more than 100 pixels.
- A long text in such a box breaks at the edge of its box, also on the way. Before, it was in one line that only broke at the end.
- If a box had cut off some of its content, like a card with "Show more", it now uncovers it as it opens. Before, all of it was there at once, also outside of the box.
- If a short text gets enough space for one line, it has one line at once, and the box uncovers it. Before, it only changed to one line when the box had stopped, and stuck out of it until then.
- The color of a `ListTile` and the ink of a button move together with the box that they are in, also in a list.
- With three or more boxes in each other, those in between no longer jump when only the innermost one starts to move.
- In a row that is aligned to baselines, everything follows the text in a box that moves, whatever is between the box and the row.
- A box always ends where its style wants it to be, also if it is around a widget with a fixed size with moving boxes in it.
- With a `FractionalOffset`, the content no longer jumps when a spring is interrupted.
- If only the opacity follows a `Listenable`, the screen also changes if nothing else asks for a new frame.
- There are no more exceptions if a box that appears without a motion has other boxes in it, or if Flutter asks a box on its way how high it would be with an endless width, or where its text is.

## [1.0.0-beta.1] - 12/24/2026

The first version of the new design. For what is new since version 0.5, see 1.0.0.

## [0.5.1] - 10/28/2026

Support the latest Flutter stable (requires Flutter 3.27 / Dart 3.6 or newer): fixes the compile error on Flutter 3.27 and newer (`hashList` was removed, #5) and replaces deprecated Flutter APIs.
The package only uses the Flutter widgets library, except for StyledPopupMenuButton, which is built on the material popup menu.
Update dependencies (morphable_shape 2.0.1, dimension 0.2.1, flutter_class_parser 0.2.6). The JSON format is unchanged.

Fixes:
- The steps of an AnimationSequence play one after another again (since 0.4.7 they all started at the same time), so multi-step explicit animations and the Flash, Pulse, Swing, Wobble and Rainbow animations work as documented.
- Width, height and foregroundDecoration animations of ExplicitAnimatedStyledContainer take effect.
- Entrance animations (e.g. FadeIn, SlideIn) no longer show the widget without the animation for one frame.
- Playing an explicit animation no longer modifies its MultiAnimationSequence, so it uses the current values when played again and its JSON does not change.
- MultiAnimationSequence.extend no longer modifies the other animation and accepts empty sequences, addDelay and rescaleTime no longer throw for empty sequences or animations without duration.
- Animating a text style no longer throws "Failed to interpolate TextStyles with different inherit values" when the surrounding text style does not inherit (e.g. inside a Scaffold).
- Scroll animations no longer leak scroll listeners when the widget is removed.
- The onMouseEnter callback of ExplicitAnimatedStyledContainer is no longer called twice when a mouse enter animation starts.
- Style, DynamicTextStyle and SmoothMatrix4 have value equality (styles with equal shadows, transforms or text styles were not equal).
- The styles of a NamedStyleMap are applied to the widgets with their id.
- JSON parsing tolerates missing keys and whole numbers written as ints (e.g. by Flutter web), Style.fromJson accepts the output of toJson without encoding it, text styles keep their font weight (w100 to w900) and no longer get a normal font weight and style when none is given, and animations of shadows are serialized (they were written as null).
- SmoothMatrix4 operations without values no longer throw.
- presetEntranceAnimations no longer contains the exit and attention seeker animations after presetAllAnimations is used.
- The styled components use their key (it was ignored).
- StyledSwitch uses the size of the hovered and disabled (and in vertical direction the selected) track styles, and no longer modifies the thumb styles.
- StyledSlider shows the disabled thumb style from the start, follows value changes of its parent, no longer modifies the thumb style, removes its tooltip when it is removed and no longer prints debug output.
- StyledPopupMenuButton calls onSelected (instead of onCanceled) when the initially selected item is selected again, and disabled items can not be selected and use their disabled style.
- ContinuousAnimationProgressNotifier notifies its listeners once per change.

Add tests.

## [0.5.0] - 12/21/2024

Update dependencies.

## [0.4.7] - 05/12/2023

Update dependencies.

## [0.4.6] - 03/22/2022

Update dependencies.

## [0.4.5] - 03/22/2022

Update dependencies.

## [0.4.4] - 03/22/2022

Update dependencies.

## [0.4.3] - 03/22/2022

Update dependencies.

## [0.4.2] - 03/21/2022

Update dependencies.

## [0.4.1] - 03/18/2022

Decoration can be not just BoxDecoration.

## [0.4.0] - 03/16/2022

Update dependencies.

## [0.3.9] - 03/16/2022

Update dependencies.

## [0.3.8] - 03/16/2022

Update dependencies.

## [0.3.7] - 03/16/2022

Update dependencies.

## [0.3.6] - 03/11/2022

Update dependencies.

## [0.3.5] - 03/11/2022

Let the styled slider able to contain the thumb within itself;

## [0.3.4] - 02/22/2022

Remove a redundant print statement;

## [0.3.3] - 02/22/2022

Update dependencies.

## [0.3.2] - 02/22/2022

Update dependencies.

## [0.3.1] - 02/18/2022

Update dependencies.

## [0.3.0] - 10/18/2021

Update dependence and remove some redundant code.
animated_styled_container

## [0.2.9] - 05/09/2021

Update license

## [0.2.8] - 04/22/2021

Update dependence

## [0.2.7] - 04/21/2021

Move the DimensionSizedBox to the dimension package

## [0.2.6] - 04/19/2021

Use a mixin instead of a single class

## [0.2.5] - 04/17/2021

Code restructure

## [0.2.4] - 04/08/2021

Refactor the constructors of styled components

## [0.2.3] - 04/06/2021

Add StyledNavigationBar

## [0.2.2] - 04/06/2021

Remove responsive features to a separate package

## [0.2.1] - 04/05/2021

Rename to animated_styled_container

## [0.2.0] - 04/03/2021

Update morphable shape dependence

## [0.1.9] - 03/30/2021

Styled Components!

## [0.1.8] - 03/19/2021

Update README

## [0.1.7] - 03/19/2021

ImageFiltered and BackdropFilter support in Style

## [0.1.6] - 03/18/2021

Explicit animation parsing

## [0.1.5] - 03/17/2021

Update README

## [0.1.4] - 03/11/2021

Merge explicit animated styled container code

## [0.1.3] - 03/09/2021

Fix double to int problem

## [0.1.2] - 03/09/2021

Update dependence

## [0.1.1] - 03/09/2021

Fix inherit text style

## [0.1.0] - 03/09/2021

Fix missing two commas

## [0.0.9] - 03/08/2021

Add predefined material shadows

## [0.0.8] - 03/06/2021

Use shape border instead of shape in style

## [0.0.7] - 03/06/2021

Font size is now based on DefaultTextStyle font size

## [0.0.6] - 03/04/2021

Put mouse enter/exit callbacks at container widget level

## [0.0.5] - 02/28/2021

Update README

## [0.0.4] - 02/28/2021

Supports inner shadow

## [0.0.3] - 02/27/2021

Update README

## [0.0.2] - 02/27/2021

Gradient shadows, dimension, morphable shapes...

## [0.0.1] - 02/08/2021

Initial release.
