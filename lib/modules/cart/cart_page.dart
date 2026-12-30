import 'package:ad_shop_pos/data/services/order_tokens.dart';
import 'package:ad_shop_pos/data/models/payment_model.dart';
import 'package:ad_shop_pos/data/services/payments.dart';
import 'package:ad_shop_pos/data/services/loyalty.dart';
import 'package:ad_shop_pos/data/services/product_image_service.dart';
import 'package:ad_shop_pos/app/widgets/app_picker_field.dart';

import 'package:ad_shop_pos/app/shell/app_shell_app_bar.dart';
import 'package:ad_shop_pos/app/shell/shell_controller.dart';
import 'package:ad_shop_pos/app/theme/app_theme.dart';
import 'package:ad_shop_pos/app/widgets/app_widgets.dart';
import 'package:ad_shop_pos/app/widgets/license_gate.dart';
import 'package:ad_shop_pos/app/utils/formatters.dart';
import 'package:ad_shop_pos/data/models/cart_item_model.dart';
import 'package:ad_shop_pos/app/widgets/access_guard.dart';
import 'package:ad_shop_pos/data/services/access.dart';
import 'package:ad_shop_pos/data/models/customer_model.dart';
import 'package:ad_shop_pos/data/services/order_totals.dart';
import 'package:ad_shop_pos/data/services/settings_service.dart';
import 'package:ad_shop_pos/modules/customers/customers_controller.dart';
import 'package:ad_shop_pos/modules/invoice/invoice_preview_page.dart';
import 'package:ad_shop_pos/modules/scanner/barcode_scanner_page.dart';
import 'package:ad_shop_pos/modules/sales/sales_controller.dart';
import 'package:ad_shop_pos/modules/staff/staff_controller.dart';
import 'package:ad_shop_pos/modules/customers/customer_form_sheet.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:ad_shop_pos/data/services/license_service.dart';
import 'package:ad_shop_pos/app/widgets/premium_gate.dart';

import 'cart_controller.dart';
import 'package:ad_shop_pos/modules/settings/settings_controller.dart';
import 'package:ad_shop_pos/modules/tables/kitchen.dart';
import 'package:ad_shop_pos/modules/tables/tables_page.dart';

