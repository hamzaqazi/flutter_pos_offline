import 'package:ad_shop_pos/modules/suppliers/suppliers_controller.dart';
import 'package:ad_shop_pos/data/services/supplier_ledger.dart';
import 'package:ad_shop_pos/modules/returns/returns_controller.dart';
import 'package:get/get.dart';

import '../../data/models/credit_payment_model.dart';
import '../../data/models/payment_model.dart';
import '../../data/services/payments.dart';
import '../../data/models/product_model.dart';
import '../../data/models/shift_model.dart';
import '../../data/services/staff_report.dart';
import '../../data/services/waiter_report.dart';
import '../staff/shifts_controller.dart';
import '../staff/staff_controller.dart';
import '../customers/customers_controller.dart';
import '../../data/services/day_range.dart';
import '../../data/services/settings_service.dart';
import '../../data/models/return_model.dart';
import '../../data/models/sale_model.dart';
import '../../data/services/shop_report_pdf_service.dart';
import '../expenses/expenses_controller.dart';
import '../products/products_controller.dart';
import '../sales/sales_controller.dart';

/// Which date-range preset the reports are currently filtered by.
///
/// A `null` [ReportsController.selectedRange] means the default "last 30
/// days" window (no chip selected); a value names the active preset.
enum ReportsRange { today, thisWeek, thisMonth, lastMonth, allTime, custom }

class ReportsController extends GetxController {
  final ProductsController _productsController = Get.find();
  final SalesController _salesController = Get.find();
  final ExpensesController _expensesController = Get.find();
  final ReturnsController _returnsController = Get.find();

  // Date range filter
  final startDate = DateTime.now().subtract(const Duration(days: 30)).obs;
  final endDate = DateTime.now().obs;

  /// The preset the range corresponds to. `null` = the default "last 30 days"
  /// window (no chip selected); a value = that preset is active, or
  /// [ReportsRange.custom] for a hand-picked range.
  final Rx<ReportsRange?> selectedRange = Rx<ReportsRange?>(null);

  void setToday() {
    final now = DateTime.now();
    startDate.value = DateTime(now.year, now.month, now.day);
    endDate.value = now;
    selectedRange.value = ReportsRange.today;
  }

  void setThisWeek() {
    final now = DateTime.now();
    final weekStart = now.subtract(Duration(days: now.weekday - 1));
    startDate.value = DateTime(weekStart.year, weekStart.month, weekStart.day);
    endDate.value = now;
    selectedRange.value = ReportsRange.thisWeek;
  }

  void setThisMonth() {
    final now = DateTime.now();
    startDate.value = DateTime(now.year, now.month, 1);
    endDate.value = now;
    selectedRange.value = ReportsRange.thisMonth;
  }

  void setLastMonth() {
    final now = DateTime.now();
    final lastMonth = DateTime(now.year, now.month - 1);
    startDate.value = DateTime(lastMonth.year, lastMonth.month, 1);
    // The last day of last month; the filter takes that whole day.
    endDate.value = DateTime(now.year, now.month, 0);
    selectedRange.value = ReportsRange.lastMonth;
  }

  void setAllTime() {
    startDate.value = DateTime(2000, 1, 1);
    endDate.value = DateTime.now();
    selectedRange.value = ReportsRange.allTime;
  }

  /// Apply a hand-picked date range (from the custom picker). The end day is
  /// stored at midnight so the filter's "+1 day / isBefore" includes the whole
  /// end day, matching the other presets.
  void setCustomRange(DateTime start, DateTime end) {
    startDate.value = DateTime(start.year, start.month, start.day);
    endDate.value = DateTime(end.year, end.month, end.day);
    selectedRange.value = ReportsRange.custom;
  }

