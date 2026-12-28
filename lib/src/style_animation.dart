import 'dart:math' show max, min, pi;

import 'package:animated_styled_widget/src/box_clock.dart';
import 'package:animated_styled_widget/src/box_geometry.dart';
import 'package:animated_styled_widget/src/complete_text_style.dart';
import 'package:animated_styled_widget/src/keyframes_player.dart';
import 'package:animated_styled_widget/src/look.dart';
import 'package:animated_styled_widget/src/style.dart';
import 'package:animated_styled_widget/src/style_motion.dart';
import 'package:animated_styled_widget/src/style_property.dart';
import 'package:animated_styled_widget/src/style_speed.dart';
import 'package:animated_styled_widget/src/style_way.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

/// How much a box may move. This is up to whoever uses the device.
enum MotionLevel {
  /// As its style says.
  full,

  /// Without bouncing, and only with keyframes that are essential.
  calm,

  /// Not at all, except for these keyframes.
  none,
}

/// A moment on the way of a box: how much there is of everything that it still
/// has to lose, and how fast that changes in a second.
@immutable
class Moment {
  /// Creates a moment.
  const Moment({
    required this.left,
    required this.push,
    this.leftSpeed = 0,
    this.pushSpeed = 0,
    this.share = const Size(1, 1),
  });

  /// The moment at which there is nothing left.
  static const end = Moment(left: 0, push: 0);

  /// How much of the way to the next style is left, from 1 to 0. If the box
  /// bounces, it can be less than 0.
  final double left;

  /// How far the speed that the box had at the start has taken it until now, as
  /// the seconds that this would take without brakes. It is 0 at the start and
  /// at the end.
  final double push;

  final double leftSpeed, pushSpeed;

  /// How much of the width and the height comes from the box itself, from 0 to
  /// 1. The rest comes from keyframes.
  final Size share;

  /// The same moment with another [share].
  Moment withShare(Size share) => share == this.share
      ? this
      : Moment(
          left: left,
          push: push,
          leftSpeed: leftSpeed,
          pushSpeed: pushSpeed,
          share: share);
}

/// Moves a box from the style that it has to the one that it should have, and
/// lays keyframes on top.
class StyleAnimation extends ChangeNotifier {
  StyleAnimation({required TickerProvider vsync, required VoidCallback onRest})
      : _vsync = vsync,
        _onRest = onRest;

  final TickerProvider _vsync;

  /// Called each time that nothing moves any more.
  final VoidCallback _onRest;

  /// The time for everything that moves.
  late final clock = BoxClock(_vsync, _onTick);

  /// What texts around the box look like.
  TextStyle _textAround = const TextStyle();

  /// The color of icons around the box.
  Color? _iconColorAround;

  /// Takes over what everything around the box looks like. The box can already
  /// be on the way to that.
  void setSurroundings(TextStyle text, Color? iconColor) {
    if (text == _textAround && iconColor == _iconColorAround) return;
    _textAround = text;
    _iconColorAround = iconColor;
    _letter = null;
    // A box only needs them if its own texts are on their way.
    final isNeeded = _isMoving && _from.textStyle != _to.textStyle;
    if (isNeeded) {
      _begin = _complete(_from, _to);
      _end = _complete(_to, _from);
      _way = null;
    }
    if (isNeeded || players.isNotEmpty || _change.isRunning) refresh();
  }

  MotionLevel _level = MotionLevel.full;

  /// How much the box may move.
  MotionLevel get level => _level;
  set level(MotionLevel level) {
    if (level == _level) return;
    _level = level;
    if (level == MotionLevel.none && _isMoving) _go(_to, _to);
  }

  /// The keyframes over the style, from the lowest to the highest.
  List<KeyframesPlayer> players = [];

  // What the box looked like when some of them have changed places, the
  // properties that this is about, and how much of the change there is to see
  // already.
  Look _before = const Look(Style());
  Set<StyleProperty> _changed = const {};
  late final _change = Course(clock, 1);

  /// Lets the box move over to what the [players] say about these [changes]
  /// now, instead of being there at once.
  void moveOver(Set<StyleProperty> changes) {
    _changed = {...changes, if (_change.isRunning) ..._changed};
    _before = _look;
    _change.stop(0);
    glide(_change, 1);
    if (_changed.any((property) => property.isPlace)) jolt();
  }

