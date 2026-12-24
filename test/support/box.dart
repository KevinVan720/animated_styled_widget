import 'package:animated_styled_widget/animated_styled_widget.dart';
import 'package:animated_styled_widget/src/render_styled_box.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// Shows the [child] in the middle of a page.
Widget page(Widget child, {MediaQueryData data = const MediaQueryData()}) =>
    Directionality(
      textDirection: TextDirection.ltr,
      child: MediaQuery(data: data, child: Center(child: child)),
    );

/// What a box looks like at the moment.
extension StylesOnScreen on WidgetTester {
  RenderStyledBox box([Finder? finder]) => renderObject(
      finder ?? find.byType(StyledContainer, skipOffstage: false).first);

  Style style([Finder? finder]) => box(finder).style;

  /// The box as it is drawn, with [Style.offset] and [Style.scale].
  Rect rectOnScreen([Finder? finder]) {
    final box = this.box(finder), child = box.child!;
    final position = (child.parentData! as BoxParentData).offset;
    return MatrixUtils.transformRect(
        child.getTransformTo(null), (box.geometry.box.shift(-position)));
  }

  /// Lets [milliseconds] pass.
  Future<void> wait(int milliseconds) =>
      pump(Duration(milliseconds: milliseconds));
}