  /// Snapshot of every figure the shop report PDF needs, read from the
  /// currently selected [startDate]/[endDate].
  ShopReportData buildReportData() {
    return ShopReportData(
      start: startDate.value,
      end: endDate.value,
      rangeLabel: describeRange(),
      revenue: totalRevenue,
      grossProfit: totalGrossProfit,
      discounts: totalDiscount,
      tax: totalTax,
      cogs: totalCOGS,
      totalExpenses: totalExpenses,
      netProfit: netProfit,
      netMargin: netMargin,
      transactions: totalTransactions,
      itemsSold: totalItemsSold,
      averageTransaction: averageTransaction,
      margin: margin,
      refunds: totalRefunds,
      returnTransactions: totalReturnTransactions,
      profitReversed: totalProfitReversed,
      profitBeforeExpenses: totalProfit,
      onCredit: totalOnCredit,
      creditPaymentsReceived: creditPaymentsReceived,
      staff: _staffForReport(),
      categories: categoryBreakdownList
          .map(
            (c) => ShopCategory(
              name: c.category,
              quantity: c.quantity,
              revenue: c.revenue,
              profit: c.profit,
            ),
          )
          .toList(),
      topProducts: topProductsByRevenue
          .take(10)
          .map(
            (p) => ShopTopProduct(
              name: p.name,
              category: p.category,
              quantity: p.quantity,
              revenue: p.revenue,
              profit: p.profit,
            ),
          )
          .toList(),
      expenses: expenseBreakdownList
          .map((e) => ShopExpenseLine(category: e.category, amount: e.amount))
          .toList(),
      inventoryRetailValue: inventoryRetailValue,
      inventoryCostValue: inventoryCostValue,
      inventoryPotentialProfit: inventoryPotentialProfit,
      stockUnits: totalStockUnits,
      lowStockCount: lowStockProducts.length,
      outOfStockCount: outOfStockProducts.length,
    );
  }

  /// The "Sales by staff" table: left out when only the owner sold.
  List<ShopStaffLine> _staffForReport() {
    final lines = staffLines;
    if (lines.isEmpty ||
        (lines.length == 1 && lines.first.personId == 'owner')) {
      return const [];
    }
    return [
      for (final l in lines)
        ShopStaffLine(
          name: l.name,
          sales: l.sales,
          netSales: l.netSales,
          profit: l.profit,
          worked: l.worked == Duration.zero ? null : l.worked,
        ),
    ];
  }

  /// Human name of the active range, e.g. "This month" or "Custom range".
  String describeRange() {
    switch (selectedRange.value) {
      case ReportsRange.today:
        return 'Today';
      case ReportsRange.thisWeek:
        return 'This week';
      case ReportsRange.thisMonth:
        return 'This month';
      case ReportsRange.lastMonth:
        return 'Last month';
      case ReportsRange.allTime:
        return 'All time';
      case ReportsRange.custom:
        return 'Custom range';
      case null:
        return 'Last 30 days';
    }
  }

  /// Sales filtered by date range.
  List<SaleModel> get filteredSales {
    return _salesController.sales.where((sale) {
      return !sale.isVoided &&
          inDayRange(sale.date, startDate.value, endDate.value);
    }).toList();
  }

  /// Returns recorded in the selected days.
  List<ReturnModel> get _returnsInRange =>
      _returnsController.returnsInRange(startDate.value, endDate.value);

  // =================== Sales Summary ===================

  double get totalRevenue {
    final gross = filteredSales.fold(0.0, (sum, s) => sum + s.total);
    return gross - totalRefunds;
  }

  double get totalGrossProfit =>
      filteredSales.fold(0, (sum, s) => sum + s.profit);

  double get totalDiscount =>
      filteredSales.fold(0, (sum, s) => sum + s.discount);

  /// Tax the shop is still holding: tax charged in the period, less the tax
  /// handed back with refunds.
  double get totalTax => totalTaxCharged - totalTaxRefunded;

  /// Tax charged on the sales in this period, before refunds.
  double get totalTaxCharged =>
      filteredSales.fold(0.0, (sum, s) => sum + s.taxAmount);

  /// Tax given back with the refunds recorded in this period.
  ///
  /// The refunds figure already nets these out of revenue; leaving them out of
  /// the tax figure meant a shop that refunded an item still reported the tax
  /// on it as collected, and would think it owed more than it did.
  double get totalTaxRefunded => taxRefundedBy(
    _returnsController.returnsInRange(startDate.value, endDate.value),
    _salesController.sales,
  );

