import 'package:ad_shop_pos/data/models/return_model.dart';
import 'package:ad_shop_pos/data/models/sale_model.dart';
import 'package:ad_shop_pos/data/models/shop_settings_model.dart';

/// One change to a customer's points, for their points history.
class PointsEntry {
  const PointsEntry({
    required this.date,
    required this.points,
    required this.label,
    this.saleId = '',
  });

  final DateTime date;

  /// Points added (above zero) or taken away (below zero).
  final int points;

  /// "Earned on INV-0042", "Used on INV-0043", "Returned items, INV-0042".
  final String label;
  final String saleId;
}

/// A customer's points, worked out from their sales and returns.
class PointsBalance {
  const PointsBalance({
    required this.earned,
    required this.used,
    required this.history,
  });

  /// Points earned, less those taken back when items were returned.
  final int earned;

  /// Points used, less those given back when items bought with them were
  /// returned.
  final int used;

  /// Newest first.
  final List<PointsEntry> history;

  /// Points the customer has now. Never below zero for using; a return can
  /// take back points already spent, which shows as zero.
  int get balance => earned - used;
  int get available => balance < 0 ? 0 : balance;
}

/// Loyalty points: named customers earn points on what they spend and use
/// them later as money off a bill. Pure: no storage.
///
/// Points are not stored as a running total. Each sale records the points it
/// earned and used, and a customer's balance is added up from their sales
/// and returns, the same way the khata balance is. So a backup, a restore or
/// a deleted sale can never leave a balance out of step with the sales.
class Loyalty {
  /// Points earned on a bill of [amount]: one per full
  /// [ShopSettingsModel.loyaltySpendPerPoint] spent.
  static int earnedFor(double amount, ShopSettingsModel s) {
    if (s.loyaltySpendPerPoint <= 0 || amount <= 0) return 0;
    // A hair of tolerance so 1,000.00 at Rs 100 a point is 10, not 9.
    return ((amount + 0.005) / s.loyaltySpendPerPoint).floor();
  }

  /// What [points] take off a bill.
  static double valueOf(int points, ShopSettingsModel s) =>
      points * s.loyaltyPointValue;

  /// The most points a customer with [available] points can use on a bill of
  /// [bill]: all of them, unless that is more than the bill. None until they
  /// have the shop's minimum.
  static int usableOn(double bill, int available, ShopSettingsModel s) {
    if (s.loyaltyPointValue <= 0 || bill <= 0) return 0;
    if (available <= 0 || available < s.loyaltyMinRedeem) return 0;
    final coversBill = ((bill + 0.005) / s.loyaltyPointValue).floor();
    return available < coversBill ? available : coversBill;
  }

  /// The share of [sale] that [refunded] gives back, 0 to 1. A sale paid
  /// entirely with points has no money to share by, so it goes by units.
  static double returnedShare(
    SaleModel sale,
    double refunded,
    int unitsReturned,
  ) {
    final double share;
    if (sale.total > 0) {
      share = refunded / sale.total;
    } else {
      final units = sale.totalUnits;
      share = units > 0 ? unitsReturned / units : 0;
    }
    return share.clamp(0, 1).toDouble();
  }

