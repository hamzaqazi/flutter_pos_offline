import 'package:ad_shop_pos/app/theme/app_theme.dart';
import 'package:ad_shop_pos/app/utils/formatters.dart';
import 'package:ad_shop_pos/app/utils/launcher.dart';
import 'package:ad_shop_pos/app/widgets/access_guard.dart';
import 'package:ad_shop_pos/data/models/supplier_model.dart';
import 'package:ad_shop_pos/data/services/access.dart';
import 'package:ad_shop_pos/data/services/license_service.dart';
import 'package:ad_shop_pos/data/services/supplier_ledger.dart';
import 'package:ad_shop_pos/modules/suppliers/purchase_detail_sheet.dart';
import 'package:ad_shop_pos/modules/suppliers/purchase_form_page.dart';
import 'package:ad_shop_pos/modules/suppliers/supplier_sheets.dart';
import 'package:ad_shop_pos/modules/suppliers/suppliers_controller.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// One supplier: what the shop owes them, every purchase and payment, and
/// their details.
class SupplierDetailPage extends StatelessWidget {
  const SupplierDetailPage({super.key, required this.supplierId});

  final String supplierId;

  @override
  Widget build(BuildContext context) {
    final controller = Get.find<SuppliersController>();
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    return Obx(() {
      LicenseService.revision.value;
      final supplier = controller.findById(supplierId);
      if (supplier == null) return Scaffold(appBar: AppBar());
      final owed = controller.balanceOf(supplierId);
      final ledger = controller.ledgerFor(supplierId);
      final bought = controller.purchases
          .where((p) => p.supplierId == supplierId && !p.isVoided)
          .toList();
      final boughtTotal = bought.fold<double>(0, (a, p) => a + p.total);
      final voided =
          controller.purchases
              .where((p) => p.supplierId == supplierId && p.isVoided)
              .toList()
            ..sort((a, b) => b.date.compareTo(a.date));
      final canBuy = LicenseService.isPremium;

      return Scaffold(
        appBar: AppBar(
          title: Text(supplier.name),
          actions: [
            IconButton(
              tooltip: 'Edit supplier',
              icon: const Icon(Icons.edit_outlined),
              onPressed: () =>
                  showSupplierFormSheet(context, existing: supplier),
            ),
            PopupMenuButton<String>(
              tooltip: 'More',
              onSelected: (v) {
                if (v == 'delete') _confirmDelete(context, supplier, owed);
              },
              itemBuilder: (_) => [
                PopupMenuItem(
                  value: 'delete',
                  child: Text(
                    'Delete supplier',
                    style: TextStyle(color: AppColors.danger),
                  ),
                ),
              ],
            ),
          ],
        ),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            AppSpacing.sm,
            AppSpacing.lg,
            48,
          ),
          children: [
            // ── Balance ──
            Card(
              margin: EdgeInsets.zero,
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.lg),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      owed > 0 ? 'You owe' : 'Balance',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      owed > 0 ? Formatters.currency(owed) : 'Nothing owed',
                      style: theme.textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        fontFeatures: AppText.tabular,
                        color: owed > 0 ? AppColors.warning : null,
                      ),
                    ),
                    if (owed > 0 || canBuy) ...[
                      const SizedBox(height: AppSpacing.md),
                      Row(
                        children: [
                          if (canBuy)
                            Expanded(
                              child: FilledButton.icon(
                                onPressed: () => _stockIn(context),
                                icon: const Icon(
                                  Icons.local_shipping_outlined,
                                  size: 18,
                                ),
                                label: const Text(
                                  'Stock in',
                                  maxLines: 1,
                                  softWrap: false,
                                ),
                              ),
                            ),
                          if (canBuy && owed > 0)
                            const SizedBox(width: AppSpacing.sm),
                          if (owed > 0)
                            Expanded(
                              child: canBuy
                                  ? OutlinedButton(
                                      onPressed: () => _pay(context, supplier),
                                      child: const Text(
                                        'Pay supplier',
                                        maxLines: 1,
                                        softWrap: false,
                                      ),
                                    )
                                  : FilledButton(
                                      onPressed: () => _pay(context, supplier),
                                      child: const Text('Pay supplier'),
                                    ),
                            ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ),

            // ── Account ──
            const _SectionLabel('Purchases and payments'),
            Card(
              margin: EdgeInsets.zero,
              clipBehavior: Clip.antiAlias,
              child: ledger.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.all(AppSpacing.lg),
                      child: Text(
                        'Stock you buy from ${supplier.name} and what you '
                        'pay them show here.',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                    )
                  : Column(
                      children: [
                        for (var i = 0; i < ledger.length; i++) ...[
                          if (i > 0) const Divider(height: 1, indent: 52),
                          _EntryRow(entry: ledger[i]),
                        ],
                      ],
                    ),
            ),
            if (ledger.any((e) => !e.isPurchase))
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.lg,
                  AppSpacing.sm,
                  AppSpacing.lg,
                  0,
                ),
                child: Text(
                  'Tap a purchase to see what came in. Press and hold a '
                  'payment to remove it if it was recorded by mistake.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: cs.onSurfaceVariant,
                  ),
                ),
              ),

            if (voided.isNotEmpty) ...[
              const _SectionLabel('Voided purchases'),
              Card(
                margin: EdgeInsets.zero,
                clipBehavior: Clip.antiAlias,
                child: Column(
                  children: [
                    for (var i = 0; i < voided.length; i++) ...[
                      if (i > 0) const Divider(height: 1, indent: 52),
                      ListTile(
                        leading: Icon(
                          Icons.block_rounded,
                          color: cs.onSurfaceVariant,
                        ),
                        title: Text(
                          Formatters.currency(voided[i].total),
                          style: const TextStyle(
                            decoration: TextDecoration.lineThrough,
                          ),
                        ),
                        subtitle: Text(
                          [
                            Formatters.dateTime(voided[i].date),
                            if (voided[i].voidReason.isNotEmpty)
                              voided[i].voidReason,
                          ].join(' · '),
                        ),
                        onTap: () => showPurchaseSheet(context, voided[i].id),
                      ),
                    ],
                  ],
                ),
              ),
            ],

            // ── Details ──
            const _SectionLabel('Details'),
            Card(
              margin: EdgeInsets.zero,
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  _InfoTile('Total bought', Formatters.currency(boughtTotal)),
                  if (bought.isNotEmpty) ...[
                    const Divider(height: 1, indent: AppSpacing.lg),
                    _InfoTile(
                      'Last purchase',
                      Formatters.dateShort(
                        bought
                            .map((p) => p.date)
                            .reduce((a, b) => a.isAfter(b) ? a : b),
                      ),
                    ),
                  ],
                  if (supplier.company.isNotEmpty) ...[
                    const Divider(height: 1, indent: AppSpacing.lg),
                    _InfoTile('Company', supplier.company),
                  ],
                  if (supplier.hasPhone) ...[
                    const Divider(height: 1, indent: AppSpacing.lg),
                    _InfoTile(
                      'Phone',
                      supplier.phone,
                      onTap: Launcher.whatsAppNumber(supplier.phone).isEmpty
                          ? null
                          : () => Launcher.openWhatsApp(
                              Launcher.whatsAppNumber(supplier.phone),
                              'Assalam o Alaikum ${supplier.name}, ',
                            ),
                    ),
                  ],
                  if (supplier.note.isNotEmpty) ...[
                    const Divider(height: 1, indent: AppSpacing.lg),
                    _InfoTile('Note', supplier.note),
                  ],
                  const Divider(height: 1, indent: AppSpacing.lg),
                  _InfoTile(
                    'Supplier since',
                    Formatters.dateShort(supplier.createdAt),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    });
  }

  Future<void> _stockIn(BuildContext context) async {
    if (!await ensureAccess(context, Perm.purchases)) return;
    Get.to(() => PurchaseFormPage(supplierId: supplierId));
  }

  Future<void> _pay(BuildContext context, SupplierModel supplier) async {
    if (!await ensureAccess(context, Perm.purchases)) return;
    if (!context.mounted) return;
    showPaySupplierSheet(context, supplier);
  }

  void _confirmDelete(
    BuildContext context,
    SupplierModel supplier,
    double owed,
  ) {
    if (owed > 0) {
      Get.dialog(
        AlertDialog(
          title: const Text("Can't delete yet"),
          content: Text(
            'You still owe ${supplier.name} ${Formatters.currency(owed)}. '
            'Record the payment first, so the debt isn\'t lost from your '
            'records.',
          ),
          actions: [TextButton(onPressed: Get.back, child: const Text('OK'))],
        ),
      );
      return;
    }
    Get.dialog(
      AlertDialog(
        title: const Text('Delete supplier?'),
        content: Text(
          '${supplier.name} will be removed. Their purchases stay in your '
          'records and in each product\'s cost history.',
        ),
        actions: [
          TextButton(onPressed: Get.back, child: const Text('Cancel')),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: AppColors.danger),
            onPressed: () async {
              if (!await ensureAccess(context, Perm.deleteRecords)) return;
              Get.find<SuppliersController>().deleteSupplier(supplier.id);
              Get.back(); // dialog
              Get.back(); // page
            },
            child: const Text('Delete'),
          ),
        ],
      ),
    );
  }
}