class CartPage extends GetView<CartController> {
  const CartPage({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    return Scaffold(
      appBar: AppShellAppBar(
        title: const Text("Cart"),
        // Help icon intentionally omitted: this bar gains Hold/Clear actions
        // as soon as the cart has items, and a fifth icon crowds small
        // screens. The manual is available from the More tab instead.
        actions: [
          Obx(() {
            if (controller.cartItems.isEmpty) return const SizedBox.shrink();
            final s = Get.find<SettingsController>().settings.value;
            return Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (s.kitchenSlips && controller.unsentCount > 0)
                  IconButton(
                    tooltip: "Kitchen slip",
                    onPressed: () => Kitchen.printUnsent(),
                    icon: const Icon(Icons.soup_kitchen_outlined),
                  ),
                if (controller.table.value.isEmpty)
                  TextButton(
                    onPressed: () => _holdCartDialog(controller),
                    child: const Text("Hold"),
                  ),
                TextButton(
                  onPressed: () => _confirmClear(controller),
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.danger,
                  ),
                  child: const Text("Clear"),
                ),
              ],
            );
          }),
          const SizedBox(width: AppSpacing.xs),
        ],
      ),
      body: LayoutBuilder(
        builder: (context, constraints) {
          final wide = constraints.maxWidth >= 900;
          final gutter = constraints.maxWidth >= 600
              ? AppSpacing.xxl
              : AppSpacing.lg;

          final heldRow = Obx(() {
            if (controller.heldCarts.isEmpty) return const SizedBox.shrink();
            final n = controller.heldCartCount;
            return Padding(
              padding: EdgeInsets.fromLTRB(gutter, AppSpacing.sm, gutter, 0),
              child: Card(
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () => _showHeldCartsSheet(controller),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.lg,
                      vertical: AppSpacing.md,
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.pause_circle_outline_rounded,
                          color: cs.onSurfaceVariant,
                        ),
                        const SizedBox(width: AppSpacing.md),
                        Expanded(
                          child: Text(
                            n == 1 ? '1 sale on hold' : '$n sales on hold',
                            style: theme.textTheme.bodyLarge,
                          ),
                        ),
                        Text(
                          'View',
                          style: theme.textTheme.bodyLarge?.copyWith(
                            color: cs.primary,
                          ),
                        ),
                        Icon(
                          Icons.chevron_right_rounded,
                          color: AppColors.textTertiary,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          });

          return Column(
            children: [
              heldRow,
              Expanded(
                child: Obx(() {
                  if (controller.cartItems.isEmpty) {
                    return _EmptyCart(gutter: gutter);
                  }

                  final list = Column(
                    children: [
                      _SkuQuickAdd(gutter: gutter),
                      Expanded(
                        child: ListView(
                          padding: EdgeInsets.fromLTRB(
                            gutter,
                            AppSpacing.md,
                            gutter,
                            AppSpacing.lg,
                          ),
                          children: [
                            const Padding(
                              padding: EdgeInsets.only(bottom: AppSpacing.md),
                              child: CartOrderRow(),
                            ),
                            Card(
                              clipBehavior: Clip.antiAlias,
                              child: Column(
                                children: [
                                  for (
                                    var i = 0;
                                    i < controller.cartItems.length;
                                    i++
                                  ) ...[
                                    if (i > 0)
                                      const Divider(
                                        height: 0.5,
                                        thickness: 0.5,
                                        indent: 76,
                                      ),
                                    _CartTile(
                                      item: controller.cartItems[i],
                                      onIncrease: () =>
                                          controller.increaseQuantity(i),
                                      onDecrease: () =>
                                          controller.decreaseQuantity(i),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  );

                  final summary = _SummaryBar(
                    total: controller.totalAmount,
                    subtotal: controller.subtotalAmount,
                    tax: controller.taxAmount,
                    service: controller.serviceCharge,
                    savings: controller.totalSavings,
                    itemCount: controller.totalItems,
                    onCheckout: () => _checkout(context),
                    sidePanel: wide,
                  );

                  if (wide) {
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(child: list),
                        SizedBox(width: 380, child: summary),
                      ],
                    );
                  }
                  return Column(
                    children: [
                      Expanded(child: list),
                      summary,
                    ],
                  );
                }),
              ),
            ],
          );
        },
      ),
    );
  }

  // ── Hold / held sales ──────────────────────────────────────────────

  static String _heldWhen(DateTime t) {
    final now = DateTime.now();
    final sameDay =
        t.year == now.year && t.month == now.month && t.day == now.day;
    if (!sameDay) return Formatters.dateTime(t);
    final h = t.hour % 12 == 0 ? 12 : t.hour % 12;
    final m = t.minute.toString().padLeft(2, '0');
    return '$h:$m ${t.hour < 12 ? 'AM' : 'PM'}';
  }

  static String _itemsLabel(int n) => n == 1 ? '1 item' : '$n items';

  Widget _sheetHandle() => Center(
    child: Container(
      margin: const EdgeInsets.only(top: AppSpacing.sm),
      width: 36,
      height: 5,
      decoration: BoxDecoration(
        color: Get.theme.colorScheme.outlineVariant,
        borderRadius: BorderRadius.circular(3),
      ),
    ),
  );

  void _confirmClear(CartController controller) {
    final n = controller.totalItems;
    Get.dialog(
      AlertDialog(
        title: const Text("Clear this sale?"),
        content: Text("All ${_itemsLabel(n)} will be removed from the cart."),
        actions: [
          TextButton(onPressed: Get.back, child: const Text("Cancel")),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: AppColors.danger),
            onPressed: () {
              Get.back();
              controller.clearCart();
            },
            child: const Text("Clear"),
          ),
        ],
      ),
    );
  }

  void _holdCartDialog(CartController controller) {
    final labelController = TextEditingController();
    void submit() {
      controller.holdCart(label: labelController.text.trim());
      Get.back();
    }

    Get.bottomSheet(
      Builder(
        builder: (context) {
          final theme = Theme.of(context);
          return Padding(
            padding: EdgeInsets.only(
              bottom: MediaQuery.of(context).viewInsets.bottom,
            ),
            child: Container(
              decoration: BoxDecoration(
                color: theme.colorScheme.surface,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(AppSpacing.radiusLg),
                ),
              ),
              child: SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.lg,
                    0,
                    AppSpacing.lg,
                    AppSpacing.lg,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _sheetHandle(),
                      const SizedBox(height: AppSpacing.lg),
                      Text("Hold sale", style: theme.textTheme.titleLarge),
                      const SizedBox(height: 2),
                      Text(
                        "${_itemsLabel(controller.totalItems)} · "
                        "${Formatters.currency(controller.totalAmount)}",
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: AppColors.textSecondary,
                          fontFeatures: AppText.tabular,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.lg),
                      TextField(
                        controller: labelController,
                        autofocus: true,
                        textCapitalization: TextCapitalization.words,
                        textInputAction: TextInputAction.done,
                        onSubmitted: (_) => submit(),
                        decoration: const InputDecoration(
                          labelText: "Name (optional)",
                          hintText: "Customer name or table",
                        ),
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      Text(
                        "The cart is cleared so you can start the next sale. "
                        "Bring this one back any time from the Cart screen.",
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: AppColors.textSecondary,
                          height: 1.4,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.lg),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton(
                              onPressed: Get.back,
                              child: const Text("Cancel"),
                            ),
                          ),
                          const SizedBox(width: AppSpacing.md),
                          Expanded(
                            flex: 2,
                            child: FilledButton(
                              onPressed: submit,
                              child: const Text("Hold sale"),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
      isScrollControlled: true,
    );
  }

  void _confirmDiscardHeld(CartController controller, dynamic held) {
    final name = (held.label as String).isNotEmpty
        ? held.label as String
        : "This held sale";
    Get.dialog(
      AlertDialog(
        title: const Text("Discard held sale?"),
        content: Text(
          "$name (${Formatters.currency(held.totalAmount as double)}) will be "
          "removed. This can't be undone.",
        ),
        actions: [
          TextButton(onPressed: Get.back, child: const Text("Cancel")),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: AppColors.danger),
            onPressed: () {
              Get.back();
              controller.deleteHeldCart(held.id as String);
              if (controller.heldCarts.isEmpty) Get.back(); // close sheet
            },
            child: const Text("Discard"),
          ),
        ],
      ),
    );
  }

  void _showHeldCartsSheet(CartController controller) {
    Get.bottomSheet(
      Builder(
        builder: (context) {
          final theme = Theme.of(context);
          final cs = theme.colorScheme;
          return Container(
            constraints: BoxConstraints(maxHeight: Get.height * 0.75),
            decoration: BoxDecoration(
              color: theme.scaffoldBackgroundColor,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(AppSpacing.radiusLg),
              ),
            ),
            child: SafeArea(
              top: false,
              child: Obx(() {
                final carts = controller.heldCarts.reversed.toList();
                return Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _sheetHandle(),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(
                        AppSpacing.lg,
                        AppSpacing.lg,
                        AppSpacing.lg,
                        AppSpacing.xs,
                      ),
                      child: Text(
                        "Sales on hold",
                        style: theme.textTheme.titleLarge,
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.lg,
                      ),
                      child: Text(
                        controller.cartItems.isEmpty
                            ? "Tap a sale to bring it back to the cart."
                            : "Tap a sale to bring it back. The sale in your "
                                  "cart now will be put on hold.",
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: AppColors.textSecondary,
                          height: 1.4,
                        ),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    if (carts.isEmpty)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(
                          AppSpacing.lg,
                          AppSpacing.xl,
                          AppSpacing.lg,
                          AppSpacing.xxl,
                        ),
                        child: Center(
                          child: Text(
                            "No sales on hold",
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ),
                      ),
                    Flexible(
                      child: ListView(
                        shrinkWrap: true,
                        padding: const EdgeInsets.fromLTRB(
                          AppSpacing.lg,
                          0,
                          AppSpacing.lg,
                          AppSpacing.lg,
                        ),
                        children: [
                          Card(
                            margin: EdgeInsets.zero,
                            clipBehavior: Clip.antiAlias,
                            child: Column(
                              children: [
                                for (var i = 0; i < carts.length; i++) ...[
                                  if (i > 0)
                                    const Divider(
                                      height: 1,
                                      indent: AppSpacing.lg,
                                    ),
                                  InkWell(
                                    onTap: () {
                                      Get.back();
                                      controller.resumeCart(carts[i].id);
                                    },
                                    child: Padding(
                                      padding: const EdgeInsets.fromLTRB(
                                        AppSpacing.lg,
                                        AppSpacing.md,
                                        0,
                                        AppSpacing.md,
                                      ),
                                      child: Row(
                                        children: [
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  carts[i].label.isNotEmpty
                                                      ? carts[i].label
                                                      : "Unnamed sale",
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: theme
                                                      .textTheme
                                                      .bodyLarge
                                                      ?.copyWith(
                                                        fontWeight:
                                                            FontWeight.w500,
                                                      ),
                                                ),
                                                const SizedBox(height: 2),
                                                Text(
                                                  "${_itemsLabel(carts[i].totalItems)}"
                                                  " · Held ${_heldWhen(carts[i].heldAt)}",
                                                  style: theme
                                                      .textTheme
                                                      .bodySmall
                                                      ?.copyWith(
                                                        color: AppColors
                                                            .textSecondary,
                                                      ),
                                                ),
                                              ],
                                            ),
                                          ),
                                          const SizedBox(width: AppSpacing.md),
                                          Text(
                                            Formatters.currency(
                                              carts[i].totalAmount,
                                            ),
                                            style: theme.textTheme.bodyLarge
                                                ?.copyWith(
                                                  fontWeight: FontWeight.w600,
                                                  fontFeatures: AppText.tabular,
                                                ),
                                          ),
                                          PopupMenuButton<String>(
                                            icon: Icon(
                                              Icons.more_horiz,
                                              color: cs.onSurfaceVariant,
                                            ),
                                            tooltip: "More",
                                            onSelected: (v) {
                                              if (v == 'resume') {
                                                Get.back();
                                                controller.resumeCart(
                                                  carts[i].id,
                                                );
                                              } else {
                                                _confirmDiscardHeld(
                                                  controller,
                                                  carts[i],
                                                );
                                              }
                                            },
                                            itemBuilder: (_) => [
                                              const PopupMenuItem(
                                                value: 'resume',
                                                child: Text("Resume sale"),
                                              ),
                                              PopupMenuItem(
                                                value: 'discard',
                                                child: Text(
                                                  "Discard…",
                                                  style: TextStyle(
                                                    color: AppColors.danger,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                );
              }),
            ),
          );
        },
      ),
      isScrollControlled: true,
    );
  }

  Future<void> _checkout(BuildContext context) async {
    if (!await LicenseGate.ensureCanSell(context)) return;
    if (!context.mounted) return;
    final cart = Get.find<CartController>();
    final cashController = TextEditingController();
    // How the customer pays: cash, one other method, or split.
    final pay = _PayState();
    final checkoutDiscountController = TextEditingController();
    String? selectedCustomerId;
    // Use the customer's loyalty points on this bill.
    var usePoints = false;

    Get.dialog(
      Dialog(
        insetPadding: const EdgeInsets.all(AppSpacing.lg),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: StatefulBuilder(
            builder: (context, setState) {
              final theme = Theme.of(context);
              final cs = theme.colorScheme;

              final settings = SettingsService.getSettings();

              // ── Checkout discount (a fixed amount, hard-blocked when out of
              // range) ──
              // More than the subtotal would make the bill negative, and an
              // unparseable value would silently read as "no discount". Both
              // are refused rather than quietly recorded.
              final discountText = checkoutDiscountController.text.trim();
              final parsedDiscount = double.tryParse(discountText);
              final discountInvalid =
                  discountText.isNotEmpty &&
                  (parsedDiscount == null ||
                      parsedDiscount < 0 ||
                      parsedDiscount > cart.subtotalAmount);
              final checkoutDiscountAmount = discountInvalid
                  ? 0.0
                  : parsedDiscount ?? 0.0;

              // ── Totals ──
              // OrderTotals is the single source of truth for this maths, and
              // SalesController.completeSale runs the very same helper — so
              // the total shown and collected here is the total that gets
              // stored against the sale.
              // ── Loyalty points ──
              // A named customer can use their points as money off the bill,
              // after the cashier's own discount. Their value joins the
              // checkout discount, so totals, profit and returns treat it
              // like any other discount.
              final customersCtl = Get.find<CustomersController>();
              final hasCustomer = selectedCustomerId != null;
              final loyaltyOn =
                  settings.loyaltyEnabled && LicenseService.isPremium;
              final pointsAvailable = loyaltyOn && hasCustomer
                  ? customersCtl.pointsOf(selectedCustomerId!).available
                  : 0;
              final pointsUsable = Loyalty.usableOn(
                OrderTotals.calculate(
                  items: cart.cartItems,
                  settings: settings,
                  checkoutDiscountAmount: checkoutDiscountAmount,
                  orderType: cart.orderType.value,
                ).total,
                pointsAvailable,
                settings,
              );
              final pointsUsed = usePoints && !discountInvalid
                  ? pointsUsable
                  : 0;
              final pointsValue = Loyalty.valueOf(pointsUsed, settings);

              final totals = OrderTotals.calculate(
                items: cart.cartItems,
                settings: settings,
                checkoutDiscountAmount: checkoutDiscountAmount + pointsValue,
                orderType: cart.orderType.value,
              );
              final pointsEarned = loyaltyOn && hasCustomer
                  ? Loyalty.earnedFor(totals.total, settings)
                  : 0;

              // Compare with a half-unit tolerance: a total like 1,744.20
              // arrives from the "Exact" chip as 1744.2, which floating-point
              // arithmetic can place a hair below the computed 1,744.2 and
              // wrongly report as short.
              const cashTolerance = 0.005;
              // ── Payment ──
              // What was entered for each way of paying, settled against
              // the bill: change comes only from cash, and anything short
              // can go on credit.
              final offered = [
                PaymentMethod.cash,
                for (final name in settings.paymentMethods)
                  ?PaymentMethod.byName(name),
              ];
              final entries = pay.entries(
                cash: double.tryParse(cashController.text.trim()),
                total: totals.total,
              );
              final entered = pay.method.isCash && !pay.split
                  ? cashController.text.trim().isNotEmpty
                  : entries.isNotEmpty;
              final settlement = Payments.settle(entries, totals.total);
              final change = settlement.change;
              final enough = settlement.covers && !discountInvalid;

              // ── Credit (khata) ──
              // A named customer can pay part or none of the bill now and owe
              // the rest. The cashier has to enter what was paid (0 included,
              // via "All on credit"), so an empty field never turns into a
              // credit sale by accident.
              // Selling on credit is a Premium feature.
              final creditAllowed = LicenseService.isPremium;
              final creditAmount =
                  !enough &&
                      creditAllowed &&
                      hasCustomer &&
                      !discountInvalid &&
                      entered &&
                      !settlement.nonCashOver
                  ? settlement.short
                  : 0.0;
              final onCredit = creditAmount > cashTolerance;
              final owedBefore = hasCustomer
                  ? customersCtl.balanceOf(selectedCustomerId!)
                  : 0.0;

              // A bill that does not cover what the goods cost: the additional
              // discount is the usual cause, and the cashier sees the figures
              // they can check by hand.
              final belowCostMessage = totals.paysBelowCost
                  ? "${Formatters.currency(totals.total)} payable, but these "
                        "items cost you ${Formatters.currency(totals.cost)} — "
                        "${Formatters.currency(totals.belowCostAmount)} short "
                        "of cost."
                  : null;

              return SingleChildScrollView(
                padding: const EdgeInsets.all(AppSpacing.xl),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text("Checkout", style: theme.textTheme.titleLarge),
                    const SizedBox(height: AppSpacing.lg),

                    // ---------- Price summary ----------
                    Container(
                      padding: const EdgeInsets.all(AppSpacing.lg),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.surfaceContainer,
                        borderRadius: BorderRadius.circular(
                          AppSpacing.radiusMd,
                        ),
                      ),
                      child: Column(
                        children: [
                          // Subtotal (after product-level discounts, before tax)
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                "Subtotal",
                                style: theme.textTheme.bodyMedium,
                              ),
                              Text(
                                Formatters.currency(cart.subtotalAmount),
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  fontFeatures: AppText.tabular,
                                ),
                              ),
                            ],
                          ),
                          // Product-level savings
                          if (cart.totalSavings > 0) ...[
                            const SizedBox(height: AppSpacing.sm),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  "Product discounts",
                                  style: theme.textTheme.bodyMedium,
                                ),
                                Text(
                                  "−${Formatters.currency(cart.totalSavings)}",
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    fontFeatures: AppText.tabular,
                                  ),
                                ),
                              ],
                            ),
                          ],
                          // Tax
                          if (cart.taxAmount > 0) ...[
                            const SizedBox(height: AppSpacing.sm),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  "${SettingsService.getSettings().taxInclusive ? 'Tax incl.' : 'Tax'} (${SettingsService.getSettings().taxRate}%)",
                                  style: theme.textTheme.bodyMedium,
                                ),
                                Text(
                                  Formatters.currency(cart.taxAmount),
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    fontFeatures: AppText.tabular,
                                  ),
                                ),
                              ],
                            ),
                          ],
                          if (totals.serviceCharge > 0) ...[
                            const SizedBox(height: AppSpacing.sm),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  serviceLabel(
                                    OrderTotals.serviceRateFor(
                                      settings,
                                      cart.orderType.value,
                                    ),
                                  ),
                                  style: theme.textTheme.bodyMedium,
                                ),
                                Text(
                                  Formatters.currency(totals.serviceCharge),
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    fontFeatures: AppText.tabular,
                                  ),
                                ),
                              ],
                            ),
                          ],
                          // Checkout discount (the cashier's own part)
                          if (checkoutDiscountAmount > 0 &&
                              !discountInvalid) ...[
                            const SizedBox(height: AppSpacing.sm),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  "Additional discount",
                                  style: theme.textTheme.bodyMedium,
                                ),
                                Text(
                                  "−${Formatters.currency(checkoutDiscountAmount)}",
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    fontFeatures: AppText.tabular,
                                  ),
                                ),
                              ],
                            ),
                          ],
                          // Loyalty points used
                          if (pointsValue > 0) ...[
                            const SizedBox(height: AppSpacing.sm),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  "Points used ($pointsUsed)",
                                  style: theme.textTheme.bodyMedium,
                                ),
                                Text(
                                  "−${Formatters.currency(pointsValue)}",
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    fontFeatures: AppText.tabular,
                                  ),
                                ),
                              ],
                            ),
                          ],
                          // Grand total
                          const Padding(
                            padding: EdgeInsets.symmetric(
                              vertical: AppSpacing.md,
                            ),
                            child: Divider(height: 1),
                          ),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                "Total payable",
                                style: theme.textTheme.titleMedium,
                              ),
                              Text(
                                Formatters.currency(totals.total),
                                style: theme.textTheme.titleLarge?.copyWith(
                                  fontWeight: FontWeight.w700,
                                  fontFeatures: AppText.tabular,
                                ),
                              ),
                            ],
                          ),
                          // The additional discount can take the bill under
                          // what the goods cost. Allowed — clearing stock is a
                          // reason to — but the cashier is told before taking
                          // payment rather than finding out in the reports.
                          if (belowCostMessage != null)
                            AppBanner.warning(
                              icon: Icons.trending_down,
                              title: "Selling below cost",
                              subtitle: belowCostMessage,
                              // margin: const EdgeInsets.only(
                              //   top: AppSpacing.md,
                              // ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: AppSpacing.lg),

                    // ---------- Checkout discount field ----------
                    // A flat amount off the bill, not a percentage.
                    TextField(
                      controller: checkoutDiscountController,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                        labelText: "Additional discount",
                        prefixText: '${settings.currencySymbol} ',
                      ),
                      onChanged: (_) => setState(() {}),
                    ),
                    // Hard block: shown while the entered discount is out of
                    // range, and Pay stays disabled until it is fixed.
                    if (discountInvalid)
                      Padding(
                        padding: const EdgeInsets.only(
                          top: AppSpacing.xs,
                          left: AppSpacing.sm,
                        ),
                        child: Text(
                          "Enter an amount between 0 and "
                          "${Formatters.currency(cart.subtotalAmount)}",
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: AppColors.danger,
                          ),
                        ),
                      ),
                    const SizedBox(height: AppSpacing.sm),
                    // Quick amounts, in the shop's currency.
                    Wrap(
                      spacing: AppSpacing.sm,
                      children: [
                        for (final amount in const [0, 100, 150, 200])
                          _discountChip(
                            amount == 0
                                ? 'None'
                                : '${settings.currencySymbol} $amount',
                            '$amount',
                            checkoutDiscountController,
                            setState,
                          ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.lg),

                    // ---------- Customer selector ----------
                    Obx(() {
                      final customersController =
                          Get.find<CustomersController>();
                      final customers = customersController.customers;
                      return AppPickerField<String?>(
                        label: "Customer",
                        sheetTitle: "Choose customer",
                        searchHint: "Search name or phone",
                        value: selectedCustomerId,
                        options: [
                          const AppPickerOption<String?>(
                            null,
                            "Walk-in customer",
                          ),
                          ...customers.map(
                            (c) => AppPickerOption<String?>(
                              c.id,
                              c.name,
                              subtitle: c.phone,
                            ),
                          ),
                        ],
                        action: AppPickerAction<String?>(
                          label: "New customer",
                          icon: Icons.person_add_alt_1_outlined,
                          onTap: () async =>
                              (await _quickAddCustomerDialog(context))?.id,
                        ),
                        onChanged: (value) => setState(() {
                          selectedCustomerId = value;
                          usePoints = false;
                        }),
                      );
                    }),
                    if (owedBefore > 0)
                      Padding(
                        padding: const EdgeInsets.only(
                          top: AppSpacing.xs,
                          left: AppSpacing.sm,
                        ),
                        child: Text(
                          "Already owes ${Formatters.currency(owedBefore)}",
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: AppColors.warning,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),

                    // The customer's points: use them, or see what this sale
                    // earns.
                    if (loyaltyOn && hasCustomer)
                      _PointsRow(
                        available: pointsAvailable,
                        usable: pointsUsable,
                        minimum: settings.loyaltyMinRedeem,
                        value: Loyalty.valueOf(pointsUsable, settings),
                        using: usePoints && pointsUsed > 0,
                        earns: pointsEarned,
                        onChanged: (v) => setState(() => usePoints = v),
                      ),
                    const SizedBox(height: AppSpacing.lg),

                    // ---------- Payment ----------
                    if (offered.length > 1) ...[
                      _PaidBy(
                        offered: offered,
                        state: pay,
                        onChanged: () => setState(() {}),
                      ),
                      const SizedBox(height: AppSpacing.md),
                    ],
                    if (pay.split)
                      _SplitRows(
                        state: pay,
                        offered: offered,
                        total: totals.total,
                        symbol: settings.currencySymbol,
                        onChanged: () => setState(() {}),
                      )
                    else if (!pay.method.isCash)
                      _OtherPayment(
                        state: pay,
                        total: totals.total,
                        symbol: settings.currencySymbol,
                        allOnCredit: hasCustomer && creditAllowed,
                        onChanged: () => setState(() {}),
                      )
                    else ...[
                      TextField(
                        controller: cashController,
                        keyboardType: TextInputType.number,
                        autofocus: true,
                        onChanged: (_) => setState(() {}),
                        decoration: const InputDecoration(
                          labelText: "Cash received",
                        ),
                      ),
                      const SizedBox(height: AppSpacing.md),
                      Wrap(
                        spacing: AppSpacing.sm,
                        children: [
                          _quickChip(
                            "Exact",
                            totals.total,
                            cashController,
                            setState,
                          ),
                          _quickChip(
                            "+500",
                            totals.total + 500,
                            cashController,
                            setState,
                          ),
                          _quickChip(
                            "+1000",
                            totals.total + 1000,
                            cashController,
                            setState,
                          ),
                          if (hasCustomer && creditAllowed)
                            _quickChip(
                              "All on credit",
                              0,
                              cashController,
                              setState,
                            ),
                        ],
                      ),
                    ],
                    const SizedBox(height: AppSpacing.md),
                    if (entered)
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            settlement.nonCashOver
                                ? "Card and wallet"
                                : onCredit
                                ? "On credit"
                                : enough &&
                                      settlement.cashTendered <=
                                          Payments.tolerance
                                ? "Paid"
                                : "Change",
                            style: theme.textTheme.bodyMedium,
                          ),
                          Text(
                            settlement.nonCashOver
                                ? "More than the bill"
                                : enough &&
                                      settlement.cashTendered <=
                                          Payments.tolerance
                                ? "In full"
                                : enough
                                ? Formatters.currency(change)
                                : onCredit
                                ? Formatters.currency(creditAmount)
                                : "${Formatters.currency(settlement.short)} short",
                            style: theme.textTheme.titleMedium?.copyWith(
                              color: settlement.nonCashOver
                                  ? AppColors.danger
                                  : enough
                                  ? AppColors.success
                                  : onCredit
                                  ? AppColors.warning
                                  : AppColors.danger,
                              fontWeight: FontWeight.w700,
                              fontFeatures: AppText.tabular,
                            ),
                          ),
                        ],
                      ),
                    // Short of the total with no customer picked: say how to
                    // sell on credit instead of only "Insufficient".
                    if (entered &&
                        !enough &&
                        !settlement.nonCashOver &&
                        creditAllowed &&
                        !hasCustomer &&
                        !discountInvalid)
                      Padding(
                        padding: const EdgeInsets.only(top: AppSpacing.xs),
                        child: Text(
                          "To sell on credit, choose a customer above.",
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                      ),
                    // Free plan, cash short: say credit sales come with
                    // Premium, and open the plans on tap.
                    if (entered &&
                        !enough &&
                        !settlement.nonCashOver &&
                        !creditAllowed &&
                        !discountInvalid)
                      Padding(
                        padding: const EdgeInsets.only(top: AppSpacing.xs),
                        child: InkWell(
                          onTap: () => showUpgradeSheet(context),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              vertical: AppSpacing.xs,
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  Icons.lock_outline_rounded,
                                  size: 14,
                                  color: cs.onSurfaceVariant,
                                ),
                                const SizedBox(width: AppSpacing.xs),
                                Expanded(
                                  child: Text(
                                    "Selling on credit comes with Premium.",
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: cs.onSurfaceVariant,
                                    ),
                                  ),
                                ),
                                Text(
                                  "See plans",
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: AppColors.seed,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    if (onCredit)
                      Padding(
                        padding: const EdgeInsets.only(top: AppSpacing.xs),
                        child: Text(
                          "${customersCtl.findById(selectedCustomerId!)?.name ?? 'The customer'} will owe "
                          "${Formatters.currency(owedBefore + creditAmount)} in total.",
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                      ),
                    const SizedBox(height: AppSpacing.xl),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: Get.back,
                            child: const Text("Cancel"),
                          ),
                        ),
                        const SizedBox(width: AppSpacing.md),
                        Expanded(
                          flex: 2,
                          child: FilledButton(
                            onPressed: enough || onCredit
                                ? () async {
                                    // A cashier's extra discount needs a
                                    // manager to approve it.
                                    // Points are the customer's own: no
                                    // approval needed for those.
                                    if (checkoutDiscountAmount > 0 &&
                                        !await ensureAccess(
                                          context,
                                          Perm.discount,
                                        )) {
                                      return;
                                    }
                                    Get.back();
                                    final invNum = Get.find<SalesController>()
                                        .peekNextInvoiceNumber();
                                    Get.to(
                                      () => InvoicePreviewPage(
                                        items: cart.cartItems,
                                        subtotal: totals.subtotal,
                                        // The helper's clamped amount, so the
                                        // preview can never disagree with what
                                        // gets stored.
                                        checkoutDiscount:
                                            totals.checkoutDiscountAmount,
                                        pointsRedeemed: pointsUsed,
                                        pointsValue: pointsValue,
                                        pointsEarned: pointsEarned,
                                        taxRate: settings.taxRate,
                                        taxInclusive: settings.taxInclusive,
                                        taxAmount: totals.taxAmount,
                                        total: totals.total,
                                        cash: settlement.cashTendered,
                                        change: change,
                                        credit: onCredit ? creditAmount : 0,
                                        payments: settlement.applied,
                                        totalSavings: totals.savings,
                                        customerId: selectedCustomerId ?? '',
                                        cashierId:
                                            Get.find<StaffController>()
                                                .activeCashierId
                                                .value ??
                                            '',
                                        invoiceNumber: invNum,
                                        token: settings.orderTokens
                                            ? OrderTokens.peek(DateTime.now())
                                            : 0,
                                        orderLabel: cart.orderLabel,
                                        serviceCharge: totals.serviceCharge,
                                      ),
                                    );
                                  }
                                : null,
                            child: Text(
                              onCredit ? "Sale on credit" : "Complete sale",
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  /// Minimal "quick add customer" dialog for the checkout flow — just name
  /// (required) and phone (optional). Saves via [CustomersController] and
  /// returns the new customer so the caller can auto-select them.
  Future<CustomerModel?> _quickAddCustomerDialog(BuildContext context) async {
    final known = Get.find<CustomersController>().customers
        .map((c) => c.id)
        .toSet();
    final picked = await showCustomerFormSheet(context, quick: true);
    if (picked != null) {
      final isNew = !known.contains(picked.id);
      Get.snackbar(
        isNew ? "Customer added" : "Customer selected",
        "${picked.name} is on this sale.",
        snackPosition: SnackPosition.BOTTOM,
        backgroundColor: AppColors.snackBar,
        colorText: Colors.white,
        duration: const Duration(seconds: 2),
      );
    }
    return picked;
  }

  Widget _quickChip(
    String label,
    double value,
    TextEditingController controller,
    void Function(void Function()) setState,
  ) {
    return ActionChip(
      label: Text(label),
      onPressed: () {
        // Fill the value to the smallest unit. Rounding here handed back less
        // than the total (e.g. 1,744 against 1,744.20), which the checkout then
        // reported as "insufficient".
        final isWhole = (value - value.roundToDouble()).abs() < 0.005;
        controller.text = isWhole
            ? value.toStringAsFixed(0)
            : value.toStringAsFixed(2);
        setState(() {});
      },
    );
  }

  Widget _discountChip(
    String label,
    String value,
    TextEditingController controller,
    void Function(void Function()) setState,
  ) {
    return ActionChip(
      label: Text(label),
      onPressed: () {
        controller.text = value;
        setState(() {});
      },
    );
  }
}

/// A customer's loyalty points at checkout: a switch to use them, or how
/// many more they need, and what this sale earns.
class _PointsRow extends StatelessWidget {
  const _PointsRow({
    required this.available,
    required this.usable,
    required this.minimum,
    required this.value,
    required this.using,
    required this.earns,
    required this.onChanged,
  });

  final int available;
  final int usable;
  final int minimum;
  final double value;
  final bool using;
  final int earns;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final small = theme.textTheme.bodySmall?.copyWith(
      color: cs.onSurfaceVariant,
    );
    final String detail;
    if (available == 0) {
      detail = 'No points yet';
    } else if (available < minimum) {
      detail = '$available points · usable from $minimum';
    } else {
      detail = '$available points';
    }
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.sm),
      child: Container(
        decoration: BoxDecoration(
          color: AppColors.muted,
          borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
        ),
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.md,
          AppSpacing.xs,
          AppSpacing.xs,
          AppSpacing.xs,
        ),
        child: Row(
          children: [
            Icon(Icons.loyalty_outlined, size: 18, color: cs.onSurfaceVariant),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    usable > 0
                        ? 'Use $usable points (−${Formatters.currency(value)})'
                        : detail,
                    style: theme.textTheme.bodyMedium,
                  ),
                  Text(
                    [
                      if (usable > 0 && usable < available) detail,
                      if (earns > 0) 'This sale earns $earns',
                    ].join(' · '),
                    style: small,
                  ),
                ],
              ),
            ),
            if (usable > 0)
              Switch.adaptive(value: using, onChanged: onChanged)
            else
              const SizedBox(height: 40),
          ],
        ),
      ),
    );
  }
}

