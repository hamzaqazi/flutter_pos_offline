import 'package:ad_shop_pos/data/services/payments.dart';
import 'package:ad_shop_pos/data/models/cart_item_model.dart';
import 'package:ad_shop_pos/data/models/payment_model.dart';
import 'package:ad_shop_pos/data/services/auto_backup_service.dart';
import 'package:ad_shop_pos/data/models/product_model.dart';
import 'package:get/get.dart';
import 'package:ad_shop_pos/data/services/license_service.dart';
import 'package:hive/hive.dart';

import '../../data/models/sale_model.dart';
import '../../app/utils/formatters.dart';
import '../../data/services/hive_service.dart';
import '../../data/models/audit_entry_model.dart';
import '../../data/models/return_model.dart';
import '../../data/models/shop_settings_model.dart';
import '../../data/services/access.dart';
import '../audit/audit_log_controller.dart';
import '../returns/returns_controller.dart';
import '../../data/services/loyalty.dart';
import '../../data/services/order_totals.dart';
import '../../data/services/order_tokens.dart';
import '../../data/services/settings_service.dart';
import '../cart/cart_controller.dart';
import '../products/products_controller.dart';
import '../customers/customers_controller.dart';

class SalesController extends GetxController {
  final sales = <SaleModel>[].obs;

  /// Sales that count: every sale except voided ones. Reports, Home, the day
  /// close, shifts, the khata and loyalty points read these.
  List<SaleModel> get activeSales => sales.where((s) => !s.isVoided).toList();

  // Search & filter state. The search box renders from this and writes back
  // to it; the text itself is owned by the field's own state (see
  // `SalesSearchField`), never by a controller whose lifetime GetX decides.
  final searchQuery = ''.obs;

  final dateFilter =
      'All'.obs; // 'All', 'Today', 'This Week', 'This Month', 'Custom'
  DateTime? customStartDate;
  DateTime? customEndDate;

  /// Only sales paid (wholly or partly) this way; null for every sale.
  final methodFilter = Rxn<PaymentMethod>();

  @override
  void onInit() {
    loadSales();
    super.onInit();
  }

  void loadSales() {
    final data = HiveService.salesBox.values.toList();

    final productsController = Get.find<ProductsController>();

    sales.assignAll(
      data.map((e) {
        final rawItems = (e['items'] as List?) ?? [];

        final items = rawItems.map((item) {
          String category = item['category'] ?? '';
          if (category.isEmpty && (item['productId'] ?? '').isNotEmpty) {
            final product = productsController.products.firstWhereOrNull(
              (p) => p.id == item['productId'],
            );
            if (product != null) category = product.category;
          }

          return CartItemModel(
            product: ProductModel(
              id: item['productId'] ?? '',
              name: item['name'] ?? '',
              brand: item['brand'] ?? '',
              sku: item['sku'] ?? '',
              barcode: item['barcode'] ?? '',
              price: (item['price'] ?? 0).toDouble(),
              purchasePrice: (item['purchasePrice'] ?? 0).toDouble(),
              discount: (item['discount'] ?? 0).toDouble(),
              category: category,
              stock: 0,
            ),
            quantity: item['qty'] ?? 1,
            choices: [
              if (item['choices'] is List)
                for (final c in item['choices'] as List) c.toString(),
            ],
          );
        }).toList();

        return SaleModel(
          id: e['id'] ?? '',
          invoiceNumber: e['invoiceNumber'] ?? '',
          token: (e['token'] as num?)?.toInt() ?? 0,
          orderType: (e['orderType'] ?? '').toString(),
          table: (e['table'] ?? '').toString(),
          waiter: (e['waiter'] ?? '').toString(),
          serviceCharge: (e['serviceCharge'] as num?)?.toDouble() ?? 0,
          items: items,
          subtotal: (e['subtotal'] ?? e['total'] ?? 0).toDouble(),
          checkoutDiscount: (e['checkoutDiscount'] ?? 0).toDouble(),
          // Records written before checkout discounts became fixed amounts
          // stored a percentage; absent flag means exactly that.
          checkoutDiscountIsPercent: e['checkoutDiscountIsPercent'] ?? true,
          taxAmount: (e['taxAmount'] ?? 0).toDouble(),
          total: (e['total'] ?? 0).toDouble(),
          cash: (e['cash'] ?? 0).toDouble(),
          change: (e['change'] ?? 0).toDouble(),
          credit: (e['credit'] ?? 0).toDouble(),
          payments: SalePayment.listFrom(e['payments']),
          discount: (e['discount'] ?? 0).toDouble(),
          profit: (e['profit'] ?? 0).toDouble(),
          profitExcludesInclusiveTax: e['profitExcludesInclusiveTax'] == true,
          customerId: e['customerId'] ?? '',
          pointsEarned: (e['pointsEarned'] as num?)?.toInt() ?? 0,
          pointsRedeemed: (e['pointsRedeemed'] as num?)?.toInt() ?? 0,
          pointsValue: (e['pointsValue'] as num?)?.toDouble() ?? 0,
          cashierId: e['cashierId'] ?? '',
          date: DateTime.tryParse(e['date'] ?? '') ?? DateTime.now(),
          voidedAt: DateTime.tryParse(e['voidedAt'] ?? ''),
          voidedBy: e['voidedBy'] ?? '',
          voidReason: e['voidReason'] ?? '',
          voidApprovedBy: e['voidApprovedBy'] ?? '',
          note: e['note'] ?? '',
          editedAt: DateTime.tryParse(e['editedAt'] ?? ''),
        );
      }).toList(),
    );
  }

