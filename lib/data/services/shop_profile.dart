import 'package:ad_shop_pos/data/models/product_model.dart';
import 'package:ad_shop_pos/data/models/shop_settings_model.dart';
import 'package:flutter/material.dart';

/// A shortcut on Home. Which ones show, and in what order, depends on the
/// kind of shop.
enum HomeShortcut {
  reports,
  customers,
  expenses,
  returns,
  closeDay,
  suppliers,
  lowStock,
  barcodeLabels,

  /// Only shown while the shop has tables.
  tables,
}

/// What kind of shop uses the app. Chosen once on first run (and changeable
/// in More → Shop type), it only picks sensible defaults: example
/// categories, the receipt's closing line, Home's shortcuts, and whether new
/// products count stock. Nothing is locked or removed.
enum ShopType {
  cafe(
    label: 'Café or coffee cart',
    example: 'Coffee, chai, juice, snacks',
    icon: Icons.local_cafe_outlined,
    categories: ['Hot drinks', 'Cold drinks', 'Snacks', 'Desserts'],
    receiptFooter: 'Thank you! See you again soon.',
    tracksStock: false,
    scanOnHome: false,
    shortcuts: [
      HomeShortcut.tables,
      HomeShortcut.closeDay,
      HomeShortcut.reports,
      HomeShortcut.expenses,
      HomeShortcut.customers,
      HomeShortcut.returns,
    ],
  ),
  restaurant(
    label: 'Restaurant or fast food',
    example: 'Burgers, karahi, BBQ, takeaway',
    icon: Icons.restaurant_outlined,
    categories: ['Main course', 'Fast food', 'BBQ', 'Drinks', 'Desserts'],
    receiptFooter: 'Thank you for dining with us!',
    tracksStock: false,
    scanOnHome: false,
    shortcuts: [
      HomeShortcut.tables,
      HomeShortcut.closeDay,
      HomeShortcut.reports,
      HomeShortcut.expenses,
      HomeShortcut.customers,
      HomeShortcut.returns,
    ],
  ),
  bakery(
    label: 'Bakery or sweets',
    example: 'Cakes, mithai, bread, nimko',
    icon: Icons.bakery_dining_outlined,
    categories: ['Cakes', 'Mithai', 'Bread', 'Biscuits', 'Nimko'],
    receiptFooter: 'Thank you! Fresh every day.',
    tracksStock: true,
    scanOnHome: false,
    shortcuts: [
      HomeShortcut.closeDay,
      HomeShortcut.reports,
      HomeShortcut.lowStock,
      HomeShortcut.expenses,
      HomeShortcut.customers,
    ],
  ),
  grocery(
    label: 'Kiryana or grocery',
    example: 'Daal, rice, oil, drinks, soap',
    icon: Icons.local_grocery_store_outlined,
    categories: [
      'Daal & rice',
      'Oil & ghee',
      'Drinks',
      'Snacks',
      'Soap & cleaning',
    ],
    receiptFooter: 'Thank you for shopping!',
    tracksStock: true,
    scanOnHome: true,
    shortcuts: [
      HomeShortcut.customers,
      HomeShortcut.lowStock,
      HomeShortcut.suppliers,
      HomeShortcut.reports,
      HomeShortcut.closeDay,
      HomeShortcut.expenses,
    ],
  ),
  clothing(
    label: 'Clothing or shoes',
    example: 'Suits, shirts, shoes, accessories',
    icon: Icons.checkroom_outlined,
    categories: ['Men', 'Women', 'Kids', 'Shoes', 'Accessories'],
    receiptFooter: 'Exchange within 7 days with this receipt.',
    tracksStock: true,
    scanOnHome: true,
    shortcuts: [
      HomeShortcut.returns,
      HomeShortcut.barcodeLabels,
      HomeShortcut.reports,
      HomeShortcut.customers,
      HomeShortcut.closeDay,
      HomeShortcut.expenses,
    ],
  ),
  pharmacy(
    label: 'Pharmacy',
    example: 'Medicines, baby care, personal care',
    icon: Icons.local_pharmacy_outlined,
    categories: [
      'Tablets',
      'Syrups',
      'Injections',
      'Baby care',
      'Personal care',
    ],
    receiptFooter:
        'Get well soon. Please check your medicines before you leave.',
    tracksStock: true,
    scanOnHome: true,
    shortcuts: [
      HomeShortcut.lowStock,
      HomeShortcut.suppliers,
      HomeShortcut.reports,
      HomeShortcut.customers,
      HomeShortcut.closeDay,
      HomeShortcut.returns,
    ],
  ),
  electronics(
    label: 'Mobile or electronics',
    example: 'Phones, chargers, covers, repairs',
    icon: Icons.phone_iphone_outlined,
    categories: ['Phones', 'Chargers & cables', 'Covers', 'Audio', 'Repairs'],
    receiptFooter: 'Keep this receipt for warranty claims.',
    tracksStock: true,
    scanOnHome: true,
    shortcuts: [
      HomeShortcut.customers,
      HomeShortcut.returns,
      HomeShortcut.reports,
      HomeShortcut.suppliers,
      HomeShortcut.closeDay,
      HomeShortcut.expenses,
    ],
  ),
  salon(
    label: 'Salon or beauty',
    example: 'Haircut, facial, shave, products',
    icon: Icons.content_cut_outlined,
    categories: ['Hair', 'Face', 'Shave', 'Makeup', 'Products'],
    receiptFooter: 'Thank you! See you next time.',
    tracksStock: false,
    scanOnHome: false,
    shortcuts: [
      HomeShortcut.customers,
      HomeShortcut.reports,
      HomeShortcut.closeDay,
      HomeShortcut.expenses,
    ],
  ),
  other(
    label: 'Other shop',
    example: 'General store, gifts, stationery…',
    icon: Icons.storefront_outlined,
    categories: [],
    receiptFooter: _defaultFooter,
    tracksStock: true,
    scanOnHome: true,
    shortcuts: [
      HomeShortcut.reports,
      HomeShortcut.customers,
      HomeShortcut.expenses,
      HomeShortcut.returns,
      HomeShortcut.closeDay,
    ],
  );