class _CartTile extends StatelessWidget {
  const _CartTile({
    required this.item,
    required this.onIncrease,
    required this.onDecrease,
  });

  final CartItemModel item;
  final VoidCallback onIncrease;
  final VoidCallback onDecrease;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final p = item.product;
    final hasDiscount = p.discount > 0;

    final thumbFile = ProductImageService.fileFor(p.image);
    final thumbFallback = Icon(
      Icons.inventory_2_outlined,
      size: 22,
      color: AppColors.textTertiary,
    );

    return RepaintBoundary(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg,
          AppSpacing.md,
          AppSpacing.md,
          AppSpacing.md,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
              child: Container(
                width: 48,
                height: 48,
                color: cs.surfaceContainer,
                child: thumbFile != null
                    ? Image.file(
                        thumbFile,
                        fit: BoxFit.cover,
                        cacheWidth: 144,
                        errorBuilder: (_, __, ___) => thumbFallback,
                      )
                    : thumbFallback,
              ),
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Text(
                          p.name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodyLarge?.copyWith(
                            fontWeight: FontWeight.w500,
                            height: 1.3,
                          ),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Text(
                        Formatters.currency(item.total),
                        style: theme.textTheme.bodyLarge?.copyWith(
                          fontWeight: FontWeight.w600,
                          fontFeatures: AppText.tabular,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(text: Formatters.currency(p.discountedPrice)),
                        if (hasDiscount) ...[
                          const TextSpan(text: '  '),
                          TextSpan(
                            text: Formatters.currency(p.price),
                            style: const TextStyle(
                              decoration: TextDecoration.lineThrough,
                            ),
                          ),
                          TextSpan(
                            text: '  −${p.discount.toStringAsFixed(0)}%',
                            style: const TextStyle(color: AppColors.danger),
                          ),
                        ],
                        const TextSpan(text: ' each'),
                        if (item.sent > 0)
                          TextSpan(
                            text: item.unsent > 0
                                ? '  ·  ${item.sent} in kitchen'
                                : '  ·  in kitchen',
                          ),
                      ],
                    ),
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontFeatures: AppText.tabular,
                    ),
                  ),
                  // A line that loses money is worth flagging at the till,
                  // not only where the discount was set.
                  if (p.sellsBelowCost) ...[
                    const SizedBox(height: 4),
                    AppBadge.warning(
                      label: "Below cost",
                      icon: Icons.trending_down,
                    ),
                  ],
                  const SizedBox(height: AppSpacing.sm),
                  _QtyStepper(
                    quantity: item.quantity,
                    onIncrease: onIncrease,
                    onDecrease: onDecrease,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// − qty + stepper; the minus becomes a remove (trash) at quantity 1.
class _QtyStepper extends StatelessWidget {
  const _QtyStepper({
    required this.quantity,
    required this.onIncrease,
    required this.onDecrease,
  });

  final int quantity;
  final VoidCallback onIncrease;
  final VoidCallback onDecrease;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    Widget btn(IconData icon, VoidCallback onTap, String label, Color color) {
      return Semantics(
        button: true,
        label: label,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
          child: SizedBox(
            width: 44,
            height: 36,
            child: Icon(icon, size: 20, color: color),
          ),
        ),
      );
    }

    return Container(
      decoration: BoxDecoration(
        border: Border.all(color: cs.outlineVariant),
        borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          btn(
            quantity > 1 ? Icons.remove_rounded : Icons.delete_outline_rounded,
            onDecrease,
            quantity > 1 ? 'Decrease quantity' : 'Remove item',
            quantity > 1 ? cs.onSurface : AppColors.danger,
          ),
          SizedBox(
            width: 32,
            child: Text(
              '$quantity',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyLarge?.copyWith(
                fontWeight: FontWeight.w600,
                fontFeatures: AppText.tabular,
              ),
            ),
          ),
          btn(Icons.add_rounded, onIncrease, 'Increase quantity', cs.onSurface),
        ],
      ),
    );
  }
}