  /// Why [sale] can't be voided, or null when it can.
  String? whyCantVoid(SaleModel sale) {
    if (sale.isVoided) return 'This sale is already voided.';
    final returns = Get.isRegistered<ReturnsController>()
        ? Get.find<ReturnsController>().returns
        : const <ReturnModel>[];
    if (returns.any((r) => r.saleId == sale.id)) {
      return 'Items from this sale were already returned. Return the rest '
          'instead of voiding it.';
    }
    return null;
  }

  /// Cancels [sale]: puts its items back in stock and marks it voided, with
  /// [reason]. It stays in the history but stops counting everywhere.
  bool voidSale(SaleModel sale, String reason) {
    if (whyCantVoid(sale) != null) return false;
    AutoBackupService.markDataChanged();
    final staff = Access.currentStaff;
    final approver = AuditLogController.peekApprover();
    final voided = sale.copyWith(
      voidedAt: DateTime.now(),
      voidedBy: staff?.name ?? 'Owner',
      voidReason: reason.trim(),
      voidApprovedBy: approver,
    );
    _save(voided);

    if (Get.isRegistered<ProductsController>()) {
      final products = Get.find<ProductsController>();
      for (final item in sale.items) {
        final p = products.products.firstWhereOrNull(
          (x) => x.id == item.product.id,
        );
        if (p != null && p.trackStock) {
          products.updateStock(p.id, p.stock + item.quantity);
        }
      }
    }

    AuditLogController.record(
      AuditAction.saleVoided,
      [
        sale.invoiceNumber.isEmpty ? 'A sale' : sale.invoiceNumber,
        Formatters.currency(sale.total),
        if (reason.trim().isNotEmpty) reason.trim(),
      ].join(' · '),
      refId: sale.id,
      amount: sale.total,
    );
    return true;
  }

  /// Why [sale]'s customer can't be changed, or null when it can.
  static String? whyCantChangeCustomer(SaleModel sale) {
    if (sale.isVoided) return 'This sale is voided.';
    if (sale.credit > 0) {
      return 'Part of this sale is on credit, owed by its customer. Void it '
          'and sell again to change who owes it.';
    }
    if (sale.pointsRedeemed > 0) {
      return 'Loyalty points were used on this sale. Void it and sell again '
          'to change the customer.';
    }
    return null;
  }

  /// The points [sale] earns after its customer becomes [customerId]: none
  /// for a walk-in, what it already earned when it had a customer, else what
  /// it would earn now.
  static int pointsAfterCustomerChange(
    SaleModel sale,
    String customerId, {
    required bool loyaltyOn,
    required ShopSettingsModel settings,
  }) {
    if (customerId.isEmpty) return 0;
    if (sale.pointsEarned > 0) return sale.pointsEarned;
    return loyaltyOn ? Loyalty.earnedFor(sale.total, settings) : 0;
  }

