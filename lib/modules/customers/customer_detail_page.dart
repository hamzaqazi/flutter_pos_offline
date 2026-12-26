import 'package:ad_shop_pos/data/models/payment_model.dart';
import 'package:ad_shop_pos/data/models/return_model.dart';
import 'package:ad_shop_pos/data/services/customer_history.dart';
import 'package:ad_shop_pos/data/services/license_service.dart';
import 'package:ad_shop_pos/modules/customers/customer_history_sections.dart';
import 'package:ad_shop_pos/modules/returns/returns_controller.dart';
import 'package:ad_shop_pos/app/widgets/access_guard.dart';
import 'package:ad_shop_pos/data/services/access.dart';
import 'package:ad_shop_pos/app/theme/app_theme.dart';
import 'package:ad_shop_pos/app/utils/formatters.dart';
import 'package:ad_shop_pos/app/utils/launcher.dart';
import 'package:ad_shop_pos/data/models/customer_model.dart';
import 'package:ad_shop_pos/data/services/khata.dart';
import 'package:ad_shop_pos/data/services/settings_service.dart';
import 'package:ad_shop_pos/modules/customers/customer_form_sheet.dart';
import 'package:ad_shop_pos/modules/customers/customers_controller.dart';
import 'package:ad_shop_pos/modules/sales/sales_controller.dart';
import 'package:ad_shop_pos/modules/staff/staff_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';

/// One customer: what they owe, their khata (credit sales, payments and
/// returns taken off the balance) and their details.
class CustomerDetailPage extends StatelessWidget {
  const CustomerDetailPage({super.key, required this.customerId});

  final String customerId;