  /// Whether the box is hidden, or on the way there.
  bool isHidden = false;

  /// Whether nobody has seen the box yet.
  bool isNew = true;

  // The box without keyframes. It is at [_to], unless it moves.
  Style _from = const Style(), _to = const Style();

  // The same, but nothing in their texts starts from nowhere.
  Style _begin = const Style(), _end = const Style();

  /// From 0, where the box is at [_from], to 1, where it is at [_to].
  late final _move = Course(clock, 1);
  bool get _isMoving => _move.isRunning;

  /// From [_begin] to [_end], with the [_speed]. Null if one of them has
  /// changed.
  StyleWay? _way;

  Style get _own => _isMoving
      ? (_way ??= StyleWay(_begin, _end, speed: _speed))
          .at(_move.value, push: _moment.push)
      : _to;

  /// The spring that moves the box, if it is one.
  SmoothSpring? _spring;

  /// How fast the box was when this motion started, except for what the spring
  /// already knows.
  StyleSpeed _speed = StyleSpeed.none;

  /// The style and the speed that the box had just before this motion started.
  Style get startStyle => _startStyle;
  Style _startStyle = const Style();
  StyleSpeed get startSpeed => _startSpeed;
  StyleSpeed _startSpeed = StyleSpeed.none;

  /// How much of its speed the box has kept then.
  double get kept => _kept;
  double _kept = 0;

  /// See [SmoothSpring.longestPush].
  double _longestPush = 0;

  /// The finger that drags the box.
  _Finger? _finger;

  /// What the box looks like now.
  ///
  /// It can be on the way to a size that depends on its content. Then this says
  /// how large it is in the end, and the box has to find its way there itself.
  /// See [goal].
  Style get now => _look.style;
  Look get look => _look;
  Look _look = const Look(Style());

  /// How much the box is in each state now, without its keyframes.
  StyleAmounts get amounts => _amounts;
  StyleAmounts _amounts = const StyleAmounts();

  /// About how much space a letter in the box needs at the moment.
  Size get letter {
    final own = now.textStyle;
    if (!identical(own, _letterStyle)) {
      _letterStyle = own;
      _letter = null;
    }
    return _letter ??= _measureLetter(own);
  }

  Size? _letter;
  TextStyle? _letterStyle;

  Size _measureLetter(TextStyle? own) {
    final text = _textAround.merge(own);
    final size = text.fontSize ?? 14;
    // About every sixth one is a space.
    final spacing = (text.letterSpacing ?? 0) + (text.wordSpacing ?? 0) / 6;
    return Size(
        max(1, size / 2 + spacing), max(1, size * (text.height ?? 1.2)));
  }

  /// The style that the box has when nothing moves any more.
  Style get target => _to;

  /// The style that the box moves to.
  ///
  /// If its size depends on its content, the box finds out with this style
  /// where it will be, and gets there while [Moment.left] goes to 0. So it
  /// doesn't matter what its content does on the way.
  ///
  /// Null if there is no such style, because keyframes say where the box is.
  Style? get goal => _isPlaced ? null : _to;
  bool _isPlaced = false;

  /// The styles that the box is between, if it can only find out with all of
  /// them where it is.
  List<StyleEnd>? get ends => _ends;
  List<StyleEnd>? _ends;

  /// Whether nobody knows yet how far some keyframes of a new box are, and so
  /// what it looks like.
  bool get isUnknown => _isUnknown;
  bool _isUnknown = false;

  /// Where the box comes from when it appears.
  Style? get beforeFirst => _beforeFirst;
  Style? _beforeFirst;

  /// Whether the box still does that.
  bool get isInFirstMotion => _motion == _firstMotion;
  int? _firstMotion;

  /// The number of this motion.
  int get motion => _motion;
  int _motion = 0;

  /// How often something else has changed all of a sudden, for example because
  /// there is no [goal] any more. Then the box has to find a new way from where
  /// it is.
  int get turns => _turns;
  int _turns = 0;

  /// How often that has happened in a way that no style can tell, so that it
  /// also matters for a box that isn't on its own way.
  int get jolts => _jolts;
  int _jolts = 0;

  /// How often the letters have become other ones on the way, like bold ones.
  /// There is nothing between them, so they need another space all of a sudden.
  int get fonts => _fonts;
  int _fonts = 0;

