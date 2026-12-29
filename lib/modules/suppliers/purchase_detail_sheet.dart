import 'package:ad_shop_pos/app/theme/app_theme.dart';
import 'package:ad_shop_pos/app/utils/formatters.dart';
import 'package:ad_shop_pos/app/widgets/access_guard.dart';
import 'package:ad_shop_pos/data/models/product_model.dart';
import 'package:ad_shop_pos/data/services/access.dart';
import 'package:ad_shop_pos/modules/staff/staff_controller.dart';
import 'package:ad_shop_pos/modules/suppliers/suppliers_controller.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// What came in on one purchase, what it cost and what was paid, with a way
/// to void it.
Future<void> showPurchaseSheet(BuildContext context, String purchaseId) {
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (ctx) => _PurchaseSheet(purchaseId: purchaseId),
  );
}

class _PurchaseSheet extends StatelessWidget {
  const _PurchaseSheet({required this.purchaseId});
  final String purchaseId;

  @override
  Widget build(BuildContext context) {
    final controller = Get.find<SuppliersController>();
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    return Obx(() {
      final p = controller.purchaseById(purchaseId);
      if (p == null) return const SizedBox(height: 120);
      final paid = controller.paidWith(p.id);
      final staff = Get.find<StaffController>();
      final who = p.cashierId.isEmpty
          ? 'Owner'
          : staff.findById(p.cashierId)?.name ?? 'Removed staff';
      TextStyle? muted = theme.textTheme.bodySmall?.copyWith(
        color: cs.onSurfaceVariant,
      );

      return DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.7,
        maxChildSize: 0.95,
        builder: (ctx, scroll) => ListView(
          controller: scroll,
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.xl,
            0,
            AppSpacing.xl,
            AppSpacing.xxl,
          ),
          children: [
            Text(
              p.isVoided ? 'Purchase (voided)' : 'Purchase',
              style: theme.textTheme.titleLarge,
            ),
            const SizedBox(height: 2),
            Text(
              [
                controller.nameOf(p.supplierId),
                Formatters.dateTime(p.date),
                if (p.billNumber.isNotEmpty) 'Bill ${p.billNumber}',
              ].join(' · '),
              style: muted,
            ),
            if (p.isVoided) ...[
              const SizedBox(height: AppSpacing.md),
              Container(
                padding: const EdgeInsets.all(AppSpacing.md),
                decoration: BoxDecoration(
                  color: AppColors.muted,
                  borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                ),
                child: Text(
                  'Voided by ${p.voidedBy} on '
                  '${Formatters.dateTime(p.voidedAt!)}'
                  '${p.voidReason.isEmpty ? '' : ' · ${p.voidReason}'}. '
                  'Its stock was taken back out and it no longer counts '
                  'towards what you owe.',
                  style: theme.textTheme.bodySmall,
                ),
              ),
            ],
            const SizedBox(height: AppSpacing.lg),
            Card(
              margin: EdgeInsets.zero,
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  for (var i = 0; i < p.items.length; i++) ...[
                    if (i > 0) const Divider(height: 1, indent: AppSpacing.lg),
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.lg,
                        vertical: AppSpacing.md,
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  p.items[i].name,
                                  style: theme.textTheme.bodyLarge,
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '${p.items[i].quantity} × '
                                  '${Formatters.currency(p.items[i].unitCost)}',
                                  style: muted,
                                ),
                              ],
                            ),
                          ),
                          Text(
                            Formatters.currency(p.items[i].total),
                            style: theme.textTheme.bodyLarge?.copyWith(
                              fontFeatures: AppText.tabular,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const Divider(height: 1),
                  _Line('Total', Formatters.currency(p.total), bold: true),
                  if (!p.isVoided) ...[
                    _Line('Paid at the time', Formatters.currency(paid)),
                    if (p.total - paid > 0.005)
                      _Line(
                        'Put on credit',
                        Formatters.currency(p.total - paid),
                        color: AppColors.warning,
                      ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            Text(
              ['Recorded by $who', if (p.note.isNotEmpty) p.note].join(' · '),
              style: muted,
            ),
            if (!p.isVoided) ...[
              const SizedBox(height: AppSpacing.xl),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.danger,
                ),
                onPressed: () => _void(context, p.id),
                icon: const Icon(Icons.block_rounded, size: 18),
                label: const Text('Void purchase'),
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                'For a purchase recorded by mistake: takes its stock back '
                'out, puts back the old cost price and removes what was '
                'paid with it.',
                style: muted,
                textAlign: TextAlign.center,
              ),
            ],
          ],
        ),
      );
    });
  }

  Future<void> _void(BuildContext context, String id) async {
    final reason = TextEditingController();
    final ok = await Get.dialog<bool>(
      AlertDialog(
        title: const Text('Void this purchase?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Its stock is taken back out and it stops counting towards '
              'what you owe. It stays in the list, marked voided.',
            ),
            const SizedBox(height: AppSpacing.md),
            TextField(
              controller: reason,
              autofocus: true,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Reason',
                hintText: 'e.g. entered twice',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Get.back(result: false),
            child: const Text('Cancel'),
          ),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: AppColors.danger),
            onPressed: () => Get.back(result: true),
            child: const Text('Void'),
          ),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    if (!await ensureAccess(context, Perm.purchases)) return;
    Get.find<SuppliersController>().voidPurchase(id, reason.text);
  }
}