  /// Tax returned by [returns] against [sales].
  ///
  /// Static and free of Hive and GetX so the arithmetic can be tested on its
  /// own. A return whose sale cannot be found reverses nothing rather than
  /// guessing.
  static double taxRefundedBy(
    List<ReturnModel> returns,
    List<SaleModel> sales,
  ) {
    var refunded = 0.0;
    for (final ret in returns) {
      final sale = sales.firstWhereOrNull((s) => s.id == ret.saleId);
      if (sale != null) refunded += sale.taxShareOf(ret.refundAmount);
    }
    return refunded;
  }

  double get totalCOGS {
    final cogs = filteredSales.fold(0.0, (sum, s) {
      return sum +
          s.items.fold(0.0, (itemSum, item) {
            return itemSum + (item.product.purchasePrice * item.quantity);
          });
    });
    // Subtract returned item costs
    final dateReturns = _returnsInRange;
    final returnedCOGS = dateReturns.fold(
      0.0,
      (sum, r) =>
          sum +
          r.items.fold(
            0.0,
            (itemSum, item) => itemSum + (item.purchasePrice * item.returnQty),
          ),
    );
    return cogs - returnedCOGS;
  }

  int get totalTransactions => filteredSales.length;

  int get totalItemsSold {
    final sold = filteredSales.fold(0, (sum, s) {
      return sum + s.items.fold(0, (itemSum, item) => itemSum + item.quantity);
    });
    // Subtract returned items in the date range
    final returnedQty = _returnsInRange.fold<int>(
      0,
      (sum, r) =>
          sum +
          r.items.fold<int>(0, (itemSum, item) => itemSum + item.returnQty),
    );
    return sold - returnedQty;
  }

  /// What a bill came to on average. Refunds are left out: they are counted
  /// against revenue, not against the size of a typical sale.
  double get averageTransaction => totalTransactions > 0
      ? filteredSales.fold(0.0, (sum, s) => sum + s.total) / totalTransactions
      : 0;

  double get margin =>
      totalRevenue > 0 ? (totalProfit / totalRevenue * 100) : 0;

  /// Left on credit (khata) by the sales in the range. Revenue counts these
  /// sales in full; this is the part not paid at the till.
  double get totalOnCredit =>
      filteredSales.fold(0.0, (sum, s) => sum + s.credit);

  /// Khata payments customers made in the range.
  double get creditPaymentsReceived {
    final payments = Get.isRegistered<CustomersController>()
        ? Get.find<CustomersController>().payments
        : const <CreditPaymentModel>[];
    return payments
        .where((p) => inDayRange(p.date, startDate.value, endDate.value))
        .fold(0.0, (sum, p) => sum + p.amount);
  }

  /// What stock bought from suppliers in the range came to.
  double get stockBought => Get.isRegistered<SuppliersController>()
      ? SupplierLedger.boughtBetween(
          Get.find<SuppliersController>().purchases,
          startDate.value,
          endDate.value,
        )
      : 0;

  /// What was paid to suppliers in the range.
  double get paidToSuppliers => Get.isRegistered<SuppliersController>()
      ? SupplierLedger.paidBetween(
          Get.find<SuppliersController>().payments,
          startDate.value,
          endDate.value,
        )
      : 0;

  /// What came in by each way of paying in the range: the sales' payments
  /// plus khata payments. Only methods that took money, in the order of
  /// [PaymentMethod].
  Map<PaymentMethod, double> get takenByMethod {
    final out = Payments.totals(filteredSales);
    final payments = Get.isRegistered<CustomersController>()
        ? Get.find<CustomersController>().payments
        : const <CreditPaymentModel>[];
    for (final p in payments.where(
      (p) => inDayRange(p.date, startDate.value, endDate.value),
    )) {
      out[p.method] = (out[p.method] ?? 0) + p.amount;
    }
    return {
      for (final m in PaymentMethod.values)
        if ((out[m] ?? 0) > Payments.tolerance) m: out[m]!,
    };
  }

  // =================== Staff ===================

