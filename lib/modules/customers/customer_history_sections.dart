import 'package:ad_shop_pos/data/models/order_type.dart';
import 'package:ad_shop_pos/app/theme/app_theme.dart';
import 'package:ad_shop_pos/app/utils/formatters.dart';
import 'package:ad_shop_pos/app/utils/launcher.dart';
import 'package:ad_shop_pos/data/models/customer_model.dart';
import 'package:ad_shop_pos/modules/customers/customers_controller.dart';
import 'package:ad_shop_pos/data/models/sale_model.dart';
import 'package:ad_shop_pos/data/models/shop_settings_model.dart';
import 'package:ad_shop_pos/data/services/customer_history.dart';
import 'package:ad_shop_pos/data/services/loyalty.dart';
import 'package:ad_shop_pos/modules/invoice/invoice_preview_page.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// Opens [sale]'s receipt, read-only.
void openSaleReceipt(SaleModel sale) {
  Get.to(
    () => InvoicePreviewPage(
      items: sale.items,
      subtotal: sale.subtotal,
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

class _Card extends StatelessWidget {
  const _Card({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0) const Divider(height: 1, indent: AppSpacing.lg),
            children[i],
          ],
        ],
      ),
    );
  }
}

class _MoreButton extends StatelessWidget {
  const _MoreButton({required this.label, required this.onTap});
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
        child: Center(
          child: Text(
            label,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: Theme.of(context).colorScheme.primary,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }
}

/// The customer's loyalty points: balance, what it is worth, and history.
class PointsSection extends StatefulWidget {
  const PointsSection({
    super.key,
    required this.customer,
    required this.points,
    required this.settings,
    required this.salesById,
    this.canSend = true,
  });

  final CustomerModel customer;

  /// Loyalty is on and the plan includes it, so the points can be sent.
  final bool canSend;
  final PointsBalance points;
  final ShopSettingsModel settings;
  final Map<String, SaleModel> salesById;

  @override
  State<PointsSection> createState() => _PointsSectionState();
}

class _PointsSectionState extends State<PointsSection> {
  bool _all = false;

  /// Opens WhatsApp with a message inviting the customer back to use their
  /// points. Asks first when they were messaged in the last few days.
  Future<void> _send(String number) async {
    final c = widget.customer;
    final last = c.pointsMessagedAt;
    if (last != null && DateTime.now().difference(last).inDays < 3) {
      final again = await Get.dialog<bool>(
        AlertDialog(
          title: const Text('Send again?'),
          content: Text(
            '${c.name} was sent their points '
            '${Loyalty.sentAgo(last, DateTime.now(), Formatters.dateShort)}. '
            'Too many messages can annoy a customer.',
          ),
          actions: [
            TextButton(
              onPressed: () => Get.back(result: false),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () => Get.back(result: true),
              child: const Text('Send'),
            ),
          ],
        ),
      );
      if (again != true) return;
    }
    final message = Loyalty.pointsMessage(
      name: c.name,
      available: widget.points.available,
      settings: widget.settings,
      money: Formatters.currency,
    );
    if (await Launcher.openWhatsApp(number, message)) {
      Get.find<CustomersController>().markPointsMessaged(c.id);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final p = widget.points;
    final s = widget.settings;
    final available = p.available;
    final String note;
    if (!s.loyaltyEnabled) {
      note = 'Loyalty points are turned off in More → Shop settings.';
    } else if (available == 0) {
      note = 'Earns ${Loyalty.describe(s, Formatters.currency)}.';
    } else if (available < s.loyaltyMinRedeem) {
      note =
          'Can be used at checkout from ${s.loyaltyMinRedeem} points '
          '(${s.loyaltyMinRedeem - available} to go).';
    } else {
      note = 'Can be used at checkout.';
    }
    final history = _all ? p.history : p.history.take(5).toList();
    // WhatsApp number to send the points to, when there is something to send.
    final sendTo = widget.canSend && s.loyaltyEnabled && available > 0
        ? Launcher.whatsAppNumber(widget.customer.phone)
        : '';

    return _Card(
      children: [
        Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Text(
                    '$available',
                    style: theme.textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      fontFeatures: AppText.tabular,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  Text(
                    available == 1 ? 'point' : 'points',
                    style: theme.textTheme.bodyMedium,
                  ),
                  const Spacer(),
                  if (available > 0)
                    Text(
                      'worth ${Formatters.currency(Loyalty.valueOf(available, s))}',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: AppColors.success,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 2),
              Text(
                note,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: cs.onSurfaceVariant,
                ),
              ),
              if (sendTo.isNotEmpty) ...[
                const SizedBox(height: AppSpacing.md),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: () => _send(sendTo),
                    icon: const Icon(Icons.chat_outlined, size: 18),
                    label: const Text('Send points on WhatsApp'),
                  ),
                ),
                if (widget.customer.pointsMessagedAt != null)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.only(top: AppSpacing.xs),
                    child: Text(
                      'Last sent '
                      '${Loyalty.sentAgo(widget.customer.pointsMessagedAt!, DateTime.now(), Formatters.dateShort)}',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                  ),
              ],
            ],
          ),
        ),
        for (final e in history)
          InkWell(
            onTap: widget.salesById[e.saleId] == null
                ? null
                : () => openSaleReceipt(widget.salesById[e.saleId]!),
            child: Padding(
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
                        Text(e.label, style: theme.textTheme.bodyMedium),
                        Text(
                          Formatters.dateTime(e.date),
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Text(
                    e.points > 0 ? '+${e.points}' : '−${-e.points}',
                    style: theme.textTheme.bodyLarge?.copyWith(
                      fontWeight: FontWeight.w600,
                      fontFeatures: AppText.tabular,
                      color: e.points > 0 ? AppColors.success : null,
                    ),
                  ),
                ],
              ),
            ),
          ),
        if (!_all && p.history.length > 5)
          _MoreButton(
            label: 'Show all ${p.history.length}',
            onTap: () => setState(() => _all = true),
          ),
      ],
    );
  }
}

