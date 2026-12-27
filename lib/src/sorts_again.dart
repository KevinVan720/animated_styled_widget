import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart' show FocusManager, FocusScopeNode;

/// Lets a screen reader read a box in the right order after it has moved.
///
/// Flutter sorts what is on a page by its place, but only when something is
/// added or gone, and not when it has only moved. So a box that comes in from
/// below would be read after what is below it, for as long as it is there.
///
/// This adds something without any content while the box is on its way. When it
/// has arrived, that is gone, and Flutter sorts everything again.
mixin SortsAgain on RenderObjectWithChildMixin<RenderBox> {
  /// Where the box was drawn when it started, as long as it is on its way.
  Rect? _start;
  _Nothing? _nothing;

  /// Whether a screen reader is on.
  bool get hasReader => owner?.semanticsOwner != null;

  /// Has to be called when a screen reader can find the content from now on. The
  /// box is drawn at [now], and it will be at [end].
  void appear(Rect now, Rect end) {
    // It may have made whole turns, and those are never exactly the same.
    _start = _isClose(now, end) ? null : now;
  }

  /// Has to be called when the box isn't drawn any more where it was [before].
  void move(Rect before, Rect now, Rect end) {
    // This isn't about a button that moves a bit while it is pressed.
    if ((before.center - end.center).distance > 8) _start ??= before;
    final start = _start;
    if (start == null) return;
    final nothing = _nothing ?? _Nothing();
    if (_nothing == null) adoptChild(_nothing = nothing);
    if (now != end || !_canSort(start.expandToInclude(end))) return;
    if (nothing.isKnown) {
      _sort();
    } else {
      // The whole way was in a single frame.
      SchedulerBinding.instance.addPostFrameCallback((_) {
        _sort();
        if (attached) markNeedsSemanticsUpdate();
      });
    }
  }

  void _sort() {
    _start = null;
    _nothing?.isKnown = false;
  }

  /// Shows a screen reader what it can find. Others can also look for that, and
  /// even during a layout.
  void visitContent(RenderObjectVisitor visitor) {
    if (_nothing case final nothing? when _start != null) visitor(nothing);
    if (child case final child?) visitor(child);
  }

  static bool _isClose(Rect a, Rect b) =>
      (a.topLeft - b.topLeft).distance < 0.1 &&
      (a.bottomRight - b.bottomRight).distance < 0.1;

  /// Whether nobody loses anything if the order changes in this [area].
  ///
  /// A browser takes the focus away from something that gets another place in
  /// its page. That would be worse than the wrong order.
  bool _canSort(Rect area) {
    final focus = kIsWeb ? FocusManager.instance.primaryFocus : null;
    if (focus is FocusScopeNode? || focus.context == null) return true;
    final Rect(:top, :bottom) =
        MatrixUtils.transformRect(getTransformTo(null), area);
    return focus.rect.bottom <= top || focus.rect.top >= bottom;
  }

  @override
  void attach(PipelineOwner owner) {
    final nothing = _nothing;
    super.attach(owner);
    nothing?.attach(owner);
  }

  @override
  void detach() {
    super.detach();
    _nothing?.detach();
  }

  @override
  void redepthChildren() {
    super.redepthChildren();
    if (_nothing case final nothing?) redepthChild(nothing);
  }

  @override
  void visitChildren(RenderObjectVisitor visitor) {
    super.visitChildren(visitor);
    if (_nothing case final nothing?) visitor(nothing);
  }

  @override
  void performLayout() {
    super.performLayout();
    _nothing?.layout(BoxConstraints.tight(const Size.square(1)));
  }

  @override
  void dispose() {
    _nothing?.dispose();
    super.dispose();
  }
}

/// Something that a screen reader knows, but that has nothing to read.
class _Nothing extends RenderBox {
  /// Whether the screen reader has got it.
  bool isKnown = false;

  @override
  bool get sizedByParent => true;

  @override
  Size computeDryLayout(BoxConstraints constraints) => constraints.smallest;

  @override
  void describeSemanticsConfiguration(SemanticsConfiguration config) {
    super.describeSemanticsConfiguration(config);
    config.isSemanticBoundary = true;
  }

  @override
  void assembleSemanticsNode(SemanticsNode node, SemanticsConfiguration config,
      Iterable<SemanticsNode> children) {
    super.assembleSemanticsNode(node, config, children);
    isKnown = true;
  }
}
