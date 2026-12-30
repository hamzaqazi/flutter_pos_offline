import 'package:ad_shop_pos/data/models/order_type.dart';
import 'package:ad_shop_pos/modules/sales/sale_actions.dart';
import 'package:ad_shop_pos/app/widgets/access_guard.dart';
import 'package:ad_shop_pos/data/services/access.dart';
import 'package:ad_shop_pos/app/shell/app_shell_app_bar.dart';
import 'package:ad_shop_pos/app/theme/app_theme.dart';
import 'package:ad_shop_pos/app/widgets/app_widgets.dart';
import 'package:ad_shop_pos/app/utils/formatters.dart';
import 'package:ad_shop_pos/modules/customers/customers_controller.dart';
import 'package:ad_shop_pos/modules/returns/return_dialog.dart';
import 'package:ad_shop_pos/modules/returns/returns_controller.dart';
import 'package:flutter/material.dart';
import 'package:ad_shop_pos/data/services/license_service.dart';
import 'package:ad_shop_pos/data/services/order_totals.dart';
import 'package:ad_shop_pos/app/utils/launcher.dart';
import 'package:get/get.dart';

import 'package:ad_shop_pos/data/models/sale_model.dart';
import 'package:ad_shop_pos/data/models/payment_model.dart';
import 'package:ad_shop_pos/data/services/payments.dart';
import 'package:ad_shop_pos/data/services/settings_service.dart';

import 'sales_controller.dart';
import 'sales_search_field.dart';
import '../invoice/invoice_preview_page.dart';

class SalesHistoryPage extends GetView<SalesController> {
  const SalesHistoryPage({super.key});