  /// How often keyframes have put the box somewhere at once, on purpose.
  /// Everything in it comes along then.
  int get cuts => _cuts;
  int _cuts = 0;

  /// The size of the box can be another one all of a sudden.
  void jolt() {
    _jolts++;
    _turns++;
  }

  /// The box is somewhere else now, and doesn't have to move there.
  void cut() => _cuts++;

  /// How far the box is on the way to its next style.
  Moment get moment => _moment;
  Moment _moment = Moment.end;

  Moment _measure() => _isMoving
      ? Moment(
          left: 1 - _move.value,
          push: _spring?.push(_move.seconds) ?? 0,
          leftSpeed: -_move.speed,
          pushSpeed: _spring?.pushSpeed(_move.seconds) ?? 0,
          share: _moment.share,
        )
      : Moment.end.withShare(_moment.share);

  void _onTick() {
    for (final player in players) {
      player.checkTime();
    }
    _moment = _measure();
    _refresh();
    _rest();
  }

  /// How far the last motions were when another one took over.
  final _breaks = <int, Moment>{};

  /// How far a [motion] was when another one took over. This is null if the box
  /// was at rest, or if that is long over.
  Moment? breakOf(int motion) => _breaks[motion];

  int _changes = 0;

  /// Makes some changes at once. The box only shows what comes out in the end.
  void change(VoidCallback changes) {
    _changes++;
    try {
      changes();
    } finally {
      _changes--;
      refresh();
    }
  }

  /// Shows the first [style]. If the box comes [from] another one, it waits
  /// there until somebody tells it to [appear]. As long as it does, both of them
  /// can still be other ones.
  void start(Style style, {Style? from}) {
    if (from != null &&
        isAppearing &&
        from.looksLike(_from) &&
        style.looksLike(_to)) {
      return moveTo(style);
    }
    _move
      ..stop(1)
      ..isPaused = false;
    if (from == null || from.looksLike(style)) {
      _from = _to = style;
      refresh();
    } else {
      _beforeFirst = from;
      _move.isPaused = true;
      _go(from, style);
      _firstMotion = _motion;
    }
  }

  /// Whether the box waits with its first motion.
  bool get isAppearing => _move.isPaused;

  /// Whether the box stays where it is although it is on the way. It waits with
  /// its first motion, or until a page in front of it is gone.
  bool get standsStill => isAppearing || clock.isRunning && clock.isMuted;

  /// Lets the box start with its first motion.
  void appear() => _move.isPaused = false;

  /// Whether the box is on its own way, also if it still waits for that.
  bool get isMoving => _isMoving;

  /// Whether the style can tell at each moment of this way how large the box is
  /// without keyframes. That needs a number at both ends, or none at both.
  bool get isWayClear => Look.kindOf(_from) == Look.kindOf(_to);

  /// Whether the box stays where it is on this way, and as large as its content.
  /// That is so if it only gets another color, for example.
  bool get staysInPlace {
    const none = TextStyle();
    return haveSameLayout(_begin, _end) &&
        (_begin.textStyle ?? none).compareTo(_end.textStyle ?? none).index <
            RenderComparison.layout.index;
  }

  /// Moves to the [next] style, from wherever the box is.
  ///
  /// As long as it [isDragged], its offset and its value are up to a finger,
  /// and not to a motion.
  void moveTo(Style next, {bool isDragged = false}) {
    StyleSpeed thrown = StyleSpeed.none;
    if (isDragged || _finger != null) {
      final way = StyleSpeed.between(_to, next, 1).ofFinger;
      if (!isDragged) {
        // Without a way to go, the box stays where the finger has left it.
        if (!way.isNone) thrown = _finger!.speed;
        _finger = null;
      } else if (_finger case final finger?) {
        finger.move(way);
        _shift(way, next);
      } else {
        _finger = _Finger();
        // If it has been caught on the way, it goes on from where it is.
        if (!_isMoving) _shift(way, next);
      }
    }
    if (next.looksLike(_to)) {
      _to = next;
      if (_isMoving && next.motion == StyleMotion.none) {
        // It doesn't want to be on its way any more.
        return _go(next, next);
      }
      if (_isMoving) {
        _end = next.withText(_end.textStyle).withIconColor(_end.ownIconColor);
        _way = null;
      }
      refresh();
    } else if (_isMoving &&
        _speed.isNone &&
        thrown.isNone &&
        next.looksLike(_from)) {
      _go(_to, next, isBack: true);
    } else {
      _go(_own, next, thrown: thrown);
    }
  }

