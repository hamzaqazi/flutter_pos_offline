import 'package:ad_shop_pos/data/models/cart_item_model.dart';
import 'package:ad_shop_pos/data/models/credit_payment_model.dart';
import 'package:ad_shop_pos/data/models/product_model.dart';
import 'package:ad_shop_pos/data/models/return_model.dart';
import 'package:ad_shop_pos/data/models/sale_model.dart';
import 'package:ad_shop_pos/data/models/shift_model.dart';
import 'package:ad_shop_pos/data/models/shop_settings_model.dart';
import 'package:ad_shop_pos/data/services/day_range.dart';
import 'package:ad_shop_pos/data/services/order_totals.dart';
import 'package:ad_shop_pos/data/services/shifts.dart';
import 'package:ad_shop_pos/data/services/staff_report.dart';
import 'package:ad_shop_pos/modules/reports/reports_controller.dart';
import 'package:flutter_test/flutter_test.dart';

/// The figures Reports shows, checked against hand-worked numbers.

CartItemModel line(
  String id,
  double price,
  double cost,
  int qty, {
  String category = 'Tea',
}) => CartItemModel(
  product: ProductModel(
    id: id,
    name: 'Item $id',
    category: category,
    price: price,
    purchasePrice: cost,
    stock: 0,
  ),
  quantity: qty,
);

/// A sale built the way checkout builds one.
SaleModel sell(
  String id,
  List<CartItemModel> items, {
  double discount = 0,
  ShopSettingsModel? settings,
  String by = '',
  double credit = 0,
  DateTime? at,
}) {
  final s = settings ?? ShopSettingsModel();
  final t = OrderTotals.calculate(
    items: items,
    settings: s,
    checkoutDiscountAmount: discount,
  );
  return SaleModel(
    id: id,
    items: items,
    subtotal: t.subtotal,
    checkoutDiscount: t.checkoutDiscountAmount,
    taxAmount: t.taxAmount,
    total: t.total,
    cash: t.total - credit,
    change: 0,
    credit: credit,
    profit: t.profit,
    profitExcludesInclusiveTax: s.taxInclusive,
    cashierId: by,
    date: at ?? DateTime(2026, 12, 10, 12),
  );
}

/// A return of [qty] units of [item] from [sale], priced as the return
/// dialog prices it.
ReturnModel giveBack(
  SaleModel sale,
  CartItemModel item,
  int qty, {
  DateTime? at,
  String by = '',
  double credit = 0,
}) {
  final unit = sale.allocationFor(item);
  final r = ReturnItemModel(
    productId: item.product.id,
    name: item.product.name,
    price: item.product.price,
    purchasePrice: item.product.purchasePrice,
    originalQty: item.quantity,
    returnQty: qty,
    refundPerUnit: unit.refundPerUnit,
    profitPerUnit: unit.profitPerUnit,
  );
  return ReturnModel(
    id: 'r-${sale.id}',
    saleId: sale.id,
    items: [r],
    refundAmount: r.totalRefund,
    refundProfit: r.profitReversed,
    creditApplied: credit,
    cashierId: by,
    date: at ?? DateTime(2026, 12, 12, 12),
  );
}

