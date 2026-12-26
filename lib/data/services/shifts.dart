import 'package:ad_shop_pos/data/models/credit_payment_model.dart';
import 'package:ad_shop_pos/data/models/return_model.dart';
import 'package:ad_shop_pos/data/models/sale_model.dart';
import 'package:ad_shop_pos/data/models/shift_model.dart';
import 'package:ad_shop_pos/data/services/payments.dart';

/// What someone took during one shift.
class ShiftSummary {
  const ShiftSummary({
    required this.sales,
    required this.sold,
    required this.cashTaken,
    required this.onCredit,
    required this.paymentsReceived,
    this.cashRefunds = 0,
    this.nonCashSales = 0,
    this.nonCashPayments = 0,
  });

  /// Number of sales they made.
  final int sales;

  /// What those sales came to.
  final double sold;

  /// Paid in cash at the till for those sales: the bill less what went on
  /// credit or was paid by card, wallet or bank.
  final double cashTaken;

  /// Left on credit (khata) by those sales.
  final double onCredit;

  /// Khata payments they received from customers.
  final double paymentsReceived;

  /// Refunds they handed back in cash.
  final double cashRefunds;

  /// Of the sales and of [paymentsReceived], what was paid by card, wallet
  /// or bank: none of it is in the drawer.
  final double nonCashSales;
  final double nonCashPayments;

  /// Everything taken other than cash.
  double get otherWays => nonCashSales + nonCashPayments;

  /// Cash that came in: sales paid in cash plus khata payments in cash,
  /// less cash refunds given.
  double get moneyIn =>
      cashTaken + paymentsReceived - nonCashPayments - cashRefunds;

  /// What the drawer should hold: [opening] cash plus [moneyIn].
  double expectedInDrawer(double? opening) => (opening ?? 0) + moneyIn;
}

/// Hours and takings worked out from shifts. Pure: no storage.
class Shifts {
  /// Who recorded a sale or payment, as a shift's person: sales by the owner
  /// carry no cashier id.
  static bool _by(String cashierId, String personId) =>
      personId == 'owner' ? cashierId.isEmpty : cashierId == personId;

  static bool _within(DateTime t, ShiftModel s, DateTime now) =>
      !t.isBefore(s.clockIn) && !t.isAfter(s.clockOut ?? now);

  /// What [shift]'s person took while on it.
  static ShiftSummary summary(
    ShiftModel shift, {
    required List<SaleModel> sales,
    List<CreditPaymentModel> payments = const [],
    List<ReturnModel> returns = const [],
    DateTime? now,
  }) {
    final at = now ?? DateTime.now();
    final mine = sales.where(
      (s) =>
          !s.isVoided &&
          _by(s.cashierId, shift.personId) &&
          _within(s.date, shift, at),
    );
    var sold = 0.0, credit = 0.0, otherSales = 0.0;
    var count = 0;
    for (final s in mine) {
      count++;
      sold += s.total;
      credit += s.credit;
      otherSales += Payments.nonCash(s);
    }
    final theirs = payments.where(
      (p) => _by(p.cashierId, shift.personId) && _within(p.date, shift, at),
    );
    final received = theirs.fold<double>(0, (a, p) => a + p.amount);
    final otherPayments = theirs
        .where((p) => !p.method.isCash)
        .fold<double>(0, (a, p) => a + p.amount);
    final refunded = returns
        .where(
          (r) => _by(r.cashierId, shift.personId) && _within(r.date, shift, at),
        )
        .fold<double>(0, (a, r) => a + r.cashRefund);
    return ShiftSummary(
      cashRefunds: refunded,
      sales: count,
      sold: sold,
      cashTaken: sold - credit - otherSales,
      onCredit: credit,
      paymentsReceived: received,
      nonCashSales: otherSales,
      nonCashPayments: otherPayments,
    );
  }

  /// Monday 00:00 of the week [day] falls in.
  static DateTime weekStart(DateTime day) {
    final d = DateTime(day.year, day.month, day.day);
    return d.subtract(Duration(days: d.weekday - DateTime.monday));
  }

  /// Shifts that started in [from, to), newest first.
  static List<ShiftModel> between(
    List<ShiftModel> shifts,
    DateTime from,
    DateTime to,
  ) =>
      shifts
          .where((s) => !s.clockIn.isBefore(from) && s.clockIn.isBefore(to))
          .toList()
        ..sort((a, b) => b.clockIn.compareTo(a.clockIn));

  /// Time worked per person over [shifts], most hours first. Open shifts
  /// count up to [now].
  static List<({String personId, String name, Duration worked, int shifts})>
  totals(List<ShiftModel> shifts, {DateTime? now}) {
    final at = now ?? DateTime.now();
    final byPerson = <String, ({String name, Duration worked, int shifts})>{};
    for (final s in shifts) {
      final prev = byPerson[s.personId];
      byPerson[s.personId] = (
        name: s.name,
        worked: (prev?.worked ?? Duration.zero) + s.length(at),
        shifts: (prev?.shifts ?? 0) + 1,
      );
    }
    final list = [
      for (final e in byPerson.entries)
        (
          personId: e.key,
          name: e.value.name,
          worked: e.value.worked,
          shifts: e.value.shifts,
        ),
    ]..sort((a, b) => b.worked.compareTo(a.worked));
    return list;
  }

  /// "3h 05m", or "45m" under an hour.
  static String hours(Duration d) {
    final h = d.inHours;
    final m = d.inMinutes.remainder(60);
    if (h == 0) return '${m}m';
    return '${h}h ${m.toString().padLeft(2, '0')}m';
  }

  /// "9:05 AM".
  static String time(DateTime t) {
    var h = t.hour % 12;
    if (h == 0) h = 12;
    final m = t.minute.toString().padLeft(2, '0');
    return '$h:$m ${t.hour >= 12 ? 'PM' : 'AM'}';
  }

  /// "Matches", "Rs 200 short" or "Rs 50 over" for a drawer [difference]
  /// (counted less expected). Within a rupee counts as matching.
  static String drawerLabel(double difference, String Function(num) money) {
    if (difference.abs() < 1) return 'Matches';
    return difference < 0
        ? '${money(-difference)} short'
        : '${money(difference)} over';
  }

  /// A shift left open this long was most likely never clocked out.
  static const forgotAfter = Duration(hours: 14);
}
