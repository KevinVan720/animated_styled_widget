import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

/// A box that can change because a mouse is over it.
///
/// It stays hovered as long as the mouse is where the box was when the mouse
/// came. Otherwise a box that moves away from the mouse, or gets smaller, would
/// come back at once, and then do the same again.
mixin HoverableBox on RenderBox implements MouseTrackerAnnotation {
  /// Whether a mouse can be over the box at all.
  bool get canBeHovered;

  /// The part of the box that a mouse at this [position] is over.
  Path hoverArea(Offset position);

  /// How far everything around the box has been scrolled.
  Offset get scrolled;

  /// Called when a mouse comes or goes.
  void onHover(bool isHovered);

  /// Where the box was on the screen when the mouse came. Without a mouse, this
  /// is null.
  Path? _home;

  /// The mouse, if it is only there, and not over the box itself any more.
  PointerEvent? _mouse;

  // The place of the box in the last frame.
  Offset _corner = Offset.zero, _scrolled = Offset.zero;
  Size _size = Size.zero;

  @override
  PointerEnterEventListener? get onEnter => (mouse) {
        _stopListening();
        if (_home != null) return;
        _home = hoverArea(globalToLocal(mouse.position))
            .transform(getTransformTo(null).storage);
        _rememberPlace();
        _follow();
        onHover(true);
      };

  @override
  PointerExitEventListener? get onExit => (mouse) {
        if (_home == null) return;
        if (_mouse == null) {
          GestureBinding.instance.pointerRouter.addGlobalRoute(_onPointer);
        }
        _mouse = mouse;
        _check();
      };

  @override
  bool get validForMouseTracker => attached;

  @override
  void dispose() {
    _stopListening();
    super.dispose();
  }

  void _stopListening() {
    if (_mouse == null) return;
    _mouse = null;
    GestureBinding.instance.pointerRouter.removeGlobalRoute(_onPointer);
  }

  void _onPointer(PointerEvent event) {
    final PointerEvent(:device, :viewId) = _mouse!;
    if (event.device != device) return;
    _mouse = event;
    event is PointerRemovedEvent || event.viewId != viewId
        ? _leave()
        : _check();
  }

  void _check() {
    final stays = canBeHovered &&
        _home!.contains(_mouse!.position) &&
        !_isCovered(_mouse!);
    if (!stays) _leave();
  }

  void _leave() {
    _stopListening();
    _home = null;
    onHover(false);
  }

  bool _isFollowing = false;

  /// Looks after each frame where the box is now, as long as it is hovered.
  void _follow() {
    if (_isFollowing) return;
    _isFollowing = true;
    SchedulerBinding.instance.addPostFrameCallback((_) {
      _isFollowing = false;
      if (_home == null) return;
      if (!attached) return _leave();
      final corner = _corner, scrolled = _scrolled, size = _size;
      _rememberPlace();
      // A box with the same size was moved by something else, for example by a
      // list that scrolls. If it has another one, that could also be the
      // reason, so only what has been scrolled counts.
      final way = _size == size ? _corner - corner : _scrolled - scrolled;
      if (!way.isFinite) return _leave();
      if (way != Offset.zero) _home = _home!.shift(way);
      if (_mouse != null) _check();
      if (_home != null) _follow();
    });
  }

  void _rememberPlace() {
    _corner = localToGlobal(Offset.zero);
    _scrolled = scrolled;
    _size = size;
  }

  /// Whether the [mouse] is over something in front of the box, such as a menu.
  bool _isCovered(PointerEvent mouse) {
    final hits = HitTestResult();
    RendererBinding.instance.hitTestInView(hits, mouse.position, mouse.viewId);
    final front = hits.path
        .map((entry) => entry.target)
        .whereType<RenderObject>()
        .firstOrNull;

    // The box, and everything that it is in.
    final around = <RenderObject, RenderObject?>{};
    RenderObject? child;
    for (RenderObject? node = this; node != null; node = node.parent) {
      around[node] = child;
      child = node;
    }
    RenderObject? other, parent = front;
    while (parent != null && !around.containsKey(parent)) {
      other = parent;
      parent = parent.parent;
    }
    // It is over something that the box is in, or over nothing.
    if (parent == null || other == null) return false;

    // What comes later is in front.
    bool isLater = false, isCovered = false;
    parent.visitChildren((child) {
      if (child == around[parent]) isLater = true;
      if (child == other) isCovered = isLater;
    });
    return isCovered;
  }
}