  /// Sales and hours per person in the range. They add up to [totalRevenue].
  List<StaffLine> get staffLines {
    final staff = Get.isRegistered<StaffController>()
        ? Get.find<StaffController>()
        : null;
    final shifts = Get.isRegistered<ShiftsController>()
        ? Get.find<ShiftsController>().shifts.toList()
        : const <ShiftModel>[];
    String nameOf(String id) {
      if (id == 'owner') return 'Owner';
      final s = staff?.findById(id);
      if (s != null) return s.name;
      // Removed since: the name they clocked in under, if any.
      for (final sh in shifts.reversed) {
        if (sh.personId == id && sh.name.isNotEmpty) return sh.name;
      }
      return 'Removed staff';
    }

    return StaffReport.build(
      sales: filteredSales,
      returns: _returnsInRange,
      allSales: _salesController.sales,
      shifts: shifts,
      start: startDate.value,
      end: endDate.value,
      nameOf: nameOf,
    );
  }

  // =================== Waiters ===================

  /// Bills per waiter in the range; empty when no sale recorded a waiter.
  List<WaiterLine> get waiterLines => WaiterReport.build(
    sales: filteredSales,
    returns: _returnsInRange,
    allSales: _salesController.sales,
  );

  /// Service charge collected in the range, less what refunds gave back.
  double get totalServiceCharge => WaiterReport.serviceChargeKept(
    sales: filteredSales,
    returns: _returnsInRange,
    allSales: _salesController.sales,
  );

  // =================== Returns / Refunds ===================

  double get totalRefunds =>
      _returnsController.totalRefundsInRange(startDate.value, endDate.value);

  double get totalProfitReversed => _returnsController
      .totalProfitReversedInRange(startDate.value, endDate.value);

  int get totalReturnTransactions =>
      _returnsController.returnCountInRange(startDate.value, endDate.value);

  double get totalProfit => totalGrossProfit - totalProfitReversed;

  // =================== Expenses ===================

  double get totalExpenses =>
      _expensesController.totalExpensesInRange(startDate.value, endDate.value);

  Map<String, double> get expensesByCategory =>
      _expensesController.expensesByCategory(startDate.value, endDate.value);

  /// True profit = Gross profit - Profit reversed from returns - Expenses
  double get netProfit => totalProfit - totalExpenses;

  double get netMargin =>
      totalRevenue > 0 ? (netProfit / totalRevenue * 100) : 0;

  List<ExpenseCategoryData> get expenseBreakdownList {
    final map = expensesByCategory;
    final list = map.entries
        .map((e) => ExpenseCategoryData(category: e.key, amount: e.value))
        .toList();
    list.sort((a, b) => b.amount.compareTo(a.amount));
    return list;
  }

  // =================== Top Products ===================

  /// Per product, keyed by product id (name for very old records).
  Map<String, BreakdownLine> get _productSalesMap => breakdown(
    sales: filteredSales,
    returns: _returnsInRange,
    allSales: _salesController.sales,
    groupOf: (id, name, category) =>
        (key: id.isNotEmpty ? id : name, name: name, category: category),
  );

  List<BreakdownLine> get topProductsByQuantity {
    final list = _visible(_productSalesMap);
    list.sort((a, b) => b.quantity.compareTo(a.quantity));
    return list;
  }

  List<BreakdownLine> get topProductsByRevenue {
    final list = _visible(_productSalesMap);
    list.sort((a, b) => b.revenue.compareTo(a.revenue));
    return list;
  }

  // =================== Category Breakdown ===================

  Map<String, BreakdownLine> get categoryBreakdown => breakdown(
    sales: filteredSales,
    returns: _returnsInRange,
    allSales: _salesController.sales,
    groupOf: (id, name, category) {
      final cat = category.isEmpty ? 'Other' : category;
      return (key: cat, name: cat, category: cat);
    },
  );

  List<BreakdownLine> get categoryBreakdownList {
    final list = _visible(categoryBreakdown);
    list.sort((a, b) => b.revenue.compareTo(a.revenue));
    return list;
  }

  /// Lines with something still sold in the range (a fully returned product
  /// drops off the lists).
  static List<BreakdownLine> _visible(Map<String, BreakdownLine> map) =>
      map.values.where((l) => l.quantity > 0).toList();

