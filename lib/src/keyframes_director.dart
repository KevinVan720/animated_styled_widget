import 'package:animated_styled_widget/src/keyframes.dart';
import 'package:animated_styled_widget/src/keyframes_player.dart';
import 'package:animated_styled_widget/src/style.dart';
import 'package:animated_styled_widget/src/style_animation.dart';
import 'package:animated_styled_widget/src/style_timeline.dart';
import 'package:animated_styled_widget/src/style_trigger.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// Starts and stops all keyframes of a box when their triggers say so.
class KeyframesDirector {
  KeyframesDirector(this._box);

  final StyleAnimation _box;

  /// The players for the keyframes that the box has now, in the same order.
  var _cues = <_Cue>[];

  Set<WidgetState> _states = const {};

  /// The states that the box is in.
  set states(Set<WidgetState> states) {
    final last = _states;
    _states = {...states};
    for (final cue in _cues) {
      final isTrue = cue.isTrueIn(_states);
      if (isTrue == null || isTrue == cue.isTrueIn(last)) continue;
      if (isTrue) {
        _fire(cue);
      } else if (cue.keyframes.isEndless) {
        cue.isOn = false;
        cue.player.stop();
      }
    }
  }

  Style? _hidden;

  /// The style that hides the box at the moment, or null if it isn't hidden.
  set hidden(Style? hidden) {
    if (hidden == _hidden) return;
    _hidden = hidden;
    for (final cue in _cues) {
      cue.player.update(_playable(cue), cue.player.source);
    }
  }

  /// The keyframes of a [cue], as they are played at the moment.
  ///
  /// What never comes to an end, or can't even begin, would keep a hidden box
  /// from going away. So it can't say anything about what hides the box.
  Keyframes _playable(_Cue cue) {
    final keyframes = cue.keyframes, hidden = _hidden;
    if (hidden == null ||
        !keyframes.isEndless && !(cue.isWaiting && _box.isHidden)) {
      return keyframes;
    }
    final over = hidden.only(keyframes.properties);
    return keyframes.copyWith(
        frames: [for (final frame in keyframes.frames) frame.merge(over)]);
  }

  /// Takes over the [keyframes] that the box has now.
  ///
  /// The [context] is that of the box. If it [isFirst], nobody has seen it yet.
  void update(List<Keyframes> keyframes, BuildContext context,
      {required bool isFirst}) {
    assert(keyframes.every((keyframes) => keyframes.debugCheck()));
    final others = [..._cues];
    final found = List<_Cue?>.filled(keyframes.length, null);
    void find(bool Function(Keyframes old, Keyframes next) isMatch) {
      for (final (index, next) in keyframes.indexed) {
        if (found[index] != null) continue;
        final old = others.indexWhere((cue) => isMatch(cue.keyframes, next));
        if (old >= 0) found[index] = others.removeAt(old);
      }
    }

    // Some of them can be new, gone, or at another place in the list.
    if (others.isNotEmpty) {
      find((old, next) => old.isLike(next));
      find((old, next) => old.isOfSameKind(next) && old.hasSamePath(next));
      find((old, next) => old.isOfSameKind(next));
    }
    _cues = [
      for (final (index, next) in keyframes.indexed)
        found[index] ?? _Cue(KeyframesPlayer(_box, next), next),
    ];
    for (final cue in others) {
      cue.dispose();
      cue.player.stop();
    }
    _restack();

    for (final (index, cue) in _cues.indexed) {
      final old = cue.keyframes, next = keyframes[index];
      cue.keyframes = next;
      if (found[index] == null) _introduce(cue);
      cue.player.update(_playable(cue),
          _sourceFor(next.timeline, cue.player.source, context));
      cue.listen(() => _box.change(() => _fire(cue)));
      if ((old.trigger, next.trigger)
          case (ChangeTrigger(value: final a), ChangeTrigger(value: final b))
          when a != b) {
        _fire(cue);
      } else if (cue.isTrueIn(_states) case final isTrue?
          when next.isEndless && old.trigger != next.trigger) {
        cue.isOn = isTrue;
      }
      _check(cue, atOnce: isFirst);
    }
  }

