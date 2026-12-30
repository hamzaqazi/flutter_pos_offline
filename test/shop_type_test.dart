import 'package:ad_shop_pos/data/models/product_model.dart';
import 'package:ad_shop_pos/data/models/shop_settings_model.dart';
import 'package:ad_shop_pos/data/services/shop_profile.dart';
import 'package:flutter_test/flutter_test.dart';

ProductModel _product({
  String category = 'Hot drinks',
  int stock = 0,
  bool trackStock = true,
}) => ProductModel(
  id: 'p',
  name: 'Item',
  category: category,
  price: 100,
  stock: stock,
  trackStock: trackStock,
);

void main() {
  group('ShopType', () {
    test('nothing chosen behaves as before (other)', () {
      final s = ShopSettingsModel();
      expect(ShopType.chosen(s), isFalse);
      expect(ShopType.of(s), ShopType.other);
      expect(ShopType.other.tracksStock, isTrue);
      expect(ShopType.other.scanOnHome, isTrue);
      expect(ShopType.other.shortcuts, [
        HomeShortcut.reports,
        HomeShortcut.customers,
        HomeShortcut.expenses,
        HomeShortcut.returns,
        HomeShortcut.closeDay,
      ]);
    });

    test('unknown ids fall back to other', () {
      expect(ShopType.byId('spaceship'), ShopType.other);
      expect(ShopType.byId('cafe'), ShopType.cafe);
    });

    test('made-to-order shops do not count stock or scan on Home', () {
      for (final t in [ShopType.cafe, ShopType.restaurant, ShopType.salon]) {
        expect(t.tracksStock, isFalse, reason: t.name);
        expect(t.scanOnHome, isFalse, reason: t.name);
      }
      expect(ShopType.grocery.tracksStock, isTrue);
    });

    test('every type lists each shortcut at most once', () {
      for (final t in ShopType.values) {
        expect(t.shortcuts.toSet().length, t.shortcuts.length, reason: t.name);
      }
    });

    test('shop type survives a settings round trip', () {
      final s = ShopSettingsModel(shopType: 'grocery');
      final back = ShopSettingsModel.fromMap(s.toMap());
      expect(ShopType.of(back), ShopType.grocery);
      expect(ShopSettingsModel.fromMap({}).shopType, '');
    });
  });

  group('ShopTypeChange.plan', () {
    test('a new shop swaps the starter categories and footer', () {
      final plan = ShopTypeChange.plan(
        current: ShopSettingsModel(),
        next: ShopType.cafe,
        categories: starterCategories,
        products: const [],
      );
      expect(plan.replaceCategories, isTrue);
      expect(plan.addCategories, isEmpty);
      expect(plan.settings.shopType, 'cafe');
      expect(plan.settings.receiptFooter, ShopType.cafe.receiptFooter);
    });

    test('starter categories in use are kept', () {
      final plan = ShopTypeChange.plan(
        current: ShopSettingsModel(),
        next: ShopType.cafe,
        categories: starterCategories,
        products: [_product(category: 'Watches')],
      );
      expect(plan.replaceCategories, isFalse);
      expect(plan.addCategories, isEmpty);
    });

    test('a shop\'s own footer is never overwritten', () {
      final plan = ShopTypeChange.plan(
        current: ShopSettingsModel(receiptFooter: 'Shukriya, phir aaiye!'),
        next: ShopType.clothing,
        categories: const ['Suits'],
        products: const [],
      );
      expect(plan.settings.receiptFooter, 'Shukriya, phir aaiye!');
    });

    test('the previous type\'s footer is replaced by the new one', () {
      final plan = ShopTypeChange.plan(
        current: ShopSettingsModel(
          shopType: 'cafe',
          receiptFooter: ShopType.cafe.receiptFooter,
        ),
        next: ShopType.restaurant,
        categories: const ['Hot drinks'],
        products: const [],
      );
      expect(plan.settings.receiptFooter, ShopType.restaurant.receiptFooter);
    });

    test('examples are added only when asked, without duplicates', () {
      final quiet = ShopTypeChange.plan(
        current: ShopSettingsModel(),
        next: ShopType.clothing,
        categories: const ['Suits', 'men'],
        products: const [],
      );
      expect(quiet.addCategories, isEmpty);

      final asked = ShopTypeChange.plan(
        current: ShopSettingsModel(),
        next: ShopType.clothing,
        categories: const ['Suits', 'men'],
        products: const [],
        addExampleCategories: true,
      );
      expect(asked.addCategories, ['Women', 'Kids', 'Shoes', 'Accessories']);
    });
  });

  group('ProductModel.trackStock', () {
    test('untracked products are never low or out of stock', () {
      final latte = _product(trackStock: false);
      expect(latte.isOutOfStock, isFalse);
      expect(latte.isLowStock(5), isFalse);
    });

    test('tracked products behave as before', () {
      expect(_product(stock: 0).isOutOfStock, isTrue);
      expect(_product(stock: 3).isLowStock(5), isTrue);
      expect(_product(stock: 9).isLowStock(5), isFalse);
    });

    test('copies keep the setting', () {
      final p = _product(trackStock: false);
      expect(p.copyWith(price: 120).trackStock, isFalse);
      expect(p.withImage(null).trackStock, isFalse);
      expect(p.copyWith(trackStock: true).trackStock, isTrue);
    });
  });
}
