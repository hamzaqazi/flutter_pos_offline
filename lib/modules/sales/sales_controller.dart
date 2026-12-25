import 'package:ad_shop_pos/data/models/cart_item_model.dart';
import 'package:ad_shop_pos/data/services/auto_backup_service.dart';
import 'package:ad_shop_pos/data/models/product_model.dart';
import 'package:get/get.dart';
import 'package:ad_shop_pos/data/services/license_service.dart';
import 'package:hive/hive.dart';

import '../../data/models/sale_model.dart';
import '../../app/utils/formatters.dart';
import '../../data/services/hive_service.dart';
import '../../data/services/order_totals.dart';
import '../../data/services/settings_service.dart';
import '../cart/cart_controller.dart';
import '../products/products_controller.dart';
import '../customers/customers_controller.dart';

class SalesController extends GetxController {
  final sales = <SaleModel>[].obs;

  // Search & filter state. The search box renders from this and writes back
  // to it; the text itself is owned by the field's own state (see
  // `SalesSearchField`), never by a controller whose lifetime GetX decides.
  final searchQuery = ''.obs;

  final dateFilter =
      'All'.obs; // 'All', 'Today', 'This Week', 'This Month', 'Custom'
  DateTime? customStartDate;
  DateTime? customEndDate;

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
          );
        }).toList();

        return SaleModel(
          id: e['id'] ?? '',
          invoiceNumber: e['invoiceNumber'] ?? '',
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
          discount: (e['discount'] ?? 0).toDouble(),
          profit: (e['profit'] ?? 0).toDouble(),
          profitExcludesInclusiveTax: e['profitExcludesInclusiveTax'] == true,
          customerId: e['customerId'] ?? '',
          cashierId: e['cashierId'] ?? '',
          date: DateTime.tryParse(e['date'] ?? '') ?? DateTime.now(),
        );
      }).toList(),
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
    double checkoutDiscount = 0,
    String customerId = '',
    String cashierId = '',
    String invoiceNumber = '',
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
    final totals = OrderTotals.calculate(
      items: cart.cartItems,
      settings: SettingsService.getSettings(),
      checkoutDiscountAmount: checkoutDiscount,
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
      discount: totals.savings,
      profit: totals.profit,
      profitExcludesInclusiveTax: SettingsService.getSettings().taxInclusive,
      customerId: customerId,
      cashierId: cashierId,
      date: DateTime.now(),
    );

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
      'discount': sale.discount,
      'profit': sale.profit,
      'profitExcludesInclusiveTax': sale.profitExcludesInclusiveTax,
      'customerId': sale.customerId,
      'cashierId': sale.cashierId,
      'date': sale.date.toIso8601String(),
    });

    sales.add(sale);
    cart.clearCart();

    Get.snackbar(
      "Success",
      sale.isCredit
          ? "Sale completed — $invNum · ${Formatters.currency(sale.credit)} on credit"
          : "Sale completed — $invNum",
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

    return result;
  }

  void clearFilters() {
    searchQuery.value = '';
    dateFilter.value = 'All';
    customStartDate = null;
    customEndDate = null;
  }
}