/// Every purchase, newest first, with what was in it. Tap for the receipt.
class PurchasesSection extends StatefulWidget {
  const PurchasesSection({super.key, required this.purchases});
  final List<SaleModel> purchases;

  @override
  State<PurchasesSection> createState() => _PurchasesSectionState();
}

class _PurchasesSectionState extends State<PurchasesSection> {
  static const _first = 10;
  bool _all = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final list = _all
        ? widget.purchases
        : widget.purchases.take(_first).toList();

    if (list.isEmpty) {
      return _Card(
        children: [
          Padding(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Text(
              'Sales with this customer picked at checkout show here.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: cs.onSurfaceVariant,
              ),
            ),
          ),
        ],
      );
    }

    return _Card(
      children: [
        for (final s in list)
          InkWell(
            onTap: () => openSaleReceipt(s),
            child: Padding(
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
                          CustomerHistory.itemsLine(s),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodyLarge,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          [
                            if (s.invoiceNumber.isNotEmpty) s.invoiceNumber,
                            Formatters.dateTime(s.date),
                            if (s.isCredit) 'on credit',
                          ].join(' · '),
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Text(
                    Formatters.currency(s.total),
                    style: theme.textTheme.bodyLarge?.copyWith(
                      fontWeight: FontWeight.w600,
                      fontFeatures: AppText.tabular,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  Icon(
                    Icons.chevron_right_rounded,
                    size: 20,
                    color: AppColors.textTertiary,
                  ),
                ],
              ),
            ),
          ),
        if (!_all && widget.purchases.length > _first)
          _MoreButton(
            label: 'Show all ${widget.purchases.length} purchases',
            onTap: () => setState(() => _all = true),
          ),
      ],
    );
  }
}

/// The products a customer buys most, after returns.
class MostBoughtSection extends StatelessWidget {
  const MostBoughtSection({super.key, required this.items});
  final List<BoughtItem> items;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    return _Card(
      children: [
        for (final b in items.take(5))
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
                      Text(b.name, style: theme.textTheme.bodyLarge),
                      Text(
                        [
                          b.times == 1
                              ? 'Bought once'
                              : 'Bought ${b.times} times',
                          if (b.lastBought != null)
                            'last ${Formatters.dateShort(b.lastBought!)}',
                        ].join(' · '),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      '×${b.quantity}',
                      style: theme.textTheme.bodyLarge?.copyWith(
                        fontWeight: FontWeight.w600,
                        fontFeatures: AppText.tabular,
                      ),
                    ),
                    Text(
                      Formatters.currency(b.spent.roundToDouble()),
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
      ],
    );
  }
}