  /// Units, revenue and profit per group (a product or a category) for
  /// [sales], less the [returns] recorded in the same days.
  ///
  /// Each unit counts what it really brought in: the checkout discount is
  /// spread across every unit of its sale (as refunds already do), so the
  /// groups add up to the Summary's revenue and profit instead of running
  /// higher whenever a bill was discounted. A returned item is put back in
  /// its own group even when its sale is from before the range (found in
  /// [allSales]).
  static Map<String, BreakdownLine> breakdown({
    required List<SaleModel> sales,
    required List<ReturnModel> returns,
    required List<SaleModel> allSales,
    required ({String key, String name, String category}) Function(
      String productId,
      String name,
      String category,
    )
    groupOf,
  }) {
    final map = <String, BreakdownLine>{};
    BreakdownLine line(String id, String name, String category) {
      final g = groupOf(id, name, category);
      return map.putIfAbsent(
        g.key,
        () => BreakdownLine(name: g.name, category: g.category),
      );
    }

    for (final sale in sales) {
      for (final item in sale.items) {
        final unit = sale.allocationFor(item);
        line(item.product.id, item.product.name, item.product.category)
          ..quantity += item.quantity
          ..revenue += unit.refundPerUnit * item.quantity
          ..profit += unit.profitPerUnit * item.quantity;
      }
    }

    final byId = {for (final s in allSales) s.id: s};
    for (final ret in returns) {
      final sale = byId[ret.saleId];
      for (final r in ret.items) {
        final orig = sale?.items.firstWhereOrNull(
          (i) => r.productId.isNotEmpty
              ? i.product.id == r.productId
              : i.product.name == r.name,
        );
        line(r.productId, r.name, orig?.product.category ?? '')
          ..quantity -= r.returnQty
          ..revenue -= r.totalRefund
          ..profit -= r.profitReversed;
      }
    }
    return map;
  }

  // =================== Inventory Valuation ===================

  double get inventoryRetailValue {
    return _productsController.products.fold(
      0,
      (sum, p) => p.trackStock ? sum + (p.discountedPrice * p.stock) : sum,
    );
  }

  double get inventoryCostValue {
    return _productsController.products.fold(
      0,
      (sum, p) => p.trackStock ? sum + (p.purchasePrice * p.stock) : sum,
    );
  }

  double get inventoryPotentialProfit {
    return inventoryRetailValue - inventoryCostValue;
  }

  int get totalStockUnits {
    return _productsController.products.fold(
      0,
      (sum, p) => p.trackStock ? sum + p.stock : sum,
    );
  }

  List<ProductModel> get lowStockProducts {
    final threshold = SettingsService.getSettings().lowStockThreshold;
    final list = _productsController.products
        .where((p) => p.isLowStock(threshold))
        .toList();
    list.sort((a, b) => a.stock.compareTo(b.stock));
    return list;
  }

  List<ProductModel> get outOfStockProducts {
    return _productsController.products.where((p) => p.isOutOfStock).toList();
  }

  // =================== Daily Sales (for chart) ===================

  Map<String, double> get dailyRevenue {
    final map = <String, double>{};
    for (final sale in filteredSales) {
      final key =
          '${sale.date.year}-${sale.date.month.toString().padLeft(2, '0')}-${sale.date.day.toString().padLeft(2, '0')}';
      map[key] = (map[key] ?? 0) + sale.total;
    }
    // Subtract refunds from their respective days
    final dateReturns = _returnsInRange;
    for (final ret in dateReturns) {
      final key =
          '${ret.date.year}-${ret.date.month.toString().padLeft(2, '0')}-${ret.date.day.toString().padLeft(2, '0')}';
      map[key] = (map[key] ?? 0) - ret.refundAmount;
    }
    return map;
  }
}

/// Units, revenue and profit for one product or category in a report.
class BreakdownLine {
  BreakdownLine({required this.name, required this.category});

  final String name;
  final String category;
  int quantity = 0;
  double revenue = 0;
  double profit = 0;
}

class ExpenseCategoryData {
  final String category;
  final double amount;

  ExpenseCategoryData({required this.category, required this.amount});
}