/// Totals + Charge. Docked at the bottom on phones, a side panel on wide
/// screens.
class _SummaryBar extends StatelessWidget {
  const _SummaryBar({
    required this.total,
    required this.subtotal,
    required this.tax,
    this.service = 0,
    required this.savings,
    required this.itemCount,
    required this.onCheckout,
    this.sidePanel = false,
  });

  final double total;
  final double subtotal;
  final double tax;
  final double service;
  final double savings;
  final int itemCount;
  final VoidCallback onCheckout;
  final bool sidePanel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final settings = SettingsService.getSettings();

    Widget line(String label, String value, {Color? color}) => Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: color ?? cs.onSurfaceVariant,
              ),
            ),
          ),
          Text(
            value,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: color ?? cs.onSurfaceVariant,
              fontFeatures: AppText.tabular,
            ),
          ),
        ],
      ),
    );

    final content = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (sidePanel) ...[
          Text('Summary', style: theme.textTheme.titleMedium),
          const SizedBox(height: AppSpacing.lg),
        ],
        line(
          'Subtotal · $itemCount item${itemCount == 1 ? '' : 's'}',
          Formatters.currency(subtotal),
        ),
        if (tax > 0)
          line(
            '${settings.taxInclusive ? 'Tax incl.' : 'Tax'} (${settings.taxRate}%)',
            Formatters.currency(tax),
          ),
        if (service > 0)
          line(
            serviceLabel(
              OrderTotals.serviceRateFor(
                settings,
                Get.find<CartController>().orderType.value,
              ),
            ),
            Formatters.currency(service),
          ),
        if (savings > 0)
          line(
            'Discounts',
            '−${Formatters.currency(savings)}',
            color: AppColors.success,
          ),
        const SizedBox(height: AppSpacing.xs),
        Row(
          children: [
            Expanded(child: Text('Total', style: theme.textTheme.titleMedium)),
            Text(
              Formatters.currency(total),
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w700,
                fontFeatures: AppText.tabular,
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        if (sidePanel) const Spacer(),
        Obx(() {
          final charge = FilledButton(
            onPressed: onCheckout,
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(52),
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text('Charge ${Formatters.currency(total)}'),
            ),
          );
          final table = Get.find<CartController>().table.value;
          if (table.isEmpty) return charge;
          // A table's order usually goes to the kitchen first and is paid
          // when they leave.
          return Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: Kitchen.sendToTable,
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(52),
                  ),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text('Send to $table'),
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(child: charge),
            ],
          );
        }),
      ],
    );

    if (sidePanel) {
      return Container(
        decoration: BoxDecoration(
          color: cs.surface,
          border: Border(
            left: BorderSide(color: cs.outlineVariant, width: 0.5),
          ),
        ),
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: content,
      );
    }

    return Container(
      decoration: BoxDecoration(
        color: cs.surface,
        border: Border(top: BorderSide(color: cs.outlineVariant, width: 0.5)),
      ),
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.md,
        AppSpacing.lg,
        AppSpacing.md,
      ),
      child: content,
    );
  }
}

