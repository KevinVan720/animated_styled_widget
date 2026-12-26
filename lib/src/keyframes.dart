import 'package:animated_styled_widget/src/keyframes_json.dart';
import 'package:animated_styled_widget/src/style.dart';
import 'package:animated_styled_widget/src/style_motion.dart';
import 'package:animated_styled_widget/src/style_property.dart';
import 'package:animated_styled_widget/src/style_timeline.dart';
import 'package:animated_styled_widget/src/style_trigger.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

/// Styles that a box goes through one after another, for everything that isn't
/// a change from one state to another one: to shake a wrong password, to let
/// something spin while it loads, or to follow a scroll position.
///
/// ```dart
/// // Shakes each time that somebody has made another mistake.
/// Keyframes(
///   const [
///     Style(),
///     Style(offset: Offset(-8, 0)),
///     Style(offset: Offset(8, 0)),
///     Style(),
///   ],
///   trigger: StyleTrigger.change(mistakes),
/// )
/// ```
///
/// The [frames] say what happens, the [trigger] says when it starts, and the
/// [timeline] says what it follows: the time, or something else.
///
/// Each frame is laid over the style that the box has anyway. What it leaves
/// out stays as it is, so an empty one is the box itself. A box can play any
/// number of keyframes at the same time, each of them with its own trigger and
/// timeline. If two of them change the same property, the later one in the list
/// wins.
///
/// After the last frame, the box moves back to its own style, if it isn't there
/// yet. See [Style.motion].
@immutable
class Keyframes with Diagnosticable {
  /// Creates an animation that goes through all [frames].
  const Keyframes(
    this.frames, {
    this.stops,
    this.curve,
    this.curves,
    this.trigger = const StyleTrigger.visible(),
    this.timeline = const StyleTimeline.time(Duration(milliseconds: 400)),
    this.isEssential = false,
  });

  /// Reads what [toJson] has saved.
  factory Keyframes.fromJson(Map<dynamic, dynamic> json) => readKeyframes(json);

  /// The styles. Their styles for states are not used.
  final List<Style> frames;

  /// When each frame is reached, from 0 to 1. Without them, the way between all
  /// frames is equally long.
  final List<double>? stops;

  /// How it moves from each frame to the next one.
  ///
  /// Without it, that is [Curves.ease] for something that takes some time, and
  /// [Curves.linear] for a [timeline] that follows something else.
  final Curve? curve;

  /// A curve for each step, if they aren't all the same. There is one less than
  /// there are [frames].
  final List<Curve>? curves;

  /// What starts it. If nothing else is given, it starts as soon as somebody
  /// can see the box, and only once.
  final StyleTrigger trigger;

  /// What it follows, and how fast. If nothing else is given, it takes 400 ms.
  final StyleTimeline timeline;

  /// Whether it also plays if somebody has asked their device for less motion.
  ///
  /// This is for what only the motion says, such as that something is loading.
  /// Most keyframes are only nice to look at.
  ///
  /// Without it, whoever wants less motion only sees those that follow
  /// something of your app: an animation, a listenable, a value or a state. All
  /// others are over at once. So this is also for keyframes that take exactly
  /// as long as something else should last, like the bar over a page that turns
  /// to the next one at its end.
  final bool isEssential;

  /// These keyframes with some other values, for example with another
  /// [trigger]:
  ///
  /// ```dart
  /// shake.copyWith(trigger: StyleTrigger.change(mistakes))
  /// ```
  Keyframes copyWith({
    List<Style>? frames,
    List<double>? stops,
    Curve? curve,
    List<Curve>? curves,
    StyleTrigger? trigger,
    StyleTimeline? timeline,
    bool? isEssential,
  }) =>
      Keyframes(
        frames ?? this.frames,
        stops: stops ?? this.stops,
        curve: curve ?? this.curve,
        curves: curves ?? this.curves,
        trigger: trigger ?? this.trigger,
        timeline: timeline ?? this.timeline,
        isEssential: isEssential ?? this.isEssential,
      );

  /// The keyframes as a map that can be encoded as JSON. To read it, use
  /// [Keyframes.fromJson].
  ///
  /// Everything that a [Style.toJson] can't save is left out, and so is what
  /// belongs to a running app: the value of a [StyleTrigger.change], a
  /// [Listenable], an animation and a scroll controller. Until somebody gives
  /// it back with [copyWith], such a trigger never starts anything, and such an
  /// animation stays at its first frame.
  Map<String, dynamic> toJson() => saveKeyframes(this);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Keyframes &&
          hasSamePath(other) &&
          other.trigger == trigger &&
          other.timeline == timeline &&
          other.isEssential == isEssential;

  @override
  int get hashCode => Object.hash(Object.hashAll(frames),
      Object.hashAll(stops ?? const []), trigger, timeline, isEssential);

