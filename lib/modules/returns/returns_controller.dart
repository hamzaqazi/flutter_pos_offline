import 'package:ad_shop_pos/data/models/return_model.dart';
import 'package:ad_shop_pos/data/services/auto_backup_service.dart';
import 'package:ad_shop_pos/data/models/sale_model.dart';
import 'package:ad_shop_pos/data/services/hive_service.dart';
import 'package:ad_shop_pos/modules/customers/customers_controller.dart';
import 'package:ad_shop_pos/modules/products/products_controller.dart';
import 'package:ad_shop_pos/modules/sales/sales_controller.dart';
import 'package:ad_shop_pos/data/services/khata.dart';
import 'package:get/get.dart';
import 'package:ad_shop_pos/modules/staff/staff_controller.dart';
import 'package:ad_shop_pos/data/services/day_range.dart';
import 'package:hive/hive.dart';
import 'package:ad_shop_pos/modules/audit/audit_log_controller.dart';
import 'package:ad_shop_pos/data/models/audit_entry_model.dart';

class ReturnsController extends GetxController {
  final returns = <ReturnModel>[].obs;

  @override
  void onInit() {
    loadReturns();
    super.onInit();
  }

  void loadReturns() {
    final data = HiveService.returnsBox.values.toList();
    returns.assignAll(
      data.map((e) => ReturnModel.fromMap(Map<dynamic, dynamic>.from(e))),
    );
  }

  /// Process a return/refund for a given sale.
  /// [saleId] - the original sale ID
  /// [returnItems] - list of ReturnItemModel with returnQty set
  /// [reason] - optional reason
  void processReturn({
    required String saleId,
    required List<ReturnItemModel> returnItems,
    String reason = '',
  }) {
    AutoBackupService.markDataChanged();
    if (returnItems.isEmpty || returnItems.every((i) => i.returnQty <= 0)) {
      Get.snackbar("No items", "Select at least one item to return");
      return;
    }

    // Filter out items with 0 return qty
    final validItems = returnItems.where((i) => i.returnQty > 0).toList();

    final returnId = DateTime.now().microsecondsSinceEpoch.toString();

    final totalRefund = validItems.fold<double>(
      0,
      (sum, item) => sum + item.totalRefund,
    );
    final totalProfitReversed = validItems.fold<double>(
      0,
      (sum, item) => sum + item.profitReversed,
    );

    final creditApplied = creditForRefund(saleId, totalRefund);

    final returnRecord = ReturnModel(
      id: returnId,
      saleId: saleId,
      items: validItems,
      refundAmount: totalRefund,
      refundProfit: totalProfitReversed,
      creditApplied: creditApplied,
      reason: reason,
      cashierId: Get.isRegistered<StaffController>()
          ? Get.find<StaffController>().activeCashierId.value ?? ''
          : '',
      date: DateTime.now(),
    );

    // Save to Hive
    HiveService.returnsBox.put(returnId, returnRecord.toMap());
    returns.add(returnRecord);

    final inv =
        Get.find<SalesController>().sales
            .firstWhereOrNull((s) => s.id == saleId)
            ?.invoiceNumber ??
        '';
    AuditLogController.record(
      AuditAction.refund,
      [
        inv.isEmpty ? 'A sale' : inv,
        _fmtCurrency(totalRefund),
        '${validItems.fold<int>(0, (s, i) => s + i.returnQty)} item(s)',
        if (reason.trim().isNotEmpty) reason.trim(),
      ].join(' · '),
      refId: returnId,
      amount: totalRefund,
    );

    // Auto-restock returned items
    final productsController = Get.find<ProductsController>();
    for (final item in validItems) {
      final product = productsController.products.firstWhereOrNull(
        (p) => p.id == item.productId,
      );
      if (product != null && product.trackStock) {
        productsController.updateStock(
          product.id,
          product.stock + item.returnQty,
        );
      }
    }

    Get.snackbar(
      "Return processed",
      "${creditApplied > 0 ? "${_fmtCurrency(creditApplied)} off their balance${totalRefund - creditApplied > Khata.epsilon ? " · ${_fmtCurrency(totalRefund - creditApplied)} cash back" : ""}" : "Refund: ${_fmtCurrency(totalRefund)}"} • ${validItems.fold<int>(0, (s, i) => s + i.returnQty)} item(s) restocked",
      snackPosition: SnackPosition.BOTTOM,
    );
  }

