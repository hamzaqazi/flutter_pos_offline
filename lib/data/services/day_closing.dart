import 'package:ad_shop_pos/data/models/supplier_model.dart';
import 'package:ad_shop_pos/data/models/credit_payment_model.dart';
import 'package:ad_shop_pos/data/models/day_close_model.dart';
import 'package:ad_shop_pos/data/models/expense_model.dart';
import 'package:ad_shop_pos/data/models/payment_model.dart';
import 'package:ad_shop_pos/data/models/return_model.dart';
import 'package:ad_shop_pos/data/models/sale_model.dart';
import 'package:ad_shop_pos/data/models/shift_model.dart';
import 'package:ad_shop_pos/data/services/day_range.dart';
import 'package:ad_shop_pos/data/services/payments.dart';

/// One person's part of a day's takings.
class DayPersonLine {
  DayPersonLine({required this.personId, required this.name});

  /// A staff id, or 'owner'.
  final String personId;
  final String name;

  int sales = 0;
  double sold = 0;
  double onCredit = 0;
  double paymentsReceived = 0;
  double cashRefunds = 0;

  /// Taken by card, wallet or bank, for sales and khata payments: not in
  /// the drawer.
  double nonCash = 0;

  /// Cash they should have put in the drawer.
  double get moneyIn =>
      sold - onCredit + paymentsReceived - nonCash - cashRefunds;
}

/// A whole day's takings across every shift.
class DayFigures {
  DayFigures({
    required this.sales,
    required this.sold,
    required this.onCredit,
    required this.paymentsReceived,
    required this.cashRefunds,
    required this.refunds,
    required this.expenses,
    required this.people,
    this.nonCashSales = 0,
    this.nonCashPayments = 0,
    this.otherMethods = const {},
    this.paidToSuppliers = 0,
  });

  /// Number of sales.
  final int sales;

  /// What the sales came to.
  final double sold;

  /// Left on credit (khata) by those sales.
  final double onCredit;

  /// Khata payments received from customers.
  final double paymentsReceived;

  /// Refunds handed back in cash.
  final double cashRefunds;

  /// Every refund, cash or taken off a khata balance.
  final double refunds;

  /// Shop expenses dated that day.
  final double expenses;

  /// Takings per person, most money in first.
  final List<DayPersonLine> people;

  /// Paid for the day's sales by card, wallet or bank.
  final double nonCashSales;

  /// Khata payments received by card, wallet or bank.
  final double nonCashPayments;

  /// Everything taken other than cash, sales and khata payments together,
  /// per method. Only methods that took money are listed.
  final Map<PaymentMethod, double> otherMethods;

  /// Cash paid to suppliers out of the drawer that day.
  final double paidToSuppliers;

  /// Paid in cash at the till for the day's sales.
  double get cashFromSales => sold - onCredit - nonCashSales;

  /// Khata payments received in cash.
  double get cashPaymentsReceived => paymentsReceived - nonCashPayments;

  /// Cash that came in less cash refunds, before expenses.
  double get moneyIn => cashFromSales + cashPaymentsReceived - cashRefunds;

  /// What the drawer should hold at the end of the day: [opening] cash plus
  /// [moneyIn], less expenses when they were paid out of the drawer, less
  /// cash paid to suppliers from it.
  double expected(double opening, {required bool expensesFromDrawer}) =>
      opening + moneyIn - (expensesFromDrawer ? expenses : 0) - paidToSuppliers;

  bool get isEmpty =>
      sales == 0 && paymentsReceived == 0 && refunds == 0 && expenses == 0;
}

/// End-of-day closing worked out from the saved records. Pure: no storage.
class DayClosing {
  static String _person(String cashierId) =>
      cashierId.isEmpty ? 'owner' : cashierId;

