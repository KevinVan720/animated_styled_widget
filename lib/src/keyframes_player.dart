import 'dart:math' show min;

import 'package:animated_styled_widget/src/box_clock.dart';
import 'package:animated_styled_widget/src/keyframes.dart';
import 'package:animated_styled_widget/src/look.dart';
import 'package:animated_styled_widget/src/style.dart';
import 'package:animated_styled_widget/src/style_animation.dart';
import 'package:animated_styled_widget/src/style_property.dart';
import 'package:animated_styled_widget/src/style_timeline.dart';
import 'package:flutter/widgets.dart';

/// Something else than the time that keyframes can follow.
class Source {
  /// Creates a source that says how far it is each time that [listenable] tells
  /// its listeners something.
  const Source(this.listenable, this._progress);

  final Listenable listenable;
  final double Function() _progress;

  /// How far it is, from 0 to 1, or null as long as nobody knows that.
  double? get progress => _progress();
}

/// Lays some [Keyframes] over the style of a box.
///
/// Nothing of it ever jumps, except for what the first frame says: they can
/// start again before they are over, they can be taken away at any time, and
/// they can change on the way.
class KeyframesPlayer {
  /// Creates a player that doesn't do anything yet.
  KeyframesPlayer(this._box, this._keyframes);

  final StyleAnimation _box;

  Keyframes _keyframes;

  /// All that they are about at the moment.
  Set<StyleProperty> get properties =>
      {..._properties, if (_before != null) ..._changed};
  late Set<StyleProperty> _properties = _keyframes.properties;

  /// Whether they can put the box or its content at another place in the
  /// layout.
  bool get changesLayout =>
      _changesLayout || _before != null && _places(_changed);
  late bool _changesLayout = _places(_properties);

  static bool _places(Set<StyleProperty> properties) =>
      properties.any((property) => property.isPlace);

  bool get _isTimed => _keyframes.timeline is TimeTimeline;

  /// Whether they are there, even if they only wait. Otherwise, the box is on
  /// the way back to its own style, or there already.
  bool get isOn => _isOn;
  bool _isOn = false;

  /// How much of them there is to see, from 0 to 1.
  late final _share = Course(_box.clock, 0);

  /// How often they have gone from one end to the other, if they follow the
  /// time.
  late final _rounds = Course(_box.clock, 0);

  /// What the box looked like when some properties have [_changed] all of a
  /// sudden, and how much of the change there is to see already. Null if that
  /// is over.
  Look? _before;
  Set<StyleProperty> _changed = const {};
  late final _change = Course(_box.clock, 1);

  /// Whether they have started again before they were over. Then the way from
  /// [_before] is their first step.
  bool _isRestarted = false;

  // What was under them in the last frame, and what they have made of it. The
  // last one is without their [_share].
  Look _under = const Look(Style()),
      _look = const Look(Style()),
      _whole = const Look(Style());

  /// Whether they make a difference at the moment.
  bool get isActive => _share.isRunning || _share.value != 0;

  /// Whether the time goes on for them, or will do that.
  bool get isPlaying => _isOn && _rounds.isRunning;

  /// Whether something about them still has to come to an end. This isn't about
  /// what never does, nor about what waits until somebody sees a hidden box.
  bool get isBusy =>
      _share.isRunning ||
      _change.isRunning ||
      isPlaying &&
          !_keyframes.isEndless &&
          !(_rounds.isPaused && _box.isHidden);

  /// Whether something that they follow, like a scroll position, has taken them
  /// somewhere between their first and their last frame.
  bool get isFollowing =>
      _isOn && _source != null && _progress != 0 && _progress != 1;

  // What they follow.

  /// What they follow, if that isn't the time or something in the box itself.
  Source? get source => _source;
  Source? _source;

  void _listenTo(Listenable? next, Listenable? last) {
    if (next == last) return;
    last?.removeListener(_goAlong);
    next?.addListener(_goAlong);
  }

  /// Most boxes of a long list aren't on the screen. When somebody scrolls,
  /// nothing changes for them.
  void _goAlong() {
    if (_place.$1 != _progress) _box.refresh();
  }

  /// Whether they stay at their first frame until somebody says that they can
  /// [goOn], even though they follow something.
  bool _isHeld = false;

  /// Whether nobody knows yet how far their [source] is. Until somebody lets
  /// them [join] it, they stay where they were.
  bool get isUnknown => _isOn && _isLost;
  bool _isLost = false;

  bool get _hasNoPlace =>
      !_isHeld && _source != null && _source!.progress == null;

