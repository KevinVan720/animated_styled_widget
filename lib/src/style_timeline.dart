import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

/// What `Keyframes` follow. It says how far they are, from 0 at the first frame
/// to 1 at the last one.
///
/// This can be the time, or anything else that changes: how far a page is
/// scrolled, an animation of your own, or any other [Listenable].
///
/// ```dart
/// // Gets green while a song plays.
/// Keyframes(
///   const [Style(), Style(color: Colors.green)],
///   timeline:
///       StyleTimeline.listenable(song, () => song.position / song.length),
/// )
/// ```
@immutable
sealed class StyleTimeline {
  const StyleTimeline();

  /// Goes from the first frame to the last one in this time.
  ///
  /// Before that, it waits at the first frame for the length of the [delay].
  const factory StyleTimeline.time(Duration duration, {Duration delay}) =
      TimeTimeline;

  /// Does the same again and again, for as long as the trigger is true, or only
  /// [count] times.
  ///
  /// With [reverse], it goes back to the first frame each second time, instead
  /// of starting there. The [duration] is the time from one end to the other,
  /// and the [delay] only happens once.
  ///
  /// It doesn't cost anything while nobody can see the box.
  const factory StyleTimeline.repeat(Duration duration,
      {Duration delay, bool reverse, int? count}) = TimeTimeline.repeat;

  /// Follows the way of the box through the scroll view that it is in: from 0,
  /// where it comes in, to 1, where it has left on the other side. At 0.5, it
  /// is in the middle.
  ///
  /// If there is more than one scroll view around the box, this is about the
  /// closest one, or the closest one that scrolls along this [axis]. A list
  /// that is only a part of a page, and has nothing to scroll itself, doesn't
  /// count. Without any scroll view, the box keeps its own style.
  const factory StyleTimeline.view({Axis? axis}) = ViewTimeline;

  /// Follows how far something is scrolled: from 0 at the start to 1 at the
  /// end, or after this [distance] in pixels.
  ///
  /// This is the scroll view with this [controller], or else the one that the
  /// box is in, like for a [view].
  const factory StyleTimeline.scroll(
      {ScrollController? controller, double? distance}) = ScrollTimeline;

  /// Follows an [animation] of your own, such as an [AnimationController], the
  /// animation of a route, or a [ValueNotifier].
  ///
  /// If it bounces, so do sizes and positions: beyond 0 and 1, they go on in
  /// the same direction for a moment.
  const factory StyleTimeline.animation(ValueListenable<double> animation) =
      AnimationTimeline;

  /// Follows anything else that tells its listeners when it changes. Then
  /// [progress] has to say how far it is.
  const factory StyleTimeline.listenable(
      Listenable listenable, double Function() progress) = ListenableTimeline;

  /// Follows the `value` of the `StyledContainer`.
  ///
  /// That is a number from the state of your app. If it changes, it moves to
  /// the new one like everything else in the style, so nothing jumps.
  const factory StyleTimeline.value() = ValueTimeline;

  /// Follows how much the box is in this [state]: from 0 to 1 while it gets
  /// there, and back again.
  ///
  /// So the keyframes are the way between two states, if it isn't a straight
  /// one. How long it takes is up to the [Style.motion].
  const factory StyleTimeline.state(WidgetState state) = StateTimeline;
}

/// See [StyleTimeline.time] and [StyleTimeline.repeat].
final class TimeTimeline extends StyleTimeline {
  const TimeTimeline(this.duration, {this.delay = Duration.zero})
      : reverse = false,
        count = 1;

  const TimeTimeline.repeat(
    this.duration, {
    this.delay = Duration.zero,
    this.reverse = false,
    this.count,
  }) : assert(count == null || count > 0, 'It has to play at least once.');

  final Duration duration, delay;
  final bool reverse;

  /// How often it goes from one end to the other, or null if there is no end.
  final int? count;

  /// How far it is after so many [rounds], and in which one of them.
  (double, int) at(double rounds) {
    final last = count == null ? null : count! - 1;
    int round = rounds.floor();
    // At its end, it doesn't start again.
    if (last != null && round > last) round = last;
    final progress = rounds - round;
    return (reverse && round.isOdd ? 1 - progress : progress, round);
  }

  @override
  bool operator ==(Object other) =>
      other is TimeTimeline &&
      other.duration == duration &&
      other.delay == delay &&
      other.reverse == reverse &&
      other.count == count;

  @override
  int get hashCode => Object.hash(duration, delay, reverse, count);