  /// Changes [sale]'s customer and note. The money, items and stock stay as
  /// they are; to change those, void the sale and sell again.
  bool editSale(SaleModel sale, {String? customerId, String? note}) {
    final changeCustomer = customerId != null && customerId != sale.customerId;
    if (changeCustomer && whyCantChangeCustomer(sale) != null) return false;
    final newNote = note?.trim();
    final changeNote = newNote != null && newNote != sale.note;
    if (!changeCustomer && !changeNote) return true;
    AutoBackupService.markDataChanged();

    final settings = SettingsService.getSettings();
    final edited = sale.copyWith(
      customerId: changeCustomer ? customerId : null,
      pointsEarned: changeCustomer
          ? pointsAfterCustomerChange(
              sale,
              customerId,
              loyaltyOn: settings.loyaltyEnabled && LicenseService.isPremium,
              settings: settings,
            )
          : null,
      note: changeNote ? newNote : null,
      editedAt: DateTime.now(),
    );
    _save(edited);

    String nameOf(String id) {
      if (id.isEmpty) return 'Walk-in';
      return Get.isRegistered<CustomersController>()
          ? Get.find<CustomersController>().findById(id)?.name ?? 'a customer'
          : 'a customer';
    }

    AuditLogController.record(
      AuditAction.saleEdited,
      [
        sale.invoiceNumber.isEmpty ? 'A sale' : sale.invoiceNumber,
        if (changeCustomer)
          'customer ${nameOf(sale.customerId)} → ${nameOf(customerId)}',
        if (changeNote) newNote.isEmpty ? 'note removed' : 'note: $newNote',
      ].join(' · '),
      refId: sale.id,
    );
    return true;
  }

  void _save(SaleModel sale) {
    HiveService.salesBox.put(sale.id, sale.toMap());
    final i = sales.indexWhere((s) => s.id == sale.id);
    if (i != -1) sales[i] = sale;
  }

  /// The points a sale may use, and the checkout discount with their value.
  ///
  /// [checkoutDiscount] arrives with the points' value already in it. The
  /// cashier's own part is taken out, the points are checked against what
  /// the customer has and against the bill after that part, and the discount
  /// is put back together from what is allowed.
  static ({bool enabled, int redeemed, double value, double checkoutDiscount})
  pointsFor({
    required ShopSettingsModel settings,
    required bool premium,
    required String customerId,
    required int redeemRequested,
    required int available,
    required double checkoutDiscount,
    required double Function(double discount) totalsFor,
  }) {
    final enabled = settings.loyaltyEnabled && premium;
    final requestedValue = Loyalty.valueOf(redeemRequested, settings);
    final manual = (checkoutDiscount - requestedValue).clamp(
      0.0,
      double.infinity,
    );
    if (!enabled || customerId.isEmpty || redeemRequested <= 0) {
      return (
        enabled: enabled,
        redeemed: 0,
        value: 0.0,
        checkoutDiscount: manual,
      );
    }
    final usable = Loyalty.usableOn(totalsFor(manual), available, settings);
    final redeemed = redeemRequested < usable ? redeemRequested : usable;
    final value = Loyalty.valueOf(redeemed, settings);
    return (
      enabled: enabled,
      redeemed: redeemed,
      value: value,
      checkoutDiscount: manual + value,
    );
  }

  /// Get the next invoice number (auto-incrementing, persisted in Hive).
  /// Format: "INV-0001", "INV-0002", etc.
  String _getNextInvoiceNumber() {
    final box = Hive.box('settings');
    int lastNum = box.get('lastInvoiceNumber', defaultValue: 0) as int;
    lastNum++;
    box.put('lastInvoiceNumber', lastNum);
    return 'INV-${lastNum.toString().padLeft(4, '0')}';
  }

  /// Increment the invoice counter (called when a pre-peeked number is used).
  void _incrementInvoiceCounter() {
    final box = Hive.box('settings');
    int lastNum = box.get('lastInvoiceNumber', defaultValue: 0) as int;
    lastNum++;
    box.put('lastInvoiceNumber', lastNum);
  }

  /// Peek at the next invoice number without incrementing.
  /// Used for preview before sale is completed.
  String peekNextInvoiceNumber() {
    final box = Hive.box('settings');
    int lastNum = box.get('lastInvoiceNumber', defaultValue: 0) as int;
    final nextNum = lastNum + 1;
    return 'INV-${nextNum.toString().padLeft(4, '0')}';
  }

  /// What a sale may leave on credit. Only a named customer can owe money,
  /// never more than the bill, and only on Premium (money already owed can
  /// still be collected on any plan).
  static double allowedCredit(
    double credit, {
    required double total,
    required String customerId,
    required bool premium,
  }) {
    if (customerId.isEmpty || !premium) return 0;
    return credit.clamp(0, total).toDouble();
  }

