import 'package:ad_shop_pos/app/theme/app_theme.dart';
import 'package:ad_shop_pos/app/utils/formatters.dart';
import 'package:ad_shop_pos/data/models/product_model.dart';
import 'package:ad_shop_pos/data/models/product_option.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Asks for the size and add-ons when a product that has them is sold.
/// Null when dismissed.
Future<OptionChoice?> showOptionPicker(
  BuildContext context,
  ProductModel product,
) {
  return showModalBottomSheet<OptionChoice>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => _OptionPicker(product: product),
  );
}

class _OptionPicker extends StatefulWidget {
  const _OptionPicker({required this.product});
  final ProductModel product;

  @override
  State<_OptionPicker> createState() => _OptionPickerState();
}

class _OptionPickerState extends State<_OptionPicker> {
  /// Picks per group, by index into the product's groups.
  late final List<Set<ProductOption>> _picked = [
    for (final g in widget.product.optionGroups) {...g.defaults},
  ];

  OptionChoice get _choice => OptionChoice([
    for (var i = 0; i < widget.product.optionGroups.length; i++)
      for (final o in widget.product.optionGroups[i].options)
        if (_picked[i].contains(o)) o,
  ]);

  void _toggle(int group, ProductOption o) {
    HapticFeedback.selectionClick();
    setState(() {
      final g = widget.product.optionGroups[group];
      final set = _picked[group];
      if (g.multiple) {
        set.contains(o) ? set.remove(o) : set.add(o);
      } else {
        set
          ..clear()
          ..add(o);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final p = widget.product;
    final unit = p.withChoice(_choice).discountedPrice;
    final groups = p.optionGroups;

    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.85,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Flexible(
            child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.xl,
                0,
                AppSpacing.xl,
                AppSpacing.md,
              ),
              children: [
                Text(p.name, style: theme.textTheme.titleLarge),
                const SizedBox(height: 2),
                Text(
                  Formatters.currency(p.discountedPrice),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: cs.onSurfaceVariant,
                  ),
                ),
                for (var i = 0; i < groups.length; i++)
                  if (groups[i].options.isNotEmpty) ...[
                    const SizedBox(height: AppSpacing.xl),
                    Text(
                      groups[i].name,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      groups[i].multiple ? 'Pick any' : 'Pick one',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    Wrap(
                      spacing: AppSpacing.sm,
                      runSpacing: AppSpacing.sm,
                      children: [
                        for (final o in groups[i].options)
                          ChoiceChip(
                            label: Text(
                              o.price > 0
                                  ? '${o.name}  +${Formatters.currency(o.price)}'
                                  : o.name,
                            ),
                            selected: _picked[i].contains(o),
                            onSelected: (_) => _toggle(i, o),
                            showCheckmark: false,
                            selectedColor: cs.secondary,
                            labelStyle: TextStyle(
                              color: _picked[i].contains(o)
                                  ? cs.onSecondary
                                  : cs.onSurface,
                            ),
                            side: BorderSide(
                              color: _picked[i].contains(o)
                                  ? cs.secondary
                                  : cs.outlineVariant,
                            ),
                          ),
                      ],
                    ),
                  ],
              ],
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.xl,
                AppSpacing.sm,
                AppSpacing.xl,
                AppSpacing.md,
              ),
              child: FilledButton(
                onPressed: () => Navigator.of(context).pop(_choice),
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(50),
                ),
                child: Text('Add · ${Formatters.currency(unit)}'),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