  /// How much of a [refund] on [saleId] comes off the customer's credit
  /// balance instead of being paid back in cash: as much as they owe. A
  /// walk-in sale, or a customer who owes nothing, gets it all in cash.
  double creditForRefund(String saleId, double refund) {
    final sale = Get.find<SalesController>().sales.firstWhereOrNull(
      (s) => s.id == saleId,
    );
    if (sale == null || !sale.hasCustomer) return 0;
    final owed = Get.find<CustomersController>().balanceOf(sale.customerId);
    return Khata.creditForRefund(refund, owed);
  }

  /// Delete a return record (does NOT undo the restock).
  void deleteReturn(String id) {
    AutoBackupService.markDataChanged();
    final r = returns.firstWhereOrNull((x) => x.id == id);
    if (r != null) {
      final inv =
          Get.find<SalesController>().sales
              .firstWhereOrNull((s) => s.id == r.saleId)
              ?.invoiceNumber ??
          '';
      AuditLogController.record(
        AuditAction.returnDeleted,
        '${inv.isEmpty ? 'A return' : 'Return on $inv'} · '
        '${_fmtCurrency(r.refundAmount)}',
        refId: id,
        amount: r.refundAmount,
      );
    }
    returns.removeWhere((r) => r.id == id);
    HiveService.returnsBox.delete(id);
  }

  /// Returns for a specific sale.
  List<ReturnModel> returnsForSale(String saleId) {
    return returns.where((r) => r.saleId == saleId).toList();
  }

  /// Total refund amount across all returns.
  double get totalRefunds => returns.fold(0, (sum, r) => sum + r.refundAmount);

  /// Total profit reversed across all returns.
  double get totalProfitReversed =>
      returns.fold(0, (sum, r) => sum + r.refundProfit);

  /// Returns recorded between [start] and the end of the [end] day.
  List<ReturnModel> returnsInRange(DateTime start, DateTime end) {
    return returns.where((r) => inDayRange(r.date, start, end)).toList();
  }

  /// Total refunds in a date range.
  double totalRefundsInRange(DateTime start, DateTime end) =>
      returnsInRange(start, end).fold(0, (sum, r) => sum + r.refundAmount);

  /// Total profit reversed in a date range.
  double totalProfitReversedInRange(DateTime start, DateTime end) =>
      returnsInRange(start, end).fold(0, (sum, r) => sum + r.refundProfit);

  /// Number of return transactions in a date range.
  int returnCountInRange(DateTime start, DateTime end) =>
      returnsInRange(start, end).length;

  /// Check how many units of a product have already been returned from a sale.
  ///
  /// [name] tells apart lines of one product sold with different sizes or
  /// add-ons ("Latte · Large", "Latte · Small").
  int alreadyReturnedQty(String saleId, String productId, {String? name}) {
    final saleReturns = returnsForSale(saleId);
    int total = 0;
    for (final ret in saleReturns) {
      for (final item in ret.items) {
        if (item.productId == productId && (name == null || item.name == name)) {
          total += item.returnQty;
        }
      }
    }
    return total;
  }

  /// Whether anything at all has been given back from [saleId].
  bool hasReturns(String saleId) => returnsForSale(saleId).isNotEmpty;

  /// True once every unit sold in [sale] has been given back.
  ///
  /// Compares per product rather than by a total, so a sale with two of one
  /// item and one of another is only "fully returned" when all three are back —
  /// returning one unit of each would otherwise look like a complete return.
  bool isFullyReturned(SaleModel sale) {
    if (sale.items.isEmpty) return false;
    for (final item in sale.items) {
      if (alreadyReturnedQty(
            sale.id,
            item.product.id,
            name: item.product.name,
          ) <
          item.quantity) {
        return false;
      }
    }
    return true;
  }

  String _fmtCurrency(double value) {
    final rounded = value.round().abs();
    final sign = value < 0 ? '-' : '';
    String symbol = 'Rs';
    try {
      final box = Hive.box('settings');
      final data = box.get('shop');
      if (data != null && data['currencySymbol'] != null) {
        symbol = data['currencySymbol'];
      }
    } catch (_) {}
    final digits = rounded.toString();
    final buffer = StringBuffer();
    for (int i = 0; i < digits.length; i++) {
      if (i != 0 && (digits.length - i) % 3 == 0) buffer.write(',');
      buffer.write(digits[i]);
    }
    return '$symbol $sign$buffer';
  }
}
