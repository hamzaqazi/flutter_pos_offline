import 'package:ad_shop_pos/app/theme/app_theme.dart';
import 'package:ad_shop_pos/app/widgets/app_widgets.dart';
import 'package:ad_shop_pos/app/utils/formatters.dart';
import 'package:ad_shop_pos/data/services/settings_service.dart';
import 'package:ad_shop_pos/modules/products/products_controller.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../data/models/product_model.dart';

class LowStockPage extends StatelessWidget {
  const LowStockPage({super.key});

  @override
  Widget build(BuildContext context) {
    final threshold = SettingsService.getSettings().lowStockThreshold;

    // Get ProductsController (lazy-loaded with fenix, so find always works)
    final controller = Get.find<ProductsController>();

    return Scaffold(
      appBar: AppBar(
        title: DefaultTextStyle.merge(
          style: const TextStyle(
            fontWeight: FontWeight.w700,
            fontSize: 18,
            letterSpacing: -0.2,
          ),
          child: const Text("Low stock"),
        ),
      ),
      body: Obx(() {
        final outOfStock = controller.outOfStockProducts;
        final lowStock = controller.lowStockProducts
            .where((p) => p.stock > 0)
            .toList();

        if (lowStock.isEmpty && outOfStock.isEmpty) {
          return _EmptyState(threshold: threshold);
        }

        return ListView(
          padding: const EdgeInsets.all(AppSpacing.lg),
          children: [
            // Summary
            Card(
              margin: EdgeInsets.zero,
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.lg),
                child: Row(
                  children: [
                    Expanded(
                      child: _SummaryStat(
                        label: "Out of stock",
                        value: outOfStock.length.toString(),
                        icon: Icons.cancel_outlined,
                      ),
                    ),
                    Expanded(
                      child: _SummaryStat(
                        label: "Running low",
                        value: lowStock.length.toString(),
                        icon: Icons.warning_amber_rounded,
                      ),
                    ),
                    Expanded(
                      child: _SummaryStat(
                        label: "Alert at",
                        value: "≤ $threshold",
                        icon: Icons.tune,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.xl),

            // Out of stock section
            if (outOfStock.isNotEmpty) ...[
              _SectionHeader(
                title: "Out of stock",
                count: outOfStock.length,
                color: AppColors.danger,
                icon: Icons.cancel_outlined,
              ),
              const SizedBox(height: AppSpacing.sm),
              _TileGroup(products: outOfStock, isOutOfStock: true),
              const SizedBox(height: AppSpacing.xl),
            ],

            // Low stock section
            if (lowStock.isNotEmpty) ...[
              _SectionHeader(
                title: "Running low",
                count: lowStock.length,
                color: AppColors.warning,
                icon: Icons.warning_amber_rounded,
              ),
              const SizedBox(height: AppSpacing.sm),
              _TileGroup(products: lowStock, isOutOfStock: false),
            ],
          ],
        );
      }),
    );
  }
}

class _LowStockTile extends StatelessWidget {
  const _LowStockTile({required this.product, required this.isOutOfStock});
  final ProductModel product;
  final bool isOutOfStock;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final color = isOutOfStock ? AppColors.danger : AppColors.warning;

    final meta = [
      if (product.hasBrand) product.brand,
      product.category,
      Formatters.currency(product.discountedPrice),
    ].join(' · ');

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.md,
        AppSpacing.md,
        AppSpacing.md,
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  product.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyLarge?.copyWith(
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  meta,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: cs.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  isOutOfStock ? "Out of stock" : "${product.stock} left",
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: color,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          OutlinedButton(
            onPressed: () => _quickRestock(context, product),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(0, 36),
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
              textStyle: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
            ),
            child: const Text("Restock"),
          ),
        ],
      ),
    );
  }

  void _quickRestock(BuildContext context, ProductModel product) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(AppSpacing.radiusLg),
        ),
      ),
      builder: (_) => _RestockSheet(product: product),
    );
  }
}

/// Bottom sheet for adding stock to one product: a quantity stepper with
/// quick amounts, and a live "now → after" preview so the result is clear
/// before confirming.
class _RestockSheet extends StatefulWidget {
  const _RestockSheet({required this.product});
  final ProductModel product;

  @override
  State<_RestockSheet> createState() => _RestockSheetState();
}

class _RestockSheetState extends State<_RestockSheet> {
  final _qty = TextEditingController();

  int get _add => int.tryParse(_qty.text.trim()) ?? 0;

  void _set(int v) {
    final clamped = v < 0 ? 0 : v;
    _qty.text = clamped == 0 ? '' : '$clamped';
    _qty.selection = TextSelection.collapsed(offset: _qty.text.length);
    setState(() {});
  }

  void _confirm() {
    final add = _add;
    if (add <= 0) return;
    Get.find<ProductsController>().incrementStock(widget.product.id, add);
    Navigator.of(context).pop();
    Get.snackbar(
      "${widget.product.name} restocked",
      "Added $add. Stock is now ${widget.product.stock + add}.",
      snackPosition: SnackPosition.BOTTOM,
    );
  }

