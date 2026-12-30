import 'dart:io';

import 'package:ad_shop_pos/data/models/cart_item_model.dart';
import 'package:ad_shop_pos/data/models/held_cart_model.dart';
import 'package:ad_shop_pos/data/models/order_type.dart';
import 'package:ad_shop_pos/data/models/product_model.dart';
import 'package:ad_shop_pos/data/models/return_model.dart';
import 'package:ad_shop_pos/data/models/sale_model.dart';
import 'package:ad_shop_pos/data/models/shop_settings_model.dart';
import 'package:ad_shop_pos/data/services/change_notes.dart';
import 'package:ad_shop_pos/data/services/order_totals.dart';
import 'package:ad_shop_pos/data/services/settings_service.dart';
import 'package:ad_shop_pos/data/services/waiter_report.dart';
import 'package:ad_shop_pos/modules/cart/cart_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive_flutter/hive_flutter.dart';

ProductModel _dish(String id, double price, double cost) => ProductModel(
  id: id,
  name: id,
  category: 'Mains',
  price: price,
  purchasePrice: cost,
  stock: 0,
  trackStock: false,
);

final _karahi = _dish('karahi', 1600, 900);
final _naan = _dish('naan', 100, 30);

List<CartItemModel> _meal() => [
  CartItemModel(product: _karahi, quantity: 1),
  CartItemModel(product: _naan, quantity: 4),
];

ShopSettingsModel _restaurant({
  double service = 10,
  bool dineInOnly = true,
  double tax = 0,
  bool inclusive = false,
}) => ShopSettingsModel(
  shopType: 'restaurant',
  orderTypes: true,
  tableCount: 10,
  serviceCharge: service,
  serviceDineInOnly: dineInOnly,
  taxRate: tax,
  taxInclusive: inclusive,
);

