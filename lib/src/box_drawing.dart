import 'package:animated_styled_widget/src/style.dart';
import 'package:animated_styled_widget/src/style_painter.dart';
import 'package:animated_styled_widget/src/style_property.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:morphable_shape/morphable_shape.dart';

/// Draws a box with a [style].
class BoxDrawing implements StyledBox {
  /// Creates a drawing. When a picture has loaded, it calls [onPicture].
  BoxDrawing({required this.onPicture});

  /// Called when there is more to draw than before.
  final VoidCallback onPicture;

  @override
  Style get style => _style;
  Style _style = const Style();

  @override
  Size get size => _size;
  Size _size = Size.zero;

  @override
  TextDirection? get textDirection => _textDirection;
  TextDirection? _textDirection;

  ImageConfiguration _configuration = ImageConfiguration.empty;

  /// Changes what is drawn.
  void update({
    Style? style,
    Size? size,
    ValueGetter<TextDirection?>? textDirection,
    ImageConfiguration? configuration,
  }) {
    if (style != null) {
      if (style.shape != _style.shape) _forgetOutline();
      _style = style;
    }
    if (size != null && size != _size) {
      _size = size;
      _forgetOutline();
    }
    if (textDirection != null && textDirection() != _textDirection) {
      _textDirection = textDirection();
      _forgetOutline();
    }
    _configuration = configuration ?? _configuration;
  }

  void _forgetOutline() {
    _path = null;
    _insides.clear();
  }

  /// Draws everything that is behind the content.
  void paintBehind(Canvas canvas) =>
      (_style.painter ?? const StylePainter()).paint(canvas, this);

  /// Draws everything that is in front of the content.
  void paintInFront(Canvas canvas) =>
      (_style.painter ?? const StylePainter()).paintOver(canvas, this);

  Rect get _rect => Offset.zero & _size;

  ShapeBorder get _shape => _style.shape ?? const RoundedRectangleBorder();

  @override
  Path get path => _path ??= _pathIn(_rect);
  Path? _path;

  Path _pathIn(Rect rect) =>
      _shape.getOuterPath(rect, textDirection: _textDirection);

  @override
  double get hovered => _amount((amounts) => amounts.hovered);
  @override
  double get focused => _amount((amounts) => amounts.focused);
  @override
  double get pressed => _amount((amounts) => amounts.pressed);
  @override
  double get dragged => _amount((amounts) => amounts.dragged);
  @override
  double get selected => _amount((amounts) => amounts.selected);
  @override
  double get scrolledUnder => _amount((amounts) => amounts.scrolledUnder);
  @override
  double get error => _amount((amounts) => amounts.error);
  @override
  double get disabled => _amount((amounts) => amounts.disabled);
  @override
  double get hidden => _amount((amounts) => amounts.hidden);
  @override
  double get value => _style.amounts.value;

  double _amount(double Function(StyleAmounts amounts) of) =>
      of(_style.amounts).clamp(0.0, 1.0);

  @override
  void paintBackground(Canvas canvas) {
    for (final shadow in _style.shadows ?? const <BoxShadow>[]) {
      final rect = _rect.shift(shadow.offset).inflate(shadow.spreadRadius);
      if (!rect.isEmpty) _drawShape(canvas, rect, _paintOf(shadow, rect));
    }
    _paintFill(canvas);
    if (_style.overlayColor case final color?) {
      _drawShape(canvas, _rect, Paint()..color = color);
    }
    if (_style.insetShadows case final shadows? when shadows.isNotEmpty) {
      canvas
        ..save()
        ..clipPath(path);
      for (final (index, shadow) in shadows.indexed) {
        _paintInsetShadow(canvas, shadow, index);
      }
      canvas.restore();
    }
  }

  /// Flutter draws some shapes faster if it knows what they are.
  void _drawShape(Canvas canvas, Rect rect, Paint paint) {
    final shape = _shape;
    if (shape.preferPaintInterior) {
      shape.paintInterior(canvas, rect, paint, textDirection: _textDirection);
    } else {
      canvas.drawPath(rect == _rect ? path : _pathIn(rect), paint);
    }
  }

  Paint _paintOf(BoxShadow shadow, Rect rect) => shadow.toPaint()
    ..shader = shadow is ShapeShadow
        ? shadow.gradient?.createShader(rect, textDirection: _textDirection)
        : null;

  void _paintFill(Canvas canvas) {
    final fill = _style.fill;
    final isPlain = fill is BoxDecoration &&
        fill.runtimeType == BoxDecoration &&
        fill.image == null &&
        fill.backgroundBlendMode == null;
    if (fill != _pictureFill) {
      _picture?.dispose();
      _picture = isPlain ? null : fill?.createBoxPainter(onPicture);
      _pictureFill = isPlain ? null : fill;
    }
    if (isPlain) {
      final paint = Paint();
      if (fill.gradient case final gradient?) {
        paint.shader =
            gradient.createShader(_rect, textDirection: _textDirection);
      } else {
        paint.color = fill.color ?? const Color(0x00000000);
      }
      _drawShape(canvas, _rect, paint);
    } else if (_picture case final picture?) {
      canvas
        ..save()
        ..clipPath(path);
      picture.paint(canvas, Offset.zero,
          _configuration.copyWith(size: _size, textDirection: _textDirection));
      canvas.restore();
    }
  }

