import 'package:ad_shop_pos/data/models/cart_item_model.dart';
import 'package:ad_shop_pos/data/models/customer_model.dart';
import 'package:ad_shop_pos/data/models/product_model.dart';
import 'package:ad_shop_pos/data/models/return_model.dart';
import 'package:ad_shop_pos/data/models/sale_model.dart';
import 'package:ad_shop_pos/data/models/shop_settings_model.dart';
import 'package:ad_shop_pos/data/services/customer_history.dart';
import 'package:ad_shop_pos/data/services/loyalty.dart';
import 'package:ad_shop_pos/modules/sales/sales_controller.dart';
import 'package:flutter_test/flutter_test.dart';

final settings = ShopSettingsModel(loyaltyEnabled: true);

CartItemModel item(String id, String name, double price, int qty) =>
    CartItemModel(
      product: ProductModel(
        id: id,
        name: name,
        category: 'General',
        price: price,
        purchasePrice: price * 0.6,
        stock: 0,
      ),
      quantity: qty,
    );

SaleModel sale(
  String id,
  double total, {
  String customer = 'ali',
  int earned = 0,
  int used = 0,
  List<CartItemModel> items = const [],
  int day = 1,
}) => SaleModel(
  id: id,
  invoiceNumber: 'INV-$id',
  items: items,
  subtotal: total + used,
  checkoutDiscount: used.toDouble(),
  checkoutDiscountIsPercent: false,
  total: total,
  cash: total,
  change: 0,
  customerId: customer,
  pointsEarned: earned,
  pointsRedeemed: used,
  pointsValue: used.toDouble(),
  date: DateTime(2026, 12, day, 12),
);

ReturnModel refund(
  String saleId,
  double amount, {
  int units = 1,
  int day = 5,
}) => ReturnModel(
  id: 'r-$saleId-$amount',
  saleId: saleId,
  items: [
    ReturnItemModel(
      productId: 'p',
      name: 'x',
      price: amount / units,
      originalQty: units,
      returnQty: units,
      refundPerUnit: amount / units,
    ),
  ],
  refundAmount: amount,
  refundProfit: 0,
  date: DateTime(2026, 12, day, 12),
);

