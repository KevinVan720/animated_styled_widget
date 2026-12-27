import 'dart:math' show max, pi;
import 'dart:ui' as ui;

import 'package:animated_styled_widget/src/box_drawing.dart';
import 'package:animated_styled_widget/src/box_geometry.dart';
import 'package:animated_styled_widget/src/hoverable_box.dart';
import 'package:animated_styled_widget/src/render_smooth_box.dart';
import 'package:animated_styled_widget/src/sorts_again.dart';
import 'package:animated_styled_widget/src/style.dart';
import 'package:animated_styled_widget/src/style_property.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart' show WidgetState;

/// Draws a box while its style moves, and notices what a pointer does with it.
///
/// This is a single render object, so that a widget with a style costs as much
/// as one with only a padding, whatever the style says.
class RenderStyledBox extends RenderSmoothBox with SortsAgain, HoverableBox {
  RenderStyledBox({
    required super.animation,
    required super.textDirection,
    required ImageConfiguration configuration,
    required bool isHidden,
    required this.isSensitive,
    required ValueGetter<Offset> scrolled,
    required this.onChange,
    required this.onTap,
    required this.onClose,
    required this.onMove,
  })  : _configuration = configuration,
        _isHidden = isHidden,
        _getScrolled = scrolled;

  /// Called when the box starts or stops to be [WidgetState.hovered] or
  /// [WidgetState.pressed].
  final void Function(WidgetState state, bool isOn) onChange;

  /// Called when somebody has tapped on the box.
  final VoidCallback onTap;

  /// Called when [closes] is something else than before.
  final ValueChanged<bool> onClose;

  /// Called when the content isn't where it was before.
  final VoidCallback onMove;

  /// Whether any of that makes a difference.
  bool isSensitive;

  ImageConfiguration _configuration;
  set configuration(ImageConfiguration configuration) {
    if (configuration == _configuration) return;
    _configuration = configuration;
    markNeedsPaint();
  }

  /// Whether nobody can reach the box, not even while it still disappears.
  bool _isHidden;
  set isHidden(bool isHidden) {
    if (isHidden == _isHidden) return;
    _isHidden = isHidden;
    markNeedsPaint();
    _checkReaders();
  }

  @override
  void update() {
    final old = style;
    super.update();
    _updateDrawing(old);
    _updateLayers();
    _checkReaders();
  }

  /// Makes sure that everything is drawn again that isn't right any more, and
  /// nothing else. The box had the [old] style until now.
  void _updateDrawing(Style old) {
    final style = this.style, isUnknown = animation.isUnknown;
    final isRedrawn = isUnknown != _wasUnknown || !style.isDrawnLike(old);
    final isMoved = !style.isMovedLike(old);
    _wasUnknown = isUnknown;
    if (isRedrawn) _countRedrawn();
    final hasLayer = animation.isUnderway &&
        (_hasLayer ||
            (isRedrawn ? _areFewRedrawn && style.isPlacedLike(old) : isMoved) &&
                _canHaveLayer);
    if (hasLayer != _hasLayer) {
      _hasLayer = hasLayer;
      markNeedsCompositingBitsUpdate();
      markNeedsPaint();
    } else if (isRedrawn || isMoved && !(hasLayer && _canStay)) {
      markNeedsPaint();
    } else if (isMoved) {
      markNeedsCompositedLayerUpdate();
    }
    // A screen reader has to know where the content is now.
    if (_areaProperties.any((property) => !property.isSame(style, old))) {
      markNeedsSemanticsUpdate();
      if (hasReader && hasSize && _canBeRead) {
        move(_drawnWith(old), _drawnWith(style), _drawnWith(animation.target));
      }
      didMove();
    }
  }

  @override
  void didMove() => onMove();

  /// Whether so few boxes are drawn again that it is worth it to spare what is
  /// around them.
  ///
  /// Many boxes often are most of what there is. Then it takes longer to have a
  /// layer for each of them than to draw everything again.
  static bool get _areFewRedrawn => max(_redrawn, _redrawnBefore) <= 8;

