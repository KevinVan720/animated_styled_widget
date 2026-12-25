import 'dart:math' show max, min;

import 'package:animated_styled_widget/src/render_styled_box.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';

/// Something that wants to know after each frame what somebody can see.
abstract interface class Watcher {
  void look(Sight sight);
}

/// Tells boxes after each frame what somebody can see.
///
/// It never asks for a frame itself: if nothing is drawn, nothing has changed.
class Lookout {
  Lookout._();

  static final instance = Lookout._();

  final _watchers = Set<Watcher>.identity();
  bool _isWaiting = false;

  /// Lets the [watcher] look after this frame and after each one that comes
  /// later.
  void add(Watcher watcher) {
    _watchers.add(watcher);
    _wait();
  }

  void remove(Watcher watcher) => _watchers.remove(watcher);

  void _wait() {
    if (_isWaiting || _watchers.isEmpty) return;
    _isWaiting = true;
    SchedulerBinding.instance.addPostFrameCallback((_) {
      _isWaiting = false;
      // An error in one of them must not be the end for all others.
      _wait();
      final sight = Sight();
      for (final watcher in [..._watchers]) {
        if (_watchers.contains(watcher)) watcher.look(sight);
      }
    });
  }
}

/// What somebody can see in one frame.
class Sight {
  /// Through which window somebody looks at the inside of an object, and how
  /// large it is at most, because all of it isn't always on the screen. Null if
  /// the object isn't drawn at all.
  ///
  /// It can have a size of 0, because something around a closed box can be
  /// closed together with it.
  ///
  /// Boxes in the same list share most of the way to the screen, so nobody has
  /// to find this out twice.
  final _windows = Map<RenderObject, (Rect, Size)?>.identity();

  (Rect, Size)? _windowOf(RenderObject node) {
    final known = _windows[node];
    return known != null || _windows.containsKey(node)
        ? known
        : _windows[node] = _findWindow(node);
  }

  (Rect, Size)? _findWindow(RenderObject node) {
    final parent = node.parent;
    if (parent == null) {
      final screen = node.paintBounds;
      return screen.isEmpty ? null : (screen, screen.size);
    }
    final window = _windowOf(parent);
    final canShow = parent is RenderStyledBox
        ? parent.canShowContent
        : parent.paintsChild(node);
    if (window == null || !canShow) return null;
    var (visible, most) = window;
    if (parent.describeApproximatePaintClip(node) case final clip?) {
      visible = visible.intersect(clip);
      if (visible.width < 0 || visible.height < 0) return null;
      most = Size(min(most.width, clip.width), min(most.height, clip.height));
    }

    final transform = Matrix4.identity();
    parent.applyPaintTransform(node, transform);
    // This is what most of them do.
    if (MatrixUtils.getAsTranslation(transform) case final offset?) {
      return (visible.shift(-offset), most);
    }
    final back =
        Matrix4.tryInvert(PointerEvent.removePerspectiveTransform(transform));
    return back == null
        ? null
        : (
            MatrixUtils.transformRect(back, visible),
            MatrixUtils.transformRect(back, Offset.zero & most).size
          );
  }

  /// Whether the [box] is drawn at all, even if it is only next to the screen.
  bool isDrawn(RenderBox box) => _windowOf(box) != null;

  /// How much of this [place] in the [box] somebody can see, from 0 to 1, or
  /// null if that is nothing.
  ///
  /// If the place is larger than any window that it is seen through, it can
  /// only fill that. A closed one only has to be there. What is around it often
  /// gets larger as soon as it opens.
  double? partOf(RenderBox box, Rect place) {
    final window = _windowOf(box);
    if (window == null) return null;
    final (visible, most) = window;
    final x =
        _part(place.left, place.right, visible.left, visible.right, most.width);
    final y = _part(
        place.top, place.bottom, visible.top, visible.bottom, most.height);
    return x == null || y == null ? null : x * y;
  }

  static double? _part(
      double start, double end, double from, double to, double most) {
    const least = 0.01;
    final part = min(end, to) - max(start, from);
    if (end - start < least) return part > -least ? 1 : null;
    return part < least ? null : min(1, part / min(end - start, most));
  }
}
