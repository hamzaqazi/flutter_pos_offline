import 'package:ad_shop_pos/app/theme/app_theme.dart';
import 'package:ad_shop_pos/app/widgets/app_widgets.dart';
import 'package:ad_shop_pos/app/utils/formatters.dart';
import 'package:ad_shop_pos/data/models/customer_model.dart';
import 'package:ad_shop_pos/modules/customers/customers_controller.dart';
import 'package:ad_shop_pos/modules/customers/customer_detail_page.dart';
import 'package:ad_shop_pos/modules/customers/customer_form_sheet.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

class CustomersPage extends GetView<CustomersController> {
  const CustomersPage({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: DefaultTextStyle.merge(
          style: const TextStyle(
            fontWeight: FontWeight.w700,
            fontSize: 18,
            letterSpacing: -0.2,
          ),
          child: Text("Customers"),
        ),
        actions: [
          IconButton(
            onPressed: () => _showAddEditDialog(context),
            icon: const Icon(Icons.add_rounded, size: 28),
            color: AppColors.seed,
            tooltip: 'Add customer',
          ),
          const SizedBox(width: AppSpacing.xs),
        ],
      ),
      body: Column(
        children: [
          // Search bar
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
                hintText: "Search name, phone or email",
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: Obx(() {
                  if (controller.searchQuery.value.isEmpty) {
                    return const SizedBox.shrink();
                  }
                  return IconButton(
                    icon: const Icon(Icons.clear, size: 20),
                    onPressed: () => controller.searchQuery.value = '',
                  );
                }),
              ),
              onChanged: (v) => controller.searchQuery.value = v,
            ),
          ),

          // Customer count, and what's owed on credit (tap to filter)
          Obx(() {
            final total = controller.totalCustomers;
            final filtered = controller.filteredCustomers.length;
            final owing = controller.balances;
            final owed = owing.values.fold<double>(0, (a, b) => a + b);
            final owingOnly = controller.owingOnly.value;
            return Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      total == filtered
                          ? "$total customer${total == 1 ? '' : 's'}"
                          : "$filtered of $total customers",
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                  ),
                  if (owing.isNotEmpty || owingOnly)
                    FilterChip(
                      selected: owingOnly,
                      showCheckmark: false,
                      visualDensity: VisualDensity.compact,
                      label: Text(
                        "Owed ${Formatters.currency(owed)}",
                        style: const TextStyle(fontFeatures: AppText.tabular),
                      ),
                      onSelected: (v) => controller.owingOnly.value = v,
                    ),
                ],
              ),
            );
          }),

          // Customer list
          Expanded(
            child: Obx(() {
              final items = controller.filteredCustomers;
              final owing = controller.balances;
              if (items.isEmpty) {
                if (controller.owingOnly.value &&
                    controller.searchQuery.value.isEmpty) {
                  return const AppEmptyState(
                    icon: Icons.check_circle_outline,
                    title: "Nobody owes you",
                    subtitle: "Customers with a credit balance show here.",
                  );
                }
                return _EmptyCustomers(
                  hasCustomers: controller.customers.isNotEmpty,
                );
              }

              return ListView(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.lg,
                  AppSpacing.md,
                  AppSpacing.lg,
                  48, // clears the home indicator
                ),
                children: [
                  Card(
                    margin: EdgeInsets.zero,
                    clipBehavior: Clip.antiAlias,
                    child: Column(
                      children: [
                        for (var i = 0; i < items.length; i++) ...[
                          if (i > 0) const Divider(height: 1, indent: 72),
                          _CustomerTile(
                            customer: items[i],
                            balance: owing[items[i].id] ?? 0,
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              );
            }),
          ),
        ],
      ),
    );
  }

  void _showAddEditDialog(BuildContext context, [CustomerModel? existing]) {
    showCustomerFormSheet(context, existing: existing);
  }
}

class _CustomerTile extends StatelessWidget {
  final CustomerModel customer;
  final double balance;
  const _CustomerTile({required this.customer, this.balance = 0});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    // Count customer's sales

    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        onTap: () => _showDetail(context),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.lg,
            vertical: AppSpacing.md,
          ),
          child: Row(
            children: [
              // Avatar
              _Avatar(name: customer.name, size: 40),
              const SizedBox(width: AppSpacing.md),
              // Info
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      customer.name,
                      style: theme.textTheme.bodyLarge?.copyWith(
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Wrap(
                      spacing: AppSpacing.md,
                      runSpacing: 2,
                      children: [
                        if (customer.hasPhone)
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.phone_outlined,
                                size: 12,
                                color: cs.onSurfaceVariant,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                customer.phone,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: cs.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        if (customer.hasEmail)
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.email_outlined,
                                size: 12,
                                color: cs.onSurfaceVariant,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                customer.email,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: cs.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              if (balance > 0) ...[
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      Formatters.currency(balance),
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: AppColors.warning,
                        fontWeight: FontWeight.w600,
                        fontFeatures: AppText.tabular,
                      ),
                    ),
                    Text(
                      'owes',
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
      ),
    );
  }

  void _showDetail(BuildContext context) {
    Get.to(() => CustomerDetailPage(customerId: customer.id));
  }
}

class _EmptyCustomers extends StatelessWidget {
  final bool hasCustomers;
  const _EmptyCustomers({required this.hasCustomers});

  @override
  Widget build(BuildContext context) {
    return AppEmptyState(
      icon: hasCustomers ? Icons.search_off : Icons.people_outline,
      title: hasCustomers ? 'No matching customers' : 'No customers yet',
      subtitle: hasCustomers
          ? 'Try a different search'
          : 'Add customers to track their purchases',
    );
  }
}

/// Neutral initial avatar: grey disc, ink letter. No brand tint.
class _Avatar extends StatelessWidget {
  const _Avatar({required this.name, required this.size});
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
