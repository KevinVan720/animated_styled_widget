import 'package:flutter/widgets.dart';

/// Something that can stand in any box, and shows which size it got.
class Marker extends LeafRenderObjectWidget {
  const Marker(this.natural, {super.key});
  final Size natural;
  @override
  RenderObject createRenderObject(BuildContext context) =>
      RenderMarker(natural);
  @override
  void updateRenderObject(BuildContext context, RenderMarker renderObject) =>
      renderObject.natural = natural;
}

class RenderMarker extends RenderBox {
  RenderMarker(this._natural);
  Size _natural;
  set natural(Size natural) {
    if (natural == _natural) return;
    _natural = natural;
    markNeedsLayout();
  }

  @override
  double computeMinIntrinsicWidth(double height) => _natural.width / 2;
  @override
  double computeMaxIntrinsicWidth(double height) => _natural.width;
  // Like a text, it is higher if it has less space.
  double _height(double width) =>
      width.isFinite && width > 0 && width < _natural.width
          ? _natural.height * _natural.width / width
          : _natural.height;
  @override
  double computeMinIntrinsicHeight(double width) => _height(width);
  @override
  double computeMaxIntrinsicHeight(double width) => _height(width);
  @override
  Size computeDryLayout(BoxConstraints constraints) {
    final width = constraints.constrainWidth(_natural.width);
    return Size(width, constraints.constrainHeight(_height(width)));
  }

  @override
  double? computeDryBaseline(
          BoxConstraints constraints, TextBaseline baseline) =>
      getDryLayout(constraints).height * 0.75;
  @override
  double? computeDistanceToActualBaseline(TextBaseline baseline) =>
      size.height * 0.75;
  @override
  void performLayout() => size = getDryLayout(constraints);
  @override
  void paint(PaintingContext context, Offset offset) {
    context.canvas
        .drawRect(offset & size, Paint()..color = const Color(0xFF7A1FA2));
  }
}