  // How many it are in this frame until now, and how many it were in the last
  // one that had some.
  static int _redrawn = 0, _redrawnBefore = 0;
  static Duration _frame = Duration.zero;

  static void _countRedrawn() {
    final frame = SchedulerBinding.instance.currentSystemFrameTimeStamp;
    if (frame != _frame) {
      _frame = frame;
      _redrawnBefore = _redrawn;
      _redrawn = 0;
    }
    _redrawn++;
  }

  /// All that can put the content at another place on the screen, or cut it
  /// off, without another layout.
  static const _areaProperties = [
    StyleProperty.offset, StyleProperty.offsetFraction, //
    StyleProperty.scale, StyleProperty.turns, StyleProperty.transformAlignment,
    StyleProperty.clipBehavior, StyleProperty.cut,
  ];

  /// Whether the box has a layer of its own, because it is on its way.
  ///
  /// Then nothing around it has to be drawn again in each frame. If it only
  /// moves or fades, even the box itself doesn't have to.
  bool _hasLayer = false;

  /// Whether everything around the box can deal with such a layer.
  ///
  /// A wheel can draw a child twice, but a layer can only be in one place. And
  /// a text cuts off or fades what is in it with its canvas, which does nothing
  /// to a layer.
  bool get _canHaveLayer {
    for (RenderObject? node = parent; node != null; node = node.parent) {
      if (node is RenderListWheelViewport || node is RenderParagraph) {
        return false;
      }
      if (node.isRepaintBoundary) break;
    }
    return true;
  }

  /// Whether the last drawing is still right, except for where its layer is and
  /// how much there is to see of it.
  bool get _canStay =>
      _blur == _drawnBlur &&
      (_opacity > 0) == _wasDrawn &&
      (!_isTranslucent || _opacityLayer.layer != null);
  bool _wasDrawn = false;
  double _drawnBlur = 0;

  @override
  bool get isRepaintBoundary => _hasLayer;

  @override
  TransformLayer updateCompositedLayer(
      {required covariant TransformLayer? oldLayer}) {
    _opacityLayer.layer?.alpha = _alpha;
    return (oldLayer ?? TransformLayer())..transform = _transform;
  }

  @override
  void performLayout() {
    final closed = closes;
    super.performLayout();
    _updateLayers();
    _checkReaders();
    if (closes != closed) onClose(closes);
  }

  @override
  void dispose() {
    _drawing.dispose();
    _removeLayers();
    super.dispose();
  }

  // The drawing.

  late final _drawing = BoxDrawing(onPicture: markNeedsPaint);

  /// As long as nobody knows what a new box looks like, nobody can see it. This
  /// is over after one frame.
  double get _opacity => animation.isUnknown
      ? 0
      : clampDouble(style.opacity ?? 1, 0, 1) * visibility;
  bool _wasUnknown = false;

  /// The blur appears and disappears together with the box.
  double get _blur => max(0, style.backdropBlur ?? 0) * _opacity;

  bool get _isTranslucent => _opacity > 0 && _opacity < 1;
  int get _alpha => (_opacity * 255).round();

  @override
  bool get alwaysNeedsCompositing => _isTranslucent || _blur > 0;
  bool _hadLayers = false;

  void _updateLayers() {
    if (alwaysNeedsCompositing == _hadLayers) return;
    _hadLayers = alwaysNeedsCompositing;
    markNeedsCompositingBitsUpdate();
  }

  /// How far a [style] moves the box from its place, in pixels.
  Offset _offsetOf(Style style) {
    final Offset(:dx, :dy) = style.offsetFraction ?? Offset.zero;
    final Size(:width, :height) = geometry.box.size;
    return (style.offset ?? Offset.zero) + Offset(dx * width, dy * height);
  }

  Matrix4 get _transform => _transformOf(style);