void main() {
  group('Service charge', () {
    test('is added to a dine-in bill and counts as income', () {
      final t = OrderTotals.calculate(
        items: _meal(),
        settings: _restaurant(),
        orderType: 'dineIn',
      );
      // 1,600 + 4 × 100 = 2,000; 10% = 200.
      expect(t.subtotal, 2000);
      expect(t.serviceCharge, 200);
      expect(t.total, 2200);
      // Margin 700 + 280, plus the service charge.
      expect(t.profit, closeTo(980 + 200, 1e-9));
    });

    test('dine-in only leaves takeaway and delivery alone', () {
      for (final type in ['takeaway', 'delivery', '']) {
        final t = OrderTotals.calculate(
          items: _meal(),
          settings: _restaurant(),
          orderType: type,
        );
        expect(t.serviceCharge, 0, reason: type);
        expect(t.total, 2000, reason: type);
      }
    });

    test('can apply to every order, and does when order types are off', () {
      final everyOrder = OrderTotals.calculate(
        items: _meal(),
        settings: _restaurant(dineInOnly: false),
        orderType: 'takeaway',
      );
      expect(everyOrder.serviceCharge, 200);

      final noTypes = OrderTotals.calculate(
        items: _meal(),
        settings: ShopSettingsModel(serviceCharge: 5),
      );
      expect(noTypes.serviceCharge, 100);
    });

    test('is not taxed, and sits after tax on the bill', () {
      final t = OrderTotals.calculate(
        items: _meal(),
        settings: _restaurant(tax: 16),
        orderType: 'dineIn',
      );
      expect(t.taxAmount, closeTo(320, 1e-9));
      expect(t.serviceCharge, 200);
      expect(t.total, closeTo(2520, 1e-9));
    });

    test('a discount can take it off too, but never below zero', () {
      final t = OrderTotals.calculate(
        items: _meal(),
        settings: _restaurant(),
        orderType: 'dineIn',
        checkoutDiscountAmount: 5000,
      );
      expect(t.total, 0);
      expect(t.checkoutDiscountAmount, 2200);
    });

    test('off by default, and old settings read as off', () {
      final t = OrderTotals.calculate(
        items: _meal(),
        settings: ShopSettingsModel(),
        orderType: 'dineIn',
      );
      expect(t.serviceCharge, 0);
      final old = ShopSettingsModel.fromMap(const {});
      expect(old.serviceCharge, 0);
      expect(old.serviceDineInOnly, isTrue);
      expect(old.waiters, isEmpty);
    });

    test('a full return gives back the charge and nets profit to zero', () {
      final t = OrderTotals.calculate(
        items: _meal(),
        settings: _restaurant(),
        orderType: 'dineIn',
      );
      final sale = SaleModel(
        id: 's',
        items: _meal(),
        subtotal: t.subtotal,
        serviceCharge: t.serviceCharge,
        total: t.total,
        cash: t.total,
        change: 0,
        profit: t.profit,
        date: DateTime(2026, 12, 30),
      );
      var refund = 0.0;
      var profit = 0.0;
      for (final line in sale.items) {
        final a = sale.allocationFor(line);
        refund += a.refundPerUnit * line.quantity;
        profit += a.profitPerUnit * line.quantity;
      }
      expect(refund, closeTo(2200, 1e-6));
      expect(profit, closeTo(t.profit, 1e-6));
    });

    test('labels show the rate', () {
      expect(serviceLabel(10), 'Service charge (10%)');
      expect(serviceLabel(7.5), 'Service charge (7.5%)');
      expect(serviceLabel(0), 'Service charge');
    });
  });

  group('Waiter', () {
    test('goes on the order line', () {
      expect(
        OrderType.describe('dineIn', 'Table 4', 'Ali'),
        'Dine-in · Table 4 · Served by Ali',
      );
      expect(OrderType.describe('dineIn', 'Table 4'), 'Dine-in · Table 4');
    });

    test('is kept on tabs and sales', () {
      final held = HeldCartModel(
        id: 'h',
        items: _meal(),
        heldAt: DateTime(2026, 12, 30),
        orderType: 'dineIn',
        table: 'Table 3',
        waiter: 'Bilal',
      );
      expect(HeldCartModel.fromMap(held.toMap()).waiter, 'Bilal');
      expect(HeldCartModel.fromMap(const {'id': 'x'}).waiter, '');

      final sale = SaleModel(
        id: 's',
        waiter: 'Bilal',
        serviceCharge: 200,
        items: const [],
        subtotal: 2000,
        total: 2200,
        cash: 2200,
        change: 0,
        date: DateTime(2026, 12, 30),
      );
      final back = SaleModel.fromMap(sale.toMap());
      expect(back.waiter, 'Bilal');
      expect(back.serviceCharge, 200);
      expect(sale.copyWith(note: 'x').waiter, 'Bilal');
    });

    test('settings keep the list, and changes are noted', () {
      final s = ShopSettingsModel(
        waiters: const ['Ali', 'Bilal'],
        serviceCharge: 10,
        serviceDineInOnly: false,
      );
      final back = ShopSettingsModel.fromMap(s.toMap());
      expect(back.waiters, ['Ali', 'Bilal']);
      expect(back.serviceCharge, 10);
      expect(back.serviceDineInOnly, isFalse);
      expect(
        ChangeNotes.settings(ShopSettingsModel(), s),
        allOf(contains('waiters'), contains('service charge')),
      );
    });
  });

  group('Waiter report', () {
    SaleModel bill(String id, String waiter, double total, double service) =>
        SaleModel(
          id: id,
          waiter: waiter,
          serviceCharge: service,
          items: const [],
          subtotal: total - service,
          total: total,
          cash: total,
          change: 0,
          date: DateTime(2026, 12, 30),
        );

    final sales = [
      bill('1', 'Ali', 2200, 200),
      bill('2', 'ali', 1100, 100),
      bill('3', 'Bilal', 5500, 500),
      bill('4', '', 900, 0),
    ];

    test('adds up each waiter\'s bills, names matched without case', () {
      final lines = WaiterReport.build(
        sales: sales,
        returns: const [],
        allSales: sales,
      );
      expect(lines.map((l) => l.name), ['Bilal', 'Ali']);
      final ali = lines[1];
      expect(ali.tables, 2);
      expect(ali.sold, 3300);
      expect(ali.serviceCharge, 300);
      expect(ali.averageBill, 1650);
    });

    test('a refund counts against who served it, service charge too', () {
      final refund = ReturnModel(
        id: 'r',
        saleId: '1',
        items: const [],
        refundAmount: 1100,
        refundProfit: 0,
        date: DateTime(2026, 12, 30),
      );
      final ali = WaiterReport.build(
        sales: sales,
        returns: [refund],
        allSales: sales,
      ).firstWhere((l) => l.name == 'Ali');
      expect(ali.refunds, 1100);
      expect(ali.netSales, 2200);
      // Half of bill 1 came back, so half its 200 service charge.
      expect(ali.serviceCharge, closeTo(200, 1e-9));
      expect(
        WaiterReport.serviceChargeKept(
          sales: sales,
          returns: [refund],
          allSales: sales,
        ),
        closeTo(700, 1e-9),
      );
    });
  });

  group('Combining orders', () {
    test('the same dish adds up, kitchen counts too; new ones are added', () {
      final a = [
        CartItemModel(product: _karahi, quantity: 1, sent: 1),
        CartItemModel(product: _naan, quantity: 2, sent: 2),
      ];
      final b = [
        CartItemModel(product: _naan, quantity: 3, sent: 1),
        CartItemModel(product: _dish('lassi', 250, 80), quantity: 1),
      ];
      final out = HeldCartModel.combine(a, b);
      expect(out.map((i) => i.product.id), ['karahi', 'naan', 'lassi']);
      expect(out[1].quantity, 5);
      expect(out[1].sent, 3);
      expect(a[1].quantity, 2, reason: 'inputs are left as they were');
    });

    test('different picks of the same dish stay apart', () {
      final large = _karahi.copyWith(name: 'karahi · Large', price: 1900);
      final out = HeldCartModel.combine(
        [CartItemModel(product: _karahi, quantity: 1)],
        [CartItemModel(product: large, quantity: 1)],
      );
      expect(out.length, 2);
    });
  });

  group('In the cart', () {
    late Directory dir;

    setUpAll(() async {
      dir = await Directory.systemTemp.createTemp('service_waiter_test');
      Hive.init(dir.path);
      await Hive.openBox('settings');
      await Hive.openBox('held_carts');
    });

    setUp(() async {
      await Hive.box('settings').clear();
      await Hive.box('held_carts').clear();
      SettingsService.saveSettings(_restaurant());
    });

    tearDown(Get.reset);

    tearDownAll(() async {
      await Hive.deleteFromDisk();
      await dir.delete(recursive: true);
    });

    test('the total follows the order type', () {
      final cart = Get.put(CartController());
      cart.addToCart(_karahi);
      cart.orderType.value = 'dineIn';
      expect(cart.serviceCharge, 160);
      expect(cart.totalAmount, 1760);
      cart.orderType.value = 'takeaway';
      expect(cart.serviceCharge, 0);
      expect(cart.totalAmount, 1600);
    });

    test('a tab keeps its waiter; a new order starts without one', () {
      final cart = Get.put(CartController());
      cart.table.value = 'Table 3';
      cart.waiter.value = 'Ali';
      cart.addToCart(_naan);
      expect(cart.orderLabel, 'Dine-in · Table 3 · Served by Ali');
      cart.holdCart(announce: false);
      expect(cart.waiter.value, '');

      final tab = cart.tabOn('Table 3')!;
      expect(tab.waiter, 'Ali');
      cart.resumeCart(tab.id, announce: false);
      expect(cart.waiter.value, 'Ali');

      cart.clearCart();
      expect(cart.waiter.value, '');
    });

    void openTab(CartController cart, String table, String waiter, int naan) {
      cart.table.value = table;
      cart.waiter.value = waiter;
      for (var i = 0; i < naan; i++) {
        cart.addToCart(_naan);
      }
      cart.markAllSent();
      cart.holdCart(announce: false);
    }

    test('a tab moves to a free table only', () {
      final cart = Get.put(CartController());
      openTab(cart, 'Table 2', 'Ali', 2);
      openTab(cart, 'Table 5', 'Bilal', 1);
      final tab = cart.tabOn('Table 2')!;
      expect(cart.moveTab(tab.id, 'Table 5'), isFalse);
      expect(cart.moveTab(tab.id, 'Table 9'), isTrue);
      expect(cart.tabOn('Table 2'), isNull);
      final moved = cart.tabOn('Table 9')!;
      expect(moved.label, 'Table 9');
      expect(moved.waiter, 'Ali');
      expect(moved.totalItems, 2);
      // Saved, not only on screen.
      cart.loadHeldCarts();
      expect(cart.tabOn('Table 9'), isNotNull);
    });

    test('merging makes one bill and frees the other table', () {
      final cart = Get.put(CartController());
      openTab(cart, 'Table 2', 'Ali', 2);
      openTab(cart, 'Table 5', '', 3);
      final from = cart.tabOn('Table 5')!;
      expect(cart.mergeTabs(from.id, 'Table 2'), isTrue);
      expect(cart.tabOn('Table 5'), isNull);
      final into = cart.tabOn('Table 2')!;
      expect(into.items.single.quantity, 5);
      expect(into.items.single.sent, 5);
      expect(into.waiter, 'Ali');
      expect(cart.heldCarts.length, 1);
    });

    test('the cart can join a table that has a tab', () {
      final cart = Get.put(CartController());
      openTab(cart, 'Table 2', 'Ali', 2);
      cart.addToCart(_karahi);
      expect(cart.mergeCartInto('Table 9'), isFalse);
      expect(cart.mergeCartInto('Table 2'), isTrue);
      expect(cart.table.value, 'Table 2');
      expect(cart.waiter.value, 'Ali');
      expect(cart.totalItems, 3);
      expect(cart.unsentCount, 1, reason: 'only the karahi is new');
      expect(cart.tabOn('Table 2'), isNull);
    });
  });
}
