import 'package:animated_styled_widget/src/keyframes.dart';
import 'package:animated_styled_widget/src/keyframes_director.dart';
import 'package:animated_styled_widget/src/lookout.dart';
import 'package:animated_styled_widget/src/render_styled_box.dart';
import 'package:animated_styled_widget/src/resting_text_style.dart';
import 'package:animated_styled_widget/src/style.dart';
import 'package:animated_styled_widget/src/style_animation.dart';
import 'package:animated_styled_widget/src/style_property.dart';
import 'package:animated_styled_widget/src/style_timeline.dart';
import 'package:animated_styled_widget/src/style_trigger.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

/// A box with a [style], which moves smoothly each time that it gets another
/// one.
///
/// ```dart
/// StyledContainer(
///   style: Style(
///     width: isOpen ? 300 : 120,
///     color: isOpen ? Colors.indigo : Colors.teal,
///     hovered: const Style(scale: 1.05),
///   ),
///   child: const Text('Hello'),
/// )
/// ```
///
/// It can go from any style to any other one, also if the last motion isn't
/// over yet. That includes sizes that depend on the content. For how it moves,
/// see [Style.motion].
///
/// The box knows itself whether a mouse is over it, whether it is held down,
/// and whether something in it has the focus. All other states come from
/// [states]. It only looks different: to do something on a tap, use a
/// [GestureDetector], or let it be the background of one of Flutter's buttons,
/// see [StyledContainer.controlled].
class StyledContainer extends StatefulWidget {
  /// Creates a box.
  const StyledContainer({
    super.key,
    this.style = const Style(),
    this.states = const {},
    this.hidden = false,
    this.startsHidden = true,
    this.value = 0,
    this.animations = const [],
    this.onEnd,
    this.child,
  }) : _isControlled = false;

  /// Creates a box that is in the given [states], and in no others.
  ///
  /// This is for a part of a component that knows its states already, such as
  /// the background of one of Flutter's buttons:
  ///
  /// ```dart
  /// TextButton(
  ///   onPressed: save,
  ///   clipBehavior: Clip.none, // Otherwise it would cut off the shadows.
  ///   style: ButtonStyle(
  ///     padding: const WidgetStatePropertyAll(EdgeInsets.zero),
  ///     minimumSize: const WidgetStatePropertyAll(Size.zero),
  ///     overlayColor: const WidgetStatePropertyAll(Colors.transparent),
  ///     splashFactory: NoSplash.splashFactory,
  ///     backgroundBuilder: (context, states, child) =>
  ///         StyledContainer.controlled(
  ///             states: states, style: style, child: child),
  ///   ),
  ///   child: const Text('Save'),
  /// )
  /// ```
  const StyledContainer.controlled({
    super.key,
    required this.states,
    this.style = const Style(),
    this.hidden = false,
    this.startsHidden = true,
    this.value = 0,
    this.animations = const [],
    this.onEnd,
    this.child,
  }) : _isControlled = true;

  final bool _isControlled;

  /// What the box looks like.
  final Style style;

  /// The states that the box is in, for example [WidgetState.selected].
  ///
  /// While it is [WidgetState.disabled], it doesn't look hovered, pressed or
  /// focused. Taps on it still work.
  final Set<WidgetState> states;

  /// Whether the box moves to its [Style.hidden] and stays there.
  ///
  /// It can't be tapped or focused then, and a screen reader doesn't find it.
  /// If it should also take no space, give the hidden style a height or a width
  /// of 0, and no margin.
  ///
  /// This style also wins against [animations] that have no end, so a box that
  /// pulses can still go away. All others first play to their end.
  final bool hidden;

  /// Whether the box comes from its [Style.hidden] when it is shown for the
  /// first time. Otherwise it is just there.
  ///
  /// This only makes a difference if the [style] has one for [hidden].
  ///
  /// Turn it off for the rows that a long list has from the start, if they are
  /// hidden with a height of 0. Without a height, all of them have room on the
  /// screen, so the list would build every one of them at once. The same goes
  /// for [animations] with a height of 0 in their first frame.
  final bool startsHidden;