  /// Moves, rotates and scales the box around a point of it, as a [style] says.
  Matrix4 _transformOf(Style style) {
    final box = geometry.box;
    final scale = style.scale ?? 1, offset = _offsetOf(style);
    if (scale == 1 && (style.turns ?? 0) == 0) {
      return Matrix4.translationValues(offset.dx, offset.dy, 0);
    }
    final point = box.topLeft +
        (style.transformAlignment ?? Alignment.center)
            .resolve(textDirection)
            .alongSize(box.size);
    return Matrix4.translationValues(
        point.dx + offset.dx, point.dy + offset.dy, 0)
      ..rotateZ((style.turns ?? 0) * 2 * pi)
      ..multiply(Matrix4.diagonal3Values(scale, scale, 1))
      ..multiply(Matrix4.translationValues(-point.dx, -point.dy, 0));
  }

  final _transformLayer = LayerHandle<TransformLayer>();
  final _blurClipLayer = LayerHandle<ClipPathLayer>();
  final _blurLayer = LayerHandle<BackdropFilterLayer>();
  final _opacityLayer = LayerHandle<OpacityLayer>();
  final _clipPathLayer = LayerHandle<ClipPathLayer>();
  final _clipRectLayer = LayerHandle<ClipRectLayer>();

  void _removeLayers() {
    for (final layer in [
      _transformLayer, _blurClipLayer, _blurLayer, _opacityLayer, //
      _clipPathLayer, _clipRectLayer,
    ]) {
      layer.layer = null;
    }
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    if (!animation.isUnknown) animation.isNew = false;
    _wasDrawn = _opacity > 0;
    _drawnBlur = _blur;
    if (!_wasDrawn || geometry.hasClosedBox) return _removeLayers();
    _drawing.update(
      style: style,
      size: geometry.box.size,
      textDirection: () => textDirection,
      configuration: _configuration,
    );
    if (_hasLayer) {
      // The layer is already where the box is.
      _transformLayer.layer = null;
      _paintBlur(context, offset);
    } else if ((style.scale ?? 1) == 1 && (style.turns ?? 0) == 0) {
      _transformLayer.layer = null;
      _paintBlur(context, offset + _offsetOf(style));
    } else {
      _transformLayer.layer = context.pushTransform(
          needsCompositing, offset, _transform, _paintBlur,
          oldLayer: _transformLayer.layer);
    }
  }

  /// The blur isn't inside of the opacity, because there would be nothing
  /// behind the box that it could blur.
  void _paintBlur(PaintingContext context, Offset offset) {
    final box = geometry.box, blur = _blur;
    if (blur > 0) {
      final layer = _blurLayer.layer ??= BackdropFilterLayer();
      layer.filter = ui.ImageFilter.blur(sigmaX: blur, sigmaY: blur);
      _blurClipLayer.layer = context.pushClipPath(
          true,
          offset + box.topLeft,
          Offset.zero & box.size,
          _drawing.path,
          (context, offset) => context.pushLayer(layer, (_, __) {}, offset),
          oldLayer: _blurClipLayer.layer);
    } else {
      _blurClipLayer.layer = null;
      _blurLayer.layer = null;
    }
    if (_isTranslucent) {
      _opacityLayer.layer = context.pushOpacity(offset, _alpha, _paintBox,
          oldLayer: _opacityLayer.layer);
    } else {
      _opacityLayer.layer = null;
      _paintBox(context, offset);
    }
  }

  void _paintBox(PaintingContext context, Offset offset) {
    final corner = offset + geometry.box.topLeft;
    _draw(context.canvas, corner, _drawing.paintBehind);

    void paintContent(PaintingContext context, Offset _) =>
        super.paint(context, offset);
    void paintCut(PaintingContext context, Offset _) {
      final path = _cutPath;
      _clipPathLayer.layer = path == null
          ? null
          : context.pushClipPath(
              needsCompositing, corner, path.getBounds(), path, paintContent,
              clipBehavior: style.clipBehavior!,
              oldLayer: _clipPathLayer.layer);
      if (path == null) paintContent(context, offset);
    }

    final window = _window;
    _clipRectLayer.layer = window == null
        ? null
        : context.pushClipRect(needsCompositing, corner, window, paintCut,
            oldLayer: _clipRectLayer.layer);
    if (window == null) paintCut(context, offset);

    // The content can have started a new canvas.
    _draw(context.canvas, corner, _drawing.paintInFront);
  }

