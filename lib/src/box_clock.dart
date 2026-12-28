import 'dart:math' show acos, exp, log, max, pow, sqrt;

import 'package:flutter/animation.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart' show TickerMode;

/// The time of a box.
///
/// All that moves in a box shares it. So however much that is, the box only
/// changes once in a frame.
class BoxClock {
  /// Creates a clock that tells in each frame that everything has gone on.
  BoxClock(TickerProvider vsync, this._onTick) : _vsync = vsync;

  final TickerProvider _vsync;
  final VoidCallback _onTick;
  Ticker? _ticker;

  final _running = <Course>[];

  /// Whether something goes on.
  bool get isRunning => _running.isNotEmpty;

  /// Whether nothing around the box should move, for example because there is
  /// another page in front of it. See [TickerMode].
  bool get isMuted => (_ticker ??= _vsync.createTicker(_tick)).muted;

  /// The time of this frame, or null between two frames. Then nobody knows that
  /// of the next one yet.
  static Duration? get _now {
    final binding = SchedulerBinding.instance;
    return binding.schedulerPhase == SchedulerPhase.idle
        ? null
        : binding.currentFrameTimeStamp;
  }

  void _add(Course course) {
    if (!_running.contains(course)) _running.add(course);
    final ticker = _ticker ??= _vsync.createTicker(_tick);
    if (!ticker.isActive) ticker.start();
  }

  void _remove(Course course) {
    _running.remove(course);
    if (_running.isEmpty) _ticker?.stop();
  }

  /// Whether everything goes on right now, because there is a new frame. That
  /// happens before anything else in this frame.
  bool get isTicking => _isTicking;
  bool _isTicking = false;

  void _tick(Duration _) {
    final now = SchedulerBinding.instance.currentFrameTimeStamp;
    _isTicking = true;
    try {
      for (final course in [..._running]) {
        course._goOn(now);
      }
      _onTick();
    } finally {
      _isTicking = false;
    }
  }

  /// Nothing goes on after this.
  void dispose() {
    _running.clear();
    _ticker?.dispose();
  }
}

/// A number that changes with the time of a [BoxClock].
class Course {
  /// Creates a number that stays as it is until somebody lets it [run].
  Course(this._clock, this.value);

  final BoxClock _clock;

  /// Where it is now.
  double value;

  /// How fast it changes in a second.
  double get speed => _simulation?.dx(seconds) ?? 0;

  /// For how many seconds it has been going on.
  double seconds = 0;

  Simulation? _simulation;

  /// When it has started, if it was never paused. Null until the next frame, if
  /// only that one knows what time it is.
  Duration? _start;

  /// Whether it isn't where it goes to yet. It can also be paused on the way.
  bool get isRunning => _simulation != null;

  /// Starts to do what the [simulation] says.
  void run(Simulation simulation) {
    _simulation = simulation;
    seconds = 0;
    value = simulation.x(0);
    if (!isPaused) _goOnFromHere();
  }

  /// Stays where it is, or goes [to] another number at once.
  void stop([double? to]) {
    if (to != null) value = to;
    if (!isRunning) return;
    _simulation = null;
    _clock._remove(this);
  }

  /// Whether the time stands still for it, now and the next time that it runs.
  bool get isPaused => _isPaused;
  bool _isPaused = false;
  set isPaused(bool isPaused) {
    if (isPaused == _isPaused) return;
    _isPaused = isPaused;
    if (isRunning) isPaused ? _clock._remove(this) : _goOnFromHere();
  }

  void _goOnFromHere() {
    final now = BoxClock._now;
    _start = now == null ? null : _startFor(now);
    _clock._add(this);
  }

  Duration _startFor(Duration now) =>
      now - Duration(microseconds: (seconds * 1e6).round());

  void _goOn(Duration now) {
    final simulation = _simulation;
    if (simulation == null || isPaused) return;
    final time = (now - (_start ??= _startFor(now))).inMicroseconds / 1e6;
    if (time < seconds) {
      // The clock of the device has been set back. A spring that runs backwards
      // would soon be far away, so this waits and goes on from here.
      _start = _startFor(now);
    } else {
      seconds = time;
    }
    value = simulation.x(seconds);
    if (simulation.isDone(seconds)) stop();
  }
}

/// Goes from one number to another one, as another [simulation] goes to 1.
class WaySimulation extends Simulation {
  /// Creates the way [from] one number [to] another one.
  WaySimulation(this.from, this.to, this.simulation);

  final double from, to;
  final Simulation simulation;

  @override
  double x(double time) =>
      isDone(time) ? to : from + (to - from) * simulation.x(time);

  @override
  double dx(double time) =>
      isDone(time) ? 0 : (to - from) * simulation.dx(time);

  @override
  bool isDone(double time) => simulation.isDone(time);
}

/// Goes to 1 in a certain time, along a curve.
class CurveSimulation extends Simulation {
  /// Creates the way from [start] to 1.
  CurveSimulation(this.start, Duration duration, this.curve)
      : assert(duration > Duration.zero, 'It would already be there.'),
        _seconds = duration.inMicroseconds / 1e6;

  final double start;
  final Curve curve;
  final double _seconds;

  @override
  double x(double time) => time >= _seconds
      ? 1
      : start + (1 - start) * curve.transform(max(0, time / _seconds));

  @override
  double dx(double time) {
    const step = 1e-3;
    return (x(time + step) - x(time - step)) / (2 * step);
  }

  @override
  bool isDone(double time) => time >= _seconds;
}

/// A spring that moves to 1, and is at rest when nobody can see any more that
/// it still moves.
class SmoothSpring extends SpringSimulation {
  /// Creates a spring that starts with this [speed]. The [ratio] tells how much
  /// it is slowed down: with 1, it doesn't bounce.
  SmoothSpring(double frequency,
      {required double ratio, required double start, required double speed})
      : this._(
            SpringDescription.withDampingRatio(
                mass: 1, stiffness: frequency * frequency, ratio: ratio),
            start,
            speed,
            _restTime(frequency, ratio, start - 1, speed));

  SmoothSpring._(this._description, double start, double speed, this.seconds)
      : super(_description, start, 1, speed);

  final SpringDescription _description;

  /// When it is at rest.
  final double seconds;

  @override
  bool isDone(double time) => time >= seconds;

  /// Where the spring would be if it had only had a speed of 1 at the start,
  /// and no way to go.
  late final _push = SpringSimulation(_description, 0, 0, 1);

  /// How far that has pushed it, and how fast that changes. It is over when the
  /// spring is at rest.
  double push(double time) => isDone(time) ? 0 : _push.x(time);
  double pushSpeed(double time) => isDone(time) ? 0 : _push.dx(time);

  /// The most that [push] can be.
  static double longestPush(double frequency, double ratio) =>
      exp(ratio == 1 ? -1 : -ratio * acos(ratio) / sqrt(1 - ratio * ratio)) /
      frequency;

  /// When a thousandth of the way is left. A spring that bounces is there more
  /// than once, so this is about how far it can swing.
  static double _restTime(
      double frequency, double ratio, double distance, double speed) {
    final decay = ratio * frequency;
    final swing = frequency * sqrt(max(0.0025, 1 - ratio * ratio));
    final widest =
        sqrt(pow(distance, 2) + pow((speed + decay * distance) / swing, 2));
    return max(0, log(1000 * widest) / decay);
  }
}