  /// A number for a [Style.painter] or for a [StyleTimeline.value], which moves
  /// along with the style. For example, how much of a file is loaded, from 0 to
  /// 1.
  ///
  /// If this isn't a number yet, like 0 / 0, it counts as 0.
  final double value;

  /// What the box does on top of its style, for example to shake, to spin, or
  /// to follow a scroll position.
  ///
  /// It can do several of these at once. Each of them has its own trigger and
  /// its own timeline, see [Keyframes].
  final List<Keyframes> animations;

  /// Called each time that the box has come to rest, also after it has
  /// appeared.
  ///
  /// This is about everything that comes to an end: the way to another style,
  /// and [animations] that take a certain time. Those that never end, or follow
  /// something else, don't count.
  ///
  /// If somebody has asked their device for less motion, this can be right
  /// after something has changed. See [Keyframes.isEssential].
  final VoidCallback? onEnd;

  /// What is in the box.
  final Widget? child;

  /// Whether the box is the same as that of the [other] widget, except for its
  /// [states] and its content.
  bool _isSameBox(StyledContainer other) =>
      style == other.style &&
      hidden == other.hidden &&
      value == other.value &&
      listEquals(animations, other.animations) &&
      _isControlled == other._isControlled;

  @override
  State<StyledContainer> createState() => _StyledContainerState();

  @override
  void debugFillProperties(DiagnosticPropertiesBuilder properties) {
    super.debugFillProperties(properties);
    properties
      ..add(style.toDiagnosticsNode(name: 'style'))
      ..add(IterableProperty<WidgetState>('states', states,
          ifEmpty: null, defaultValue: const <WidgetState>{}))
      ..add(FlagProperty('hidden', value: hidden, ifTrue: 'hidden'))
      ..add(DoubleProperty('value', value, defaultValue: 0.0))
      ..add(IterableProperty<Keyframes>('animations', animations,
          ifEmpty: null, defaultValue: const <Keyframes>[]));
  }
}

