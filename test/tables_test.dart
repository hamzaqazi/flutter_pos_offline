import 'dart:io';

import 'package:ad_shop_pos/data/models/cart_item_model.dart';
import 'package:ad_shop_pos/data/models/held_cart_model.dart';
import 'package:ad_shop_pos/data/models/order_type.dart';
import 'package:ad_shop_pos/data/models/product_model.dart';
import 'package:ad_shop_pos/data/models/sale_model.dart';
import 'package:ad_shop_pos/data/models/shop_settings_model.dart';
import 'package:ad_shop_pos/data/services/change_notes.dart';
import 'package:ad_shop_pos/data/services/settings_service.dart';
import 'package:ad_shop_pos/data/services/shop_profile.dart';
import 'package:ad_shop_pos/modules/cart/cart_controller.dart';
import 'package:ad_shop_pos/modules/tables/order_settings_page.dart';
import 'package:ad_shop_pos/modules/tables/tables_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive_flutter/hive_flutter.dart';

final _tea = ProductModel(
  id: 'tea',
  name: 'Karak chai',
  category: 'Hot drinks',
  price: 150,
  purchasePrice: 40,
  stock: 0,
  trackStock: false,
);

final _biryani = ProductModel(
  id: 'biryani',
  name: 'Biryani',
  category: 'Mains',
  price: 650,
  purchasePrice: 300,
  stock: 0,
  trackStock: false,
);