  static void _draw(
      Canvas canvas, Offset corner, void Function(Canvas canvas) draw) {
    canvas
      ..save()
      ..translate(corner.dx, corner.dy);
    draw(canvas);
    canvas.restore();
  }

  /// The outline that the content is cut off at, if it is.
  ///
  /// It grows on the way to a box that doesn't do that, until nothing sticks
  /// out of it any more.
  Path? get _cutPath {
    final cut = style.cut;
    if (cut == 0) return null;
    final path = _drawing.path;
    if (cut == 1) return path;
    final Rect(:left, :top, :right, :bottom, :width, :height) =
        path.getBounds();
    if (width == 0 || height == 0) return path;
    final size = geometry.box.size;
    final all = (Offset.zero & size).expandToInclude(geometry.content);
    // Some shapes are smaller than the box, and the content can be larger.
    final most = [
      size.shortestSide / 4,
      left - all.left, top - all.top, //
      all.right - right, all.bottom - bottom,
    ].reduce(max);
    final around = most * (1 - cut) / cut;
    return path
        .transform((Matrix4.translationValues(left - around, top - around, 0)
              ..multiply(Matrix4.diagonal3Values(
                  1 + 2 * around / width, 1 + 2 * around / height, 1))
              ..multiply(Matrix4.translationValues(-left, -top, 0)))
            .storage);
  }

  /// Which part of the box and of everything around it can show some content,
  /// if the box is too small for it at the moment.
  ///
  /// The content can also draw something around itself, like a shadow. This
  /// can't be cut off while the box is much too small, and be there a moment
  /// later. So the window opens during the last few pixels.
  Rect? get _window {
    if (child == null || geometry.content.isEmpty) return null;
    final Rect(:left, :top, :right, :bottom) = geometry.content;
    final Size(:width, :height) = geometry.box.size;
    double around(double before, double after) {
      const start = 4.0;
      final tooMuch = max(before, after);
      return tooMuch <= BoxGeometry.visible
          ? _farAway
          : max(0, start * start / tooMuch - start);
    }

    final x = around(-left, right - width), y = around(-top, bottom - height);
    return x == _farAway && y == _farAway
        ? null
        : Rect.fromLTRB(-x, -y, width + x, height + y);
  }

  static const _farAway = 1e5;

  @override
  bool paintsChild(covariant RenderObject child) =>
      _opacity > 0 && !geometry.hasClosedBox;

  /// Whether somebody could see the content as soon as it has a size.
  bool get canShowContent => _opacity > 0 && !isClosedByStyle;

  @override
  void applyPaintTransform(covariant RenderObject child, Matrix4 transform) {
    transform.multiply(_transform);
    super.applyPaintTransform(child, transform);
  }

  @override
  Rect? describeApproximatePaintClip(covariant RenderObject child) =>
      switch (style.cut == 1 ? Offset.zero & geometry.box.size : _window) {
        null => null,
        final window => MatrixUtils.transformRect(
            _transform, window.shift(geometry.box.topLeft)),
      };

  /// Whether a screen reader can find the content.
  ///
  /// It can also do that if the box is only transparent for the moment, for
  /// example because it waits below the end of the screen. Otherwise nobody
  /// could get there.
  bool get _canBeRead =>
      !_isHidden &&
      (_opacity > 0 || !closes && (animation.target.opacity ?? 1) > 0);
  bool? _couldBeRead;

