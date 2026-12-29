import 'package:ad_shop_pos/app/widgets/access_guard.dart';
import 'package:ad_shop_pos/data/services/access.dart';
import 'package:ad_shop_pos/app/theme/app_theme.dart';
import 'package:ad_shop_pos/app/utils/formatters.dart';
import 'package:ad_shop_pos/app/widgets/app_widgets.dart';
import 'package:ad_shop_pos/app/widgets/premium_gate.dart';
import 'package:ad_shop_pos/data/models/supplier_model.dart';
import 'package:ad_shop_pos/data/services/license_service.dart';
import 'package:ad_shop_pos/modules/suppliers/purchase_form_page.dart';
import 'package:ad_shop_pos/modules/suppliers/supplier_detail_page.dart';
import 'package:ad_shop_pos/modules/suppliers/supplier_sheets.dart';
import 'package:ad_shop_pos/modules/suppliers/suppliers_controller.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// Everyone the shop buys from, with what it owes each of them.
class SuppliersPage extends GetView<SuppliersController> {
  const SuppliersPage({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Suppliers'),
        actions: [
          Obx(() {
            LicenseService.revision.value;
            if (!LicenseService.isPremium) return const SizedBox.shrink();
            return IconButton(
              onPressed: () => showSupplierFormSheet(context),
              icon: const Icon(Icons.add_rounded, size: 28),
              color: AppColors.seed,
              tooltip: 'Add supplier',
            );
          }),
          const SizedBox(width: AppSpacing.xs),
        ],
      ),
      // Money already owed can be paid on any plan; buying needs Premium.
      body: Obx(() {
        LicenseService.revision.value;
        if (!LicenseService.isPremium && controller.suppliers.isEmpty) {
          return const PremiumGate(
            feature: 'Suppliers & purchases',
            child: SizedBox.shrink(),
          );
        }
        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.lg,
                AppSpacing.sm,
                AppSpacing.lg,
                AppSpacing.sm,
              ),
              child: TextField(
                textAlignVertical: TextAlignVertical.center,
                decoration: InputDecoration(
                  hintText: 'Search name, company or phone',
                  prefixIcon: const Icon(Icons.search_rounded),
                  suffixIcon: controller.searchQuery.value.isEmpty
                      ? null
                      : IconButton(
                          icon: const Icon(Icons.clear, size: 20),
                          onPressed: () => controller.searchQuery.value = '',
                        ),
                ),
                onChanged: (v) => controller.searchQuery.value = v,
              ),
            ),
            _CountRow(controller: controller),
            Expanded(child: _list(context, theme, cs)),
          ],
        );
      }),
      floatingActionButton: Obx(() {
        LicenseService.revision.value;
        if (!LicenseService.isPremium || controller.suppliers.isEmpty) {
          return const SizedBox.shrink();
        }
        return FloatingActionButton.extended(
          onPressed: () async {
            if (!await ensureAccess(context, Perm.purchases)) return;
            Get.to(() => const PurchaseFormPage());
          },
          icon: const Icon(Icons.local_shipping_outlined),
          label: const Text('Stock in'),
        );
      }),
    );
  }

  Widget _list(BuildContext context, ThemeData theme, ColorScheme cs) {
    final items = controller.filteredSuppliers;
    final owed = controller.balances;
    if (items.isEmpty) {
      if (controller.suppliers.isEmpty) {
        return AppEmptyState(
          icon: Icons.local_shipping_outlined,
          title: 'No suppliers yet',
          subtitle:
              'Add the people you buy stock from. Record what you buy and '
              'the app keeps your stock, costs and what you owe up to date.',
          actionLabel: LicenseService.isPremium ? 'Add supplier' : null,
          onAction: LicenseService.isPremium
              ? () => showSupplierFormSheet(context)
              : null,
        );
      }
      if (controller.owingOnly.value && controller.searchQuery.value.isEmpty) {
        return const AppEmptyState(
          icon: Icons.check_circle_outline,
          title: 'You owe nobody',
          subtitle: 'Suppliers you owe money show here.',
        );
      }
      return const AppEmptyState(
        icon: Icons.search_off,
        title: 'No matching suppliers',
        subtitle: 'Try a different search',
      );
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.md,
        AppSpacing.lg,
        120, // clears the button
      ),
      children: [
        Card(
          margin: EdgeInsets.zero,
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              for (var i = 0; i < items.length; i++) ...[
                if (i > 0) const Divider(height: 1, indent: 72),
                _SupplierTile(supplier: items[i], owed: owed[items[i].id] ?? 0),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _CountRow extends StatelessWidget {
  const _CountRow({required this.controller});
  final SuppliersController controller;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final total = controller.suppliers.length;
    final shown = controller.filteredSuppliers.length;
    final owed = controller.totalOwed;
    final owingOnly = controller.owingOnly.value;
    if (total == 0) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
      child: Row(
        children: [
          Expanded(
            child: Text(
              total == shown
                  ? '$total supplier${total == 1 ? '' : 's'}'
                  : '$shown of $total suppliers',
              style: theme.textTheme.bodySmall?.copyWith(
                color: cs.onSurfaceVariant,
              ),
            ),
          ),
          if (owed > 0 || owingOnly)
            FilterChip(
              selected: owingOnly,
              showCheckmark: false,
              visualDensity: VisualDensity.compact,
              selectedColor: cs.secondary,
              labelStyle: TextStyle(
                color: owingOnly ? cs.onSecondary : cs.onSurface,
                fontFeatures: AppText.tabular,
              ),
              side: BorderSide(
                color: owingOnly ? cs.secondary : cs.outlineVariant,
              ),
              label: Text('You owe ${Formatters.currency(owed)}'),
              onSelected: (v) => controller.owingOnly.value = v,
            ),
        ],
      ),
    );
  }
}

class _SupplierTile extends StatelessWidget {
  const _SupplierTile({required this.supplier, required this.owed});
  final SupplierModel supplier;
  final double owed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final sub = [
      if (supplier.company.isNotEmpty) supplier.company,
      if (supplier.hasPhone) supplier.phone,
    ].join(' · ');
    return InkWell(
      onTap: () => Get.to(() => SupplierDetailPage(supplierId: supplier.id)),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.lg,
          vertical: AppSpacing.md,
        ),
        child: Row(
          children: [
            SupplierAvatar(name: supplier.name, size: 40),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    supplier.name,
                    style: theme.textTheme.bodyLarge?.copyWith(
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  if (sub.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      sub,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (owed > 0) ...[
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    Formatters.currency(owed),
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: AppColors.warning,
                      fontWeight: FontWeight.w600,
                      fontFeatures: AppText.tabular,
                    ),
                  ),
                  Text(
                    'you owe',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: cs.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
              const SizedBox(width: AppSpacing.xs),
            ],
            Icon(Icons.chevron_right, color: cs.onSurfaceVariant, size: 20),
          ],
        ),
      ),
    );
  }
}

/// Neutral initial avatar: grey disc, ink letter.
class SupplierAvatar extends StatelessWidget {
  const SupplierAvatar({super.key, required this.name, required this.size});
  final String name;
  final double size;

  @override
  Widget build(BuildContext context) {
    final letter = name.trim().isNotEmpty ? name.trim()[0].toUpperCase() : '?';
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: AppColors.muted, shape: BoxShape.circle),
      child: Text(
        letter,
        style: TextStyle(
          color: AppColors.textSecondary,
          fontSize: size * 0.4,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
