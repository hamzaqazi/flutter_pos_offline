import 'package:ad_shop_pos/data/services/order_totals.dart';
import 'package:ad_shop_pos/modules/cart/cart_controller.dart';
import 'package:ad_shop_pos/modules/tables/kitchen.dart';
import 'package:ad_shop_pos/app/widgets/app_badge.dart';
import 'dart:typed_data';

import 'package:ad_shop_pos/app/shell/shell_controller.dart';
import 'package:ad_shop_pos/app/theme/app_theme.dart';
import 'package:ad_shop_pos/app/utils/formatters.dart';
import 'package:ad_shop_pos/modules/customers/customers_controller.dart';
import 'package:ad_shop_pos/modules/printer/thermal_printer_service.dart';
import 'package:ad_shop_pos/modules/sales/sales_controller.dart';
import 'package:ad_shop_pos/modules/settings/settings_controller.dart';
import 'package:ad_shop_pos/modules/staff/staff_controller.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../data/models/cart_item_model.dart';
import '../../data/models/payment_model.dart';
import '../../data/services/payments.dart';
import '../../data/services/invoice_pdf_service.dart';
import 'package:printing/printing.dart';
import 'package:ad_shop_pos/app/utils/share_helper.dart';
import 'package:ad_shop_pos/app/widgets/license_gate.dart';

class InvoicePreviewPage extends StatelessWidget {
  final List<CartItemModel> items;
  final double subtotal;
  final double checkoutDiscount; // checkout discount, as money off the bill
  final double taxRate; // tax rate %
  final bool taxInclusive; // whether tax is included in price
  final double taxAmount; // calculated tax amount

  /// Service charge included in [total]; 0 when none.
  final double serviceCharge;
  final double total;
  final double cash;
  final double change;

  /// What the customer owes on credit for this sale (0 when fully paid).
  final double credit;

  /// How the customer paid, cash net of change. Empty for a sale from
  /// before payment methods.
  final List<SalePayment> payments;
  final double totalSavings;
  final String customerId; // linked customer
  final String cashierId; // staff who processed this sale
  final String invoiceNumber; // e.g. "INV-0001"

  /// Order number for the counter ("Token 23"); 0 when not used.
  final int token;

  /// "Dine-in · Table 4"; empty when not used.
  final String orderLabel;

  /// Loyalty points used on this sale and their value (included in
  /// [checkoutDiscount]), and the points it earned.
  final int pointsRedeemed;
  final double pointsValue;
  final int pointsEarned;

  /// When the sale was made, for a past receipt. Null for a sale being made
  /// now.
  final DateTime? date;

  /// The sale was voided: the receipt says so.
  final bool voided;

  /// When true, this is a past receipt being viewed (no sale completion).
  final bool readOnly;

  const InvoicePreviewPage({
    super.key,
    required this.items,
    this.subtotal = 0,
    this.checkoutDiscount = 0,
    this.taxRate = 0,
    this.taxInclusive = false,
    this.taxAmount = 0,
    this.serviceCharge = 0,
    required this.total,
    required this.cash,
    required this.change,
    this.credit = 0,
    this.payments = const [],
    this.totalSavings = 0,
    this.customerId = '',
    this.cashierId = '',
    this.invoiceNumber = '',
    this.token = 0,
    this.orderLabel = '',
    this.pointsRedeemed = 0,
    this.pointsValue = 0,
    this.pointsEarned = 0,
    this.date,
    this.voided = false,
    this.readOnly = false,
  });

  /// The checkout discount is passed in as money, not a percentage.
  double get _checkoutDiscountAmount => checkoutDiscount;

  /// The cashier's own discount, without the points used.
  double get _manualDiscount =>
      (checkoutDiscount - pointsValue).clamp(0, double.infinity);

  String get _customerName {
    if (customerId.isEmpty) return '';
    final controller = Get.find<CustomersController>();
    final customer = controller.findById(customerId);
    return customer?.name ?? '';
  }

  String get _cashierName {
    if (cashierId.isEmpty) return '';
    final controller = Get.find<StaffController>();
    final staff = controller.findById(cashierId);
    return staff?.name ?? '';
  }