  const ShopType({
    required this.label,
    required this.example,
    required this.icon,
    required this.categories,
    required this.receiptFooter,
    required this.tracksStock,
    required this.scanOnHome,
    required this.shortcuts,
  });

  final String label;

  /// What such a shop sells, under the label on the picker.
  final String example;
  final IconData icon;

  /// Example categories for a new shop.
  final List<String> categories;

  /// The receipt's closing line.
  final String receiptFooter;

  /// Whether new products count stock. Off for drinks, meals and services,
  /// which are made to order and never run out; each product can still
  /// switch it on (bottled water, cookies, shampoo).
  final bool tracksStock;

  /// Whether Home shows the Scan button next to New sale.
  final bool scanOnHome;

  /// Home's shortcuts, most used first.
  final List<HomeShortcut> shortcuts;

  /// Whether sales get an order number for the counter ("Token 23").
  bool get orderTokens => this == cafe || this == restaurant || this == bakery;

  /// Whether orders are Dine-in, Takeaway or Delivery.
  bool get orderTypes => this == cafe || this == restaurant;

  /// Tables to start with: a restaurant has them, a café can add some.
  int get tableCount => this == restaurant ? 10 : 0;

  /// Whether a kitchen slip prints for each order.
  bool get kitchenSlips => this == restaurant;

  /// The order type a new cart starts with.
  String get defaultOrderType => switch (this) {
    restaurant => 'dineIn',
    cafe => 'takeaway',
    _ => '',
  };

  /// The type stored in [ShopSettingsModel.shopType]; [other] when none or
  /// unknown, which is how the app has always behaved.
  static ShopType of(ShopSettingsModel settings) => byId(settings.shopType);

  static ShopType byId(String id) =>
      ShopType.values.firstWhere((t) => t.name == id, orElse: () => other);

  /// Whether a type has been chosen at all.
  static bool chosen(ShopSettingsModel settings) =>
      ShopType.values.any((t) => t.name == settings.shopType);
}

const _defaultFooter = 'Thank you for shopping!';

/// The categories a new install starts with, before a shop type is chosen.
const starterCategories = ['Watches', 'Caps', 'Perfumes', 'Glasses'];

/// What changes when [next] is chosen in place of [previous]: nothing the
/// shop has made its own is overwritten.
class ShopTypeChange {
  ShopTypeChange._({
    required this.settings,
    required this.replaceCategories,
    required this.addCategories,
  });

  /// Settings with the new type and, when still a preset, its footer.
  final ShopSettingsModel settings;

  /// Swap the starter categories for the type's own (nothing uses them).
  final bool replaceCategories;

  /// Categories to add, when the starter ones aren't in place any more.
  final List<String> addCategories;

  /// Works out the change. [categories] are the shop's category names and
  /// [products] its products.
  factory ShopTypeChange.plan({
    required ShopSettingsModel current,
    required ShopType next,
    required List<String> categories,
    required List<ProductModel> products,
    bool addExampleCategories = false,
  }) {
    final previous = ShopType.of(current);
    // Saving the type already chosen keeps the shop's own order settings.
    final keep = next == previous && ShopType.chosen(current);
    final footer = current.receiptFooter.trim();
    final footerIsPreset =
        footer.isEmpty ||
        footer == _defaultFooter ||
        footer == previous.receiptFooter;

    final starter =
        categories.length == starterCategories.length &&
        categories.every(starterCategories.contains) &&
        !products.any((p) => starterCategories.contains(p.category));
    final replace = starter && next.categories.isNotEmpty;
    final lower = {for (final c in categories) c.toLowerCase()};
    final add = !replace && addExampleCategories
        ? [
            for (final c in next.categories)
              if (!lower.contains(c.toLowerCase())) c,
          ]
        : <String>[];

    return ShopTypeChange._(
      settings: current.copyWith(
        shopType: next.name,
        orderTokens: keep ? null : next.orderTokens,
        orderTypes: keep ? null : next.orderTypes,
        tableCount: keep ? null : next.tableCount,
        kitchenSlips: keep ? null : next.kitchenSlips,
        receiptFooter: footerIsPreset ? next.receiptFooter : null,
      ),
      replaceCategories: replace,
      addCategories: add,
    );
  }
}
