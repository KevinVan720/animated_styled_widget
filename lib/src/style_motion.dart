import 'dart:math' show max, pi;

import 'package:flutter/animation.dart';
import 'package:flutter/foundation.dart';

/// How a box moves from one style to the next one.
///
/// It is a part of a `Style`, and the style that a box moves to decides. So a
/// box can react to a press at once, and still take its time to come back.
///
/// If somebody has asked their device for less motion, a box doesn't bounce. If
/// they have turned animations off, it changes at once.
@immutable
sealed class StyleMotion {
  const StyleMotion();

  /// Moves like a spring. This is what a box does if nothing else is given.
  ///
  /// If the style changes again on the way, a box doesn't stop. The next spring
  /// takes over the speed that it has, and turns it into the new direction.
  /// Only if that would take the box further than it was about to go, it gets
  /// slower.
  ///
  /// The [duration] is about how long it takes, 300 ms by default. After that,
  /// a box still gets closer to the end, but hardly anybody can see it. The
  /// [bounce] is from 0, which is the default, to almost 1. With one, sizes and
  /// positions go a little too far before they come back, and this takes
  /// longer. Colors never go too far.
  const factory StyleMotion.spring({Duration duration, double bounce}) =
      SpringMotion;

  /// Moves in exactly this time, along a curve. That is [Curves.ease] by
  /// default.
  ///
  /// If the box turns back on the way, it takes less time: as much of it as the
  /// box has come of the way.
  const factory StyleMotion.curve(Duration duration, [Curve curve]) =
      CurveMotion;

  /// Changes at once.
  static const StyleMotion none = CurveMotion(Duration.zero);
}

/// See [StyleMotion.spring].
final class SpringMotion extends StyleMotion {
  /// Creates a spring.
  const SpringMotion({
    this.duration = const Duration(milliseconds: 300),
    this.bounce = 0,
  }) : assert(bounce >= 0 && bounce < 1,
            'The bounce of a spring goes from 0 to almost 1.');

  /// About how long it takes.
  final Duration duration;

  /// How much it goes too far.
  final double bounce;

  /// How fast it swings.
  double get frequency => 2 * pi / (max(1, duration.inMicroseconds) / 1e6);

  @override
  bool operator ==(Object other) =>
      other is SpringMotion &&
      other.duration == duration &&
      other.bounce == bounce;

  @override
  int get hashCode => Object.hash(duration, bounce);

  @override
  String toString() =>
      'StyleMotion.spring(duration: $duration, bounce: $bounce)';
}

/// See [StyleMotion.curve].
final class CurveMotion extends StyleMotion {
  /// Creates a motion with a fixed time.
  const CurveMotion(this.duration, [this.curve = Curves.ease]);

  /// How long it takes.
  final Duration duration;

  /// How fast it is at which time.
  final Curve curve;

  @override
  bool operator ==(Object other) =>
      other is CurveMotion &&
      other.duration == duration &&
      isSameCurve(other.curve, curve);

  @override
  int get hashCode => Object.hash(duration, curve.runtimeType);

  @override
  String toString() => duration == Duration.zero
      ? 'StyleMotion.none'
      : 'StyleMotion.curve($duration, $curve)';
}

/// Whether two curves are the same. Unless they are constants, they can't tell
/// that themselves.
bool isSameCurve(Curve a, Curve b) => switch ((a, b)) {
      _ when a == b => true,
      _ when a.runtimeType != b.runtimeType => false,
      (final Cubic a, final Cubic b) =>
        a.a == b.a && a.b == b.b && a.c == b.c && a.d == b.d,
      (final Interval a, final Interval b) =>
        a.begin == b.begin && a.end == b.end && isSameCurve(a.curve, b.curve),
      (FlippedCurve(curve: final a), FlippedCurve(curve: final b)) =>
        isSameCurve(a, b),
      // Some of their points have to be enough.
      _ => [for (int i = 1; i < 32; i++) i / 32]
          .every((time) => a.transform(time) == b.transform(time)),
    };