  @override
  String toString() => count == 1
      ? 'StyleTimeline.time($duration, delay: $delay)'
      : 'StyleTimeline.repeat($duration, delay: $delay, reverse: $reverse, '
          'count: $count)';
}

/// Counts how often a [TimeTimeline] has gone from one end to the other.
class RoundsSimulation extends Simulation {
  /// Starts at the beginning, or after so many rounds.
  ///
  /// If nothing [moves], it takes no time.
  RoundsSimulation(TimeTimeline timeline, {double from = 0, bool moves = true})
      : _count = timeline.count,
        _round = moves ? timeline.duration.inMicroseconds / 1e6 : 0,
        _delay = timeline.delay.inMicroseconds / 1e6,
        _from = from;

  final int? _count;
  final double _round, _delay, _from;

  double _played(double time) =>
      _from > 0 ? time + _from * _round : time - _delay;

  @override
  double x(double time) {
    final played = _played(time), count = _count;
    if (played <= 0) return 0;
    // Without an end, it stays where it is.
    if (_round == 0) return count?.toDouble() ?? 0;
    final rounds = played / _round;
    return count == null || rounds < count ? rounds : count.toDouble();
  }

  @override
  double dx(double time) => 0;

  @override
  bool isDone(double time) => _round == 0 || _count != null
      ? _played(time) >= _round * (_count ?? 0) - precisionErrorTolerance
      : false;
}

/// See [StyleTimeline.view].
final class ViewTimeline extends StyleTimeline {
  const ViewTimeline({this.axis});

  final Axis? axis;

  @override
  bool operator ==(Object other) => other is ViewTimeline && other.axis == axis;

  @override
  int get hashCode => Object.hash(ViewTimeline, axis);

  @override
  String toString() => 'StyleTimeline.view(axis: $axis)';
}

/// See [StyleTimeline.scroll].
final class ScrollTimeline extends StyleTimeline {
  const ScrollTimeline({this.controller, this.distance})
      : assert(distance == null || distance > 0,
            'The distance of a timeline has to be more than 0.');

  final ScrollController? controller;
  final double? distance;

  /// How far the scroll view with this [position] is. As long as nobody knows
  /// its size, this is 0.
  double at(ScrollPosition? position) {
    if (position == null || !position.hasPixels) return 0;
    final pixels = position.pixels;
    if (distance case final distance?) return pixels / distance;
    if (!position.hasContentDimensions) return 0;
    final ScrollPosition(:minScrollExtent, :maxScrollExtent) = position;
    final length = maxScrollExtent - minScrollExtent;
    return length <= 0 ? 0 : (pixels - minScrollExtent) / length;
  }

  @override
  bool operator ==(Object other) =>
      other is ScrollTimeline &&
      other.controller == controller &&
      other.distance == distance;

  @override
  int get hashCode => Object.hash(ScrollTimeline, controller, distance);

  @override
  String toString() =>
      'StyleTimeline.scroll(controller: $controller, distance: $distance)';
}

/// See [StyleTimeline.animation].
final class AnimationTimeline extends StyleTimeline {
  const AnimationTimeline(this.animation);

  final ValueListenable<double> animation;

  @override
  bool operator ==(Object other) =>
      other is AnimationTimeline && other.animation == animation;

  @override
  int get hashCode => Object.hash(AnimationTimeline, animation);

  @override
  String toString() => 'StyleTimeline.animation($animation)';
}

/// See [StyleTimeline.listenable].
final class ListenableTimeline extends StyleTimeline {
  const ListenableTimeline(this.listenable, this.progress);

  final Listenable listenable;
  final double Function() progress;

  @override
  bool operator ==(Object other) =>
      other is ListenableTimeline &&
      other.listenable == listenable &&
      other.progress == progress;

  @override
  int get hashCode => Object.hash(ListenableTimeline, listenable, progress);

  @override
  String toString() => 'StyleTimeline.listenable($listenable)';
}

/// See [StyleTimeline.value].
final class ValueTimeline extends StyleTimeline {
  const ValueTimeline();

  @override
  bool operator ==(Object other) => other is ValueTimeline;

  @override
  int get hashCode => (ValueTimeline).hashCode;

  @override
  String toString() => 'StyleTimeline.value()';
}

/// See [StyleTimeline.state].
final class StateTimeline extends StyleTimeline {
  const StateTimeline(this.state);

  final WidgetState state;

  @override
  bool operator ==(Object other) =>
      other is StateTimeline && other.state == state;

  @override
  int get hashCode => Object.hash(StateTimeline, state);

  @override
  String toString() => 'StyleTimeline.state($state)';
}