class _EntryRow extends StatelessWidget {
  const _EntryRow({required this.entry});
  final SupplierEntry entry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final controller = Get.find<SuppliersController>();
    final purchase = entry.isPurchase
        ? controller.purchaseById(entry.refId)
        : null;
    final title = entry.isPurchase
        ? 'Stock bought${purchase == null ? '' : ' · ${purchase.units} ${purchase.units == 1 ? 'unit' : 'units'}'}'
        : 'Paid';
    final subtitle = [
      Formatters.dateTime(entry.date),
      if (entry.detail.isNotEmpty) entry.detail,
    ].join(' · ');
    final owesMore = entry.amount > 0;

    return InkWell(
      onTap: entry.isPurchase
          ? () => showPurchaseSheet(context, entry.refId)
          : null,
      onLongPress: entry.isPurchase ? null : () => _confirmRemove(context),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.lg,
          vertical: AppSpacing.md,
        ),
        child: Row(
          children: [
            Icon(
              entry.isPurchase
                  ? Icons.local_shipping_outlined
                  : Icons.payments_outlined,
              size: 22,
              color: cs.onSurfaceVariant,
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: theme.textTheme.bodyLarge),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: cs.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: AppSpacing.md),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  '${owesMore ? '+' : '−'}${Formatters.currency(entry.amount.abs())}',
                  style: theme.textTheme.bodyLarge?.copyWith(
                    fontWeight: FontWeight.w600,
                    fontFeatures: AppText.tabular,
                    color: owesMore ? AppColors.warning : AppColors.success,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Owed ${Formatters.currency(entry.balanceAfter < SupplierLedger.epsilon ? 0 : entry.balanceAfter)}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: cs.onSurfaceVariant,
                    fontFeatures: AppText.tabular,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  void _confirmRemove(BuildContext context) {
    Get.dialog(
      AlertDialog(
        title: const Text('Remove this payment?'),
        content: Text(
          'Only if it was recorded by mistake. '
          '${Formatters.currency(entry.amount.abs())} goes back onto what '
          'you owe.',
        ),
        actions: [
          TextButton(onPressed: Get.back, child: const Text('Cancel')),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: AppColors.danger),
            onPressed: () async {
              if (!await ensureAccess(Get.context!, Perm.deleteRecords)) {
                return;
              }
              Get.find<SuppliersController>().deletePayment(entry.refId);
              Get.back();
            },
            child: const Text('Remove'),
          ),
        ],
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.xl,
        AppSpacing.lg,
        AppSpacing.sm,
      ),
      child: Text(
        text,
        style: theme.textTheme.bodySmall?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class _InfoTile extends StatelessWidget {
  const _InfoTile(this.label, this.value, {this.onTap});
  final String label;
  final String value;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.lg,
          vertical: AppSpacing.md,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: theme.textTheme.bodyMedium),
            const SizedBox(width: AppSpacing.lg),
            Expanded(
              child: Text(
                value,
                textAlign: TextAlign.end,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: onTap == null
                      ? theme.colorScheme.onSurfaceVariant
                      : AppColors.seed,
                  fontFeatures: AppText.tabular,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
