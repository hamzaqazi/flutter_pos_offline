import 'package:ad_shop_pos/data/models/payment_model.dart';
import 'package:ad_shop_pos/data/models/sale_model.dart';

/// What the cashier entered for one way of paying. For cash, [amount] is
/// what the customer handed over, change included.
class PaymentEntry {
  PaymentEntry(this.method, [this.amount = 0, this.reference = '']);
  PaymentMethod method;
  double amount;
  String reference;
}

/// A bill's payments worked out: what each method paid towards it, the
/// change, and what is still owed.
class Settlement {
  const Settlement({
    required this.applied,
    required this.cashTendered,
    required this.change,
    required this.short,
    required this.nonCashOver,
  });

  /// The payments to store: each method's part of the bill, cash net of
  /// change.
  final List<SalePayment> applied;

  /// Cash handed over, before change.
  final double cashTendered;
  final double change;

  /// What the payments fall short of the bill by (0 when covered).
  final double short;

  /// Card or wallet payments came to more than the bill. Change is only
  /// given from cash, so this can't be accepted.
  final bool nonCashOver;

  double get paid => applied.fold(0, (a, p) => a + p.amount);
  bool get covers => short <= Payments.tolerance && !nonCashOver;
}

/// Payments at checkout and in the records. Pure: no storage.
class Payments {
  /// Half a paisa: amounts closer than this count as equal.
  static const tolerance = 0.005;

  /// Settles [entries] against a bill of [total].
  static Settlement settle(List<PaymentEntry> entries, double total) {
    var cash = 0.0, other = 0.0;
    for (final e in entries) {
      if (e.amount <= 0) continue;
      e.method.isCash ? cash += e.amount : other += e.amount;
    }
    final received = cash + other;
    final excess = received - total;
    final change = excess > tolerance ? (excess < cash ? excess : cash) : 0.0;
    final short = total - received > tolerance ? total - received : 0.0;
    final kept = cash - change;
    return Settlement(
      applied: [
        for (final e in entries)
          if (!e.method.isCash && e.amount > 0)
            SalePayment(e.method, e.amount, reference: e.reference.trim()),
        if (kept > tolerance) SalePayment(PaymentMethod.cash, kept),
      ],
      cashTendered: cash,
      change: change,
      short: short,
      nonCashOver: other > total + tolerance,
    );
  }

  /// [sale]'s payments. Sales from before payment methods were all cash:
  /// the bill less what went on credit.
  static List<SalePayment> of(SaleModel sale) {
    if (sale.payments.isNotEmpty) return sale.payments;
    final paid = sale.total - sale.credit;
    return paid > tolerance ? [SalePayment(PaymentMethod.cash, paid)] : [];
  }

  /// What [sale] took in [method].
  static double paidBy(SaleModel sale, PaymentMethod method) =>
      of(sale).where((p) => p.method == method).fold(0, (a, p) => a + p.amount);

  /// What [sale] took in anything but cash.
  static double nonCash(SaleModel sale) =>
      of(sale).where((p) => !p.method.isCash).fold(0, (a, p) => a + p.amount);

  /// The methods [sale] was paid with, e.g. "Cash", "JazzCash",
  /// "Cash + Card". Empty for a sale left wholly on credit.
  static String label(SaleModel sale) {
    final seen = <PaymentMethod>[];
    for (final p in of(sale)) {
      if (!seen.contains(p.method)) seen.add(p.method);
    }
    return seen.map((m) => m.short).join(' + ');
  }

  /// Totals per method across [sales], in the order of [PaymentMethod].
  static Map<PaymentMethod, double> totals(Iterable<SaleModel> sales) {
    final out = {for (final m in PaymentMethod.values) m: 0.0};
    for (final s in sales) {
      for (final p in of(s)) {
        out[p.method] = out[p.method]! + p.amount;
      }
    }
    out.removeWhere((_, v) => v.abs() < tolerance);
    return out;
  }

  /// The payment lines of a receipt, as (label, amount or text). Sales
  /// recorded before payment methods show cash and change as before.
  static List<(String, String)> receiptLines({
    required List<SalePayment> payments,
    required double cash,
    required double change,
    required double credit,
    required String Function(num) money,
  }) {
    if (payments.isEmpty) {
      return credit > 0
          ? [('Paid', money(cash)), ('On credit', money(credit))]
          : [('Cash', money(cash)), ('Change', money(change))];
    }
    final lines = <(String, String)>[];
    for (final p in payments.where((p) => !p.method.isCash)) {
      lines.add((p.method.label, money(p.amount)));
      if (p.reference.isNotEmpty) lines.add(('  Ref', p.reference));
    }
    if (payments.any((p) => p.method.isCash) || cash > tolerance) {
      lines.add(('Cash', money(cash)));
      if (change > tolerance) lines.add(('Change', money(change)));
    }
    if (credit > tolerance) lines.add(('On credit', money(credit)));
    return lines;
  }
}