  /// Puts all players in the right order, from the lowest to the highest. Those
  /// that are only there until they have gone away stay where they were.
  void _restack() {
    final last = _box.players, stack = [for (final cue in _cues) cue.player];
    KeyframesPlayer? below;
    for (final player in last) {
      if (!stack.contains(player)) {
        if (!player.isActive) continue;
        stack.insert(below == null ? 0 : stack.indexOf(below) + 1, player);
      }
      below = player;
    }
    _box.players = stack;

    // If two of them have changed places, the other one wins now.
    List<KeyframesPlayer> active(List<KeyframesPlayer> players) => [
          for (final player in players)
            if (player.isActive) player,
        ];
    if (!listEquals(active(last), active(stack))) {
      _box.moveOver({for (final player in active(stack)) ...player.properties});
    }
  }

  void _introduce(_Cue cue) {
    if (cue.keyframes.trigger
        case VisibleTrigger(:final fraction, :final once)) {
      cue.isOn = true;
      // What follows something else is just there, unless somebody first has to
      // see more of the box, or has to see it again.
      cue.isWaiting = cue.isTimed || fraction > 0 || !once;
    } else {
      cue.isOn = cue.keyframes.isEndless && (cue.isTrueIn(_states) ?? false);
    }
  }

  /// Whether somebody who has asked for less motion wants to see them.
  bool _mayPlay(_Cue cue) =>
      (_box.level == MotionLevel.full ||
          cue.keyframes.isEssential ||
          cue.keyframes.followsApp) &&
      (cue.player.source != null || !cue.needsSource);

  void _fire(_Cue cue) {
    if (cue.keyframes.isEndless) cue.isOn = true;
    _mayPlay(cue) ? cue.player.start() : _box.skip();
  }

  /// Starts or stops them, if that has to do with something else than their
  /// trigger. If nobody has seen the box without them, that happens [atOnce].
  void _check(_Cue cue, {bool atOnce = false}) {
    final player = cue.player;
    if (!_mayPlay(cue)) {
      if (player.isOn) player.stop();
      if (cue.isOn && !cue.keyframes.isEndless) {
        // It was only about to begin, so it is over.
        cue.isOn = cue.isWaiting = false;
        _box.skip();
      }
    } else if (cue.isOn && !player.isOn) {
      cue.isWaiting
          ? player.wait(atOnce: atOnce)
          : player.start(atOnce: atOnce);
    } else if (!cue.isOn && player.isOn && cue.keyframes.isEndless) {
      player.stop();
    }
  }

  /// Takes over how much the box may move now.
  void checkLevel() => _cues.forEach(_check);

  /// Somebody has tapped on the box.
  void tap() {
    for (final cue in _cues) {
      if (cue.keyframes.trigger is TapTrigger) _fire(cue);
    }
  }

  /// Whether anything has to know what somebody can see.
  bool get needsSight => _cues.any((cue) => cue.needsSight);

  /// Whether any of them can't start any more if somebody asks for less motion.
  bool get needsMotion => _cues
      .any((cue) => !cue.keyframes.isEssential && !cue.keyframes.followsApp);

  /// Finds out after a frame which part of the [box] somebody can see, and
  /// where it is in a scroll view.
  ///
  /// The [place] is where the box is without anything that moves it, if it
  /// [isThere] at all, and [part] says how much of it there is to see.
  void look(RenderBox box, Rect place, double? part, {required bool isThere}) {
    for (final cue in _cues) {
      final player = cue.player;
      if (player.source case final _Way way when isThere && player.isOn) {
        final isOther = way.measure(box, place);
        if (isOther) _box.change(() => player.join(atOnce: _box.isNew));
      }
      _lookAt(cue, part);
    }
    if (isThere && _box.isNew) {
      _box
        ..isNew = false
        ..change(() {
          for (final cue in _cues) {
            cue.player.giveUp();
          }
        });
    } else if (_cues.any((cue) => cue.player.isBehind)) {
      _box.refresh();
    }
  }