  /// Moves the box with all of its way, so that it is where the finger is in
  /// the [next] style.
  void _shift(StyleSpeed way, Style next) {
    if (way.isNone) return;
    if (_isMoving) {
      _from = way.after(_from, 1);
      _begin = way.after(_begin, 1);
      _end = _end.withFingerOf(next);
      _way = null;
    }
    _to = _to.withFingerOf(next);
  }

  /// Starts a motion [from] what the box looks like now [to] another style, or
  /// straight back on the way that it has come. Somebody may have [thrown] it.
  void _go(Style from, Style to,
      {bool isBack = false, StyleSpeed thrown = StyleSpeed.none}) {
    final last = _measure();
    _startStyle = isBack ? _own : from;
    StyleSpeed speed = thrown;
    if (_isMoving) {
      _breaks[_motion] = last;
      speed += StyleSpeed.between(_begin, _end, -last.leftSpeed) +
          _speed * last.pushSpeed;
    }
    _motion++;
    _breaks.removeWhere((motion, _) => motion < _motion - 3);

    _from = from;
    _to = to;
    _begin = _complete(from, to);
    _end = _complete(to, from);

    final longestPush = _longestPushOf(to.motion);
    if (to.motion is CurveMotion) {
      _kept = 0;
    } else if (!thrown.isNone) {
      _kept = 1;
    } else if (_isMoving) {
      // A slow spring can't stop a fast box soon. So the box gets a bit slower,
      // if it would otherwise go further than it was about to.
      final wayToGo = last.leftSpeed == 0
          ? double.infinity
          : (last.left / last.leftSpeed).abs();
      _kept = min(1, max(wayToGo, _longestPush) / longestPush);
    } else {
      _kept = 0;
    }
    _longestPush = longestPush;

    final simulation = _simulate(to.motion,
        start: isBack ? last.left : 0,
        speed: isBack ? last.leftSpeed * _kept : 0);
    _spring = simulation is SmoothSpring ? simulation : null;
    if (simulation == null) {
      _move.stop(1);
      _hasMoved = true;
    } else {
      _move.run(simulation);
    }
    _startSpeed = speed * _kept;
    _speed = isBack ? StyleSpeed.none : _startSpeed;
    _way = null;
    _moment = _measure();
    refresh();
  }

  /// The way to 1 with a [motion], or null if that takes no time.
  Simulation? _simulate(StyleMotion? motion,
      {double start = 0, double speed = 0}) {
    if (level == MotionLevel.none) return null;
    final isCalm = level == MotionLevel.calm;
    switch (motion ?? const SpringMotion()) {
      case SpringMotion(:final frequency, :final bounce):
        return SmoothSpring(frequency,
            ratio: isCalm ? 1 : 1 - bounce, start: start, speed: speed);
      case CurveMotion(:final duration, :final curve):
        // Some curves start or end on the other side.
        final wayToGo = min(1.0, (1 - start).abs());
        return duration * wayToGo == Duration.zero
            ? null
            : CurveSimulation(
                start, duration * wayToGo, isCalm ? Curves.ease : curve);
    }
  }

  /// See [SmoothSpring.longestPush]. For a curve, it is that of a spring that
  /// takes as long.
  double _longestPushOf(StyleMotion? motion) =>
      switch (motion ?? const SpringMotion()) {
        SpringMotion(:final frequency, :final bounce) =>
          SmoothSpring.longestPush(
              frequency, level == MotionLevel.calm ? 1 : 1 - bounce),
        CurveMotion(duration: Duration.zero) => 0,
        CurveMotion(:final duration) =>
          SmoothSpring.longestPush(2 * pi / (duration.inMicroseconds / 1e6), 1),
      };

  /// Moves a [course] to another number, just like the box moves to its style.
  void glide(Course course, double to) {
    final way = to - course.value;
    final simulation =
        way == 0 ? null : _simulate(_to.motion, speed: course.speed / way);
    if (simulation == null) {
      if (way != 0) {
        _hasMoved = true;
        cut();
      }
      course.stop(to);
    } else {
      course.run(WaySimulation(course.value, to, simulation));
    }
  }