  /// Draws a [_pictureFill], for which a single color or gradient isn't enough.
  BoxPainter? _picture;
  Decoration? _pictureFill;

  /// What each of the inner shadows covers. This takes long, so it is only done
  /// again if the outline or the shadow itself moves.
  final _insides = <int, (BoxShadow shadow, Path path)>{};

  void _paintInsetShadow(Canvas canvas, BoxShadow shadow, int index) {
    // What the shadow leaves free. A large one leaves nothing.
    final rect = _rect.deflate(shadow.spreadRadius);
    var path = switch (_insides[index]) {
      (final last, final path)
          when last.offset == shadow.offset &&
              last.spreadRadius == shadow.spreadRadius &&
              last.blurRadius == shadow.blurRadius =>
        path,
      _ => null,
    };
    if (path == null) {
      final hole = rect.isEmpty ? Path() : _pathIn(rect).shift(shadow.offset);
      final frame = Path()
        ..addRect(
            _rect.inflate(2 * shadow.blurRadius + shadow.offset.distance));
      path = _difference(frame, hole);
      _insides[index] = (shadow, path);
    }
    canvas.drawPath(path, _paintOf(shadow, rect.isEmpty ? _rect : rect));
  }

  static Path _difference(Path frame, Path hole) {
    Path path;
    try {
      path = Path.combine(PathOperation.difference, frame, hole)
        // In a browser, it only fails when the path is used.
        ..getBounds();
    } catch (_) {
      // Flutter can't do this with every outline. This looks the same, unless a
      // hole overlaps itself.
      path = frame..addPath(hole, Offset.zero);
    }
    // On the web, combined paths have the wrong type.
    return path..fillType = PathFillType.evenOdd;
  }

  /// The space between the box and its outline.
  static const _gap = 2;

  @override
  void paintLines(Canvas canvas) {
    _paintSide(canvas, _style.side);
    final outline = _style.outline;
    if (outline != null && outline.width > 0) _paintOutline(canvas, outline);
  }

  void _paintOutline(Canvas canvas, BorderSide outline) {
    if (outline.style == BorderStyle.none) return;
    final shape = _shape;
    if (shape is! MorphableShapeBorder && _canDraw(shape, outline) ||
        outline is DynamicBorderSide && !outline.isWhole) {
      return _paintSide(
          canvas, outline.copyWith(strokeAlign: 1 + 2 * _gap / outline.width));
    }
    // All of it is just as far away from the shape. Moving the sides of the
    // shape instead would let a corner suddenly have a tip when it isn't round
    // any more.
    final BorderSide(:width, :color) = outline;
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = 2 * (_gap + width)
      ..color = color
      ..shader = outline is DynamicBorderSide
          ? outline.gradient?.createShader(_rect, textDirection: _textDirection)
          : null;
    final nothing = Paint()..blendMode = BlendMode.clear;
    canvas
      ..saveLayer(path.getBounds().inflate(_gap + width + 1), Paint())
      ..drawPath(path, line)
      ..drawPath(path, nothing)
      ..drawPath(
          path,
          nothing
            ..style = PaintingStyle.stroke
            ..strokeJoin = StrokeJoin.round
            ..strokeWidth = 2.0 * _gap)
      ..restore();
  }

  /// Draws a [side] along the shape. Without one, the shape draws its own
  /// lines.
  void _paintSide(Canvas canvas, BorderSide? side) {
    if (side?.style == BorderStyle.none) return;
    final shape = _shape;
    final OutlinedBorder border = shape is OutlinedBorder &&
            _canDraw(shape, side ?? shape.side) &&
            (side == null || !_knowsOutline(shape, side))
        ? shape
        // This draws everything along any shape.
        : MorphShapeBorder(begin: shape, end: shape, t: 0);
    (side == null ? border : border.copyWith(side: side))
        .paint(canvas, _rect, textDirection: _textDirection);
  }

  /// Whether it is faster to only draw another [side] along the [shape] than to
  /// give it that side, because it would have to find its outline again.
  static bool _knowsOutline(ShapeBorder shape, BorderSide side) =>
      shape is MorphableShapeBorder &&
      shape is! MorphShapeBorder &&
      (side is! DynamicBorderSide || side.isWhole);

  /// Whether a [shape] draws this [side] in the same way as on the way to
  /// another shape.
  ///
  /// Flutter does that only for some shapes. The border of a star, for example,
  /// is not as wide everywhere.
  static bool _canDraw(ShapeBorder shape, BorderSide side) =>
      shape is MorphableShapeBorder ||
      const [RoundedRectangleBorder, StadiumBorder, CircleBorder]
              .contains(shape.runtimeType) &&
          !(shape is CircleBorder && shape.eccentricity != 0) &&
          !(side is DynamicBorderSide &&
              (side.gradient != null ||
                  side.beginFraction != 0 ||
                  side.endFraction != 1));

  /// Lets go of the pictures.
  void dispose() {
    _picture?.dispose();
    _picture = null;
    _pictureFill = null;
  }
}