  @override
  Widget build(BuildContext context) {
    final controller = Get.find<CustomersController>();
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    return Obx(() {
      final customer = controller.findById(customerId);
      if (customer == null) {
        // Deleted while open.
        return Scaffold(appBar: AppBar());
      }
      final balance = controller.balanceOf(customerId);
      final ledger = controller.ledgerFor(customerId);
      final sales = CustomerHistory.purchases(
        customerId,
        Get.find<SalesController>().sales,
      );
      final spent = sales.fold<double>(0, (a, s) => a + s.total);
      final returns = Get.isRegistered<ReturnsController>()
          ? Get.find<ReturnsController>().returns
          : const <ReturnModel>[];
      final topItems = CustomerHistory.topItems(sales, returns: returns);
      final settings = SettingsService.getSettings();
      final points = controller.pointsOf(customerId);
      final showPoints =
          (settings.loyaltyEnabled && LicenseService.isPremium) ||
          points.history.isNotEmpty;

      return Scaffold(
        appBar: AppBar(
          title: Text(customer.name),
          actions: [
            IconButton(
              tooltip: 'Edit customer',
              icon: const Icon(Icons.edit_outlined),
              onPressed: () =>
                  showCustomerFormSheet(context, existing: customer),
            ),
            PopupMenuButton<String>(
              tooltip: 'More',
              onSelected: (v) {
                if (v == 'delete') _confirmDelete(context, customer, balance);
              },
              itemBuilder: (_) => [
                PopupMenuItem(
                  value: 'delete',
                  child: Text(
                    'Delete customer',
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
                      balance > 0 ? 'Owes you' : 'Balance',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      balance > 0
                          ? Formatters.currency(balance)
                          : 'Nothing owed',
                      style: theme.textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        fontFeatures: AppText.tabular,
                        color: balance > 0 ? AppColors.warning : null,
                      ),
                    ),
                    if (balance > 0) ...[
                      const SizedBox(height: AppSpacing.md),
                      Row(
                        children: [
                          Expanded(
                            flex: 3,
                            child: FilledButton(
                              onPressed: () =>
                                  showReceivePaymentSheet(context, customer),
                              child: const Text(
                                'Receive payment',
                                maxLines: 1,
                                softWrap: false,
                              ),
                            ),
                          ),
                          if (Launcher.whatsAppNumber(
                            customer.phone,
                          ).isNotEmpty) ...[
                            const SizedBox(width: AppSpacing.sm),
                            Expanded(
                              flex: 2,
                              child: OutlinedButton(
                                onPressed: () => _remind(customer, balance),
                                child: const Text('Remind'),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ),

            // ── Loyalty points ──
            if (showPoints) ...[
              _SectionLabel('Loyalty points'),
              PointsSection(
                customer: customer,
                canSend: LicenseService.isPremium,
                points: points,
                settings: settings,
                salesById: {for (final s in sales) s.id: s},
              ),
            ],

            // ── Khata ──
            _SectionLabel('Khata'),
            Card(
              margin: EdgeInsets.zero,
              clipBehavior: Clip.antiAlias,
              child: ledger.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.all(AppSpacing.lg),
                      child: Text(
                        'Sales on credit and payments show here.',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                    )
                  : Column(
                      children: [
                        for (var i = 0; i < ledger.length; i++) ...[
                          if (i > 0) const Divider(height: 1, indent: 52),
                          _LedgerRow(entry: ledger[i]),
                        ],
                      ],
                    ),
            ),
            if (ledger.any((e) => e.kind == KhataKind.payment))
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.lg,
                  AppSpacing.sm,
                  AppSpacing.lg,
                  0,
                ),
                child: Text(
                  'Press and hold a payment to remove it if it was '
                  'recorded by mistake.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: cs.onSurfaceVariant,
                  ),
                ),
              ),

            // ── Purchases ──
            _SectionLabel(
              sales.isEmpty ? 'Purchases' : 'Purchases (${sales.length})',
            ),
            PurchasesSection(purchases: sales),

            // ── Most bought ──
            if (topItems.isNotEmpty) ...[
              _SectionLabel('Most bought'),
              MostBoughtSection(items: topItems),
            ],

            // ── Details ──
            _SectionLabel('Details'),
            Card(
              margin: EdgeInsets.zero,
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  _InfoTile('Total spent', Formatters.currency(spent)),
                  if (sales.isNotEmpty) ...[
                    const Divider(height: 1, indent: AppSpacing.lg),
                    _InfoTile(
                      'Average purchase',
                      Formatters.currency(spent / sales.length),
                    ),
                    const Divider(height: 1, indent: AppSpacing.lg),
                    _InfoTile(
                      'Last purchase',
                      Formatters.dateShort(sales.first.date),
                    ),
                  ],
                  if (customer.hasPhone) ...[
                    const Divider(height: 1, indent: AppSpacing.lg),
                    _InfoTile('Phone', customer.phone),
                  ],
                  if (customer.hasEmail) ...[
                    const Divider(height: 1, indent: AppSpacing.lg),
                    _InfoTile('Email', customer.email),
                  ],
                  if (customer.hasAddress) ...[
                    const Divider(height: 1, indent: AppSpacing.lg),
                    _InfoTile('Address', customer.address),
                  ],
                  const Divider(height: 1, indent: AppSpacing.lg),
                  _InfoTile(
                    'Customer since',
                    Formatters.dateShort(customer.createdAt),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    });
  }

  void _remind(CustomerModel customer, double balance) {
    final shop = SettingsService.getSettings().shopName;
    final message =
        'Assalam o Alaikum ${customer.name}, this is a reminder from $shop. '
        'Your balance is ${Formatters.currency(balance)}. '
        'Please pay when you can. Thank you!';
    Launcher.openWhatsApp(Launcher.whatsAppNumber(customer.phone), message);
  }

  void _confirmDelete(
    BuildContext context,
    CustomerModel customer,
    double balance,
  ) {
    if (balance > 0) {
      Get.dialog(
        AlertDialog(
          title: const Text("Can't delete yet"),
          content: Text(
            '${customer.name} still owes ${Formatters.currency(balance)}. '
            'Record their payment first, so the money isn\'t lost from '
            'your records.',
          ),
          actions: [TextButton(onPressed: Get.back, child: const Text('OK'))],
        ),
      );
      return;
    }
    Get.dialog(
      AlertDialog(
        title: const Text('Delete customer?'),
        content: Text(
          '${customer.name} will be removed. Their sales stay in your '
          'history but won\'t be linked to them.',
        ),
        actions: [
          TextButton(onPressed: Get.back, child: const Text('Cancel')),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: AppColors.danger),
            onPressed: () async {
              if (!await ensureAccess(context, Perm.deleteRecords)) return;
              Get.find<CustomersController>().deleteCustomer(customer.id);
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

/// Bottom sheet to record money a customer paid towards their balance.
Future<void> showReceivePaymentSheet(
  BuildContext context,
  CustomerModel customer,
) {
  final controller = Get.find<CustomersController>();
  final owed = controller.balanceOf(customer.id);
  final amountCtl = TextEditingController(text: _plain(owed));
  final noteCtl = TextEditingController();
  final refCtl = TextEditingController();
  final settings = SettingsService.getSettings();
  final symbol = settings.currencySymbol;
  final offered = [
    PaymentMethod.cash,
    for (final n in settings.paymentMethods) ?PaymentMethod.byName(n),
  ];
  var method = PaymentMethod.cash;

  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) {
        final theme = Theme.of(ctx);
        final cs = theme.colorScheme;
        final amount = double.tryParse(amountCtl.text.trim());
        final tooMuch = amount != null && amount > owed + Khata.epsilon;
        final valid = amount != null && amount > 0 && !tooMuch;
        final left = valid ? owed - amount : owed;
        return Padding(
          padding: EdgeInsets.fromLTRB(
            AppSpacing.xl,
            0,
            AppSpacing.xl,
            MediaQuery.of(ctx).viewInsets.bottom + AppSpacing.xl,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Receive payment', style: theme.textTheme.titleLarge),
              const SizedBox(height: 2),
              Text(
                '${customer.name} owes ${Formatters.currency(owed)}',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: cs.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: AppSpacing.lg),
              TextField(
                controller: amountCtl,
                autofocus: true,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                ],
                decoration: InputDecoration(
                  labelText: 'Amount received',
                  prefixText: '$symbol ',
                  errorText: tooMuch
                      ? 'More than they owe (${Formatters.currency(owed)})'
                      : null,
                ),
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: AppSpacing.sm),
              Wrap(
                spacing: AppSpacing.sm,
                children: [
                  ActionChip(
                    label: const Text('Full balance'),
                    onPressed: () =>
                        setState(() => amountCtl.text = _plain(owed)),
                  ),
                  ActionChip(
                    label: const Text('Half'),
                    onPressed: () =>
                        setState(() => amountCtl.text = _plain(owed / 2)),
                  ),
                ],
              ),
              if (offered.length > 1) ...[
                const SizedBox(height: AppSpacing.lg),
                Text('Paid by', style: theme.textTheme.labelLarge),
                const SizedBox(height: AppSpacing.sm),
                Wrap(
                  spacing: AppSpacing.sm,
                  runSpacing: AppSpacing.sm,
                  children: [
                    for (final m in offered)
                      ChoiceChip(
                        label: Text(m.short),
                        selected: method == m,
                        showCheckmark: false,
                        selectedColor: cs.secondary,
                        labelStyle: TextStyle(
                          color: method == m ? cs.onSecondary : cs.onSurface,
                          fontWeight: FontWeight.w500,
                        ),
                        side: BorderSide(
                          color: method == m ? cs.secondary : cs.outlineVariant,
                        ),
                        onSelected: (_) => setState(() => method = m),
                      ),
                  ],
                ),
                if (!method.isCash) ...[
                  const SizedBox(height: AppSpacing.md),
                  TextField(
                    controller: refCtl,
                    decoration: InputDecoration(
                      labelText: method == PaymentMethod.card
                          ? 'Card slip or last 4 digits (optional)'
                          : 'Transaction ID (optional)',
                    ),
                  ),
                ],
              ],
              const SizedBox(height: AppSpacing.md),
              TextField(
                controller: noteCtl,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(labelText: 'Note (optional)'),
              ),
              const SizedBox(height: AppSpacing.md),
              Text(
                valid
                    ? (left < Khata.epsilon
                          ? 'This clears their balance.'
                          : 'They will still owe ${Formatters.currency(left)}.')
                    : ' ',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: cs.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: valid
                      ? () {
                          final taken = controller.receivePayment(
                            customer.id,
                            amount,
                            note: noteCtl.text.trim(),
                            method: method,
                            reference: method.isCash ? '' : refCtl.text,
                            cashierId:
                                Get.find<StaffController>()
                                    .activeCashierId
                                    .value ??
                                '',
                          );
                          Navigator.of(ctx).pop();
                          if (taken > 0) {
                            HapticFeedback.lightImpact();
                            Get.snackbar(
                              'Payment recorded',
                              '${Formatters.currency(taken)} from ${customer.name}'
                                  '${method.isCash ? '' : ' by ${method.label}'}',
                              snackPosition: SnackPosition.BOTTOM,
                            );
                          }
                        }
                      : null,
                  child: const Text('Record payment'),
                ),
              ),
            ],
          ),
        );
      },
    ),
  );
}

/// An amount for a text field: no thousands separators, no needless ".00".
String _plain(double v) {
  final whole = (v - v.roundToDouble()).abs() < 0.005;
  return whole ? v.toStringAsFixed(0) : v.toStringAsFixed(2);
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
  const _InfoTile(this.label, this.value);
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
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
                color: theme.colorScheme.onSurfaceVariant,
                fontFeatures: AppText.tabular,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _LedgerRow extends StatelessWidget {
  const _LedgerRow({required this.entry});
  final KhataEntry entry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final (IconData icon, String title) = switch (entry.kind) {
      KhataKind.creditSale => (
        Icons.receipt_long_outlined,
        entry.invoiceNumber.isEmpty
            ? 'Sale on credit'
            : 'Sale on credit · ${entry.invoiceNumber}',
      ),
      KhataKind.payment => (Icons.payments_outlined, 'Payment received'),
      KhataKind.returnCredit => (
        Icons.undo_rounded,
        entry.invoiceNumber.isEmpty
            ? 'Return'
            : 'Return · ${entry.invoiceNumber}',
      ),
    };
    final subtitle = [
      Formatters.dateTime(entry.date),
      if (entry.note.isNotEmpty) entry.note,
    ].join(' · ');
    final owesMore = entry.amount > 0;

    return InkWell(
      onLongPress: entry.kind == KhataKind.payment
          ? () => _confirmRemovePayment(entry)
          : null,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.lg,
          vertical: AppSpacing.md,
        ),
        child: Row(
          children: [
            Icon(icon, size: 22, color: cs.onSurfaceVariant),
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
                  'Bal. ${Formatters.currency(entry.balanceAfter < Khata.epsilon ? 0 : entry.balanceAfter)}',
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

  void _confirmRemovePayment(KhataEntry entry) {
    Get.dialog(
      AlertDialog(
        title: const Text('Remove this payment?'),
        content: Text(
          'Only if it was recorded by mistake. '
          '${Formatters.currency(entry.amount.abs())} goes back onto '
          'their balance.',
        ),
        actions: [
          TextButton(onPressed: Get.back, child: const Text('Cancel')),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: AppColors.danger),
            onPressed: () async {
              if (!await ensureAccess(Get.context!, Perm.deleteRecords)) {
                return;
              }
              Get.find<CustomersController>().deletePayment(entry.refId);
              Get.back();
            },
            child: const Text('Remove'),
          ),
        ],
      ),
    );
  }
}