/// An empty cart starts the sale: scan items, pick products, or type a
/// code (a USB or Bluetooth barcode gun types into the same box).
class _EmptyCart extends StatelessWidget {
  const _EmptyCart({required this.gutter});
  final double gutter;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      children: [
        _SkuQuickAdd(gutter: gutter, showScan: false),
        Expanded(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.xxl,
                vertical: AppSpacing.xl,
              ),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 360),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Icon(
                      Icons.shopping_cart_outlined,
                      size: 44,
                      color: AppColors.textTertiary,
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    Text(
                      'Cart is empty',
                      style: theme.textTheme.titleMedium,
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      'Scan items, or tap a product to add it.',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: AppSpacing.xl),
                    SizedBox(
                      height: 50,
                      child: FilledButton.icon(
                        onPressed: BarcodeScannerHelper.scanToCart,
                        icon: const Icon(
                          Icons.qr_code_scanner_rounded,
                          size: 20,
                        ),
                        label: const Text('Scan items'),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    TextButton(
                      onPressed: () => ShellController.to.goProducts(),
                      child: const Text('Browse products'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Barcode/SKU entry row: scan · code field · add.
class _SkuQuickAdd extends StatefulWidget {
  const _SkuQuickAdd({required this.gutter, this.showScan = true});
  final double gutter;

  /// The empty cart has its own big Scan button.
  final bool showScan;

  @override
  State<_SkuQuickAdd> createState() => _SkuQuickAddState();
}

class _SkuQuickAddState extends State<_SkuQuickAdd> {
  final _code = TextEditingController();
  final _focus = FocusNode();

  /// Set when a code was entered from the box. The first item swaps the
  /// empty cart for the cart list, which builds a new box; it takes the
  /// focus back so a barcode gun can keep scanning.
  static bool _refocus = false;

  @override
  void initState() {
    super.initState();
    if (_refocus) {
      _refocus = false;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _focus.requestFocus();
      });
    }
  }

  @override
  void dispose() {
    _code.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _addByCode() {
    final code = _code.text.trim();
    if (code.isEmpty) return;
    _code.clear();
    _refocus = _focus.hasFocus;
    BarcodeScannerHelper.addSkuToCart(code);
    // Still here (the cart already had items): stay in the box.
    WidgetsBinding.instance.addPostFrameCallback((_) => _refocus = false);
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        widget.gutter,
        AppSpacing.md,
        widget.gutter,
        0,
      ),
      child: Row(
        children: [
          Expanded(
            child: TextField(
              textAlignVertical: TextAlignVertical.center,
              controller: _code,
              focusNode: _focus,
              textCapitalization: TextCapitalization.characters,
              textInputAction: TextInputAction.done,
              // Keep the keyboard focus after Enter, so the next scan from
              // a barcode gun lands here too.
              onEditingComplete: () {},
              decoration: InputDecoration(
                hintText: "Barcode or SKU",
                prefixIcon: const Icon(Icons.search_rounded, size: 20),
                suffixIcon: IconButton(
                  tooltip: 'Add',
                  onPressed: _addByCode,
                  icon: const Icon(Icons.keyboard_return_rounded, size: 20),
                ),
              ),
              onSubmitted: (_) => _addByCode(),
            ),
          ),
          if (widget.showScan) const SizedBox(width: AppSpacing.sm),
          if (widget.showScan)
            SizedBox(
              height: 50,
              child: OutlinedButton.icon(
                onPressed: BarcodeScannerHelper.scanToCart,
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(0, 50),
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.lg,
                  ),
                ),
                icon: const Icon(Icons.qr_code_scanner_rounded, size: 20),
                label: const Text('Scan'),
              ),
            ),
        ],
      ),
    );
  }
}

/// One line of a split payment.
class _SplitRow {
  _SplitRow(this.method);
  PaymentMethod method;
  final amount = TextEditingController();
}

/// How the customer is paying at checkout.
class _PayState {
  PaymentMethod method = PaymentMethod.cash;
  bool split = false;