  static const _filters = ['All', 'Today', 'This Week', 'This Month', 'Custom'];
  static const _filterLabels = {
    'All': 'All',
    'Today': 'Today',
    'This Week': 'This week',
    'This Month': 'This month',
    'Custom': 'Custom…',
  };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    return Scaffold(
      appBar: AppShellAppBar(
        title: const Text("Sales"),
        helpTopicId: 'sales-history',
      ),
      body: Obx(() {
        if (controller.sales.isEmpty) return _EmptySales();

        return LayoutBuilder(
          builder: (context, constraints) {
            final gutter = constraints.maxWidth >= 600
                ? AppSpacing.xxl
                : AppSpacing.lg;

            return Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 900),
                child: Column(
                  children: [
                    // ---------- Search ----------
                    // The field owns its own text controller — see SalesSearchField.
                    SalesSearchField(query: controller.searchQuery),
                    const SizedBox(height: AppSpacing.sm),

                    // ---------- Period filter ----------
                    SizedBox(
                      height: 40,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        padding: EdgeInsets.symmetric(horizontal: gutter),
                        itemCount: _filters.length + 1,
                        separatorBuilder: (_, __) =>
                            const SizedBox(width: AppSpacing.sm),
                        itemBuilder: (_, i) => i < _filters.length
                            ? _filterChip(context, _filters[i])
                            : _methodChip(context),
                      ),
                    ),

                    // ---------- List ----------
                    Expanded(
                      child: Obx(() {
                        final sales = controller.filteredSales;
                        final returnsCtrl = Get.find<ReturnsController>();
                        // Subscribe here: per-row reads below happen during
                        // layout and would not otherwise be tracked.
                        returnsCtrl.returns.length;

                        final children = <Widget>[
                          _Summary(sales: sales, returnsCtrl: returnsCtrl),
                          _activeFilterRow(theme, cs, sales.length),
                        ];

                        if (sales.isEmpty) {
                          children.add(
                            const Padding(
                              padding: EdgeInsets.only(top: AppSpacing.huge),
                              child: AppEmptyState(
                                icon: Icons.search_off_rounded,
                                title: 'No matching sales',
                                subtitle: 'Try another search or period.',
                              ),
                            ),
                          );
                        }

                        // Group by calendar day (sales arrive newest first).
                        DateTime? currentDay;
                        var group = <Widget>[];
                        void flush() {
                          if (group.isEmpty) return;
                          children.add(
                            Card(
                              clipBehavior: Clip.antiAlias,
                              child: Column(children: group),
                            ),
                          );
                          group = <Widget>[];
                        }

                        for (final sale in sales) {
                          final day = DateTime(
                            sale.date.year,
                            sale.date.month,
                            sale.date.day,
                          );
                          if (day != currentDay) {
                            flush();
                            currentDay = day;
                            final daySales = sales.where(
                              (x) =>
                                  x.date.year == day.year &&
                                  x.date.month == day.month &&
                                  x.date.day == day.day,
                            );
                            final dayTotal = daySales
                                .where((x) => !x.isVoided)
                                .fold<double>(0, (sum, x) => sum + x.total);
                            children.add(
                              _DayHeader(
                                label: _dayLabel(day),
                                total: Formatters.currency(dayTotal),
                              ),
                            );
                          } else {
                            group.add(
                              const Divider(
                                height: 0.5,
                                thickness: 0.5,
                                indent: 16,
                              ),
                            );
                          }
                          group.add(
                            _SaleRow(
                              sale: sale,
                              returnsCtrl: returnsCtrl,
                              onReturn: () async {
                                if (sale.isVoided) return;
                                if (!LicenseService.isPremium) {
                                  _showUpgradeDialog(context);
                                  return;
                                }
                                if (!await ensureAccess(context, Perm.refund)) {
                                  return;
                                }
                                showReturnDialog(sale);
                              },
                            ),
                          );
                        }
                        flush();

                        return ListView(
                          padding: EdgeInsets.fromLTRB(
                            gutter,
                            AppSpacing.md,
                            gutter,
                            AppSpacing.navClearance,
                          ),
                          children: children,
                        );
                      }),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      }),
    );
  }

  Widget _filterChip(BuildContext context, String filter) {
    return Obx(() {
      final selected = controller.dateFilter.value == filter;
      final cs = Theme.of(context).colorScheme;
      return ChoiceChip(
        label: Text(_filterLabels[filter] ?? filter),
        selected: selected,
        selectedColor: cs.secondary,
        labelStyle: TextStyle(
          color: selected ? cs.onSecondary : cs.onSurface,
          fontWeight: FontWeight.w500,
        ),
        side: BorderSide(color: selected ? cs.secondary : cs.outlineVariant),
        onSelected: (_) async {
          if (filter == 'Custom') {
            final picked = await showDateRangePicker(
              context: Get.context!,
              firstDate: DateTime(2020),
              lastDate: DateTime.now(),
              initialDateRange:
                  controller.customStartDate != null &&
                      controller.customEndDate != null
                  ? DateTimeRange(
                      start: controller.customStartDate!,
                      end: controller.customEndDate!,
                    )
                  : null,
            );
            if (picked != null) {
              controller.customStartDate = picked.start;
              controller.customEndDate = picked.end;
              controller.dateFilter.value = 'Custom';
            }
          } else {
            controller.dateFilter.value = filter;
          }
        },
      );
    });
  }

  /// "Paid by" filter: hidden for a cash-only shop unless one is set.
  Widget _methodChip(BuildContext context) {
    return Obx(() {
      final current = controller.methodFilter.value;
      final offered = SettingsService.getSettings().paymentMethods;
      if (current == null && offered.isEmpty) return const SizedBox.shrink();
      final cs = Theme.of(context).colorScheme;
      final selected = current != null;
      return MenuAnchor(
        menuChildren: [
          MenuItemButton(
            onPressed: () => controller.methodFilter.value = null,
            child: const Text('Any way of paying'),
          ),
          for (final m in PaymentMethod.values)
            MenuItemButton(
              leadingIcon: Icon(m.icon, size: 20),
              onPressed: () => controller.methodFilter.value = m,
              child: Text(m.label),
            ),
        ],
        builder: (context, menu, _) => ChoiceChip(
          label: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(selected ? 'Paid by ${current.short}' : 'Paid by'),
              Icon(
                Icons.arrow_drop_down_rounded,
                size: 20,
                color: selected ? cs.onSecondary : cs.onSurfaceVariant,
              ),
            ],
          ),
          selected: selected,
          showCheckmark: false,
          selectedColor: cs.secondary,
          labelStyle: TextStyle(
            color: selected ? cs.onSecondary : cs.onSurface,
            fontWeight: FontWeight.w500,
          ),
          side: BorderSide(color: selected ? cs.secondary : cs.outlineVariant),
          onSelected: (_) => menu.isOpen ? menu.close() : menu.open(),
        ),
      );
    });
  }

