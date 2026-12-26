import 'package:ad_shop_pos/data/models/credit_payment_model.dart';
import 'package:ad_shop_pos/data/models/return_model.dart';
import 'package:ad_shop_pos/data/models/sale_model.dart';

/// What moved a customer's balance.
enum KhataKind {
  /// A sale where part or all of the bill was put on credit.
  creditSale,

  /// The customer paid towards their balance.
  payment,

  /// A return on one of their sales was taken off what they owe instead of
  /// being paid back in cash.
  returnCredit,
}

/// One line of a customer's khata.
class KhataEntry {
  final KhataKind kind;
  final DateTime date;

  /// Signed: positive adds to what the customer owes, negative takes away.
  final double amount;

  /// What the customer owed after this entry.
  final double balanceAfter;

  /// The sale's invoice number, for credit sales and returns.
  final String invoiceNumber;

  /// The record behind the entry (sale, payment or return id).
  final String refId;
  final String note;

  const KhataEntry({
    required this.kind,
    required this.date,
    required this.amount,
    required this.balanceAfter,
    this.invoiceNumber = '',
    required this.refId,
    this.note = '',
  });
}

/// Customer balances ("khata"), worked out from the records rather than
/// stored, so they can never drift from the sales, returns and payments
/// they come from.
///
/// A customer owes the credit on their sales, less what they've paid and
/// less any returns that were taken off the balance.
class Khata {
  Khata._();

  /// Amounts below this are treated as nothing owed (rounding dust).
  static const double epsilon = 0.005;

  /// Every customer's balance, keyed by customer id. Customers who owe
  /// nothing are left out.
  static Map<String, double> balances({
    required Iterable<SaleModel> sales,
    required Iterable<ReturnModel> returns,
    required Iterable<CreditPaymentModel> payments,
  }) {
    final owed = <String, double>{};
    final saleCustomer = <String, String>{};
    for (final s in sales) {
      // A voided sale is owed by nobody.
      if (s.customerId.isEmpty || s.isVoided) continue;
      saleCustomer[s.id] = s.customerId;
      if (s.credit > 0) {
        owed[s.customerId] = (owed[s.customerId] ?? 0) + s.credit;
      }
    }
    for (final r in returns) {
      final customer = saleCustomer[r.saleId];
      if (customer == null || r.creditApplied <= 0) continue;
      owed[customer] = (owed[customer] ?? 0) - r.creditApplied;
    }
    for (final p in payments) {
      if (p.customerId.isEmpty) continue;
      owed[p.customerId] = (owed[p.customerId] ?? 0) - p.amount;
    }
    owed.removeWhere((_, v) => v < epsilon);
    return owed;
  }

  /// What one customer owes now (0 when settled).
  static double balanceOf(
    String customerId, {
    required Iterable<SaleModel> sales,
    required Iterable<ReturnModel> returns,
    required Iterable<CreditPaymentModel> payments,
  }) {
    final entries = ledger(
      customerId,
      sales: sales,
      returns: returns,
      payments: payments,
    );
    if (entries.isEmpty) return 0;
    final b = entries.last.balanceAfter;
    return b < epsilon ? 0 : b;
  }

  /// One customer's khata, oldest first, with the running balance.
  static List<KhataEntry> ledger(
    String customerId, {
    required Iterable<SaleModel> sales,
    required Iterable<ReturnModel> returns,
    required Iterable<CreditPaymentModel> payments,
  }) {
    if (customerId.isEmpty) return const [];
    final raw = <({KhataKind kind, DateTime date, double amount, String inv,
        String id, String note})>[];
    final theirSales = <String, SaleModel>{};
    for (final s in sales) {
      if (s.customerId != customerId || s.isVoided) continue;
      theirSales[s.id] = s;
      if (s.credit > 0) {
        raw.add((
          kind: KhataKind.creditSale,
          date: s.date,
          amount: s.credit,
          inv: s.invoiceNumber,
          id: s.id,
          note: '',
        ));
      }
    }
    for (final r in returns) {
      final sale = theirSales[r.saleId];
      if (sale == null || r.creditApplied <= 0) continue;
      raw.add((
        kind: KhataKind.returnCredit,
        date: r.date,
        amount: -r.creditApplied,
        inv: sale.invoiceNumber,
        id: r.id,
        note: r.reason,
      ));
    }
    for (final p in payments) {
      if (p.customerId != customerId) continue;
      raw.add((
        kind: KhataKind.payment,
        date: p.date,
        amount: -p.amount,
        inv: '',
        id: p.id,
        // A card, wallet or bank payment says so, with its reference.
        note: [
          if (!p.method.isCash)
            p.reference.isEmpty
                ? p.method.label
                : '${p.method.label} ${p.reference}',
          if (p.note.isNotEmpty) p.note,
        ].join(' · '),
      ));
    }
    raw.sort((a, b) => a.date.compareTo(b.date));
    var running = 0.0;
    return [
      for (final e in raw)
        KhataEntry(
          kind: e.kind,
          date: e.date,
          amount: e.amount,
          balanceAfter: (running += e.amount),
          invoiceNumber: e.inv,
          refId: e.id,
          note: e.note,
        ),
    ];
  }

  /// How much of a refund to take off the customer's balance rather than
  /// pay back in cash: all of it, up to what they owe.
  static double creditForRefund(double refund, double balance) {
    if (refund <= 0 || balance < epsilon) return 0;
    return refund < balance ? refund : balance;
  }
}