  /// Everything that happened on [day] (the whole calendar day).
  static DayFigures figures(
    DateTime day, {
    required List<SaleModel> sales,
    List<ReturnModel> returns = const [],
    List<CreditPaymentModel> payments = const [],
    List<ExpenseModel> expenses = const [],
    List<SupplierPaymentModel> supplierPayments = const [],
    required String Function(String personId) nameOf,
  }) {
    bool on(DateTime t) => inDayRange(t, day, day);
    final people = <String, DayPersonLine>{};
    DayPersonLine line(String cashierId) {
      final id = _person(cashierId);
      return people.putIfAbsent(
        id,
        () => DayPersonLine(personId: id, name: nameOf(id)),
      );
    }

    var count = 0;
    var sold = 0.0, credit = 0.0, received = 0.0, cashBack = 0.0;
    var refunds = 0.0, otherSales = 0.0, otherPayments = 0.0;
    final other = <PaymentMethod, double>{};
    for (final s in sales.where((s) => on(s.date) && !s.isVoided)) {
      count++;
      sold += s.total;
      credit += s.credit;
      var nonCash = 0.0;
      for (final p in Payments.of(s).where((p) => !p.method.isCash)) {
        nonCash += p.amount;
        other[p.method] = (other[p.method] ?? 0) + p.amount;
      }
      otherSales += nonCash;
      line(s.cashierId)
        ..sales += 1
        ..sold += s.total
        ..onCredit += s.credit
        ..nonCash += nonCash;
    }
    for (final p in payments.where((p) => on(p.date))) {
      received += p.amount;
      final person = line(p.cashierId)..paymentsReceived += p.amount;
      if (!p.method.isCash) {
        otherPayments += p.amount;
        person.nonCash += p.amount;
        other[p.method] = (other[p.method] ?? 0) + p.amount;
      }
    }
    for (final r in returns.where((r) => on(r.date))) {
      refunds += r.refundAmount;
      cashBack += r.cashRefund;
      line(r.cashierId).cashRefunds += r.cashRefund;
    }
    final spent = expenses
        .where((e) => on(e.date))
        .fold<double>(0, (a, e) => a + e.amount);
    final toSuppliers = supplierPayments
        .where((p) => p.outOfDrawer && on(p.date))
        .fold<double>(0, (a, p) => a + p.amount);

    return DayFigures(
      sales: count,
      sold: sold,
      onCredit: credit,
      paymentsReceived: received,
      cashRefunds: cashBack,
      refunds: refunds,
      expenses: spent,
      paidToSuppliers: toSuppliers,
      nonCashSales: otherSales,
      nonCashPayments: otherPayments,
      otherMethods: {
        for (final m in PaymentMethod.values)
          if ((other[m] ?? 0) > Payments.tolerance) m: other[m]!,
      },
      people: people.values.toList()
        ..sort((a, b) => b.moneyIn.compareTo(a.moneyIn)),
    );
  }

  /// The close of the latest day before [day], if any.
  static DayCloseModel? previousBefore(
    DateTime day,
    Iterable<DayCloseModel> closings,
  ) {
    final id = DayCloseModel.idFor(day);
    DayCloseModel? best;
    for (final c in closings) {
      // 'yyyy-mm-dd' ids sort as dates.
      if (c.id.compareTo(id) >= 0) continue;
      if (best == null || c.id.compareTo(best.id) > 0) best = c;
    }
    return best;
  }

  /// Cash in the drawer when [day] began: what the last close left in it,
  /// otherwise the starting cash entered at the day's first clock-in,
  /// otherwise nothing.
  static double openingFor(
    DateTime day, {
    required Iterable<DayCloseModel> closings,
    Iterable<ShiftModel> shifts = const [],
  }) {
    final prev = previousBefore(day, closings);
    if (prev != null) return prev.floatLeft;
    final first =
        shifts
            .where(
              (s) => s.openingCash != null && inDayRange(s.clockIn, day, day),
            )
            .toList()
          ..sort((a, b) => a.clockIn.compareTo(b.clockIn));
    return first.isEmpty ? 0 : first.first.openingCash!;
  }

  /// From this hour Home reminds that today isn't closed yet.
  static const remindFromHour = 18;

  /// Whether Home should say [day] still needs closing at [now]: it had
  /// takings and has no close. Today only in the evening; an earlier day
  /// only for a shop that closes its days (has [closedBefore]).
  static bool needsClosing(
    DateTime day,
    DateTime now, {
    required bool closed,
    required DayFigures figures,
    bool closedBefore = false,
  }) {
    if (closed || figures.isEmpty) return false;
    final today = DateTime(now.year, now.month, now.day);
    final d = DateTime(day.year, day.month, day.day);
    if (d == today) return now.hour >= remindFromHour;
    return d.isBefore(today) && closedBefore;
  }

  /// Shifts that started on [day] or were still running into it, earliest
  /// first.
  static List<ShiftModel> shiftsOn(
    DateTime day,
    Iterable<ShiftModel> shifts, {
    DateTime? now,
  }) {
    final from = DateTime(day.year, day.month, day.day);
    final until = DateTime(day.year, day.month, day.day + 1);
    final at = now ?? DateTime.now();
    return shifts
        .where(
          (s) => s.clockIn.isBefore(until) && (s.clockOut ?? at).isAfter(from),
        )
        .toList()
      ..sort((a, b) => a.clockIn.compareTo(b.clockIn));
  }
}