  Style _complete(Style style, Style other) => style.textStyle ==
          other.textStyle
      ? style
      : style
          .withText(
              completeTextStyle(_textAround, style.textStyle, other.textStyle))
          .withIconColor(style.iconColor ?? _iconColorAround);

  /// The style on the way from [a] to [b]. Nothing in its texts starts from
  /// nowhere.
  Style between(Style a, Style b, double t) => t == 0 || t == 1
      ? Style.lerp(a, b, t)
      : Style.lerp(_complete(a, b), _complete(b, a), t);

  /// The same for all that a box can look like.
  Look lookBetween(Look a, Look b, double t) =>
      Look.between(a, b, t, between(a.style, b.style, t));

  /// Finds out what the box looks like now.
  void refresh() {
    if (_changes > 0) return;
    _refresh();
    if (isBusy) {
      _hasMoved = true;
    } else if (_hasMoved) {
      _restLater();
    }
  }

  void _refresh() {
    final before = now, own = _own;
    _amounts = own.amounts;
    _isUnknown = isNew && players.any((player) => player.isUnknown);

    Look look = Look(own);
    Size ownShare = const Size(1, 1);
    bool isPlaced = false;
    for (final player in players) {
      if (!player.isActive) continue;
      if (player.changesLayout) {
        final Size(:width, :height) = player.shareUnder;
        ownShare = Size(ownShare.width * width, ownShare.height * height);
        isPlaced = true;
      }
      look = player.over(look);
    }
    if (_change.isRunning) {
      look =
          lookBetween(look.replacing(_changed, _before), look, _change.value);
    }
    _look = look;
    _ends = look.ends;

    if (isPlaced != _isPlaced) {
      _isPlaced = !_isPlaced;
      _turns++;
    }
    if ((isPlaced || _isMoving) &&
        !haveSameFont(_textAround, before.textStyle, now.textStyle)) {
      _fonts++;
    }
    _moment = _moment.withShare(ownShare);
    notifyListeners();
  }

  /// Whether anything is still on its way, and will get there.
  bool get isBusy =>
      _isMoving || _change.isRunning || players.any((player) => player.isBusy);

  /// Whether the box probably looks different again soon, whatever the reason
  /// is.
  bool get isUnderway =>
      clock.isRunning ||
      _finger != null ||
      players.any((player) => player.isFollowing);

  /// Whether something has moved, and nobody has been told yet that this is
  /// over.
  bool _hasMoved = false;

  void _rest() {
    if (!_hasMoved || isBusy) return;
    _hasMoved = false;
    _onRest();
  }

  bool _isResting = false;
  bool _isDisposed = false;

  /// Whoever changes a style doesn't expect an answer before that is done.
  void _restLater() {
    if (_isResting) return;
    _isResting = true;
    WidgetsBinding.instance
      ..addPostFrameCallback((_) {
        _isResting = false;
        if (!_isDisposed) _rest();
      })
      ..ensureVisualUpdate();
  }

  /// There was something to play, but nobody wants to see it. Whoever waits for
  /// its end still hears about that.
  void skip() => _hasMoved = true;

  @override
  void dispose() {
    _isDisposed = true;
    for (final player in players) {
      player.dispose();
    }
    clock.dispose();
    super.dispose();
  }
}

/// Remembers how a finger has moved a box, to know how fast it is when it lets
/// go.
class _Finger {
  /// How far it was from the start, and when.
  final _places = [(_now, StyleSpeed.none)];

  /// If it hasn't moved for longer than this, it has stopped.
  static const _memory = Duration(milliseconds: 50);

  static Duration get _now =>
      SchedulerBinding.instance.currentSystemFrameTimeStamp;

  /// It has gone this [way] since the last time.
  void move(StyleSpeed way) {
    final (last, before) = _places.last;
    final now = _now;
    if (now == last) _places.removeLast();
    if (now - last > _memory) _places.clear();
    _places.add((now, before + way));
    while (_places.length > 2 && now - _places[1].$1 >= _memory) {
      _places.removeAt(0);
    }
  }

  /// How fast it was lately, on average.
  StyleSpeed get speed {
    final (begin, first) = _places.first;
    final (end, last) = _places.last;
    if (end == begin || _now - end > _memory) return StyleSpeed.none;
    return (last + first * -1) * (1e6 / (end - begin).inMicroseconds);
  }
}