  void _checkReaders() {
    // Before that, nobody knows where it is.
    if (!hasSize) return;
    final canBeRead = _canBeRead;
    if (_couldBeRead == canBeRead) return;
    _couldBeRead = canBeRead;
    markNeedsSemanticsUpdate();
    if (hasReader && canBeRead) {
      appear(_drawnWith(style), _drawnWith(animation.target));
    }
  }

  @override
  void visitChildrenForSemantics(RenderObjectVisitor visitor) {
    if (_canBeRead) visitContent(visitor);
  }

  /// Where the top left and the bottom right corner of the box are drawn. If it
  /// is upside down, the first one is below the other one.
  Rect _drawnWith(Style style) {
    final transform = _transformOf(style), box = geometry.box;
    final start = MatrixUtils.transformPoint(transform, box.topLeft);
    final end = MatrixUtils.transformPoint(transform, box.bottomRight);
    return Rect.fromLTRB(start.dx, start.dy, end.dx, end.dy);
  }

  // The pointers.

  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) {
    if (_isHidden || geometry.hasClosedBox) return false;
    return result.addWithPaintTransform(
      transform: _transform,
      position: position,
      hitTest: (result, position) {
        final isInside = _outline.contains(position);
        // Unless the content is cut off, some of it can also be in a corner
        // that the outline leaves free.
        final isOnContent =
            (isInside || style.cut < 1 && geometry.box.contains(position)) &&
                hitTestChildren(result, position: position);
        if (!isOnContent && !(isInside && _isSolid)) return false;
        result.add(BoxHitTestEntry(this, position));
        return true;
      },
    );
  }

  /// Whether the box itself can be touched, and not only its content. If there
  /// is nothing to see of it, what is behind it gets the touch, like with a
  /// [Container].
  bool get _isSolid =>
      isSensitive || style.mouseCursor != null || style.isDrawn;

  /// The outline of the box before it is moved, scaled and rotated.
  Path get _outline {
    _drawing.update(
        style: style,
        size: geometry.box.size,
        textDirection: () => textDirection);
    return _drawing.path.shift(geometry.box.topLeft);
  }

  int? _pointer;
  Offset _pressedAt = Offset.zero;

  @override
  void handleEvent(PointerEvent event, covariant BoxHitTestEntry entry) {
    assert(debugHandleEvent(event, entry));
    switch (event) {
      case PointerDownEvent()
          when _pointer == null && event.buttons == kPrimaryButton:
        _pointer = event.pointer;
        _pressedAt = event.position;
        onChange(WidgetState.pressed, true);
      case PointerMoveEvent()
          when event.pointer == _pointer &&
              (event.position - _pressedAt).distance > kTouchSlop:
      case PointerUpEvent() || PointerCancelEvent()
          when event.pointer == _pointer:
        _pointer = null;
        onChange(WidgetState.pressed, false);
        if (event is PointerUpEvent) onTap();
    }
  }

  @override
  bool get canBeHovered => !_isHidden;

  @override
  Path hoverArea(Offset position) {
    final transform = _transform.storage;
    final outline = _outline.transform(transform);
    // It can also be over some content in a corner that the outline leaves
    // free.
    return outline.contains(position)
        ? outline
        : (Path()..addRect(geometry.box)).transform(transform);
  }

  final ValueGetter<Offset> _getScrolled;
  @override
  Offset get scrolled => _getScrolled();

  @override
  void onHover(bool isHovered) => onChange(WidgetState.hovered, isHovered);

  @override
  MouseCursor get cursor => style.mouseCursor ?? MouseCursor.defer;

  @override
  void debugFillProperties(DiagnosticPropertiesBuilder properties) {
    super.debugFillProperties(properties);
    properties
      ..add(style.toDiagnosticsNode(name: 'style'))
      ..add(FlagProperty('isHidden', value: _isHidden, ifTrue: 'hidden'))
      ..add(EnumProperty<TextDirection>('textDirection', textDirection,
          defaultValue: null));
  }
}