  @override
  void dispose() {
    _qty.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final p = widget.product;
    final add = _add;
    final after = p.stock + add;

    Widget stepButton(IconData icon, VoidCallback? onTap) => SizedBox(
      width: 52,
      height: 52,
      child: OutlinedButton(
        onPressed: onTap,
        style: OutlinedButton.styleFrom(
          padding: EdgeInsets.zero,
          minimumSize: const Size(52, 52),
        ),
        child: Icon(icon),
      ),
    );

    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg,
          AppSpacing.sm,
          AppSpacing.lg,
          AppSpacing.lg,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 36,
                height: 5,
                decoration: BoxDecoration(
                  color: cs.outlineVariant,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            Text("Restock", style: theme.textTheme.titleLarge),
            const SizedBox(height: 2),
            Text(
              [p.name, if (p.hasBrand) p.brand].join(' · '),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: AppSpacing.lg),

            // Now → after
            Container(
              padding: const EdgeInsets.all(AppSpacing.md),
              decoration: BoxDecoration(
                color: AppColors.muted,
                borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: _StockFigure(
                      label: "In stock",
                      value: p.stock,
                      color: p.stock <= 0 ? AppColors.danger : null,
                    ),
                  ),
                  Icon(Icons.arrow_forward_rounded, color: cs.onSurfaceVariant),
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: _StockFigure(
                        label: "After restock",
                        value: after,
                        alignEnd: true,
                        muted: add == 0,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.lg),

            Text("Quantity to add", style: theme.textTheme.titleSmall),
            const SizedBox(height: AppSpacing.sm),
            Row(
              children: [
                stepButton(Icons.remove, add > 0 ? () => _set(add - 1) : null),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: TextField(
                    controller: _qty,
                    autofocus: true,
                    textAlign: TextAlign.center,
                    keyboardType: TextInputType.number,
                    textInputAction: TextInputAction.done,
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontFeatures: AppText.tabular,
                    ),
                    decoration: const InputDecoration(hintText: "0"),
                    onChanged: (_) => setState(() {}),
                    onSubmitted: (_) => _confirm(),
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                stepButton(Icons.add, () => _set(add + 1)),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            Wrap(
              spacing: AppSpacing.sm,
              children: [
                for (final n in const [5, 10, 25, 50])
                  ActionChip(
                    label: Text("+$n"),
                    onPressed: () => _set(add + n),
                  ),
              ],
            ),
            const SizedBox(height: AppSpacing.xl),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text("Cancel"),
                  ),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  flex: 2,
                  child: FilledButton(
                    onPressed: add > 0 ? _confirm : null,
                    child: Text(add > 0 ? "Add $add to stock" : "Add to stock"),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _StockFigure extends StatelessWidget {
  const _StockFigure({
    required this.label,
    required this.value,
    this.color,
    this.alignEnd = false,
    this.muted = false,
  });

  final String label;
  final int value;
  final Color? color;
  final bool alignEnd;
  final bool muted;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: alignEnd
          ? CrossAxisAlignment.end
          : CrossAxisAlignment.start,
      children: [
        Text(label, style: theme.textTheme.bodySmall),
        const SizedBox(height: 2),
        Text(
          "$value",
          style: theme.textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.w700,
            fontFeatures: AppText.tabular,
            color: muted ? AppColors.textTertiary : color,
          ),
        ),
      ],
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({
    required this.title,
    required this.count,
    required this.color,
    required this.icon,
  });

  final String title;
  final int count;
  final Color color;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
      child: Text(
        "$title · $count",
        style: Theme.of(
          context,
        ).textTheme.titleSmall?.copyWith(color: AppColors.textSecondary),
      ),
    );
  }
}

class _SummaryStat extends StatelessWidget {
  const _SummaryStat({
    required this.label,
    required this.value,
    required this.icon,
  });

  final String label;
  final String value;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: theme.textTheme.bodySmall),
        const SizedBox(height: 2),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            value,
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w600,
              fontFeatures: AppText.tabular,
            ),
          ),
        ),
      ],
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.threshold});
  final int threshold;

  @override
  Widget build(BuildContext context) {
    return AppEmptyState(
      icon: Icons.check_circle_outline_rounded,
      title: 'All products are well-stocked',
      subtitle: 'No products below $threshold units',
    );
  }
}

class _TileGroup extends StatelessWidget {
  const _TileGroup({required this.products, required this.isOutOfStock});
  final List<ProductModel> products;
  final bool isOutOfStock;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          for (var i = 0; i < products.length; i++) ...[
            if (i > 0) const Divider(height: 1, indent: AppSpacing.lg),
            _LowStockTile(product: products[i], isOutOfStock: isOutOfStock),
          ],
        ],
      ),
    );
  }
}