class _StyledContainerState extends State<StyledContainer>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver
    implements Watcher {
  late final _animation =
      StyleAnimation(vsync: this, onRest: () => widget.onEnd?.call())
        ..addListener(_onRefresh);
  late final _director = KeyframesDirector(_animation);

  /// What the box itself knows about its states.
  final _own = <WidgetState>{};

  void _setOwn(WidgetState state, bool isOn) {
    // The box can be gone when it is let go of.
    if (!mounted || _own.contains(state) == isOn) return;
    isOn ? _own.add(state) : _own.remove(state);
    final counts = switch (state) {
      WidgetState.hovered => _usesHover,
      WidgetState.pressed => _usesPress,
      _ => _usesFocus,
    };
    if (!counts) return;
    // Something can also be over before there is another frame.
    _animation.change(() => _director.states = _states);
    // This waits for the next frame, so that a box that already moves doesn't
    // stand still in it.
    setState(() => _hasAimed = false);
  }

  void _onTap() {
    if (!mounted || widget.states.contains(WidgetState.disabled)) return;
    _animation.change(_director.tap);
  }

  /// How far everything around the box has been scrolled.
  Offset _scrolled() {
    Offset way = Offset.zero;
    ScrollableState? of(BuildContext context) =>
        context.findAncestorStateOfType<ScrollableState>();
    for (ScrollableState? scrollable = of(context);
        scrollable != null;
        scrollable = of(scrollable.context)) {
      final position = scrollable.position;
      if (!position.hasPixels) continue;
      way += switch (scrollable.axisDirection) {
        AxisDirection.down => Offset(0, -position.pixels),
        AxisDirection.up => Offset(0, position.pixels),
        AxisDirection.right => Offset(-position.pixels, 0),
        AxisDirection.left => Offset(position.pixels, 0),
      };
    }
    return way;
  }

  /// Knows whether something in the box has the focus.
  final _focusNode = FocusNode(
      debugLabel: 'StyledContainer',
      canRequestFocus: false,
      skipTraversal: true);

  bool get _hasFocus =>
      _focusNode.hasFocus &&
      FocusManager.instance.primaryFocus is! FocusScopeNode;

  void _updateFocus() => _setOwn(WidgetState.focused, _hasFocus);

  /// Whether the box has a size of 0, or will have it when it is there.
  bool _isClosed = false;

  void _setClosed(bool isClosed) {
    _isClosed = isClosed;
    _updateReach();
  }

  /// Nobody should be able to type into something that nobody can see.
  void _updateReach() =>
      _focusNode.descendantsAreFocusable = !widget.hidden && !_isClosed;

  // What makes a difference.
  bool _usesHover = false, _usesPress = false, _usesFocus = false;
  bool _usesTap = false, _usesAmounts = false, _hasImage = false;

  void _updateUses() {
    final Style(:any) = widget.style;
    final animations = widget.animations;
    bool has(Object? Function(Style style) property) =>
        any((style) => property(style) != null) ||
        animations.any((keyframes) =>
            keyframes.frames.any((frame) => property(frame) != null));
    final hasPainter = has((style) => style.painter);
    bool uses(WidgetState state, Style? Function(Style style) of) =>
        !widget._isControlled &&
        (hasPainter ||
            any((style) => of(style) != null) ||
            animations.any((keyframes) => keyframes.isAbout(state)));
    _usesHover = uses(WidgetState.hovered, (style) => style.hovered);
    _usesPress = uses(WidgetState.pressed, (style) => style.pressed);
    _usesTap = animations.any((keyframes) => keyframes.trigger is TapTrigger);
    _usesAmounts = hasPainter ||
        animations.any((keyframes) =>
            keyframes.timeline is ValueTimeline ||
            keyframes.timeline is StateTimeline);
    _hasImage = has((style) => style.image);

    final usesFocus = uses(WidgetState.focused, (style) => style.focused);
    if (usesFocus == _usesFocus) return;
    _usesFocus = usesFocus;
    if (usesFocus) {
      FocusManager.instance.addListener(_updateFocus);
      if (_hasFocus) _own.add(WidgetState.focused);
    } else {
      FocusManager.instance.removeListener(_updateFocus);
      _own.remove(WidgetState.focused);
    }
  }

  /// All states that the box is in.
  Set<WidgetState> get _states =>
      widget._isControlled || widget.states.contains(WidgetState.disabled)
          ? widget.states
          : {...widget.states, ..._own};

  Style _styleFor({required bool hidden}) {
    final states = _states;
    Style style = widget.style.resolve(states, hidden: hidden);
    if (hidden && widget.style.hidden == null) {
      style = style.merge(const Style(opacity: 0));
    }
    final value = widget.value.isFinite ? widget.value : 0.0;
    return _usesAmounts
        ? style.withAmounts(
            StyleAmounts.at(states, isHidden: hidden, value: value))
        : style;
  }

  MotionLevel get _level {
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) {
      return MotionLevel.none;
    }
    // This is only known on iOS.
    final features =
        WidgetsBinding.instance.platformDispatcher.accessibilityFeatures;
    return features.reduceMotion ? MotionLevel.calm : MotionLevel.full;
  }

  /// An animation can also start when the box isn't built again, or play all
  /// the time. So it has to hear at once that somebody wants less motion.
  bool _isObserver = false;

  void _setObserver(bool isObserver) {
    if (isObserver == _isObserver) return;
    _isObserver = isObserver;
    final binding = WidgetsBinding.instance;
    isObserver ? binding.addObserver(this) : binding.removeObserver(this);
  }

  @override
  void didChangeAccessibilityFeatures() => _animation.change(() {
        _animation.level = _level;
        _director.checkLevel();
      });

  bool _isBuilding = false, _hasStarted = false, _hasAimed = false;

  /// The states of the widget at that time. Buttons change theirs without a new
  /// set.
  Set<WidgetState> _statesThen = const {};

  /// The style that hides the box, or that it comes from when it appears.
  Style? get _hiddenStyle => widget.hidden || _animation.isAppearing
      ? widget.style.hidden?.resolve(_states, hidden: true) ??
          const Style(opacity: 0)
      : null;

  /// Takes over what is around the box.
  void _lookAround() => _animation
    ..setSurroundings(
        DefaultTextStyle.of(context).style, IconTheme.of(context).color)
    ..level = _level;

  /// Moves the box to the style that it should have now.
  void _aim() {
    _hasAimed = true;
    _statesThen = widget.states.isEmpty ? const {} : {...widget.states};
    _lookAround();
    _animation.isHidden = widget.hidden;
    final style = _styleFor(hidden: widget.hidden);
    // As long as nobody has seen the box, it doesn't have to move anywhere. But
    // whoever hides it doesn't want to wait for that.
    if (_hasStarted && (widget.hidden || !_animation.isAppearing)) {
      _animation.moveTo(style,
          isDragged: widget.states.contains(WidgetState.dragged));
      if (widget.hidden) _animation.appear();
    } else {
      final appears =
          widget.startsHidden && !widget.hidden && widget.style.hidden != null;
      _animation.start(style, from: appears ? _styleFor(hidden: true) : null);
    }
    _director
      ..hidden = _hiddenStyle
      ..states = _states;
  }

  /// Takes over everything that the widget says.
  void _update() {
    _isBuilding = true;
    _updateUses();
    _animation.change(() {
      _aim();
      _director.update(widget.animations, context, isFirst: !_hasStarted);
    });
    _hasStarted = true;
    _setObserver(_director.needsMotion);
    _isBuilding = false;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // While texts around the box fade to another color, this happens in every
    // frame. But only animations can need anything else from around it.
    if (!_hasStarted || widget.animations.isNotEmpty) return _update();
    _isBuilding = true;
    _lookAround();
    _isBuilding = false;
  }

  @override
  void didUpdateWidget(StyledContainer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget._isSameBox(oldWidget) && setEquals(widget.states, _statesThen)) {
      return;
    }
    _update();
  }

  /// Whether something waits until somebody can see the box, or has to know
  /// where it is.
  bool _isLooking = false;

  void _updateLookout() {
    final isLooking = _animation.isAppearing || _director.needsSight;
    if (isLooking == _isLooking) return;
    _isLooking = isLooking;
    isLooking ? Lookout.instance.add(this) : Lookout.instance.remove(this);
  }

  /// Finds out after a frame what somebody can see of the box.
  @override
  void look(Sight sight) {
    final renderBox = context.findRenderObject();
    if (renderBox is! RenderStyledBox || !renderBox.hasSize) return;
    // It can still be there, but not for long.
    if (widget.hidden && _animation.isMoving) return;
    final isThere = sight.isDrawn(renderBox);
    final place = isThere ? renderBox.restingPlace : Rect.zero;
    double? part;
    // If its time stands still, there can be another page in front of it.
    if (isThere &&
        !widget.hidden &&
        !_animation.clock.isMuted &&
        Visibility.of(context)) {
      part = sight.partOf(renderBox, place);
      // What is around a closed box can cut off the place where it will be.
      final now = renderBox.geometry;
      if (now.hasClosedBox) part ??= sight.partOf(renderBox, now.box);
    }
    if (part != null && _animation.isAppearing) {
      _animation.change(() {
        _animation.appear();
        _director.hidden = _hiddenStyle;
      });
    }
    _director.look(renderBox, place, part, isThere: isThere);
    _updateLookout();
  }

  @override
  void dispose() {
    if (_usesFocus) FocusManager.instance.removeListener(_updateFocus);
    _setObserver(false);
    Lookout.instance.remove(this);
    _focusNode.dispose();
    _director.dispose();
    _animation.dispose();
    super.dispose();
  }

  // What the texts in the box look like now.
  TextStyle? _textStyle;
  TextAlign? _textAlign;
  Color? _iconColor;

  void _onRefresh() {
    _updateLookout();
    final now = _animation.now;
    if (now.textStyle == _textStyle &&
        now.textAlign == _textAlign &&
        now.iconColor == _iconColor) {
      return;
    }
    _textStyle = now.textStyle;
    _textAlign = now.textAlign;
    _iconColor = now.iconColor;
    if (!_isBuilding) setState(() {});
  }

  /// Tells everything around the box that its content is somewhere else now.
  ///
  /// For example, the color of a ListTile in the box and the ink of an InkWell
  /// are drawn by the Material around it. Otherwise, it wouldn't notice that.
  void _onMove() {
    if (mounted) const LayoutChangedNotification().dispatch(context);
  }

  @override
  Widget build(BuildContext context) {
    if (!_hasAimed) {
      _isBuilding = true;
      _animation.change(_aim);
      _isBuilding = false;
    }
    _updateReach();
    return _StyledBox(
      animation: _animation,
      isHidden: widget.hidden,
      isSensitive: _usesHover || _usesPress || _usesTap,
      scrolled: _scrolled,
      onChange: _setOwn,
      onTap: _onTap,
      onClose: _setClosed,
      onMove: _onMove,
      configuration: _hasImage
          ? createLocalImageConfiguration(context)
          : ImageConfiguration.empty,
      child: widget.child == null ? null : _content(widget.child!),
    );
  }

  /// These are always the same widgets, so that the state of the [child] is
  /// never lost.
  Widget _content(Widget child) {
    final texts = DefaultTextStyle.of(context), icons = IconTheme.of(context);
    final resting = RestingTextStyle.of(context);
    return Focus.withExternalFocusNode(
      focusNode: _focusNode,
      includeSemantics: false,
      child: DefaultTextStyle(
        style: texts.style.merge(_textStyle),
        textAlign: _textAlign ?? texts.textAlign,
        softWrap: texts.softWrap,
        overflow: texts.overflow,
        maxLines: texts.maxLines,
        textWidthBasis: texts.textWidthBasis,
        textHeightBehavior: texts.textHeightBehavior,
        child: IconTheme(
          data: _iconColor == null ? icons : icons.copyWith(color: _iconColor),
          child: RestingTextStyle(
              style: resting.merge(_animation.target.textStyle), child: child),
        ),
      ),
    );
  }
}

