import 'package:animated_styled_widget/animated_styled_widget.dart';
import 'package:flutter/material.dart';

import 'layout.dart';

/// Boxes that open and close. None of them knows how large its content is.
class LayoutPage extends StatefulWidget {
  const LayoutPage({super.key});

  @override
  State<LayoutPage> createState() => _LayoutPageState();
}

class _LayoutPageState extends State<LayoutPage> {
  static const _questions = [
    (
      'Can I change my order?',
      'Yes, until it leaves our kitchen. Open it in the app and tap on "Edit".',
    ),
    (
      'How do I pay?',
      'With a card, or in cash when it arrives. You can also split the bill '
          'with everybody at your table. Each of them gets a link, and we start '
          'to cook when all have paid.',
    ),
    ('Do you deliver on Sundays?', 'Yes.'),
  ];
  int? _open = 0;

  static const _toppings = [
    'Basil', 'Extra cheese', 'Garlic', 'Chili oil', 'Mushrooms', //
  ];
  final _chosen = {'Garlic'};

  static const _basket = ['Margherita', 'Lemonade', 'Tiramisu'];
  final _removed = <String>{};

  @override
  Widget build(BuildContext context) => ExamplePage(
        title: 'Open and close',
        children: [
          const SectionTitle('Questions'),
          for (final (index, (question, answer)) in _questions.indexed)
            _Question(
              question: question,
              answer: answer,
              isOpen: _open == index,
              onTap: () =>
                  setState(() => _open = _open == index ? null : index),
            ),
          const SectionTitle('Toppings'),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final topping in _toppings)
                _Chip(
                  label: topping,
                  isOn: _chosen.contains(topping),
                  onTap: () => setState(() => _chosen.contains(topping)
                      ? _chosen.remove(topping)
                      : _chosen.add(topping)),
                ),
            ],
          ),
          const SectionTitle('Basket'),
          Column(
            children: [
              for (final item in _basket)
                _BasketItem(
                  name: item,
                  isRemoved: _removed.contains(item),
                  onRemove: () => setState(() => _removed.add(item)),
                ),
              TextButton(
                onPressed:
                    _removed.isEmpty ? null : () => setState(_removed.clear),
                child: const Text('Put everything back'),
              ),
            ],
          ),
        ],
      );
}

class _Question extends StatelessWidget {
  const _Question({
    required this.question,
    required this.answer,
    required this.isOpen,
    required this.onTap,
  });

  final String question, answer;
  final bool isOpen;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return StyledContainer(
      states: {if (isOpen) WidgetState.selected},
      style: Style(
        color: colors.surfaceContainer,
        shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.all(Radius.circular(12))),
        clipBehavior: Clip.antiAlias,
        selected: Style(
          color: colors.primaryContainer,
          shape: const RoundedRectangleBorder(
              borderRadius: BorderRadius.all(Radius.circular(24))),
        ),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              expanded: isOpen,
              child: ListTile(
                title: Text(question),
                trailing: StyledContainer(
                  style: Style(turns: isOpen ? 0.5 : 0),
                  child: const Icon(Icons.expand_more),
                ),
                onTap: onTap,
              ),
            ),
            StyledContainer(
              hidden: !isOpen,
              style: const Style(
                padding: EdgeInsets.fromLTRB(16, 0, 16, 16),
                hidden: Style(height: 0, opacity: 0),
              ),
              child: Text(answer),
            ),
          ],
        ),
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({required this.label, required this.isOn, required this.onTap});

  final String label;
  final bool isOn;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      selected: isOn,
      child: GestureDetector(
        onTap: onTap,
        child: StyledContainer(
          states: {if (isOn) WidgetState.selected},
          style: Style(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            shape: const RoundedRectangleBorder(
                borderRadius: BorderRadius.all(Radius.circular(8))),
            side: BorderSide(color: colors.outline),
            textStyle: TextStyle(color: colors.onSurface),
            pressed: const Style(scale: 0.95),
            selected: Style(
              color: colors.primary,
              shape: const StadiumBorder(),
              side: BorderSide(color: colors.primary),
              textStyle: TextStyle(color: colors.onPrimary),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              StyledContainer(
                style: Style(width: isOn ? null : 0),
                child: const Padding(
                  padding: EdgeInsets.only(right: 8),
                  child: Icon(Icons.check, size: 18),
                ),
              ),
              Flexible(child: Text(label)),
            ],
          ),
        ),
      ),
    );
  }
}

class _BasketItem extends StatelessWidget {
  const _BasketItem({
    required this.name,
    required this.isRemoved,
    required this.onRemove,
  });

  final String name;
  final bool isRemoved;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return StyledContainer(
      hidden: isRemoved,
      style: Style(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.fromLTRB(16, 4, 4, 4),
        color: colors.surfaceContainerHigh,
        shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.all(Radius.circular(12))),
        hidden: const Style(
            height: 0,
            margin: EdgeInsets.zero,
            opacity: 0,
            offsetFraction: Offset(0.5, 0)),
      ),
      child: Row(
        children: [
          Expanded(child: Text(name)),
          IconButton(
            tooltip: 'Remove $name',
            icon: const Icon(Icons.close),
            onPressed: onRemove,
          ),
        ],
      ),
    );
  }
}