  /// How far they were when they were drawn the last time.
  double _progress = 0;

  bool get _isElsewhere => (_place.$1 - _progress).abs() > 1e-5;

  /// Whether they have to be drawn again, because what they follow has gone on
  /// without telling anybody.
  bool get isBehind => _isOn && !_isTimed && _isElsewhere;

  /// Nobody can be at a place that isn't a number. Only what [bounces] can go
  /// too far, and not without an end either.
  static double _clean(double progress, {bool bounces = false}) =>
      switch (bounces) {
        _ when progress.isNaN => 0,
        true => progress.clamp(-1, 2),
        false => progress.clamp(0, 1),
      };

  /// How far they are, and whether they do that for the first time.
  (double, bool) get _place => switch (_keyframes.timeline) {
        final TimeTimeline timeline => switch (timeline.at(_rounds.value)) {
            (final progress, final round) => (_clean(progress), round == 0),
          },
        // Whatever happens now has nothing to do with them any more.
        _ when !_isOn || _isLost => (_progress, false),
        _ when _isHeld => (0, false),
        ValueTimeline() => (_clean(_box.amounts.value), false),
        StateTimeline(:final state) => (_clean(_box.amounts.of(state)), false),
        final timeline => (
            _clean(_source?.progress ?? 0,
                bounces: timeline is AnimationTimeline),
            false
          ),
      };

  // How they start and stop.

  /// Starts at the first frame. If they don't follow the time, they are just
  /// there, and the box moves to them, unless that has to happen [atOnce].
  void start({bool atOnce = false}) {
    if (!_isTimed) return _follow(isHeld: false, atOnce: atOnce);
    final before = isActive ? _look : null, changed = properties;
    final isCut = _begin(isPaused: false);
    if (before == null) return;
    if (!isCut && _places(changed)) _box.jolt();
    _isRestarted = true;
    _before = before;
    _changed = changed;
  }

  /// Waits at the first frame, until somebody says that they can [goOn].
  void wait({bool atOnce = false}) =>
      _isTimed ? _begin(isPaused: true) : _follow(isHeld: true, atOnce: atOnce);

  /// They don't have to [wait] any longer.
  void goOn() {
    _rounds.isPaused = false;
    if (!_isHeld) return;
    _isHeld = false;
    join();
  }

  void _follow({required bool isHeld, required bool atOnce}) {
    _isHeld = isHeld;
    if (_isOn) {
      if (isHeld) _isLost = false;
      return;
    }
    _isOn = true;
    _listenTo(_source?.listenable, null);
    join(atOnce: atOnce);
  }

  /// Lets the box move to where they are now, as soon as somebody knows that.
  /// If nobody has seen the box yet, it is there [atOnce].
  void join({bool atOnce = false}) {
    _isLost = _hasNoPlace;
    if (atOnce) {
      _box.cut();
      return _share.stop(1);
    }
    if (_isLost) return;
    if (_isElsewhere) _moveOver(_properties);
    _box.glide(_share, 1);
  }

  /// Leaves the box as it is without them, if they are still [isUnknown].
  void giveUp() {
    if (!isUnknown) return;
    _box.cut();
    _share.stop(0);
  }

  /// Starts at the first frame. If that says itself where the box is, it is
  /// there at once, and this is true.
  bool _begin({required bool isPaused}) {
    final first = _keyframes.frames.first;
    final isCut = _properties.any((it) => it.isPlace && it.of(first) != null);
    if (isCut) _box.cut();
    _isOn = true;
    _isRestarted = false;
    _before = null;
    _change.stop(1);
    _share.stop(1);
    _rounds
      ..stop(0)
      ..isPaused = isPaused;
    _play();
    return isCut;
  }

  /// Lets the time go on from where they are.
  void _play() =>
      _rounds.run(RoundsSimulation(_keyframes.timeline as TimeTimeline,
          from: _rounds.value, moves: _keyframes.frames.length > 1));

  /// Whether the time stands still for them, because nobody can see the box.
  bool get isPaused => _rounds.isPaused;
  set isPaused(bool isPaused) => _rounds.isPaused = isPaused;

  /// Goes away. The box moves back to what is under them.
  void stop() {
    if (!_isOn) return;
    _rounds.stop();
    _listenTo(null, _source?.listenable);
    _isOn = false;
    _lookOver(_under).isLike(_under) ? _share.stop(0) : _box.glide(_share, 0);
  }