  /// The amount for a single card or wallet payment. Left empty, it is the
  /// whole bill.
  final amount = TextEditingController();
  final reference = TextEditingController();
  final rows = <_SplitRow>[];

  /// What was entered, ready to settle. [cash] is the cash field's value.
  List<PaymentEntry> entries({double? cash, required double total}) {
    if (split) {
      return [
        for (final r in rows)
          if ((double.tryParse(r.amount.text.trim()) ?? 0) > 0)
            PaymentEntry(r.method, double.parse(r.amount.text.trim())),
      ];
    }
    if (method.isCash) {
      return cash == null ? [] : [PaymentEntry(PaymentMethod.cash, cash)];
    }
    final text = amount.text.trim();
    final value = text.isEmpty ? total : (double.tryParse(text) ?? 0);
    return [PaymentEntry(method, value, reference.text)];
  }
}

/// Cash and to-the-paisa amounts as plain text for a field.
String _amountText(double v) => (v - v.roundToDouble()).abs() < 0.005
    ? v.toStringAsFixed(0)
    : v.toStringAsFixed(2);

/// "Paid by": the shop's ways of paying, and Split.
class _PaidBy extends StatelessWidget {
  const _PaidBy({
    required this.offered,
    required this.state,
    required this.onChanged,
  });
  final List<PaymentMethod> offered;
  final _PayState state;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    Widget chip(String label, bool selected, VoidCallback onTap) => ChoiceChip(
      label: Text(label),
      selected: selected,
      showCheckmark: false,
      selectedColor: cs.secondary,
      labelStyle: TextStyle(
        color: selected ? cs.onSecondary : cs.onSurface,
        fontWeight: FontWeight.w500,
      ),
      side: BorderSide(color: selected ? cs.secondary : cs.outlineVariant),
      onSelected: (_) {
        onTap();
        onChanged();
      },
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text("Paid by", style: theme.textTheme.labelLarge),
        const SizedBox(height: AppSpacing.sm),
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          children: [
            for (final m in offered)
              chip(m.short, !state.split && state.method == m, () {
                state
                  ..split = false
                  ..method = m;
              }),
            chip("Split", state.split, () {
              state.split = true;
              if (state.rows.isEmpty) {
                state.rows.addAll([
                  _SplitRow(PaymentMethod.cash),
                  _SplitRow(offered.firstWhere((m) => !m.isCash)),
                ]);
              }
            }),
          ],
        ),
      ],
    );
  }
}