void main() {
  group('report days', () {
    test('the first day counts from midnight', () {
      // Expenses are often dated exactly at midnight.
      expect(
        inDayRange(
          DateTime(2026, 12, 1),
          DateTime(2026, 12, 1),
          DateTime(2026, 12, 25),
        ),
        isTrue,
      );
    });

    test('the last day counts until midnight, and not past it', () {
      final start = DateTime(2026, 11, 1);
      final end = DateTime(2026, 11, 30); // "Last month" in December
      expect(inDayRange(DateTime(2026, 11, 30, 23, 59), start, end), isTrue);
      expect(inDayRange(DateTime(2026, 12, 1, 0, 0), start, end), isFalse);
      expect(inDayRange(DateTime(2026, 12, 1, 15), start, end), isFalse);
      expect(inDayRange(DateTime(2026, 10, 31, 23, 59), start, end), isFalse);
    });

    test('an end with a time of day still takes the whole day', () {
      expect(
        inDayRange(
          DateTime(2026, 12, 25, 22),
          DateTime(2026, 12, 25),
          DateTime(2026, 12, 25, 9), // "today", read at 9 am
        ),
        isTrue,
      );
    });
  });

  group('products and categories add up to the totals', () {
    test('a checkout discount is shared across every unit', () {
      final tea = line('t', 500, 300, 2);
      final cups = line('c', 250, 100, 4, category: 'Cups');
      final sale = sell('1', [tea, cups], discount: 120);
      // 1,000 + 1,000 = 2,000, less 120 = 1,880; profit 400 + 600 - 120.
      expect(sale.total, closeTo(1880, 1e-9));
      expect(sale.profit, closeTo(880, 1e-9));

      final cats = ReportsController.breakdown(
        sales: [sale],
        returns: const [],
        allSales: [sale],
        groupOf: (id, name, cat) => (key: cat, name: cat, category: cat),
      );
      final revenue = cats.values.fold(0.0, (a, l) => a + l.revenue);
      final profit = cats.values.fold(0.0, (a, l) => a + l.profit);
      expect(revenue, closeTo(sale.total, 1e-6));
      expect(profit, closeTo(sale.profit, 1e-6));
      // The 120 is shared by price: Tea and Cups each sold 1,000, so 60 each.
      expect(cats['Tea']!.profit, closeTo(400 - 60, 1e-6));
      expect(cats['Cups']!.profit, closeTo(600 - 60, 1e-6));
      expect(cats['Tea']!.revenue, closeTo(940, 1e-6));
    });

    test('a partial refund takes back money and profit that agree', () {
      // Mixed prices, a discount and tax on top: the refund less its tax and
      // the cost of the goods is exactly the profit it reverses.
      final settings = ShopSettingsModel(taxRate: 10);
      final dear = line('d', 1000, 600, 1);
      final cheap = line('c', 100, 40, 5);
      final sale = sell('1', [dear, cheap], discount: 150, settings: settings);
      for (final item in [dear, cheap]) {
        final ret = giveBack(sale, item, 1);
        final tax = sale.taxShareOf(ret.refundAmount);
        final cost = item.product.purchasePrice;
        expect(
          ret.refundAmount - tax - cost,
          closeTo(ret.refundProfit, 1e-6),
          reason: item.product.name,
        );
      }
    });

    test('tax added on top is in revenue, as in the Summary', () {
      final settings = ShopSettingsModel(taxRate: 10);
      final sale = sell('1', [line('t', 1000, 600, 1)], settings: settings);
      expect(sale.total, closeTo(1100, 1e-9));
      final cats = ReportsController.breakdown(
        sales: [sale],
        returns: const [],
        allSales: [sale],
        groupOf: (id, name, cat) => (key: cat, name: cat, category: cat),
      );
      expect(cats['Tea']!.revenue, closeTo(1100, 1e-6));
      expect(cats['Tea']!.profit, closeTo(400, 1e-6));
    });

    test('a refund of an older sale comes off its own category', () {
      final cups = line('c', 250, 100, 4, category: 'Cups');
      final old = sell('old', [cups], at: DateTime(2026, 11, 20));
      final now = sell('new', [line('t', 500, 300, 1)]);
      final ret = giveBack(old, cups, 1);

      final cats = ReportsController.breakdown(
        sales: [now], // the old sale is outside the range
        returns: [ret],
        allSales: [old, now],
        groupOf: (id, name, cat) {
          final c = cat.isEmpty ? 'Other' : cat;
          return (key: c, name: c, category: c);
        },
      );
      expect(cats['Cups']!.revenue, closeTo(-250, 1e-6));
      expect(cats.containsKey('Other'), isFalse);
      expect(cats['Tea']!.revenue, closeTo(500, 1e-6));
    });
  });

  group('tax inside the price is not profit', () {
    test('checkout leaves inclusive tax out of profit', () {
      // 1,160 on the shelf with 16% inside it: 160 tax, 1,000 net, cost 700.
      final t = OrderTotals.calculate(
        items: [line('t', 1160, 700, 1)],
        settings: ShopSettingsModel(taxRate: 16, taxInclusive: true),
      );
      expect(t.taxAmount, closeTo(160, 1e-9));
      expect(t.profit, closeTo(300, 1e-9));
    });

    test('tax added on top never was in profit', () {
      final t = OrderTotals.calculate(
        items: [line('t', 1000, 700, 1)],
        settings: ShopSettingsModel(taxRate: 16),
      );
      expect(t.profit, closeTo(300, 1e-9));
    });

    test('a full refund reverses exactly the profit recorded', () {
      final item = line('t', 1160, 700, 2);
      final sale = sell(
        '1',
        [item],
        discount: 60,
        settings: ShopSettingsModel(taxRate: 16, taxInclusive: true),
      );
      final ret = giveBack(sale, item, 2);
      expect(ret.refundAmount, closeTo(sale.total, 1e-6));
      expect(ret.refundProfit, closeTo(sale.profit, 1e-6));
    });

    test('older inclusive sales keep the profit they were saved with', () {
      final item = line('t', 1160, 700, 1);
      final legacy = SaleModel(
        id: 'old',
        items: [item],
        subtotal: 1160,
        taxAmount: 160,
        total: 1160,
        cash: 1160,
        change: 0,
        profit: 460, // tax was counted in, back then
        date: DateTime(2026, 6, 1),
      );
      expect(legacy.allocationFor(item).profitPerUnit, closeTo(460, 1e-9));
    });
  });

  group('sales per staff', () {
    final tea = line('t', 500, 300, 2);
    final bilalSale = sell('b1', [tea], by: 'bilal', credit: 400);
    final ownerSale = sell('o1', [line('c', 250, 100, 4)]);
    final olderBilal = sell(
      'b0',
      [line('x', 300, 200, 1)],
      by: 'bilal',
      at: DateTime(2026, 11, 28),
    );
    final refund = giveBack(olderBilal, olderBilal.items.first, 1, by: '');

    List<StaffLine> build() => StaffReport.build(
      sales: [bilalSale, ownerSale],
      returns: [refund],
      allSales: [olderBilal, bilalSale, ownerSale],
      shifts: [
        ShiftModel(
          id: 's1',
          personId: 'bilal',
          name: 'Bilal',
          clockIn: DateTime(2026, 12, 10, 9),
          clockOut: DateTime(2026, 12, 10, 17),
        ),
        ShiftModel(
          id: 's0',
          personId: 'bilal',
          name: 'Bilal',
          clockIn: DateTime(2026, 11, 30, 9), // before the range
          clockOut: DateTime(2026, 11, 30, 17),
        ),
      ],
      start: DateTime(2026, 12, 1),
      end: DateTime(2026, 12, 31),
      nameOf: (id) => id == 'owner' ? 'Owner' : 'Bilal',
    );

    test('everyone adds up to the Summary revenue', () {
      final lines = build();
      final total = lines.fold(0.0, (a, l) => a + l.netSales);
      // Summary: sales in range less refunds in range.
      expect(total, closeTo(1000 + 1000 - 300, 1e-6));
    });

    test('a refund counts against whoever made the sale', () {
      final bilal = build().firstWhere((l) => l.personId == 'bilal');
      expect(bilal.sold, closeTo(1000, 1e-6));
      expect(bilal.refunds, closeTo(300, 1e-6));
      expect(bilal.netSales, closeTo(700, 1e-6));
      expect(bilal.profit, closeTo(400 - 100, 1e-6));
      expect(bilal.onCredit, 400);
      expect(bilal.itemsSold, 2 - 1);
    });

    test('the owner\'s sales are under Owner; hours only from the range', () {
      final lines = build();
      final owner = lines.firstWhere((l) => l.personId == 'owner');
      expect(owner.name, 'Owner');
      expect(owner.sales, 1);
      expect(owner.worked, Duration.zero);
      expect(owner.perHour, isNull);
      final bilal = lines.firstWhere((l) => l.personId == 'bilal');
      expect(bilal.worked, const Duration(hours: 8));
      expect(bilal.perHour, closeTo(700 / 8, 1e-6));
    });
  });

  group('drawer count', () {
    final shift = ShiftModel(
      id: 's',
      personId: 'bilal',
      name: 'Bilal',
      clockIn: DateTime(2026, 12, 10, 9),
      clockOut: DateTime(2026, 12, 10, 17),
      openingCash: 2000,
      countedCash: 4350,
    );

    test('expected = starting cash + cash taken + khata in − cash refunds', () {
      final item = line('t', 1000, 600, 1);
      final cash = sell('1', [item], by: 'bilal');
      final partCredit = sell(
        '2',
        [line('c', 1500, 900, 1)],
        by: 'bilal',
        credit: 500,
      );
      final sum = Shifts.summary(
        shift,
        sales: [cash, partCredit],
        payments: [
          CreditPaymentModel(
            id: 'p',
            customerId: 'c',
            amount: 600,
            cashierId: 'bilal',
            date: DateTime(2026, 12, 10, 15),
          ),
        ],
        returns: [
          // 1,000 refunded, 400 of it off the customer's balance.
          giveBack(
            cash,
            item,
            1,
            by: 'bilal',
            credit: 400,
            at: DateTime(2026, 12, 10, 16),
          ),
          // Someone else's refund is not in Bilal's drawer.
          giveBack(cash, item, 1, by: 'sana', at: DateTime(2026, 12, 10, 16)),
        ],
      );
      expect(sum.cashTaken, 2000); // 1,000 + (1,500 − 500)
      expect(sum.paymentsReceived, 600);
      expect(sum.cashRefunds, 600);
      expect(sum.moneyIn, 2000);
      expect(sum.expectedInDrawer(shift.openingCash), 4000);
      expect(sum.expectedInDrawer(null), 2000);
    });

    test('short, over or matching', () {
      String money(num v) => 'Rs ${v.round()}';
      expect(Shifts.drawerLabel(-200, money), 'Rs 200 short');
      expect(Shifts.drawerLabel(50, money), 'Rs 50 over');
      expect(Shifts.drawerLabel(0.4, money), 'Matches');
    });

    test('starting and counted cash survive a save and load', () {
      final back = ShiftModel.fromMap(shift.toMap());
      expect(back.openingCash, 2000);
      expect(back.countedCash, 4350);
      final none = ShiftModel.fromMap(
        ShiftModel(
          id: 'n',
          personId: 'p',
          name: 'P',
          clockIn: DateTime(2026),
        ).toMap(),
      );
      expect(none.openingCash, isNull);
      expect(none.countedCash, isNull);
    });
  });
}
