import 'package:ad_shop_pos/data/models/supplier_model.dart';
import 'package:ad_shop_pos/data/services/day_range.dart';

/// One line of what the shop owes a supplier.
class SupplierEntry {
  /// True for stock bought, false for money paid.
  final bool isPurchase;
  final DateTime date;

  /// Signed: positive adds to what the shop owes, negative takes away.
  final double amount;

  /// What the shop owed after this entry.
  final double balanceAfter;

  /// The purchase or payment id.
  final String refId;

  /// A bill number, or how a payment was made.
  final String detail;

  const SupplierEntry({
    required this.isPurchase,
    required this.date,
    required this.amount,
    required this.balanceAfter,
    required this.refId,
    this.detail = '',
  });
}

/// A price the shop paid for a product, from one purchase.
class CostPoint {
  final DateTime date;
  final String supplierId;
  final String purchaseId;
  final int quantity;
  final double unitCost;

  const CostPoint({
    required this.date,
    required this.supplierId,
    required this.purchaseId,
    required this.quantity,
    required this.unitCost,
  });
}

/// What the shop owes its suppliers, worked out from purchases and payments
/// rather than stored, so it can never drift from them. Pure: no storage.
class SupplierLedger {
  SupplierLedger._();

  /// Amounts below this count as nothing owed (rounding dust).
  static const double epsilon = 0.005;

  /// What the shop owes each supplier, keyed by supplier id. Suppliers the
  /// shop owes nothing are left out.
  static Map<String, double> balances({
    required Iterable<PurchaseModel> purchases,
    required Iterable<SupplierPaymentModel> payments,
  }) {
    final owed = <String, double>{};
    for (final p in purchases) {
      if (p.isVoided || p.supplierId.isEmpty) continue;
      owed[p.supplierId] = (owed[p.supplierId] ?? 0) + p.total;
    }
    for (final p in payments) {
      if (p.supplierId.isEmpty) continue;
      owed[p.supplierId] = (owed[p.supplierId] ?? 0) - p.amount;
    }
    owed.removeWhere((_, v) => v < epsilon);
    return owed;
  }

  /// What the shop owes [supplierId] now (0 when settled).
  static double balanceOf(
    String supplierId, {
    required Iterable<PurchaseModel> purchases,
    required Iterable<SupplierPaymentModel> payments,
  }) {
    final entries = ledger(
      supplierId,
      purchases: purchases,
      payments: payments,
    );
    if (entries.isEmpty) return 0;
    final b = entries.last.balanceAfter;
    return b < epsilon ? 0 : b;
  }

  /// [supplierId]'s account, oldest first, with the running balance.
  static List<SupplierEntry> ledger(
    String supplierId, {
    required Iterable<PurchaseModel> purchases,
    required Iterable<SupplierPaymentModel> payments,
  }) {
    if (supplierId.isEmpty) return const [];
    final raw =
        <({bool buy, DateTime date, double amount, String id, String detail})>[
          for (final p in purchases)
            if (p.supplierId == supplierId && !p.isVoided)
              (
                buy: true,
                date: p.date,
                amount: p.total,
                id: p.id,
                detail: p.billNumber.isEmpty ? '' : 'Bill ${p.billNumber}',
              ),
          for (final p in payments)
            if (p.supplierId == supplierId)
              (
                buy: false,
                date: p.date,
                amount: -p.amount,
                id: p.id,
                detail: [
                  if (!p.method.isCash)
                    p.reference.isEmpty
                        ? p.method.label
                        : '${p.method.label} ${p.reference}',
                  if (p.note.isNotEmpty) p.note,
                ].join(' · '),
              ),
        ];
    // A purchase comes before the payment made with it.
    raw.sort((a, b) {
      final c = a.date.compareTo(b.date);
      if (c != 0) return c;
      return a.buy == b.buy ? 0 : (a.buy ? -1 : 1);
    });
    var running = 0.0;
    return [
      for (final e in raw)
        SupplierEntry(
          isPurchase: e.buy,
          date: e.date,
          amount: e.amount,
          balanceAfter: (running += e.amount),
          refId: e.id,
          detail: e.detail,
        ),
    ];
  }

  /// A product's cost price after buying [quantity] more at [unitCost]: the
  /// average of the stock on hand at its old cost and the new stock at what
  /// was paid. With nothing in stock (or a cost never set), the new price.
  static double averageCost({
    required int stockBefore,
    required double costBefore,
    required int quantity,
    required double unitCost,
  }) {
    if (quantity <= 0) return costBefore;
    if (stockBefore <= 0 || costBefore <= 0) return unitCost;
    final value = stockBefore * costBefore + quantity * unitCost;
    final cost = value / (stockBefore + quantity);
    // Whole paisa, so a price shows the same everywhere.
    return (cost * 100).roundToDouble() / 100;
  }

  /// Every price paid for [productId], newest first. Voided purchases are
  /// left out.
  static List<CostPoint> costHistory(
    String productId,
    Iterable<PurchaseModel> purchases,
  ) {
    final out = <CostPoint>[
      for (final p in purchases)
        if (!p.isVoided)
          for (final i in p.items)
            if (i.productId == productId)
              CostPoint(
                date: p.date,
                supplierId: p.supplierId,
                purchaseId: p.id,
                quantity: i.quantity,
                unitCost: i.unitCost,
              ),
    ];
    out.sort((a, b) => b.date.compareTo(a.date));
    return out;
  }

  /// What stock bought between [start] and [end] (whole days) came to.
  static double boughtBetween(
    Iterable<PurchaseModel> purchases,
    DateTime start,
    DateTime end,
  ) => purchases
      .where((p) => !p.isVoided && inDayRange(p.date, start, end))
      .fold(0.0, (a, p) => a + p.total);

  /// What was paid to suppliers between [start] and [end] (whole days).
  static double paidBetween(
    Iterable<SupplierPaymentModel> payments,
    DateTime start,
    DateTime end,
  ) => payments
      .where((p) => inDayRange(p.date, start, end))
      .fold(0.0, (a, p) => a + p.amount);

  /// How much of a purchase's [total] can be paid now: all of it at most.
  static double payableNow(double asked, double total) {
    if (asked <= 0) return 0;
    return asked > total ? total : asked;
  }
}