  /// [customerId]'s points from their [sales] and the [returns] made on them.
  ///
  /// Returning items takes back the points those items earned and gives back
  /// the points spent on them, in proportion to what was returned.
  static PointsBalance balanceFor(
    String customerId, {
    required Iterable<SaleModel> sales,
    Iterable<ReturnModel> returns = const [],
  }) {
    final mine = {
      for (final s in sales)
        if (s.customerId == customerId &&
            s.customerId.isNotEmpty &&
            !s.isVoided)
          s.id: s,
    };
    var earned = 0, used = 0;
    final history = <PointsEntry>[];

    for (final s in mine.values) {
      earned += s.pointsEarned;
      used += s.pointsRedeemed;
      final inv = s.invoiceNumber.isEmpty ? 'a sale' : s.invoiceNumber;
      if (s.pointsRedeemed > 0) {
        history.add(
          PointsEntry(
            date: s.date,
            points: -s.pointsRedeemed,
            label: 'Used on $inv',
            saleId: s.id,
          ),
        );
      }
      if (s.pointsEarned > 0) {
        history.add(
          PointsEntry(
            date: s.date,
            points: s.pointsEarned,
            label: 'Earned on $inv',
            saleId: s.id,
          ),
        );
      }
    }

    // Returns, per sale, so several part-returns round to the same total as
    // one return of everything.
    final bySale = <String, List<ReturnModel>>{};
    for (final r in returns) {
      if (mine.containsKey(r.saleId)) {
        bySale.putIfAbsent(r.saleId, () => []).add(r);
      }
    }
    for (final e in bySale.entries) {
      final sale = mine[e.key]!;
      if (sale.pointsEarned == 0 && sale.pointsRedeemed == 0) continue;
      final list = e.value..sort((a, b) => a.date.compareTo(b.date));
      var refunded = 0.0;
      var units = 0;
      var takenSoFar = 0, givenSoFar = 0;
      for (final r in list) {
        refunded += r.refundAmount;
        units += r.items.fold<int>(0, (a, i) => a + i.returnQty);
        final share = returnedShare(sale, refunded, units);
        final taken = (sale.pointsEarned * share).round() - takenSoFar;
        final given = (sale.pointsRedeemed * share).round() - givenSoFar;
        takenSoFar += taken;
        givenSoFar += given;
        earned -= taken;
        used -= given;
        final net = given - taken;
        if (net != 0) {
          history.add(
            PointsEntry(
              date: r.date,
              points: net,
              label:
                  'Returned items, ${sale.invoiceNumber.isEmpty ? 'a sale' : sale.invoiceNumber}',
              saleId: sale.id,
            ),
          );
        }
      }
    }

    history.sort((a, b) => b.date.compareTo(a.date));
    return PointsBalance(earned: earned, used: used, history: history);
  }

  /// The WhatsApp message inviting [name] back to use their [available]
  /// points at [shopName]. With enough to use, it says what they are worth;
  /// short of the minimum, it says how close they are.
  static String pointsMessage({
    required String name,
    required int available,
    required ShopSettingsModel settings,
    required String Function(num) money,
  }) {
    final shop = settings.shopName.trim().isEmpty
        ? 'our shop'
        : settings.shopName.trim();
    final hello = name.trim().isEmpty
        ? 'Assalam o Alaikum'
        : 'Assalam o Alaikum ${name.trim()}';
    final pts = available == 1 ? '1 point' : '$available points';
    final contact = settings.phone.trim().isEmpty
        ? ''
        : ' Call or WhatsApp us on ${settings.phone.trim()}.';
    final min = settings.loyaltyMinRedeem;

    if (available >= min) {
      return '$hello, you have $pts at $shop, worth '
          '${money(valueOf(available, settings))} off your next purchase. '
          'Come in and use them anytime.$contact '
          'Thank you for shopping with us!';
    }
    final toGo = min - available;
    final spend = toGo * settings.loyaltySpendPerPoint;
    return '$hello, you have $pts at $shop. Just $toGo more and you can '
        'take ${money(valueOf(min, settings))} off a purchase. Spend '
        '${money(spend)} more to get there.$contact '
        'Thank you for shopping with us!';
  }

  /// "today", "yesterday", "3 days ago" or "on 2 Dec 2026", for when the
  /// last points message went out.
  static String sentAgo(
    DateTime sent,
    DateTime now,
    String Function(DateTime) date,
  ) {
    final days = DateTime(
      now.year,
      now.month,
      now.day,
    ).difference(DateTime(sent.year, sent.month, sent.day)).inDays;
    if (days <= 0) return 'today';
    if (days == 1) return 'yesterday';
    if (days < 30) return '$days days ago';
    return 'on ${date(sent)}';
  }

  /// "1 point for every Rs 100 · 1 point = Rs 1", for settings and help.
  static String describe(ShopSettingsModel s, String Function(num) money) =>
      '1 point for every ${money(s.loyaltySpendPerPoint)} spent · '
      '1 point = ${money(s.loyaltyPointValue)} off';

  /// What a customer gets back, as a percentage of what they spend.
  static double rewardPercent(ShopSettingsModel s) =>
      s.loyaltySpendPerPoint <= 0
      ? 0
      : s.loyaltyPointValue / s.loyaltySpendPerPoint * 100;
}