  /// Takes over the [next] ones, and the [source] that these follow. What is
  /// different in them moves there, and everything else just goes on.
  void update(Keyframes next, Source? source) {
    final last = _keyframes, lastSource = _source;
    if (_isOn) _listenTo(source?.listenable, lastSource?.listenable);
    _source = source;
    if (_isOn && _hasNoPlace) _isLost = true;
    final isSame = identical(next, last);
    if (isSame && source?.listenable == lastSource?.listenable) return;

    final changes = {
      if (isActive && !isSame) ...last.changesTo(next),
    };
    _keyframes = next;
    _properties = next.properties;
    _changesLayout = _places(_properties);
    final isOther = switch ((last.timeline, next.timeline)) {
      // Most of these have another function each time that somebody builds
      // them.
      (final ListenableTimeline a, final ListenableTimeline b) =>
        a.listenable != b.listenable,
      (final a, final b) =>
        a != b || source?.listenable != lastSource?.listenable,
    };
    if (isOther) {
      if (_isTimed && _rounds.isRunning) _play();
      if (_isElsewhere) changes.addAll(_properties);
    }
    if (changes.isNotEmpty) _moveOver(changes);
  }

  /// Lets these [changes] move to where they are now, instead of being there at
  /// once.
  void _moveOver(Set<StyleProperty> changes) {
    if (!isActive) return;
    // What is still on the way from the last time needs a new start, too.
    _changed = {...changes, if (_before != null) ..._changed};
    _before = _whole;
    _isRestarted = false;
    _change.stop(0);
    _box.glide(_change, 1);
    if (_places(_changed)) _box.jolt();
  }

  /// Looks what is over, after the time has gone on.
  void checkTime() {
    if (_isRestarted ? !_isInFirstStep : !_change.isRunning) _before = null;
    if (_isOn && _isTimed && !_keyframes.isEndless && !_rounds.isRunning) {
      stop();
    }
  }

  /// Forgets everything that it listens to.
  void dispose() {
    if (_isOn) _listenTo(null, _source?.listenable);
    _isOn = false;
  }

  // What they look like.

  /// The two frames that they were between the last time, over what was under
  /// them, and over nothing.
  _Step? _step, _stepOverNothing;

  bool get _isInFirstStep {
    final (progress, isFirst) = _place;
    return isFirst && _keyframes.at(progress).$1 == 0;
  }

  /// What they look like over what is [under] them, without their [_share].
  Look _wholeOver(Look under) {
    final (index, t) = _keyframes.at(_progress = _place.$1);
    final frames = _keyframes.frames, before = _before;
    final start = before != null && _isRestarted && _isInFirstStep
        ? under.replacing(_changed, before)
        : under;
    final frame = frames[index],
        next = frames[min(index + 1, frames.length - 1)];
    final isOverNothing = identical(under, _nothing);
    _Step? step = isOverNothing ? _stepOverNothing : _step;
    if (step == null || !step.isBetween(frame, next, start, under)) {
      step = _Step(frame, next, start, under);
      isOverNothing ? _stepOverNothing = step : _step = step;
    }
    final whole = _box.lookBetween(step.from, step.to, t);
    return before == null || _isRestarted
        ? whole
        : _box.lookBetween(
            whole.replacing(_changed, before), whole, _change.value);
  }

  static const _nothing = Look(Style());

  Look _lookOver(Look under) =>
      _box.lookBetween(under, _wholeOver(under), _share.value);

  /// What the box looks like with these keyframes over what is [under] them.
  Look over(Look under) => _look = _box.lookBetween(
      _under = under, _whole = _wholeOver(under), _share.value);

  /// How much of the width and of the height still comes from what is under
  /// them, from 0 to 1. With only a minimum or a maximum, the size is still up
  /// to that.
  Size get shareUnder {
    final look = _lookOver(_nothing);
    return Size(look.shareWithout(StyleProperty.width),
        look.shareWithout(StyleProperty.height));
  }
}

/// Two frames next to each other over what is under them.
///
/// In most frames of the screen, only how far the box is between them has
/// changed. So nobody has to put them together each time.
class _Step {
  _Step(this._frame, this._next, this._start, this._under)
      : from = _start.merge(_frame),
        to = _under.merge(_next);

  final Style _frame, _next;
  final Look _start, _under;

  /// What the box looks like at both ends.
  final Look from, to;

  bool isBetween(Style frame, Style next, Look start, Look under) =>
      identical(frame, _frame) &&
      identical(next, _next) &&
      start.isSameAs(_start) &&
      under.isSameAs(_under);
}