void main() {
  group('OrderType', () {
    test('describes the type and table for the receipt', () {
      expect(OrderType.describe('dineIn', 'Table 4'), 'Dine-in · Table 4');
      expect(OrderType.describe('takeaway', ''), 'Takeaway');
      expect(OrderType.describe('', 'Table 2'), 'Table 2');
      expect(OrderType.describe(null, ''), '');
      expect(OrderType.describe('nonsense', ''), '');
    });

    test('tables are numbered from 1', () {
      expect(tableNames(3), ['Table 1', 'Table 2', 'Table 3']);
      expect(tableNames(0), isEmpty);
    });
  });

  group('Kitchen counts', () {
    test('only what is not on a slip yet is unsent', () {
      final line = CartItemModel(product: _tea, quantity: 3, sent: 1);
      expect(line.unsent, 2);
      line.sent = 5;
      expect(line.unsent, 0);
    });
  });

  group('Saved orders', () {
    test('a held tab keeps its type, table and what the kitchen has', () {
      final held = HeldCartModel(
        id: 'h',
        items: [CartItemModel(product: _tea, quantity: 3, sent: 2)],
        heldAt: DateTime(2026, 12, 30, 13),
        label: 'Table 4',
        orderType: 'dineIn',
        table: 'Table 4',
      );
      final back = HeldCartModel.fromMap(held.toMap());
      expect(back.orderType, 'dineIn');
      expect(back.table, 'Table 4');
      expect(back.items.single.sent, 2);
      expect(back.items.single.unsent, 1);
      expect(back.items.single.product.trackStock, isFalse);
    });

    test('old held carts read as plain sales', () {
      final back = HeldCartModel.fromMap({
        'id': 'old',
        'items': [
          {'productId': 'x', 'name': 'Cap', 'price': 500, 'qty': 1},
        ],
        'heldAt': '2026-12-01T10:00:00.000',
      });
      expect(back.orderType, '');
      expect(back.table, '');
      expect(back.items.single.sent, 0);
      expect(back.items.single.product.trackStock, isTrue);
    });

    test('a sale keeps its type and table', () {
      final sale = SaleModel(
        id: 's',
        orderType: 'dineIn',
        table: 'Table 7',
        items: const [],
        subtotal: 650,
        total: 650,
        cash: 650,
        change: 0,
        date: DateTime(2026, 12, 30),
      );
      final back = SaleModel.fromMap(sale.toMap());
      expect(back.orderType, 'dineIn');
      expect(back.table, 'Table 7');
      expect(sale.copyWith(note: 'x').table, 'Table 7');
    });
  });

  group('Shop type defaults', () {
    test('restaurants get tables, order types and kitchen slips', () {
      final plan = ShopTypeChange.plan(
        current: ShopSettingsModel(),
        next: ShopType.restaurant,
        categories: const [],
        products: const [],
      );
      expect(plan.settings.orderTypes, isTrue);
      expect(plan.settings.tableCount, 10);
      expect(plan.settings.kitchenSlips, isTrue);
    });

    test('cafés get order types but no tables', () {
      final plan = ShopTypeChange.plan(
        current: ShopSettingsModel(),
        next: ShopType.cafe,
        categories: const [],
        products: const [],
      );
      expect(plan.settings.orderTypes, isTrue);
      expect(plan.settings.tableCount, 0);
      expect(plan.settings.kitchenSlips, isFalse);
    });

    test('a clothing shop turns them off', () {
      final plan = ShopTypeChange.plan(
        current: ShopSettingsModel(
          shopType: 'restaurant',
          orderTypes: true,
          tableCount: 10,
          kitchenSlips: true,
        ),
        next: ShopType.clothing,
        categories: const [],
        products: const [],
      );
      expect(plan.settings.orderTypes, isFalse);
      expect(plan.settings.tableCount, 0);
      expect(plan.settings.kitchenSlips, isFalse);
    });

    test('re-saving the same type keeps the shop\'s own choices', () {
      final plan = ShopTypeChange.plan(
        current: ShopSettingsModel(
          shopType: 'restaurant',
          orderTypes: true,
          tableCount: 24,
          kitchenSlips: false,
        ),
        next: ShopType.restaurant,
        categories: const [],
        products: const [],
      );
      expect(plan.settings.tableCount, 24);
      expect(plan.settings.kitchenSlips, isFalse);
    });

    test('Tables is a restaurant shortcut', () {
      expect(ShopType.restaurant.shortcuts, contains(HomeShortcut.tables));
      expect(ShopType.clothing.shortcuts, isNot(contains(HomeShortcut.tables)));
    });

    test('settings keep the values and the change is noted', () {
      final s = ShopSettingsModel(
        orderTypes: true,
        tableCount: 12,
        kitchenSlips: true,
      );
      final back = ShopSettingsModel.fromMap(s.toMap());
      expect(back.orderTypes, isTrue);
      expect(back.tableCount, 12);
      expect(back.kitchenSlips, isTrue);
      expect(ShopSettingsModel.fromMap(const {}).tableCount, 0);
      expect(
        ChangeNotes.settings(ShopSettingsModel(), s),
        allOf(contains('tables'), contains('kitchen slips')),
      );
    });

    test('the More row sums up what is on', () {
      expect(
        OrderSettingsPage.summary(
          ShopSettingsModel(orderTokens: true, tableCount: 8),
        ),
        'Tokens · 8 tables',
      );
    });
  });

  group('Tabs in the cart', () {
    late Directory dir;

    setUpAll(() async {
      dir = await Directory.systemTemp.createTemp('tables_test');
      Hive.init(dir.path);
      await Hive.openBox('settings');
      await Hive.openBox('held_carts');
    });

    setUp(() async {
      await Hive.box('settings').clear();
      await Hive.box('held_carts').clear();
      SettingsService.saveSettings(
        ShopSettingsModel(
          shopType: 'restaurant',
          orderTypes: true,
          tableCount: 10,
          kitchenSlips: true,
        ),
      );
    });

    tearDown(Get.reset);

    tearDownAll(() async {
      await Hive.deleteFromDisk();
      await dir.delete(recursive: true);
    });

    test('send, add more, and only the new items are unsent', () {
      final cart = Get.put(CartController());
      expect(cart.orderType.value, 'dineIn');
      cart.table.value = 'Table 4';
      cart.addToCart(_tea);
      cart.addToCart(_tea);
      cart.addToCart(_biryani);
      expect(cart.orderLabel, 'Dine-in · Table 4');
      expect(cart.unsentCount, 3);

      // Sent to the kitchen and kept as the table's tab.
      cart.markAllSent();
      expect(cart.unsentCount, 0);
      cart.holdCart(announce: false);
      expect(cart.cartItems, isEmpty);
      expect(cart.table.value, '');
      final tab = cart.tabOn('Table 4')!;
      expect(tab.label, 'Table 4');
      expect(tab.totalAmount, 950);
      expect(cart.tabOn('Table 5'), isNull);

      // Back to the table for one more tea.
      cart.resumeCart(tab.id, announce: false);
      expect(cart.table.value, 'Table 4');
      expect(cart.orderType.value, 'dineIn');
      cart.addToCart(_tea);
      expect(cart.unsentCount, 1);
      expect(cart.tabOn('Table 4'), isNull);
    });

    test('taking items off never leaves more sent than ordered', () {
      final cart = Get.put(CartController());
      cart.addToCart(_tea);
      cart.addToCart(_tea);
      cart.markAllSent();
      cart.decreaseQuantity(0);
      expect(cart.cartItems.single.quantity, 1);
      expect(cart.cartItems.single.sent, 1);
      cart.addToCart(_tea);
      expect(cart.unsentCount, 1);
    });

    test('turning order types off clears the type and table', () {
      final cart = Get.put(CartController());
      cart.table.value = 'Table 2';
      SettingsService.saveSettings(ShopSettingsModel(shopType: 'restaurant'));
      cart.applyOrderDefaults();
      expect(cart.orderType.value, '');
      expect(cart.table.value, '');
      expect(cart.orderLabel, '');
    });

    test('a new order after a sale starts with the default type', () {
      final cart = Get.put(CartController());
      cart.orderType.value = 'takeaway';
      cart.table.value = 'Table 3';
      cart.addToCart(_tea);
      cart.clearCart();
      expect(cart.orderType.value, 'dineIn');
      expect(cart.table.value, '');
    });
  });
}