  void _lookAt(_Cue cue, double? part) {
    final player = cue.player;
    if (cue.keyframes.trigger case VisibleTrigger(:final fraction, :final once)
        when cue.isOn || !once) {
      if (cue.isWaiting) {
        if (part == null || part < fraction - 1e-3) return;
        cue.isWaiting = false;
        cue.isTimed ? player.goOn() : _box.change(player.goOn);
        // From now on, they are on their own.
        if (!cue.keyframes.isEndless) cue.isOn = false;
      } else if (part == null && !once && _mayPlay(cue)) {
        cue.isOn = cue.isWaiting = true;
        _box.change(() {
          player
            ..update(_playable(cue), player.source)
            ..wait();
        });
      }
    }
    // What never ends has time to wait until somebody can see it.
    if (cue.isTimed && cue.keyframes.isEndless && player.isOn) {
      player.isPaused = part == null;
    }
  }

  /// Forgets everything that it listens to.
  void dispose() {
    for (final cue in _cues) {
      cue.dispose();
    }
  }
}

/// A player, and what has to happen so that it starts.
class _Cue {
  _Cue(this.player, this.keyframes);

  final KeyframesPlayer player;

  /// What it is about. The player can also have a part of it, see
  /// [KeyframesDirector._playable].
  Keyframes keyframes;

  bool get isTimed => keyframes.timeline is TimeTimeline;

  /// Whether the player should be there, if that isn't only up to the time.
  bool isOn = false;

  /// Whether it waits until somebody can see the box.
  bool isWaiting = false;

  /// Whether they follow something that there isn't always.
  bool get needsSource => switch (keyframes.timeline) {
        ViewTimeline() || ScrollTimeline() => true,
        _ => false,
      };

  bool get needsSight =>
      isWaiting ||
      isTimed && keyframes.isEndless && player.isPlaying ||
      needsSource && player.isOn ||
      switch (keyframes.trigger) {
        VisibleTrigger(:final once) => !once,
        _ => false,
      };

  /// Whether it is true in these [states] what the trigger is about. Null if it
  /// isn't about a state.
  bool? isTrueIn(Set<WidgetState> states) => switch (keyframes.trigger) {
        EnterTrigger(:final state) => states.contains(state),
        LeaveTrigger(:final state) => !states.contains(state),
        _ => null,
      };

  Listenable? _listenable;
  VoidCallback? _onChange;

  /// Listens to what the trigger is about, if it is a [Listenable].
  void listen(VoidCallback onChange) {
    final next = switch (keyframes.trigger) {
      ListenableTrigger(:final listenable) => listenable,
      _ => null,
    };
    if (next == _listenable) return;
    dispose();
    _listenable = next?..addListener(_onChange = onChange);
  }

  void dispose() {
    if (_onChange case final onChange?) _listenable?.removeListener(onChange);
    _listenable = _onChange = null;
  }
}

/// Finds what a [timeline] follows from the [context] of a box. If it is the
/// [last] source, or none that is needed, nothing changes.
Source? _sourceFor(StyleTimeline timeline, Source? last, BuildContext context) {
  switch (timeline) {
    case AnimationTimeline(:final animation):
      return Source(animation, () => animation.value);
    case ListenableTimeline(:final listenable, :final progress):
      return Source(listenable, progress);
    case ScrollTimeline(:final controller?):
      return Source(
          controller, () => timeline.at(controller.positions.lastOrNull));
    case ScrollTimeline():
      final views = _Views.around(context, last: last);
      return views == null ? null : _Scrolled(views, timeline);
    case ViewTimeline(:final axis):
      final views = _Views.around(context, axis: axis, last: last);
      if (views == null) return null;
      return last is _Way && last.views == views ? last : _Way(views);
    case TimeTimeline() || ValueTimeline() || StateTimeline():
      return null;
  }
}

