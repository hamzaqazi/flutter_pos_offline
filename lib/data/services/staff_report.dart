import 'package:ad_shop_pos/data/models/return_model.dart';
import 'package:ad_shop_pos/data/models/sale_model.dart';
import 'package:ad_shop_pos/data/models/shift_model.dart';
import 'package:ad_shop_pos/data/services/day_range.dart';

/// One person's sales and hours over a report's days.
class StaffLine {
  StaffLine({required this.personId, required this.name});

  /// A staff id, or 'owner'.
  final String personId;
  final String name;

  int sales = 0;
  int itemsSold = 0;

  /// What their sales came to, before refunds.
  double sold = 0;

  /// Refunds in the range against sales they made.
  double refunds = 0;
  double onCredit = 0;

  /// Profit on their sales, less the profit reversed by those refunds.
  double profit = 0;
  Duration worked = Duration.zero;

  /// Their sales after refunds. Across everyone these add up to the
  /// Summary's revenue.
  double get netSales => sold - refunds;
  double get averageSale => sales > 0 ? sold / sales : 0;

  /// Net sales per hour on shift; null when no shift was clocked.
  double? get perHour {
    final h = worked.inMinutes / 60;
    return h > 0 ? netSales / h : null;
  }
}

/// Sales per person for a report. Pure: no storage.
class StaffReport {
  /// The person a sale or refund belongs to: the owner's carry no cashier id.
  static String personOf(String cashierId) =>
      cashierId.isEmpty ? 'owner' : cashierId;

  /// Everyone who sold or worked between [start] and [end] (whole days),
  /// most net sales first.
  ///
  /// [sales] and [returns] are already limited to the range, as the Summary
  /// uses them, so the people add up to its revenue. A refund counts against
  /// whoever made the sale, found in [allSales]. Hours come from shifts that
  /// started in the range, open ones up to [now].
  static List<StaffLine> build({
    required List<SaleModel> sales,
    required List<ReturnModel> returns,
    required List<SaleModel> allSales,
    required List<ShiftModel> shifts,
    required DateTime start,
    required DateTime end,
    required String Function(String personId) nameOf,
    DateTime? now,
  }) {
    final at = now ?? DateTime.now();
    final lines = <String, StaffLine>{};
    StaffLine line(String id) =>
        lines.putIfAbsent(id, () => StaffLine(personId: id, name: nameOf(id)));

    for (final s in sales.where((s) => !s.isVoided)) {
      final l = line(personOf(s.cashierId))
        ..sales += 1
        ..sold += s.total
        ..onCredit += s.credit
        ..profit += s.profit;
      for (final i in s.items) {
        l.itemsSold += i.quantity;
      }
    }

    final byId = {for (final s in allSales) s.id: s};
    for (final r in returns) {
      final seller = personOf(byId[r.saleId]?.cashierId ?? '');
      final l = line(seller)
        ..refunds += r.refundAmount
        ..profit -= r.refundProfit;
      for (final i in r.items) {
        l.itemsSold -= i.returnQty;
      }
    }

    for (final sh in shifts) {
      if (!inDayRange(sh.clockIn, start, end)) continue;
      line(sh.personId).worked += sh.length(at);
    }

    return lines.values.toList()
      ..sort((a, b) => b.netSales.compareTo(a.netSales));
  }
}