  void completeSale({
    required double cash,
    required double change,
    double credit = 0,
    List<SalePayment> payments = const [],
    double checkoutDiscount = 0,
    int pointsRedeemed = 0,
    String customerId = '',
    String cashierId = '',
    String invoiceNumber = '',
    int token = 0,
  }) {
    AutoBackupService.markDataChanged();
    // `checkoutDiscount` is an absolute amount off the bill (see OrderTotals).
    final cart = Get.find<CartController>();
    final products = Get.find<ProductsController>();

    if (cart.cartItems.isEmpty) return;

    final saleId = DateTime.now().microsecondsSinceEpoch.toString();

    // The checkout dialog computes its figures with this same helper, so the
    // stored subtotal, tax, discount and total are exactly what the cashier
    // saw and collected. (Previously this recomputed the total from
    // `cart.totalAmount`, which taxed the *undiscounted* subtotal and so
    // recorded more than the customer paid.)
    // Loyalty points used: only by a named customer, only as many as they
    // have, and never more than the bill. Their value is part of the
    // checkout discount the checkout passed in.
    final settings = SettingsService.getSettings();
    final points = pointsFor(
      settings: settings,
      premium: LicenseService.isPremium,
      customerId: customerId,
      redeemRequested: pointsRedeemed,
      available: customerId.isEmpty
          ? 0
          : Get.find<CustomersController>().pointsOf(customerId).available,
      checkoutDiscount: checkoutDiscount,
      totalsFor: (discount) => OrderTotals.calculate(
        items: cart.cartItems,
        settings: settings,
        checkoutDiscountAmount: discount,
        orderType: cart.orderType.value,
      ).total,
    );
    final totals = OrderTotals.calculate(
      items: cart.cartItems,
      settings: settings,
      checkoutDiscountAmount: points.checkoutDiscount,
      orderType: cart.orderType.value,
    );

    // Generate invoice number — always increment the counter
    final invNum = invoiceNumber.isNotEmpty
        ? invoiceNumber
        : _getNextInvoiceNumber();

    // If an invoice number was pre-peeked, still increment the counter
    // so the next sale gets the correct number
    if (invoiceNumber.isNotEmpty) {
      _incrementInvoiceCounter();
    }

    final sale = SaleModel(
      id: saleId,
      invoiceNumber: invNum,
      token: token,
      orderType: cart.orderType.value,
      table: cart.table.value,
      waiter: cart.waiter.value,
      serviceCharge: totals.serviceCharge,
      items: List.from(cart.cartItems),
      subtotal: totals.subtotal,
      checkoutDiscount: totals.checkoutDiscountAmount,
      taxAmount: totals.taxAmount,
      total: totals.total,
      cash: cash,
      change: change,
      credit: allowedCredit(
        credit,
        total: totals.total,
        customerId: customerId,
        premium: LicenseService.isPremium,
      ),
      payments: payments,
      discount: totals.savings,
      profit: totals.profit,
      profitExcludesInclusiveTax: SettingsService.getSettings().taxInclusive,
      customerId: customerId,
      pointsEarned: points.enabled && customerId.isNotEmpty
          ? Loyalty.earnedFor(totals.total, settings)
          : 0,
      pointsRedeemed: points.redeemed,
      pointsValue: points.value,
      cashierId: cashierId,
      date: DateTime.now(),
    );

    if (token > 0) OrderTokens.claim(token, sale.date);

    // Reduce stock from each product's *live* level rather than the snapshot
    // held in the cart. Using the snapshot meant that a restock performed
    // while the item sat in the cart got overwritten by the older figure —
    // e.g. stock 5 → 2 in cart → restocked to 50 → sale would write back 3.
    for (final item in cart.cartItems) {
      products.decrementStock(item.product.id, item.quantity);
    }

    // SAVE FULL INVOICE (IMPORTANT)
    HiveService.salesBox.put(saleId, {
      'id': sale.id,
      'invoiceNumber': sale.invoiceNumber,
      'items': sale.items
          .map(
            (e) => {
              'productId': e.product.id,
              'name': e.product.name,
              'brand': e.product.brand,
              'sku': e.product.sku,
              'barcode': e.product.barcode,
              'price': e.product.price,
              'purchasePrice': e.product.purchasePrice,
              'discount': e.product.discount,
              'discountedPrice': e.product.discountedPrice,
              'qty': e.quantity,
              'category': e.product.category,
              if (e.choices.isNotEmpty) 'choices': e.choices,
            },
          )
          .toList(),
      'subtotal': sale.subtotal,
      'checkoutDiscount': sale.checkoutDiscount,
      // Written explicitly (false for new sales) so `loadSales` can tell an
      // amount apart from the percentages legacy records stored.
      'checkoutDiscountIsPercent': sale.checkoutDiscountIsPercent,
      'taxAmount': sale.taxAmount,
      'total': sale.total,
      'cash': sale.cash,
      'change': sale.change,
      'credit': sale.credit,
      'payments': sale.payments.map((p) => p.toMap()).toList(),
      'discount': sale.discount,
      'profit': sale.profit,
      'profitExcludesInclusiveTax': sale.profitExcludesInclusiveTax,
      'customerId': sale.customerId,
      'pointsEarned': sale.pointsEarned,
      'pointsRedeemed': sale.pointsRedeemed,
      'pointsValue': sale.pointsValue,
      'cashierId': sale.cashierId,
      'date': sale.date.toIso8601String(),
      if (sale.token > 0) 'token': sale.token,
      if (sale.orderType.isNotEmpty) 'orderType': sale.orderType,
      if (sale.table.isNotEmpty) 'table': sale.table,
      if (sale.waiter.isNotEmpty) 'waiter': sale.waiter,
      if (sale.serviceCharge > 0) 'serviceCharge': sale.serviceCharge,
    });

    sales.add(sale);

    // A cashier's own discount goes in the activity log (points a customer
    // uses are theirs, not a discount someone gave).
    final manual = sale.manualDiscountAmount;
    if (manual > 0.005) {
      AuditLogController.record(
        AuditAction.discount,
        '${sale.invoiceNumber} · ${Formatters.currency(manual)} off a '
        '${Formatters.currency(sale.total + manual)} bill',
        refId: sale.id,
        amount: manual,
      );
    }
    cart.clearCart();

    Get.snackbar(
      "Success",
      [
        "Sale completed — $invNum",
        if (sale.isCredit) "${Formatters.currency(sale.credit)} on credit",
        if (sale.pointsEarned > 0) "+${sale.pointsEarned} points",
      ].join(' · '),
    );
  }

