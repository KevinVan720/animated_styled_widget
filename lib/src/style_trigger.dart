import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show WidgetState;

/// What starts `Keyframes`.
///
/// If they come to an end, they play once each time, and always to the end. If
/// they don't, because they repeat or follow something, they go on for as long
/// as it is true what their trigger is about. So this pulses while a mouse is
/// over the box:
///
/// ```dart
/// const Keyframes(
///   [Style(), Style(scale: 1.1)],
///   trigger: StyleTrigger.enter(WidgetState.hovered),
///   timeline: StyleTimeline.repeat(Duration(milliseconds: 500), reverse: true),
/// )
/// ```
@immutable
sealed class StyleTrigger {
  const StyleTrigger();

  /// As soon as somebody can see the box. This is what keyframes do if they
  /// have no other trigger.
  ///
  /// So in a list, they wait at their first frame until the box is scrolled
  /// into view. It is about the place that the box has there, and not about
  /// where its [Style.offset] moves it.
  ///
  /// The [fraction] says how much of the box there has to be to see, from 0 to
  /// 1. If the box is larger than the screen, or than the list, this is about
  /// how much of that it fills.
  ///
  /// Unless this is only [once], they start again each time that the box comes
  /// back. Other frames are no reason to start again. For that, there is
  /// [change].
  ///
  /// Keyframes that follow something else than the time have nothing to wait
  /// for: they are already where they should be when somebody sees the box.
  /// With a [fraction], or if this isn't only [once], they wait at their first
  /// frame, too, and move there after that.
  const factory StyleTrigger.visible({double fraction, bool once}) =
      VisibleTrigger;

  /// Each time that the box gets into this [state], for example when a mouse
  /// comes to it, or when it is selected.
  ///
  /// A box that is already selected when it appears doesn't start anything that
  /// comes to an end.
  const factory StyleTrigger.enter(WidgetState state) = EnterTrigger;

  /// Each time that the box isn't in this [state] any more.
  const factory StyleTrigger.leave(WidgetState state) = LeaveTrigger;

  /// Each time that the box is tapped or clicked.
  ///
  /// A keyboard and a screen reader don't tap on anything. If something also
  /// happens with them, better let the keyframes start when that [change]s
  /// something.
  const factory StyleTrigger.tap() = TapTrigger;

  /// Each time that this [value] is another one, for example the number of
  /// messages, or how often somebody has made a mistake.
  ///
  /// The first value doesn't start anything. Here, null is one like any other.
  const factory StyleTrigger.change(Object? value) = ChangeTrigger;

  /// Each time that this [listenable] tells its listeners something.
  const factory StyleTrigger.listenable(Listenable listenable) =
      ListenableTrigger;
}

/// See [StyleTrigger.visible].
final class VisibleTrigger extends StyleTrigger {
  const VisibleTrigger({this.fraction = 0, this.once = true})
      : assert(fraction >= 0 && fraction <= 1,
            'The fraction of a box that is visible goes from 0 to 1.');

  final double fraction;
  final bool once;

  @override
  bool operator ==(Object other) =>
      other is VisibleTrigger &&
      other.fraction == fraction &&
      other.once == once;

  @override
  int get hashCode => Object.hash(VisibleTrigger, fraction, once);

  @override
  String toString() => 'StyleTrigger.visible(fraction: $fraction, once: $once)';
}

/// See [StyleTrigger.enter].
final class EnterTrigger extends StyleTrigger {
  const EnterTrigger(this.state);

  final WidgetState state;

  @override
  bool operator ==(Object other) =>
      other is EnterTrigger && other.state == state;

  @override
  int get hashCode => Object.hash(EnterTrigger, state);

  @override
  String toString() => 'StyleTrigger.enter($state)';
}

/// See [StyleTrigger.leave].
final class LeaveTrigger extends StyleTrigger {
  const LeaveTrigger(this.state);

  final WidgetState state;

  @override
  bool operator ==(Object other) =>
      other is LeaveTrigger && other.state == state;

  @override
  int get hashCode => Object.hash(LeaveTrigger, state);

  @override
  String toString() => 'StyleTrigger.leave($state)';
}

/// See [StyleTrigger.tap].
final class TapTrigger extends StyleTrigger {
  const TapTrigger();

  @override
  bool operator ==(Object other) => other is TapTrigger;

  @override
  int get hashCode => (TapTrigger).hashCode;

  @override
  String toString() => 'StyleTrigger.tap()';
}

/// See [StyleTrigger.change].
final class ChangeTrigger extends StyleTrigger {
  const ChangeTrigger(this.value);

  final Object? value;

  @override
  bool operator ==(Object other) =>
      other is ChangeTrigger && other.value == value;

  @override
  int get hashCode => Object.hash(ChangeTrigger, value);

  @override
  String toString() => 'StyleTrigger.change($value)';
}

/// See [StyleTrigger.listenable].
final class ListenableTrigger extends StyleTrigger {
  const ListenableTrigger(this.listenable);

  final Listenable listenable;

  @override
  bool operator ==(Object other) =>
      other is ListenableTrigger && other.listenable == listenable;

  @override
  int get hashCode => Object.hash(ListenableTrigger, listenable);

  @override
  String toString() => 'StyleTrigger.listenable($listenable)';
}