  Future<void> _printInvoice() async {
    final pdfBytes = await _generatePdfBytes();
    await Printing.layoutPdf(onLayout: (format) async => pdfBytes);
  }

  /// Share the receipt as a PDF file via the native share sheet
  /// (WhatsApp, email, Bluetooth, etc.).
  Future<void> _shareInvoice() async {
    final pdfBytes = await _generatePdfBytes();
    final safeInv = invoiceNumber.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '-');
    final filename = safeInv.isNotEmpty
        ? 'receipt_$safeInv.pdf'
        : 'receipt.pdf';
    await Printing.sharePdf(
      bytes: pdfBytes,
      filename: filename,
      bounds: shareOrigin(),
    );
  }

  Future<Uint8List> _generatePdfBytes() {
    return InvoicePdfService.generateInvoice(
      items: items,
      subtotal: subtotal,
      checkoutDiscount: checkoutDiscount,
      pointsRedeemed: pointsRedeemed,
      pointsValue: pointsValue,
      pointsEarned: pointsEarned,
      date: date,
      voided: voided,
      taxRate: taxRate,
      taxInclusive: taxInclusive,
      taxAmount: taxAmount,
      serviceCharge: serviceCharge,
      total: total,
      cash: cash,
      change: change,
      credit: credit,
      payments: payments,
      totalSavings: totalSavings,
      customerName: _customerName,
      cashierName: _cashierName,
      invoiceNumber: invoiceNumber,
      token: token,
      orderLabel: orderLabel,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    return Scaffold(
      appBar: AppBar(title: Text(readOnly ? "Receipt" : "Invoice Preview")),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.xl),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // ---------- Header ----------
                    Center(
                      child: Column(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(AppSpacing.md),
                            decoration: BoxDecoration(
                              color: cs.primary.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(
                                AppSpacing.radiusMd,
                              ),
                            ),
                            child: Icon(
                              Icons.storefront,
                              color: cs.primary,
                              size: 28,
                            ),
                          ),
                          const SizedBox(height: AppSpacing.md),
                          Obx(() {
                            final settings = Get.find<SettingsController>();
                            return Column(
                              children: [
                                Text(
                                  settings.shopName.toUpperCase(),
                                  style: theme.textTheme.titleLarge?.copyWith(
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: 1,
                                  ),
                                ),
                                if (settings.address.isNotEmpty) ...[
                                  const SizedBox(height: 2),
                                  Text(
                                    settings.address,
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: cs.onSurfaceVariant,
                                    ),
                                    textAlign: TextAlign.center,
                                  ),
                                ],
                                if (settings.phone.isNotEmpty) ...[
                                  const SizedBox(height: 1),
                                  Text(
                                    settings.phone,
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: cs.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ],
                            );
                          }),
                          const SizedBox(height: 4),
                          if (token > 0)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 6),
                              child: Text(
                                'Token $token',
                                style: theme.textTheme.headlineMedium
                                    ?.copyWith(
                                      fontWeight: FontWeight.w800,
                                      fontFeatures: AppText.tabular,
                                    ),
                              ),
                            ),
                          if (orderLabel.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 6),
                              child: Text(
                                orderLabel,
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          // Invoice number badge
                          if (invoiceNumber.isNotEmpty)
                            Container(
                              margin: const EdgeInsets.only(bottom: 4),
                              padding: const EdgeInsets.symmetric(
                                horizontal: AppSpacing.md,
                                vertical: AppSpacing.xs,
                              ),
                              decoration: BoxDecoration(
                                color: cs.primary.withValues(alpha: 0.08),
                                borderRadius: BorderRadius.circular(
                                  AppSpacing.radiusSm,
                                ),
                              ),
                              child: Text(
                                invoiceNumber,
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  fontWeight: FontWeight.w700,
                                  color: cs.primary,
                                  letterSpacing: 1,
                                ),
                              ),
                            ),
                          Text(
                            Formatters.dateTime(date ?? DateTime.now()),
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: cs.onSurfaceVariant,
                            ),
                          ),
                          if (voided)
                            Padding(
                              padding: const EdgeInsets.only(
                                top: AppSpacing.sm,
                              ),
                              child: AppBadge.danger(
                                label: 'VOIDED · this sale was cancelled',
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    const _DashedDivider(),
                    const SizedBox(height: AppSpacing.md),

                    // ---------- Customer ----------
                    if (customerId.isNotEmpty && _customerName.isNotEmpty) ...[
                      Row(
                        children: [
                          Icon(
                            Icons.person_outline,
                            size: 16,
                            color: cs.onSurfaceVariant,
                          ),
                          const SizedBox(width: AppSpacing.sm),
                          Text(
                            "Customer: $_customerName",
                            style: theme.textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.md),
                      const _DashedDivider(),
                      const SizedBox(height: AppSpacing.md),
                    ],

                    // ---------- Cashier ----------
                    if (cashierId.isNotEmpty && _cashierName.isNotEmpty) ...[
                      Row(
                        children: [
                          Icon(
                            Icons.badge_outlined,
                            size: 16,
                            color: cs.onSurfaceVariant,
                          ),
                          const SizedBox(width: AppSpacing.sm),
                          Text(
                            "Cashier: $_cashierName",
                            style: theme.textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.md),
                      const _DashedDivider(),
                      const SizedBox(height: AppSpacing.md),
                    ],

                    // ---------- Items ----------
                    if (items.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          vertical: AppSpacing.md,
                        ),
                        child: Text(
                          "Item details not available",
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                      )
                    else
                      ...items.map(
                        (item) => Padding(
                          padding: const EdgeInsets.symmetric(
                            vertical: AppSpacing.sm,
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          item.product.name,
                                          style: theme.textTheme.bodyMedium,
                                        ),
                                        if (item.product.hasBrand)
                                          Text(
                                            item.product.brand,
                                            style: theme.textTheme.bodySmall
                                                ?.copyWith(
                                                  color: cs.onSurfaceVariant,
                                                  fontSize: 10,
                                                ),
                                          ),
                                        if (item.product.hasSku)
                                          Text(
                                            "SKU: ${item.product.sku}",
                                            style: theme.textTheme.bodySmall
                                                ?.copyWith(
                                                  color: cs.onSurfaceVariant,
                                                  fontSize: 9,
                                                  fontFamily: 'monospace',
                                                ),
                                          ),
                                      ],
                                    ),
                                  ),
                                  Text(
                                    "${item.quantity} × ${Formatters.currency(item.product.discountedPrice)}",
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: cs.onSurfaceVariant,
                                    ),
                                  ),
                                  const SizedBox(width: AppSpacing.md),
                                  Text(
                                    Formatters.currency(item.total),
                                    style: theme.textTheme.bodyMedium?.copyWith(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ],
                              ),
                              if (item.product.discount > 0)
                                Padding(
                                  padding: const EdgeInsets.only(
                                    top: 2,
                                    left: AppSpacing.xs,
                                  ),
                                  child: Text(
                                    "Original: ${Formatters.currency(item.product.price)} each (-${item.product.discount.toStringAsFixed(0)}%)",
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: AppColors.success,
                                      fontSize: 10,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),

                    const SizedBox(height: AppSpacing.md),
                    const _DashedDivider(),
                    const SizedBox(height: AppSpacing.md),

                    // ---------- Totals ----------
                    _row(theme, "Subtotal", Formatters.currency(subtotal)),
                    const SizedBox(height: AppSpacing.sm),
                    // Product-level discount savings
                    if (totalSavings - _checkoutDiscountAmount > 0) ...[
                      _row(
                        theme,
                        "Product discounts",
                        "-${Formatters.currency(totalSavings - _checkoutDiscountAmount)}",
                        valueColor: AppColors.success,
                      ),
                      const SizedBox(height: AppSpacing.sm),
                    ],
                    // Checkout discount
                    if (_manualDiscount > 0.005) ...[
                      _row(
                        theme,
                        "Checkout discount",
                        "-${Formatters.currency(_manualDiscount)}",
                        valueColor: AppColors.danger,
                      ),
                      const SizedBox(height: AppSpacing.sm),
                    ],
                    if (pointsValue > 0) ...[
                      _row(
                        theme,
                        "Points used ($pointsRedeemed)",
                        "-${Formatters.currency(pointsValue)}",
                      ),
                      const SizedBox(height: AppSpacing.sm),
                    ],
                    // Tax
                    if (taxAmount > 0) ...[
                      _row(
                        theme,
                        taxInclusive
                            ? "Tax incl. (${taxRate.toStringAsFixed(1)}%)"
                            : "Tax (${taxRate.toStringAsFixed(1)}%)",
                        Formatters.currency(taxAmount),
                        valueColor: AppColors.accent,
                      ),
                      const SizedBox(height: AppSpacing.sm),
                    ],
                    if (serviceCharge > 0) ...[
                      _row(
                        theme,
                        serviceLabel(
                          subtotal > 0 ? serviceCharge / subtotal * 100 : 0,
                        ),
                        Formatters.currency(serviceCharge),
                      ),
                      const SizedBox(height: AppSpacing.sm),
                    ],
                    const Divider(height: 1),
                    const SizedBox(height: AppSpacing.sm),
                    _row(
                      theme,
                      "Total",
                      Formatters.currency(total),
                      emphasize: true,
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    for (final (label, value) in Payments.receiptLines(
                      payments: payments,
                      cash: cash,
                      change: change,
                      credit: credit,
                      money: Formatters.currency,
                    )) ...[
                      _row(
                        theme,
                        label,
                        value,
                        valueColor: label == 'On credit'
                            ? AppColors.warning
                            : null,
                      ),
                      const SizedBox(height: AppSpacing.sm),
                    ],
                    if (pointsEarned > 0) ...[
                      const SizedBox(height: AppSpacing.sm),
                      _row(theme, "Points earned", "+$pointsEarned"),
                    ],

                    const SizedBox(height: AppSpacing.lg),
                    const _DashedDivider(),
                    const SizedBox(height: AppSpacing.lg),
                    Center(
                      child: Obx(() {
                        final settings = Get.find<SettingsController>();
                        return Text(
                          settings.receiptFooter,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: cs.onSurfaceVariant,
                          ),
                        );
                      }),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: readOnly
              ? Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            icon: const Icon(Icons.print_outlined),
                            label: const Text("Print PDF"),
                            onPressed: _printInvoice,
                          ),
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        IconButton.filledTonal(
                          onPressed: _shareInvoice,
                          icon: const Icon(Icons.share_outlined, size: 20),
                          tooltip: "Share receipt as PDF",
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        Expanded(
                          child: Obx(() {
                            final settings = Get.find<SettingsController>();
                            final hasPrinter =
                                settings.receiptSettings.value.hasPrinter;
                            return FilledButton.tonalIcon(
                              icon: Icon(
                                Icons.bluetooth,
                                color: hasPrinter ? AppColors.accent : null,
                              ),
                              label: Text(
                                hasPrinter ? "Thermal Print" : "Pair Printer",
                              ),
                              onPressed: () async {
                                if (!hasPrinter) {
                                  ShellController.to.goSettings();
                                  return;
                                }
                                await ThermalPrinterService.printReceipt(
                                  items: items,
                                  subtotal: subtotal,
                                  checkoutDiscount: checkoutDiscount,
                                  pointsRedeemed: pointsRedeemed,
                                  pointsValue: pointsValue,
                                  pointsEarned: pointsEarned,
                                  date: date,
                                  voided: voided,
                                  taxRate: taxRate,
                                  taxInclusive: taxInclusive,
                                  taxAmount: taxAmount,
                                  serviceCharge: serviceCharge,
                                  total: total,
                                  cash: cash,
                                  change: change,
                                  credit: credit,
                                  payments: payments,
                                  totalSavings: totalSavings,
                                  customerName: _customerName,
                                  cashierName: _cashierName,
                                  invoiceNumber: invoiceNumber,
                                  token: token,
                                  orderLabel: orderLabel,
                                );
                              },
                            );
                          }),
                        ),
                      ],
                    ),
                  ],
                )
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            icon: const Icon(Icons.print_outlined),
                            label: const Text("PDF"),
                            onPressed: _printInvoice,
                          ),
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        IconButton.filledTonal(
                          onPressed: _shareInvoice,
                          icon: const Icon(Icons.share_outlined, size: 20),
                          tooltip: "Share receipt as PDF",
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        Obx(() {
                          final settings = Get.find<SettingsController>();
                          final hasPrinter =
                              settings.receiptSettings.value.hasPrinter;
                          return Expanded(
                            child: FilledButton.tonalIcon(
                              icon: Icon(
                                Icons.bluetooth,
                                color: hasPrinter ? AppColors.accent : null,
                                size: 18,
                              ),
                              label: Text(hasPrinter ? "Thermal" : "Pair"),
                              onPressed: () async {
                                if (!hasPrinter) {
                                  ShellController.to.goSettings();
                                  return;
                                }
                                await ThermalPrinterService.printReceipt(
                                  items: items,
                                  subtotal: subtotal,
                                  checkoutDiscount: checkoutDiscount,
                                  pointsRedeemed: pointsRedeemed,
                                  pointsValue: pointsValue,
                                  pointsEarned: pointsEarned,
                                  date: date,
                                  voided: voided,
                                  taxRate: taxRate,
                                  taxInclusive: taxInclusive,
                                  taxAmount: taxAmount,
                                  serviceCharge: serviceCharge,
                                  total: total,
                                  cash: cash,
                                  change: change,
                                  credit: credit,
                                  payments: payments,
                                  totalSavings: totalSavings,
                                  customerName: _customerName,
                                  cashierName: _cashierName,
                                  invoiceNumber: invoiceNumber,
                                  token: token,
                                  orderLabel: orderLabel,
                                );
                              },
                            ),
                          );
                        }),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.md),
                    FilledButton.icon(
                      icon: const Icon(Icons.check_circle_outline),
                      label: const Text("Complete sale"),
                      onPressed: () async {
                        if (!await LicenseGate.ensureCanSell(context)) return;
                        // Whatever the kitchen hasn't had a slip for yet
                        // (a takeaway rung up and paid at once) gets one now.
                        if (Kitchen.autoPrint &&
                            Get.find<CartController>().unsentCount > 0) {
                          await Kitchen.printUnsent(token: token);
                        }
                        // completeSale recomputes the totals with
                        // OrderTotals — the same helper this preview was
                        // built from — so the saved sale matches what was
                        // shown here.
                        Get.find<SalesController>().completeSale(
                          cash: cash,
                          change: change,
                          credit: credit,
                          payments: payments,
                          checkoutDiscount: checkoutDiscount,
                          pointsRedeemed: pointsRedeemed,
                          customerId: customerId,
                          cashierId: cashierId,
                          invoiceNumber: invoiceNumber,
                          token: token,
                        );
                        Get.offAllNamed('/');
                      },
                    ),
                  ],
                ),
        ),
      ),
    );
  }

  Widget _row(
    ThemeData theme,
    String label,
    String value, {
    bool emphasize = false,
    Color? valueColor,
  }) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: emphasize
              ? theme.textTheme.titleMedium
              : theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
        ),
        Text(
          value,
          style: emphasize
              ? theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: valueColor ?? theme.colorScheme.primary,
                )
              : theme.textTheme.bodyLarge?.copyWith(
                  fontWeight: FontWeight.w600,
                  color: valueColor,
                ),
        ),
      ],
    );
  }
}

class _DashedDivider extends StatelessWidget {
  const _DashedDivider();

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.outlineVariant;
    return LayoutBuilder(
      builder: (context, constraints) {
        const dashWidth = 5.0;
        const dashSpace = 4.0;
        final count = (constraints.maxWidth / (dashWidth + dashSpace)).floor();
        return Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: List.generate(
            count,
            (_) => SizedBox(
              width: dashWidth,
              height: 1,
              child: DecoratedBox(decoration: BoxDecoration(color: color)),
            ),
          ),
        );
      },
    );
  }
}