class _Line extends StatelessWidget {
  const _Line(this.label, this.value, {this.bold = false, this.color});
  final String label;
  final String value;
  final bool bold;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style = theme.textTheme.bodyLarge?.copyWith(
      fontWeight: bold ? FontWeight.w600 : null,
      color: color,
      fontFeatures: AppText.tabular,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.lg,
        vertical: AppSpacing.sm + 2,
      ),
      child: Row(
        children: [
          Expanded(child: Text(label, style: style)),
          Text(value, style: style),
        ],
      ),
    );
  }
}

/// Every price paid for [product], newest first, with who it came from.
Future<void> showCostHistorySheet(BuildContext context, ProductModel product) {
  final controller = Get.find<SuppliersController>();
  final history = controller.costHistory(product.id);
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (ctx) {
      final theme = Theme.of(ctx);
      final cs = theme.colorScheme;
      final muted = theme.textTheme.bodySmall?.copyWith(
        color: cs.onSurfaceVariant,
      );
      return DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.6,
        maxChildSize: 0.95,
        builder: (ctx, scroll) => ListView(
          controller: scroll,
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.xl,
            0,
            AppSpacing.xl,
            AppSpacing.xxl,
          ),
          children: [
            Text('Cost history', style: theme.textTheme.titleLarge),
            const SizedBox(height: 2),
            Text(
              '${product.name} · cost now '
              '${Formatters.currency(product.purchasePrice)}',
              style: muted,
            ),
            const SizedBox(height: AppSpacing.lg),
            if (history.isEmpty)
              Text(
                'No purchases recorded for this product yet. Use Stock in '
                'on a supplier to record what you pay.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: cs.onSurfaceVariant,
                ),
              )
            else
              Card(
                margin: EdgeInsets.zero,
                clipBehavior: Clip.antiAlias,
                child: Column(
                  children: [
                    for (var i = 0; i < history.length; i++) ...[
                      if (i > 0)
                        const Divider(height: 1, indent: AppSpacing.lg),
                      Builder(
                        builder: (_) {
                          final h = history[i];
                          // The next older price, to show a rise or a drop.
                          final older = i + 1 < history.length
                              ? history[i + 1].unitCost
                              : null;
                          final change = older == null || older == 0
                              ? null
                              : (h.unitCost - older) / older * 100;
                          return ListTile(
                            title: Text(
                              Formatters.currency(h.unitCost),
                              style: const TextStyle(
                                fontFeatures: AppText.tabular,
                              ),
                            ),
                            subtitle: Text(
                              '${controller.nameOf(h.supplierId)} · '
                              '${h.quantity} bought · '
                              '${Formatters.dateShort(h.date)}',
                            ),
                            trailing: change == null || change.abs() < 0.05
                                ? null
                                : Text(
                                    '${change > 0 ? '+' : '−'}'
                                    '${change.abs().toStringAsFixed(1)}%',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w600,
                                      color: change > 0
                                          ? AppColors.warning
                                          : AppColors.success,
                                    ),
                                  ),
                          );
                        },
                      ),
                    ],
                  ],
                ),
              ),
          ],
        ),
      );
    },
  );
}