  @override
  void debugFillProperties(DiagnosticPropertiesBuilder properties) {
    super.debugFillProperties(properties);
    properties
      ..add(IntProperty('frames', frames.length))
      ..add(DiagnosticsProperty<StyleTrigger>('trigger', trigger))
      ..add(DiagnosticsProperty<StyleTimeline>('timeline', timeline))
      ..add(
          FlagProperty('isEssential', value: isEssential, ifTrue: 'essential'));
  }
}

/// Whether these [stops] go from 0 to 1, and never back.
bool areStops(List<double> stops) {
  double last = 0;
  for (final stop in stops) {
    // This is also false for something that isn't a number.
    if (!(stop >= last && stop <= 1)) return false;
    last = stop;
  }
  return true;
}

/// What only the rest of this package needs to know about [Keyframes].
extension KeyframesInternals on Keyframes {
  /// Says in debug mode if they can't work like that.
  bool debugCheck() {
    assert(frames.isNotEmpty, 'Keyframes need at least one frame.');
    assert(stops == null || stops!.length == frames.length,
        'Keyframes need a stop for each frame, or none at all.');
    assert(stops == null || areStops(stops!),
        'The stops of keyframes go from 0 to 1, and never back: $stops');
    assert(curves == null || curves!.length == frames.length - 1,
        'Keyframes need a curve for each step, or none at all.');
    return true;
  }

  /// The number of the frame that comes before this [progress], and how far it
  /// is on the way to the next one.
  (int, double) at(double progress) {
    final last = frames.length - 1;
    if (last == 0) return (0, 0);
    double stop(int index) => stops?[index] ?? index / last;
    int index = 0;
    while (index < last - 1 && progress >= stop(index + 1)) {
      index++;
    }
    final begin = stop(index), end = stop(index + 1), length = end - begin;
    if (length <= 0) return (index, 1);
    final share = ((progress - begin) / length).clamp(0.0, 1.0);
    // Something that bounces goes on in the same direction for a moment. But a
    // frame that lasts until the end stays.
    final more = switch (progress) {
      < 0 when begin == 0 => progress / length,
      > 1 when end == 1 => (progress - 1) / length,
      _ => 0,
    };
    return (index, _curveOf(index).transform(share) + more);
  }

  Curve _curveOf(int step) => curves?[step] ?? _curveOfAll;

  Curve get _curveOfAll =>
      curve ?? (timeline is TimeTimeline ? Curves.ease : Curves.linear);

  /// Whether [other] ones go through the same frames in the same way.
  bool hasSamePath(Keyframes other) {
    bool areSame(List<Curve>? a, List<Curve>? b) =>
        identical(a, b) ||
        a != null &&
            b != null &&
            a.length == b.length &&
            a.indexed.every((curve) => isSameCurve(curve.$2, b[curve.$1]));
    return listEquals(other.frames, frames) &&
        listEquals(other.stops, stops) &&
        areSame(curves, other.curves) &&
        areSame([_curveOfAll], [other._curveOfAll]);
  }

  /// Whether the [next] ones are the same, except for the value that their
  /// trigger has.
  bool isLike(Keyframes next) =>
      this == next ||
      trigger is ChangeTrigger &&
          next.trigger is ChangeTrigger &&
          this == next.copyWith(trigger: trigger);

  /// Whether the [next] ones can go on where these are now.
  bool isOfSameKind(Keyframes next) =>
      trigger.runtimeType == next.trigger.runtimeType &&
      timeline.runtimeType == next.timeline.runtimeType &&
      isEndless == next.isEndless;

  /// Whether there is no end to it, unless something else ends it.
  bool get isEndless => switch (timeline) {
        TimeTimeline(:final count) => count == null,
        _ => true,
      };

  /// Whether it is about something in the app, and not only about motion.
  bool get followsApp => switch (timeline) {
        TimeTimeline() || ViewTimeline() || ScrollTimeline() => false,
        _ => true,
      };

  /// Whether it matters for them if the box is in this [state].
  bool isAbout(WidgetState state) =>
      switch (trigger) {
        EnterTrigger(state: final own) => own == state,
        LeaveTrigger(state: final own) => own == state,
        _ => false,
      } ||
      switch (timeline) {
        StateTimeline(state: final own) => own == state,
        _ => false,
      };

  /// All properties that at least one of the frames has.
  Set<StyleProperty> get properties => {
        for (final property in StyleProperty.values)
          if (frames.any((frame) => property.of(frame) != null)) property,
      };

  /// All properties that aren't the same on the way through [other] ones.
  Set<StyleProperty> changesTo(Keyframes other) {
    final isSamePath = frames.length == other.frames.length &&
        hasSamePath(other.copyWith(frames: frames));
    return {
      for (final property in {...properties, ...other.properties})
        if (!isSamePath ||
            frames.indexed.any(
                (frame) => !property.isSame(frame.$2, other.frames[frame.$1])))
          property,
    };
  }
}