  /// Filtered sales based on search query and date filter.
  List<SaleModel> get filteredSales {
    var result = sales.reversed.toList();

    // Date filter
    final now = DateTime.now();
    switch (dateFilter.value) {
      case 'Today':
        result = result
            .where(
              (s) =>
                  s.date.year == now.year &&
                  s.date.month == now.month &&
                  s.date.day == now.day,
            )
            .toList();
        break;
      case 'This Week':
        final weekStart = now.subtract(Duration(days: now.weekday - 1));
        final start = DateTime(weekStart.year, weekStart.month, weekStart.day);
        result = result
            .where(
              (s) => s.date.isAfter(start) || s.date.isAtSameMomentAs(start),
            )
            .toList();
        break;
      case 'This Month':
        result = result
            .where((s) => s.date.year == now.year && s.date.month == now.month)
            .toList();
        break;
      case 'Custom':
        if (customStartDate != null) {
          final start = DateTime(
            customStartDate!.year,
            customStartDate!.month,
            customStartDate!.day,
          );
          result = result
              .where(
                (s) => s.date.isAfter(start) || s.date.isAtSameMomentAs(start),
              )
              .toList();
        }
        if (customEndDate != null) {
          final end = DateTime(
            customEndDate!.year,
            customEndDate!.month,
            customEndDate!.day,
            23,
            59,
            59,
          );
          result = result
              .where(
                (s) => s.date.isBefore(end) || s.date.isAtSameMomentAs(end),
              )
              .toList();
        }
        break;
    }

    // Search filter (invoice number, customer name, item name)
    // if (searchQuery.value.isNotEmpty) {
    //   final query = searchQuery.value.toLowerCase();
    //   final customersController = Get.tryFind<CustomersController>();
    //   result = result.where((s) {
    //     if (s.invoiceNumber.toLowerCase().contains(query)) return true;
    //     if (s.hasCustomer && customersController != null) {
    //       final customer = customersController.findById(s.customerId);
    //       if (customer != null && customer.name.toLowerCase().contains(query)) return true;
    //     }
    //     // Search by item name
    //     for (final item in s.items) {
    //       if (item.product.name.toLowerCase().contains(query)) return true;
    //     }
    //     return false;
    //   }).toList();
    // }
    if (searchQuery.value.isNotEmpty) {
      final query = searchQuery.value.toLowerCase();

      final customersController = Get.isRegistered<CustomersController>()
          ? Get.find<CustomersController>()
          : null;

      result = result.where((s) {
        if (s.invoiceNumber.toLowerCase().contains(query)) {
          return true;
        }

        if (s.hasCustomer && customersController != null) {
          final customer = customersController.findById(s.customerId);

          if (customer != null && customer.name.toLowerCase().contains(query)) {
            return true;
          }
        }

        for (final item in s.items) {
          if (item.product.name.toLowerCase().contains(query)) {
            return true;
          }
        }

        return false;
      }).toList();
    }

    final method = methodFilter.value;
    if (method != null) {
      result = result
          .where((s) => Payments.of(s).any((p) => p.method == method))
          .toList();
    }

    return result;
  }

  void clearFilters() {
    methodFilter.value = null;
    searchQuery.value = '';
    dateFilter.value = 'All';
    customStartDate = null;
    customEndDate = null;
  }
}
