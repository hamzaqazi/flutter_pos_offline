import 'package:ad_shop_pos/data/models/return_model.dart';
import 'package:ad_shop_pos/data/models/sale_model.dart';

/// One waiter's tables over a report's days.
class WaiterLine {
  WaiterLine(this.name);

  final String name;

  /// Bills they served (one per table sitting).
  int tables = 0;

  /// What those bills came to, before refunds.
  double sold = 0;

  /// Service charge on their bills, less the share given back with refunds.
  double serviceCharge = 0;

  /// Refunds in the range against bills they served.
  double refunds = 0;

  double get netSales => sold - refunds;
  double get averageBill => tables > 0 ? sold / tables : 0;
}

/// Sales per waiter, for commission and tips. Pure: no storage.
class WaiterReport {
  /// The part of a refund of [refund] on [sale] that was service charge:
  /// refunds give it back in proportion to the bill.
  static double serviceShareOf(SaleModel sale, double refund) =>
      sale.total > 0 ? refund * sale.serviceCharge / sale.total : 0;

  /// Every waiter with a bill in [sales] (already limited to the range, as
  /// the Summary uses them), most net sales first. A refund in [returns]
  /// counts against whoever served the bill, found in [allSales]. Sales
  /// without a waiter are left out.
  static List<WaiterLine> build({
    required List<SaleModel> sales,
    required List<ReturnModel> returns,
    required List<SaleModel> allSales,
  }) {
    final lines = <String, WaiterLine>{};
    // Names are matched without case, and shown as first written.
    WaiterLine line(String name) =>
        lines.putIfAbsent(name.toLowerCase(), () => WaiterLine(name));

    for (final s in sales) {
      if (s.isVoided || s.waiter.isEmpty) continue;
      line(s.waiter)
        ..tables += 1
        ..sold += s.total
        ..serviceCharge += s.serviceCharge;
    }

    final byId = {for (final s in allSales) s.id: s};
    for (final r in returns) {
      final sale = byId[r.saleId];
      if (sale == null || sale.waiter.isEmpty) continue;
      line(sale.waiter)
        ..refunds += r.refundAmount
        ..serviceCharge -= serviceShareOf(sale, r.refundAmount);
    }

    return lines.values.toList()
      ..sort((a, b) => b.netSales.compareTo(a.netSales));
  }

  /// Service charge collected over [sales], less what [returns] gave back.
  static double serviceChargeKept({
    required List<SaleModel> sales,
    required List<ReturnModel> returns,
    required List<SaleModel> allSales,
  }) {
    var total = 0.0;
    for (final s in sales) {
      if (!s.isVoided) total += s.serviceCharge;
    }
    final byId = {for (final s in allSales) s.id: s};
    for (final r in returns) {
      final sale = byId[r.saleId];
      if (sale != null) total -= serviceShareOf(sale, r.refundAmount);
    }
    return total;
  }
}
