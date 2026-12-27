import 'package:flutter/material.dart';

/// A page with everything below each other, or in several columns if there is
/// enough space.
class ExamplePage extends StatelessWidget {
  const ExamplePage({
    super.key,
    required this.title,
    required this.children,
    this.controller,
    this.bottom,
  });

  final String title;
  final List<Widget> children;
  final ScrollController? controller;

  /// What is below the title, and stays there.
  final PreferredSizeWidget? bottom;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(title), bottom: bottom),
        body: ListView(
          controller: controller,
          children: [
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 520),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final child in children)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 16),
                          // Otherwise, a screen reader would read all texts of
                          // the page at once.
                          child: Semantics(
                            container: true,
                            explicitChildNodes: true,
                            child: child,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      );
}

/// The title of a part of a page.
class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Semantics(
          header: true,
          headingLevel: 2,
          child: Text(text, style: Theme.of(context).textTheme.titleMedium),
        ),
      );
}
