import 'package:animated_styled_widget/src/keyframes.dart';
import 'package:animated_styled_widget/src/style.dart';
import 'package:animated_styled_widget/src/style_json.dart';
import 'package:animated_styled_widget/src/style_timeline.dart';
import 'package:animated_styled_widget/src/style_trigger.dart';
import 'package:flutter/widgets.dart';

/// See [Keyframes.toJson].
Map<String, dynamic> saveKeyframes(Keyframes keyframes) {
  final Keyframes(:frames, :stops, :curve, :curves) = keyframes;
  return {
    'frames': [for (final frame in frames) frame.toJson()],
    if (stops != null) 'stops': [...stops],
    if (curve != null)
      if (curveJson.save(curve) case final saved?) 'curve': saved,
    if (curves != null)
      'curves': [for (final curve in curves) curveJson.save(curve)],
    'trigger': _saveTrigger(keyframes.trigger),
    'timeline': _saveTimeline(keyframes.timeline),
    if (keyframes.isEssential) 'isEssential': true,
  };
}

/// See [Keyframes.fromJson].
Keyframes readKeyframes(Map<dynamic, dynamic> json) {
  final frames = [
    if (json['frames'] case final List<dynamic> all)
      for (final Object? frame in all)
        frame is Map ? Style.fromJson({...frame}) : const Style(),
  ];
  List<T>? listOf<T extends Object>(
      String name, int length, T? Function(Object saved) read) {
    final all = json[name];
    if (all is! List || all.length != length) return null;
    final values = [
      for (final Object? saved in all) saved == null ? null : read(saved),
    ];
    return values.contains(null) ? null : [...values.nonNulls];
  }

  final stops = listOf('stops', frames.length, numberJson.read);
  return Keyframes(
    frames.isEmpty ? const [Style()] : frames,
    stops: stops != null && stops.isNotEmpty && areStops(stops) ? stops : null,
    curve: _read(curveJson, json['curve']),
    curves: listOf('curves', frames.length - 1, curveJson.read),
    trigger: _readTrigger(json['trigger']),
    timeline: _readTimeline(json['timeline']),
    isEssential: json['isEssential'] == true,
  );
}

T? _read<T extends Object>(JsonType<T> type, Object? saved) =>
    saved == null ? null : type.read(saved);

Object _saveTrigger(StyleTrigger trigger) {
  switch (trigger) {
    case VisibleTrigger(:final fraction, :final once):
      return {
        'type': 'visible',
        if (fraction != 0) 'fraction': fraction,
        if (!once) 'once': false,
      };
    case EnterTrigger(:final state):
      return {'type': 'enter', 'state': state.name};
    case LeaveTrigger(:final state):
      return {'type': 'leave', 'state': state.name};
    case TapTrigger():
      return {'type': 'tap'};
    case ChangeTrigger(:final value):
      if (value != null) leaveOut('the value of the trigger');
      return {'type': 'change'};
    case ListenableTrigger(:final listenable):
      leaveOut('the listenable of the trigger', listenable);
      return {'type': 'listenable'};
  }
}

StyleTrigger _readTrigger(Object? saved) => switch (saved) {
      {'type': 'enter', 'state': final String state}
          when _states.containsKey(state) =>
        StyleTrigger.enter(_states[state]!),
      {'type': 'leave', 'state': final String state}
          when _states.containsKey(state) =>
        StyleTrigger.leave(_states[state]!),
      {'type': 'tap'} => const StyleTrigger.tap(),
      // Until somebody gives them something, they never start.
      {'type': 'change' || 'listenable' || 'enter' || 'leave'} =>
        const StyleTrigger.change(null),
      {'type': 'visible'} => StyleTrigger.visible(
          fraction: (_read(numberJson, saved['fraction']) ?? 0).clamp(0, 1),
          once: saved['once'] != false),
      _ => const StyleTrigger.visible(),
    };

final _states = WidgetState.values.asNameMap();

Object _saveTimeline(StyleTimeline timeline) {
  switch (timeline) {
    case TimeTimeline(:final duration, :final delay, :final reverse):
      final count = timeline.count;
      return {
        'type': count == 1 && !reverse ? 'time' : 'repeat',
        'duration': durationJson.save(duration),
        if (delay != Duration.zero) 'delay': durationJson.save(delay),
        if (reverse) 'reverse': true,
        if (count != null && (count != 1 || reverse)) 'count': count,
      };
    case ViewTimeline(:final axis):
      return {'type': 'view', if (axis != null) 'axis': axis.name};
    case ScrollTimeline(:final controller, :final distance):
      if (controller != null) leaveOut('the controller of the timeline');
      return {'type': 'scroll', if (distance != null) 'distance': distance};
    case AnimationTimeline(:final animation):
      // This is what [readKeyframes] uses for one that was left out before.
      if (animation != kAlwaysDismissedAnimation) {
        leaveOut('the animation of the timeline', animation);
      }
      return {'type': 'animation'};
    case ListenableTimeline(:final listenable):
      leaveOut('the listenable of the timeline', listenable);
      return {'type': 'listenable'};
    case ValueTimeline():
      return {'type': 'value'};
    case StateTimeline(:final state):
      return {'type': 'state', 'state': state.name};
  }
}

StyleTimeline _readTimeline(Object? saved) {
  const usual = StyleTimeline.time(Duration(milliseconds: 400));
  if (saved is! Map) return usual;
  final duration = _read(durationJson, saved['duration']);
  final delay = _read(durationJson, saved['delay']) ?? Duration.zero;
  switch (saved['type']) {
    case 'time' when duration != null:
      return StyleTimeline.time(duration, delay: delay);
    case 'repeat' when duration != null:
      final count = saved['count'];
      return StyleTimeline.repeat(duration,
          delay: delay,
          reverse: saved['reverse'] == true,
          count: count is int && count > 0 ? count : null);
    case 'view':
      final axis = saved['axis'];
      return StyleTimeline.view(axis: Axis.values.asNameMap()[axis]);
    case 'scroll':
      final distance = _read(numberJson, saved['distance']);
      return StyleTimeline.scroll(
          distance: distance != null && distance > 0 ? distance : null);
    case 'value':
      return const StyleTimeline.value();
    case 'state' when _states.containsKey(saved['state']):
      return StyleTimeline.state(_states[saved['state']]!);
    // Until somebody gives them something, they stay at their first frame.
    case 'animation' || 'listenable' || 'state':
      return const StyleTimeline.animation(kAlwaysDismissedAnimation);
    default:
      return usual;
  }
}
