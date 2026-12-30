import 'package:ad_shop_pos/data/models/product_model.dart';
import 'package:ad_shop_pos/data/models/product_option.dart';
import 'package:ad_shop_pos/data/models/sale_model.dart';
import 'package:ad_shop_pos/data/models/shop_settings_model.dart';
import 'package:ad_shop_pos/data/services/order_tokens.dart';
import 'package:ad_shop_pos/data/services/shop_profile.dart';
import 'package:ad_shop_pos/modules/cart/cart_controller.dart';
import 'package:flutter_test/flutter_test.dart';

const _size = ProductOptionGroup(
  name: 'Size',
  options: [
    ProductOption(name: 'Small'),
    ProductOption(name: 'Large', price: 100),
  ],
);
const _addOns = ProductOptionGroup(
  name: 'Add-ons',
  multiple: true,
  options: [
    ProductOption(name: 'Extra shot', price: 80),
    ProductOption(name: 'Caramel', price: 60),
  ],
);

final _latte = ProductModel(
  id: 'latte',
  name: 'Latte',
  category: 'Hot drinks',
  price: 450,
  purchasePrice: 150,
  stock: 0,
  trackStock: false,
  optionGroups: const [_size, _addOns],
);

void main() {
  group('Options', () {
    test('defaults pick the first size and no add-ons', () {
      final c = OptionChoice.defaultsFor(_latte.optionGroups);
      expect(c.names, ['Small']);
      expect(c.extra, 0);
    });

    test('a choice names the line and adds its extras to the price', () {
      const c = OptionChoice([
        ProductOption(name: 'Large', price: 100),
        ProductOption(name: 'Extra shot', price: 80),
      ]);
      final line = _latte.withChoice(c);
      expect(line.name, 'Latte · Large, Extra shot');
      expect(line.price, 630);
      expect(line.id, 'latte');
      expect(line.purchasePrice, 150);
    });

    test('no choice leaves the product as it is', () {
      expect(identical(_latte.withChoice(OptionChoice.none), _latte), isTrue);
    });

    test('groups survive a round trip and bad data is ignored', () {
      final back = ProductOptionGroup.listFrom([
        _size.toMap(),
        _addOns.toMap(),
        'junk',
      ]);
      expect(back.length, 2);
      expect(back[0].name, 'Size');
      expect(back[0].multiple, isFalse);
      expect(back[1].multiple, isTrue);
      expect(back[1].options.last.price, 60);
      expect(ProductOptionGroup.listFrom(null), isEmpty);
    });

    test('hasOptions needs at least one option', () {
      expect(_latte.hasOptions, isTrue);
      expect(
        _latte
            .copyWith(optionGroups: const [ProductOptionGroup(name: 'Empty')])
            .hasOptions,
        isFalse,
      );
    });
  });

  group('Cart lines with options', () {
    test('same picks add up, different picks are their own line', () {
      final cart = CartController();
      const large = OptionChoice([ProductOption(name: 'Large', price: 100)]);
      const small = OptionChoice([ProductOption(name: 'Small')]);
      expect(cart.addToCart(_latte, choice: large), isTrue);
      expect(cart.addToCart(_latte, choice: large), isTrue);
      expect(cart.addToCart(_latte, choice: small), isTrue);

      expect(cart.cartItems.length, 2);
      expect(cart.cartItems[0].quantity, 2);
      expect(cart.cartItems[0].product.name, 'Latte · Large');
      expect(cart.cartItems[0].choices, ['Large']);
      expect(cart.cartItems[1].product.name, 'Latte · Small');
      expect(cart.quantityOf('latte'), 3);
      expect(cart.subtotalAmount, 550 * 2 + 450);
    });
  });

  group('Order tokens', () {
    final day = DateTime(2026, 12, 30, 9);

    test('count up through the day', () {
      expect(OrderTokens.after(lastDay: '2026-12-30', last: 22, now: day), 23);
    });

    test('start at 1 on a new day or the first time', () {
      expect(OrderTokens.after(lastDay: '2026-12-29', last: 87, now: day), 1);
      expect(OrderTokens.after(lastDay: null, last: 0, now: day), 1);
    });

    test('a sale keeps its token', () {
      final sale = SaleModel(
        id: 's',
        token: 23,
        items: const [],
        subtotal: 450,
        total: 450,
        cash: 500,
        change: 50,
        date: day,
      );
      expect(SaleModel.fromMap(sale.toMap()).token, 23);
      expect(sale.copyWith(note: 'x').token, 23);
    });

    test('cafés, restaurants and bakeries use them', () {
      expect(ShopType.cafe.orderTokens, isTrue);
      expect(ShopType.restaurant.orderTokens, isTrue);
      expect(ShopType.bakery.orderTokens, isTrue);
      expect(ShopType.clothing.orderTokens, isFalse);
    });

    test('choosing a type sets tokens; re-saving the same type keeps them', () {
      final toCafe = ShopTypeChange.plan(
        current: ShopSettingsModel(),
        next: ShopType.cafe,
        categories: const [],
        products: const [],
      );
      expect(toCafe.settings.orderTokens, isTrue);

      final same = ShopTypeChange.plan(
        current: ShopSettingsModel(shopType: 'cafe', orderTokens: false),
        next: ShopType.cafe,
        categories: const [],
        products: const [],
      );
      expect(same.settings.orderTokens, isFalse);
    });
  });
}