class _StyledBox extends SingleChildRenderObjectWidget {
  const _StyledBox({
    required this.animation,
    required this.isHidden,
    required this.isSensitive,
    required this.scrolled,
    required this.onChange,
    required this.onTap,
    required this.onClose,
    required this.onMove,
    required this.configuration,
    required super.child,
  });

  final StyleAnimation animation;
  final bool isHidden, isSensitive;
  final ValueGetter<Offset> scrolled;
  final void Function(WidgetState state, bool isOn) onChange;
  final VoidCallback onTap, onMove;
  final ValueChanged<bool> onClose;
  final ImageConfiguration configuration;

  @override
  RenderStyledBox createRenderObject(BuildContext context) => RenderStyledBox(
        animation: animation,
        textDirection: Directionality.maybeOf(context),
        configuration: configuration,
        isHidden: isHidden,
        isSensitive: isSensitive,
        scrolled: scrolled,
        onChange: onChange,
        onTap: onTap,
        onClose: onClose,
        onMove: onMove,
      );

  @override
  void updateRenderObject(BuildContext context, RenderStyledBox renderObject) {
    renderObject
      ..textDirection = Directionality.maybeOf(context)
      ..configuration = configuration
      ..isHidden = isHidden
      ..isSensitive = isSensitive;
  }
}