  Widget _activeFilterRow(ThemeData theme, ColorScheme cs, int count) {
    final hasFilter =
        controller.methodFilter.value != null ||
        controller.dateFilter.value != 'All' ||
        controller.searchQuery.value.isNotEmpty;
    if (!hasFilter) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.xs),
      child: Row(
        children: [
          Text(
            "$count result${count == 1 ? '' : 's'}",
            style: theme.textTheme.bodySmall,
          ),
          const Spacer(),
          TextButton(
            onPressed: () => controller.clearFilters(),
            child: const Text("Clear filters"),
          ),
        ],
      ),
    );
  }

  static String _dayLabel(DateTime day) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final diff = today.difference(day).inDays;
    if (diff == 0) return 'Today';
    if (diff == 1) return 'Yesterday';
    const wd = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    const mo = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    final base = '${wd[day.weekday - 1]} ${day.day} ${mo[day.month - 1]}';
    return day.year == now.year ? base : '$base ${day.year}';
  }
}

/// Totals for whatever the filters currently show.
class _Summary extends StatelessWidget {
  const _Summary({required this.sales, required this.returnsCtrl});

  final List<SaleModel> sales;
  final ReturnsController returnsCtrl;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // Voided sales don't count.
    final sales = this.sales.where((s) => !s.isVoided).toList();

    final saleIds = sales.map((s) => s.id).toSet();
    final filteredReturns = returnsCtrl.returns
        .where((r) => saleIds.contains(r.saleId))
        .toList();
    final totalRefundAmount = filteredReturns.fold<double>(
      0,
      (sum, r) => sum + r.refundAmount,
    );
    final totalProfitReversed = filteredReturns.fold<double>(
      0,
      (sum, r) => sum + r.refundProfit,
    );
    final totalRevenue =
        sales.fold<double>(0, (sum, s) => sum + s.total) - totalRefundAmount;
    final totalProfit =
        sales.fold<double>(0, (sum, s) => sum + s.profit) - totalProfitReversed;
    final totalDiscount = sales.fold<double>(0, (sum, s) => sum + s.discount);

    Widget figure(String label, String value, {Color? color}) => Expanded(
      child: Padding(
        padding: const EdgeInsets.only(right: AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: theme.textTheme.bodySmall),
            const SizedBox(height: 2),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                value,
                style: theme.textTheme.titleMedium?.copyWith(
                  color: color,
                  fontFeatures: AppText.tabular,
                ),
              ),
            ),
          ],
        ),
      ),
    );

    final notes = [
      if (totalRefundAmount > 0)
        'Refunds ${Formatters.currency(totalRefundAmount)}',
      if (totalDiscount > 0) 'Discounts ${Formatters.currency(totalDiscount)}',
    ];

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Revenue', style: theme.textTheme.bodySmall),
            const SizedBox(height: 2),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                Formatters.currency(totalRevenue),
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  fontFeatures: AppText.tabular,
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            Row(
              children: [
                // Profit is for people who may see reports.
                if (Access.can(Perm.viewReports))
                  figure(
                    totalProfitReversed > 0 ? 'Net profit' : 'Profit',
                    Formatters.currency(totalProfit),
                    color: totalProfit < 0 ? AppColors.danger : null,
                  ),
                figure('Sales', '${sales.length}'),
              ],
            ),
            if (notes.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.md),
              Text(notes.join('  ·  '), style: theme.textTheme.bodySmall),
            ],
          ],
        ),
      ),
    );
  }
}

class _DayHeader extends StatelessWidget {
  const _DayHeader({required this.label, required this.total});
  final String label;
  final String total;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.xs,
        AppSpacing.xl,
        AppSpacing.xs,
        AppSpacing.sm,
      ),
      child: Row(
        children: [
          Expanded(child: Text(label, style: theme.textTheme.titleSmall)),
          Text(
            total,
            style: theme.textTheme.bodySmall?.copyWith(
              fontFeatures: AppText.tabular,
            ),
          ),
        ],
      ),
    );
  }
}