void main() {
  group('earning and using', () {
    test('1 point for every Rs 100 spent, whole points only', () {
      expect(Loyalty.earnedFor(99, settings), 0);
      expect(Loyalty.earnedFor(100, settings), 1);
      expect(Loyalty.earnedFor(1000, settings), 10);
      expect(Loyalty.earnedFor(1099.99, settings), 10);
      expect(Loyalty.earnedFor(0, settings), 0);
    });

    test('points are usable only from the minimum, never past the bill', () {
      expect(Loyalty.usableOn(500, 99, settings), 0); // below 100
      expect(Loyalty.usableOn(500, 340, settings), 340);
      expect(Loyalty.usableOn(250, 340, settings), 250); // bill is less
      expect(Loyalty.usableOn(0, 340, settings), 0);
      final worth2 = settings.copyWith(loyaltyPointValue: 2);
      expect(Loyalty.usableOn(250, 340, worth2), 125); // 125 × Rs 2
      expect(Loyalty.valueOf(125, worth2), 250);
    });

    test('reward percent for the settings screen', () {
      expect(Loyalty.rewardPercent(settings), 1);
    });
  });

  group('balance', () {
    test('adds up earned and used across a customer\'s sales only', () {
      final b = Loyalty.balanceFor(
        'ali',
        sales: [
          sale('1', 12000, earned: 120),
          sale('2', 5000, earned: 50, day: 2),
          sale('3', 900, earned: 9, used: 100, day: 3),
          sale('4', 8000, customer: 'sara', earned: 80),
        ],
      );
      expect(b.earned, 179);
      expect(b.used, 100);
      expect(b.balance, 79);
      expect(b.history.first.label, 'Used on INV-3'); // newest first
      expect(b.history.map((e) => e.points).fold<int>(0, (a, p) => a + p), 79);
    });

    test(
      'a return takes back the points earned and gives back points used',
      () {
        final sales = [
          sale('1', 1000, earned: 10),
          sale('2', 800, earned: 8, used: 200, day: 2),
        ];
        // Half of sale 1 back: -5. All of sale 2 back: -8 earned, +200 used.
        final b = Loyalty.balanceFor(
          'ali',
          sales: sales,
          returns: [refund('1', 500), refund('2', 800)],
        );
        expect(b.earned, 10 + 8 - 5 - 8);
        expect(b.used, 200 - 200);
        expect(b.balance, 5);
        final returned = b.history.where((e) => e.label.startsWith('Returned'));
        expect(returned.map((e) => e.points).toSet(), {-5, 192});
      },
    );

    test('several part returns round to the same as one full return', () {
      final sales = [sale('1', 999, earned: 9)];
      final parts = Loyalty.balanceFor(
        'ali',
        sales: sales,
        returns: [
          refund('1', 333),
          refund('1', 333, day: 6),
          refund('1', 333, day: 7),
        ],
      );
      expect(parts.earned, 0);
    });

    test('a sale paid fully with points shares a return by units', () {
      final s = SaleModel(
        id: 'z',
        items: [item('p', 'Tea', 300, 3)],
        subtotal: 900,
        checkoutDiscount: 900,
        checkoutDiscountIsPercent: false,
        total: 0,
        cash: 0,
        change: 0,
        customerId: 'ali',
        pointsRedeemed: 900,
        pointsValue: 900,
        date: DateTime(2026, 12, 1),
      );
      final b = Loyalty.balanceFor(
        'ali',
        sales: [s],
        returns: [refund('z', 0, units: 1)],
      );
      expect(b.used, 600); // a third given back
    });

    test('a balance taken below zero shows nothing to use', () {
      final b = Loyalty.balanceFor(
        'ali',
        sales: [sale('1', 1000, earned: 10), sale('2', 0, used: 10, day: 2)],
        returns: [refund('1', 1000)],
      );
      expect(b.balance, -10);
      expect(b.available, 0);
    });
  });

  group('checkout limits (SalesController.pointsFor)', () {
    double total(double discount) => 1000 - discount;

    test('keeps the cashier\'s discount and adds the allowed points', () {
      final p = SalesController.pointsFor(
        settings: settings,
        premium: true,
        customerId: 'ali',
        redeemRequested: 150,
        available: 150,
        checkoutDiscount: 50 + 150,
        totalsFor: total,
      );
      expect(p.redeemed, 150);
      expect(p.value, 150);
      expect(p.checkoutDiscount, 200);
    });

    test('never uses more than the customer has', () {
      final p = SalesController.pointsFor(
        settings: settings,
        premium: true,
        customerId: 'ali',
        redeemRequested: 500,
        available: 120,
        checkoutDiscount: 500,
        totalsFor: total,
      );
      expect(p.redeemed, 120);
      expect(p.checkoutDiscount, 120);
    });

    test('nothing without Premium, a customer, or loyalty turned on', () {
      for (final (premium, customer, on) in [
        (false, 'ali', true),
        (true, '', true),
        (true, 'ali', false),
      ]) {
        final p = SalesController.pointsFor(
          settings: settings.copyWith(loyaltyEnabled: on),
          premium: premium,
          customerId: customer,
          redeemRequested: 150,
          available: 150,
          checkoutDiscount: 50 + 150,
          totalsFor: total,
        );
        expect(p.redeemed, 0);
        expect(p.checkoutDiscount, 50); // the cashier's discount stays
      }
    });
  });

  test('a sale keeps its points through save and load', () {
    final s = sale('1', 900, earned: 9, used: 100);
    final back = SaleModel.fromMap(s.toMap());
    expect(back.pointsEarned, 9);
    expect(back.pointsRedeemed, 100);
    expect(back.pointsValue, 100);
    expect(back.manualDiscountAmount, 0);
  });

  test('settings keep loyalty through save and load, off by default', () {
    expect(ShopSettingsModel.fromMap({}).loyaltyEnabled, isFalse);
    final s = ShopSettingsModel.fromMap(
      settings
          .copyWith(
            loyaltySpendPerPoint: 200,
            loyaltyPointValue: 2,
            loyaltyMinRedeem: 50,
          )
          .toMap(),
    );
    expect(s.loyaltyEnabled, isTrue);
    expect(s.loyaltySpendPerPoint, 200);
    expect(s.loyaltyPointValue, 2);
    expect(s.loyaltyMinRedeem, 50);
  });

  group('purchase history', () {
    final s1 = sale(
      'a',
      1100,
      items: [item('rice', 'Basmati Rice', 500, 2), item('oil', 'Oil', 100, 1)],
    );
    final s2 = sale(
      'b',
      1300,
      day: 3,
      items: [item('rice', 'Basmati Rice', 500, 1), item('tea', 'Tea', 200, 4)],
    );

    test('newest first, only this customer', () {
      final list = CustomerHistory.purchases('ali', [
        s1,
        s2,
        sale('c', 10, customer: 'sara'),
      ]);
      expect(list.map((s) => s.id), ['b', 'a']);
    });

    test('items line', () {
      expect(CustomerHistory.itemsLine(s1), 'Basmati Rice ×2, Oil');
      expect(CustomerHistory.itemsLine(s2, show: 1), 'Basmati Rice, +1 more');
    });

    test('most bought counts units after returns', () {
      final r = ReturnModel(
        id: 'r',
        saleId: 'b',
        items: [
          ReturnItemModel(
            productId: 'tea',
            name: 'Tea',
            price: 200,
            originalQty: 4,
            returnQty: 4,
            refundPerUnit: 200,
          ),
        ],
        refundAmount: 800,
        refundProfit: 0,
        date: DateTime(2026, 12, 4),
      );
      final top = CustomerHistory.topItems([s2, s1], returns: [r]);
      expect(top.map((b) => b.name), ['Basmati Rice', 'Oil']); // tea gone
      expect(top.first.quantity, 3);
      expect(top.first.times, 2);
      expect(top.first.lastBought, s2.date);
    });
  });

  group('points message', () {
    String money(num v) => 'Rs ${v.toStringAsFixed(0)}';
    final shop = settings.copyWith(shopName: 'My Shop', phone: '0300-1112223');

    test('enough to use: what they are worth', () {
      final m = Loyalty.pointsMessage(
        name: 'Ayesha',
        available: 340,
        settings: shop,
        money: money,
      );
      expect(
        m,
        'Assalam o Alaikum Ayesha, you have 340 points at My Shop, worth '
        'Rs 340 off your next purchase. Come in and use them anytime. Call '
        'or WhatsApp us on 0300-1112223. Thank you for shopping with us!',
      );
    });

    test('short of the minimum: how close they are', () {
      final m = Loyalty.pointsMessage(
        name: 'Ayesha',
        available: 60,
        settings: shop.copyWith(phone: ''),
        money: money,
      );
      expect(
        m,
        'Assalam o Alaikum Ayesha, you have 60 points at My Shop. Just 40 '
        'more and you can take Rs 100 off a purchase. Spend Rs 4000 more to '
        'get there. Thank you for shopping with us!',
      );
    });

    test('no shop name falls back to "our shop"', () {
      final m = Loyalty.pointsMessage(
        name: '',
        available: 1,
        settings: settings.copyWith(shopName: ' '),
        money: money,
      );
      expect(m, startsWith('Assalam o Alaikum, you have 1 point at our shop.'));
    });

    test('last sent', () {
      final now = DateTime(2026, 12, 26, 9);
      String date(DateTime d) => '${d.day}/${d.month}';
      expect(Loyalty.sentAgo(DateTime(2026, 12, 26, 1), now, date), 'today');
      expect(
        Loyalty.sentAgo(DateTime(2026, 12, 25, 23), now, date),
        'yesterday',
      );
      expect(Loyalty.sentAgo(DateTime(2026, 12, 23), now, date), '3 days ago');
      expect(Loyalty.sentAgo(DateTime(2026, 11, 2), now, date), 'on 2/11');
    });

    test('the last-sent date survives save, load and edit', () {
      final c = CustomerModel(
        id: 'c',
        name: 'Ayesha',
        pointsMessagedAt: DateTime(2026, 12, 20, 10),
      );
      final back = CustomerModel.fromMap(c.toMap());
      expect(back.pointsMessagedAt, DateTime(2026, 12, 20, 10));
      expect(back.copyWith(name: 'Ayesha K').pointsMessagedAt, isNotNull);
      expect(CustomerModel.fromMap({'id': 'x'}).pointsMessagedAt, isNull);
    });
  });
}
