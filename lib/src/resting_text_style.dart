import 'package:flutter/widgets.dart';

/// The style that the texts in the [child] have once their box has come to
/// rest.
///
/// While a [StyledContainer] moves to another text style, `DefaultTextStyle`
/// changes in every frame, and everything that uses it is built again. That is
/// right for a text. But whatever moves to its own look by itself only has to
/// know where the texts are going, and that changes only once:
///
/// ```dart
/// StyledContainer(
///   style: Style(
///     side: BorderSide(color: RestingTextStyle.of(context).color!),
///   ),
/// )
/// ```
///
/// Each [StyledContainer] has one around its content. You only need one of your
/// own right below a `DefaultTextStyle` that also moves.
class RestingTextStyle extends InheritedTheme {
  /// Tells everything in the [child] where its texts are going.
  const RestingTextStyle({
    super.key,
    required this.style,
    required super.child,
  });

  /// What the texts look like in the end.
  final TextStyle style;

  /// What the texts at this [context] look like in the end.
  ///
  /// If there is another `DefaultTextStyle` in between, that is what they look
  /// like right now.
  static TextStyle of(BuildContext context) {
    InheritedElement? textsAt(BuildContext context) =>
        context.getElementForInheritedWidgetOfExactType<DefaultTextStyle>();
    final around =
        context.getElementForInheritedWidgetOfExactType<RestingTextStyle>();
    if (around != null && textsAt(context) == textsAt(around)) {
      context.dependOnInheritedElement(around);
      return (around.widget as RestingTextStyle).style;
    }
    return DefaultTextStyle.of(context).style;
  }

  @override
  Widget wrap(BuildContext context, Widget child) =>
      RestingTextStyle(style: style, child: child);

  @override
  bool updateShouldNotify(RestingTextStyle oldWidget) =>
      style != oldWidget.style;
}