/// One sale: invoice · time · items · customer on the left, amount and
/// profit/return status on the right, overflow menu for actions.
class _SaleRow extends StatelessWidget {
  const _SaleRow({
    required this.sale,
    required this.returnsCtrl,
    required this.onReturn,
  });

  final SaleModel sale;
  final ReturnsController returnsCtrl;
  final VoidCallback onReturn;

  void _openReceipt() {
    Get.to(
      () => InvoicePreviewPage(
        items: sale.items,
        subtotal: sale.subtotal,
        // Resolves the legacy percentage records, so an old receipt
        // reprints correctly.
        checkoutDiscount: sale.checkoutDiscountAmount,
        taxAmount: sale.taxAmount,
        total: sale.total,
        cash: sale.cash,
        change: sale.change,
        credit: sale.credit,
        payments: sale.payments,
        totalSavings: sale.discount,
        customerId: sale.customerId,
        cashierId: sale.cashierId,
        invoiceNumber: sale.invoiceNumber,
        token: sale.token,
        orderLabel: OrderType.describe(sale.orderType, sale.table, sale.waiter),
        serviceCharge: sale.serviceCharge,
        pointsRedeemed: sale.pointsRedeemed,
        pointsValue: sale.pointsValue,
        pointsEarned: sale.pointsEarned,
        date: sale.date,
        voided: sale.isVoided,
        readOnly: true,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    final itemCount = sale.items.fold<int>(0, (s, i) => s + i.quantity);
    final saleReturns = returnsCtrl.returnsForSale(sale.id);
    final totalRefund = saleReturns.fold<double>(
      0,
      (sum, r) => sum + r.refundAmount,
    );
    final profitReversed = saleReturns.fold<double>(
      0,
      (sum, r) => sum + r.refundProfit,
    );
    final netProfit = sale.profit - profitReversed;
    // Returns give back the margin on the units they take, so a reversal
    // shrinks a loss the same way it shrinks a profit.
    final loss = OrderTotals.lossFrom(netProfit);
    final fullyReturned = returnsCtrl.isFullyReturned(sale);
    final partiallyReturned = !fullyReturned && returnsCtrl.hasReturns(sale.id);

    String? customerName;
    if (sale.hasCustomer) {
      customerName = Get.find<CustomersController>()
          .findById(sale.customerId)
          ?.name;
    }

    final t = sale.date;
    final time =
        '${t.hour % 12 == 0 ? 12 : t.hour % 12}:${t.minute.toString().padLeft(2, '0')} ${t.hour < 12 ? 'AM' : 'PM'}';
    final meta = [
      time,
      if (sale.isVoided)
        sale.voidReason.isEmpty
            ? 'Voided by ${sale.voidedBy}'
            : 'Voided: ${sale.voidReason}'
      else ...[
        '$itemCount item${itemCount == 1 ? '' : 's'}',
        if (customerName != null) customerName,
        if (sale.payments.any((p) => !p.method.isCash)) Payments.label(sale),
        if (sale.isCredit) '${Formatters.currency(sale.credit)} on credit',
        if (sale.note.isNotEmpty) sale.note,
      ],
    ].join(' · ');

    // Status line under the amount: return state wins, then loss, then profit.
    Widget status;
    if (sale.isVoided) {
      status = AppBadge.danger(label: 'Voided');
    } else if (fullyReturned) {
      status = AppBadge.danger(label: 'Returned');
    } else if (partiallyReturned) {
      status = Text(
        'Refunded ${Formatters.currency(totalRefund)}',
        style: theme.textTheme.bodySmall?.copyWith(color: AppColors.warning),
      );
    } else if (loss > 0 && Access.can(Perm.viewReports)) {
      status = Text(
        '−${Formatters.currency(loss)} loss',
        style: theme.textTheme.bodySmall?.copyWith(
          color: AppColors.danger,
          fontFeatures: AppText.tabular,
        ),
      );
    } else if (!Access.can(Perm.viewReports)) {
      // Cashiers don't see profit or loss.
      status = const SizedBox.shrink();
    } else {
      status = Text(
        '+${Formatters.currency(netProfit)}',
        style: theme.textTheme.bodySmall?.copyWith(
          color: AppColors.success,
          fontFeatures: AppText.tabular,
        ),
      );
    }

    return InkWell(
      onTap: _openReceipt,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg,
          AppSpacing.md,
          AppSpacing.xs,
          AppSpacing.md,
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    sale.hasInvoiceNumber ? sale.invoiceNumber : 'Sale',
                    style: theme.textTheme.bodyLarge?.copyWith(
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    meta,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall,
                  ),
                ],
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  Formatters.currency(sale.total),
                  style: theme.textTheme.bodyLarge?.copyWith(
                    fontWeight: FontWeight.w600,
                    fontFeatures: AppText.tabular,
                    // A fully refunded sale is no longer money taken.
                    decoration: fullyReturned || sale.isVoided
                        ? TextDecoration.lineThrough
                        : null,
                    color: fullyReturned || sale.isVoided
                        ? cs.onSurfaceVariant
                        : null,
                  ),
                ),
                const SizedBox(height: 2),
                status,
              ],
            ),
            PopupMenuButton<String>(
              tooltip: 'More actions',
              icon: Icon(Icons.more_horiz_rounded, color: cs.onSurfaceVariant),
              onSelected: (v) {
                if (v == 'receipt') _openReceipt();
                if (v == 'return') onReturn();
                if (v == 'edit') showEditSaleSheet(context, sale);
                if (v == 'void') showVoidSaleSheet(context, sale);
              },
              itemBuilder: (_) => [
                const PopupMenuItem(
                  value: 'receipt',
                  child: Text('View receipt'),
                ),
                PopupMenuItem(
                  value: 'return',
                  // Nothing left to give back once the whole sale has been
                  // returned.
                  enabled: !fullyReturned && !sale.isVoided,
                  child: const Text('Process return'),
                ),
                PopupMenuItem(
                  value: 'edit',
                  enabled: !sale.isVoided,
                  child: const Text('Change customer or note'),
                ),
                PopupMenuItem(
                  value: 'void',
                  enabled: !sale.isVoided,
                  child: Text(
                    'Void sale',
                    style: TextStyle(
                      color: sale.isVoided ? null : AppColors.danger,
                    ),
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

void _showUpgradeDialog(BuildContext context) {
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (_) {
      final theme = Theme.of(context);
      final cs = theme.colorScheme;
      return Padding(
        padding: EdgeInsets.only(
          left: AppSpacing.xl,
          right: AppSpacing.xl,
          top: AppSpacing.xl,
          bottom: MediaQuery.of(context).viewInsets.bottom + AppSpacing.xl,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: cs.outlineVariant,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            Icon(
              Icons.lock_outline_rounded,
              size: 36,
              color: cs.onSurfaceVariant,
            ),
            const SizedBox(height: AppSpacing.md),
            Text('Returns & refunds', style: theme.textTheme.titleLarge),
            const SizedBox(height: AppSpacing.sm),
            Text(
              'This feature is available on Premium plans.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: cs.onSurfaceVariant,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: AppSpacing.xl),
            // WhatsApp purchase button
            SizedBox(
              width: double.infinity,
              height: 48,
              child: FilledButton.icon(
                onPressed: () => Launcher.openWhatsApp(
                  '923153507075',
                  'Hi, I want to purchase Codynest POS license.\nPlan: Any\nFeature: Returns & Refunds',
                ),
                icon: const Icon(Icons.chat, size: 20),
                label: const Text('Purchase via WhatsApp'),
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            // Call option
            SizedBox(
              width: double.infinity,
              height: 44,
              child: OutlinedButton.icon(
                onPressed: () => Launcher.makeCall('923153507075'),
                icon: const Icon(Icons.call, size: 18),
                label: const Text('Call: 0315-3507075'),
              ),
            ),
          ],
        ),
      );
    },
  );
}

class _EmptySales extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return const AppEmptyState(
      icon: Icons.receipt_long_outlined,
      title: 'No sales yet',
      subtitle: 'Completed sales will appear here',
    );
  }
}