/// The scroll views around a box that all scroll in the same direction.
class _Views {
  _Views._(ScrollableState closest) : _all = [closest] {
    final axis = axisDirectionToAxis(closest.axisDirection);
    ScrollableState? around(ScrollableState view) =>
        view.context.findAncestorStateOfType<ScrollableState>();
    for (ScrollableState? view = around(closest);
        view != null;
        view = around(view)) {
      if (axisDirectionToAxis(view.axisDirection) == axis) _all.add(view);
    }
  }

  /// Finds them, or null if there is none. If they are still those of the
  /// [last] source, these stay the same, so that nobody has to listen to them
  /// anew.
  static _Views? around(BuildContext context, {Axis? axis, Source? last}) {
    final closest = Scrollable.maybeOf(context, axis: axis);
    if (closest == null) return null;
    final next = _Views._(closest);
    final old = switch (last) {
      _Way(:final views) || _Scrolled(:final views) => views,
      _ => null,
    };
    return old != null && listEquals(old._positions, next._positions)
        ? old
        : next;
  }

  /// From the inside to the outside.
  final List<ScrollableState> _all;

  late final _positions = [for (final view in _all) view.position];

  late final Listenable listenable =
      _positions.length == 1 ? _positions.single : Listenable.merge(_positions);

  /// The closest one. If that has nothing to scroll, it is only a part of
  /// another one around it, so it is that one.
  ScrollableState get closest => _all.firstWhere((view) {
        final ScrollableState(:position) = view;
        return position.hasContentDimensions &&
            position.maxScrollExtent > position.minScrollExtent;
      }, orElse: () => _all.first);
}

/// How far a scroll view around a box is scrolled.
class _Scrolled implements Source {
  const _Scrolled(this.views, this._timeline);

  final _Views views;
  final ScrollTimeline _timeline;

  @override
  Listenable get listenable => views.listenable;

  @override
  double? get progress => _timeline.at(views.closest.position);
}

/// The way of a box through a scroll view.
class _Way implements Source {
  _Way(this.views);

  final _Views views;

  @override
  Listenable get listenable => views.listenable;

  /// The one that the box has its way through, as far as somebody knows that.
  ScrollableState? _view;

  // How far it is scrolled when the box comes in, and when it has left.
  double _start = 0, _end = 0;

  @override
  double? get progress => switch (_view?.position) {
        final position? when position.hasPixels =>
          _end - _start <= 0 ? 0 : (position.pixels - _start) / (_end - _start),
        _ => null,
      };

  /// Finds out where this [place] in the [box] is, and says whether that is in
  /// another view than before.
  bool measure(RenderBox box, Rect place) {
    final view = views.closest, outside = view.context.findRenderObject();
    // This is the outermost one that is still in the view.
    RenderAbstractViewport? viewport;
    for (RenderObject? node = box.parent;
        node != null && node != outside;
        node = node.parent) {
      if (node is RenderAbstractViewport) viewport = node;
    }
    if (viewport == null && outside is RenderAbstractViewport) {
      viewport = outside;
    }
    if (viewport == null) return false;
    final axis = axisDirectionToAxis(view.axisDirection);
    double along(Size size) =>
        axis == Axis.horizontal ? size.width : size.height;
    // A view can also start somewhere else than at its edge. This is something
    // that [RenderAbstractViewport.getOffsetToReveal] doesn't know.
    final before = switch (viewport) {
      RenderViewport(:final anchor, :final size) => anchor * along(size),
      _ => 0,
    };
    double offset(double alignment) =>
        before +
        viewport!
            .getOffsetToReveal(box, alignment, rect: place, axis: axis)
            .offset;
    // With 0, it is at the start of the view, and with 1 at its end.
    final length = along(place.size);
    _start = offset(1) - length;
    _end = offset(0) + length;
    final isOther = view != _view;
    _view = view;
    return isOther;
  }
}
