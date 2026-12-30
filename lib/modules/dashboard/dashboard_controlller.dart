import 'dart:async';

import 'package:ad_shop_pos/data/services/auto_backup_service.dart';
import 'package:ad_shop_pos/data/services/day_range.dart';
import 'package:ad_shop_pos/data/services/settings_service.dart';
import 'package:ad_shop_pos/modules/expenses/expenses_controller.dart';
import 'package:ad_shop_pos/modules/products/products_controller.dart';
import 'package:ad_shop_pos/modules/returns/returns_controller.dart';
import 'package:ad_shop_pos/modules/sales/sales_controller.dart';
import 'package:get/get.dart';

class DashboardController extends GetxController {
  final ProductsController productsController = Get.find();
  final SalesController salesController = Get.find();
  final ReturnsController returnsController = Get.find();
  final ExpensesController expensesController = Get.find();

  // All-time stats
  RxInt totalProducts = 0.obs;
  RxInt totalSales = 0.obs;
  RxDouble totalRevenue = 0.0.obs;
  RxDouble totalGrossProfit = 0.0.obs; // Revenue - COGS
  RxDouble totalProfit = 0.0.obs; // Gross profit - returns
  RxDouble totalNetProfit = 0.0.obs; // Gross profit - returns - expenses
  RxInt lowStockCount = 0.obs;
  RxDouble totalRefunds = 0.0.obs;
  RxInt totalReturnCount = 0.obs;
  RxDouble totalExpenses = 0.0.obs;

  // Today's stats
  RxInt todaySales = 0.obs;
  RxDouble todayRevenue = 0.0.obs; // Sales minus refunds paid today
  RxDouble todayGrossSales = 0.0.obs;
  RxDouble todayRefunds = 0.0.obs; // Paid back today, for sales of any day
  RxInt todayReturnCount = 0.obs;
  RxDouble todayGrossProfit = 0.0.obs;
  RxDouble todayProfit = 0.0.obs; // After returns
  RxDouble todayExpenses = 0.0.obs;

  /// The day the "Today" figures are for; changes at midnight.
  final day = DateTime.now().obs;

  @override
  void onInit() {
    super.onInit();

    ever(productsController.products, (_) => _recalcProducts());
    ever(salesController.sales, (_) => _recalcSales());
    ever(returnsController.returns, (_) => _recalcSales());
    ever(expensesController.expenses, (_) => _recalcSales());

    _recalcProducts();
    _recalcSales();
    _scheduleMidnight();
  }

  /// Recounts "Today" when the day changes while the app stays open, so the
  /// Home screen never shows yesterday's takings as today's.
  Timer? _midnight;
  void _scheduleMidnight() {
    _midnight?.cancel();
    final now = DateTime.now();
    final next = DateTime(now.year, now.month, now.day + 1);
    _midnight = Timer(next.difference(now) + const Duration(seconds: 1), () {
      _recalcSales();
      _scheduleMidnight();
    });
  }

  @override
  void onClose() {
    _midnight?.cancel();
    super.onClose();
  }

  Future<void> refreshData() async {
    productsController.loadProducts();
    salesController.loadSales();
    returnsController.loadReturns();
    expensesController.loadExpenses();
    _recalcProducts();
    _recalcSales();
    AutoBackupService.lastBackupAgo; // Refresh the last backup time
  }

  void _recalcProducts() {
    totalProducts.value = productsController.products.length;
    final threshold = SettingsService.getSettings().lowStockThreshold;
    lowStockCount.value = productsController.products
        .where((p) => p.isLowStock(threshold))
        .length;
  }

  void _recalcSales() {
    // All-time stats
    totalSales.value = salesController.activeSales.length;
    // Net revenue = gross sales - refunds
    final grossRevenue = salesController.activeSales.fold<double>(
      0,
      (sum, sale) => sum + sale.total,
    );
    totalRevenue.value = grossRevenue - returnsController.totalRefunds;
    totalGrossProfit.value = salesController.activeSales.fold<double>(
      0,
      (sum, sale) => sum + sale.profit,
    );
    totalRefunds.value = returnsController.totalRefunds;
    totalReturnCount.value = returnsController.returns.length;
    totalExpenses.value = expensesController.expenses.fold<double>(
      0,
      (sum, e) => sum + e.amount,
    );

    // Profit after returns
    totalProfit.value =
        totalGrossProfit.value - returnsController.totalProfitReversed;
    // Net profit after returns + expenses
    totalNetProfit.value = totalProfit.value - totalExpenses.value;

    // Today's stats
    final now = DateTime.now();
    day.value = DateTime(now.year, now.month, now.day);
    final todaySalesList = salesController.activeSales
        .where((s) => inDayRange(s.date, now, now))
        .toList();
    todaySales.value = todaySalesList.length;
    // Today's net revenue = gross sales - refunds
    final todayGrossRevenue = todaySalesList.fold<double>(
      0,
      (sum, s) => sum + s.total,
    );
    final todayReturns = returnsController.returns
        .where((r) => inDayRange(r.date, now, now))
        .toList();
    final todayRefundAmount = todayReturns.fold<double>(
      0,
      (sum, r) => sum + r.refundAmount,
    );
    todayGrossSales.value = todayGrossRevenue;
    todayRefunds.value = todayRefundAmount;
    todayReturnCount.value = todayReturns.length;
    // Refunds count on the day the money goes back, like the till, so a
    // day with returns of older sales and few new sales can be negative.
    todayRevenue.value = todayGrossRevenue - todayRefundAmount;
    todayGrossProfit.value = todaySalesList.fold<double>(
      0,
      (sum, s) => sum + s.profit,
    );

    // Today's returns
    final todayReturnsProfitReversed = returnsController.returns
        .where((r) => inDayRange(r.date, now, now))
        .fold<double>(0, (sum, r) => sum + r.refundProfit);
    todayProfit.value = todayGrossProfit.value - todayReturnsProfitReversed;

    // Today's expenses
    todayExpenses.value = expensesController.expenses
        .where((e) => inDayRange(e.date, now, now))
        .fold<double>(0, (sum, e) => sum + e.amount);
  }
}