/// A single card or wallet payment: the amount (the whole bill unless
/// changed) and an optional transaction id.
class _OtherPayment extends StatelessWidget {
  const _OtherPayment({
    required this.state,
    required this.total,
    required this.symbol,
    required this.allOnCredit,
    required this.onChanged,
  });
  final _PayState state;
  final double total;
  final String symbol;
  final bool allOnCredit;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final m = state.method;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextField(
          controller: state.amount,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          onChanged: (_) => onChanged(),
          decoration: InputDecoration(
            labelText: "Paid by ${m.label}",
            prefixText: '$symbol ',
            hintText: '${_amountText(total)} (full bill)',
            floatingLabelBehavior: FloatingLabelBehavior.always,
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        Wrap(
          spacing: AppSpacing.sm,
          children: [
            ActionChip(
              label: const Text("Full bill"),
              onPressed: () {
                state.amount.clear();
                onChanged();
              },
            ),
            if (allOnCredit)
              ActionChip(
                label: const Text("All on credit"),
                onPressed: () {
                  state.amount.text = '0';
                  onChanged();
                },
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        TextField(
          controller: state.reference,
          textCapitalization: TextCapitalization.characters,
          decoration: InputDecoration(
            labelText: m == PaymentMethod.card
                ? "Card slip or last 4 digits (optional)"
                : "Transaction ID (optional)",
          ),
        ),
      ],
    );
  }
}

/// A bill paid in parts: a method and an amount per line.
class _SplitRows extends StatelessWidget {
  const _SplitRows({
    required this.state,
    required this.offered,
    required this.total,
    required this.symbol,
    required this.onChanged,
  });
  final _PayState state;
  final List<PaymentMethod> offered;
  final double total;
  final String symbol;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    double amountOf(_SplitRow r) => double.tryParse(r.amount.text.trim()) ?? 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final r in state.rows)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.sm),
            child: Row(
              children: [
                SizedBox(
                  width: 120,
                  child: DropdownButtonFormField<PaymentMethod>(
                    initialValue: r.method,
                    isExpanded: true,
                    decoration: const InputDecoration(isDense: true),
                    items: [
                      for (final m in offered)
                        DropdownMenuItem(value: m, child: Text(m.short)),
                    ],
                    onChanged: (m) {
                      if (m == null) return;
                      r.method = m;
                      onChanged();
                    },
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: TextField(
                    controller: r.amount,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    onChanged: (_) => onChanged(),
                    decoration: InputDecoration(
                      isDense: true,
                      prefixText: '$symbol ',
                      hintText: 'Amount',
                      suffixIcon: TextButton(
                        onPressed: () {
                          final others = state.rows
                              .where((o) => o != r)
                              .fold<double>(0, (a, o) => a + amountOf(o));
                          final rest = total - others;
                          r.amount.text = rest > 0 ? _amountText(rest) : '';
                          onChanged();
                        },
                        child: const Text('Rest'),
                      ),
                    ),
                  ),
                ),
                if (state.rows.length > 2)
                  IconButton(
                    tooltip: 'Remove',
                    onPressed: () {
                      state.rows.remove(r);
                      onChanged();
                    },
                    icon: Icon(
                      Icons.close_rounded,
                      size: 20,
                      color: AppColors.textTertiary,
                    ),
                  ),
              ],
            ),
          ),
        TextButton.icon(
          onPressed: () {
            final used = state.rows.map((r) => r.method).toSet();
            state.rows.add(
              _SplitRow(
                offered.firstWhere(
                  (m) => !used.contains(m),
                  orElse: () => offered.first,
                ),
              ),
            );
            onChanged();
          },
          icon: const Icon(Icons.add_rounded, size: 18),
          label: const Text('Add a payment'),
        ),
      ],
    );
  }
}
