import 'product_option.dart';

class ProductModel {
  final String id;
  final String name;
  final String brand;
  final String category;
  final double price;
  final double purchasePrice;
  final double discount;
  final int stock;
  final String? image;
  final String sku; // internal SKU code (e.g. W0001, P0002)
  final String barcode; // real-world barcode from product packaging (EAN, UPC, etc.)

  /// Whether sales count this product down. Made-to-order items (a latte, a
  /// haircut) don't: they can always be sold, never show as low or out of
  /// stock, and aren't in stock value.
  final bool trackStock;

  /// Choices asked when it's sold: sizes, add-ons. Empty for most products.
  final List<ProductOptionGroup> optionGroups;

  ProductModel({
    required this.id,
    required this.name,
    this.brand = '',
    required this.category,
    required this.price,
    this.purchasePrice = 0,
    this.discount = 0,
    required this.stock,
    this.image,
    this.sku = '',
    this.barcode = '',
    this.trackStock = true,
    this.optionGroups = const [],
  });

  /// Anything closer together than this counts as the same amount of money, so
  /// a rounding artefact cannot turn a break-even price into a reported loss —
  /// the same tolerance the currency formatter uses to decide a value is whole.
  static const double _moneyTolerance = 0.005;

  /// Selling price after a discount of [discountPercent] applied to [price].
  static double discountedPriceFor(double price, double discountPercent) {
    if (discountPercent <= 0) return price;
    return price - (price * discountPercent / 100);
  }

  /// The money lost on a single unit sold at [price] after [discountPercent]
  /// off, given what it cost.
  ///
  /// Zero when the unit still sells at or above cost — including when the
  /// purchase price is unknown (0), which must never read as a loss.
  static double lossFor({
    required double price,
    required double purchasePrice,
    required double discountPercent,
  }) {
    final profit = discountedPriceFor(price, discountPercent) - purchasePrice;
    return profit < -_moneyTolerance ? -profit : 0;
  }

  /// Selling price after applying discount percentage.
  double get discountedPrice => discountedPriceFor(price, discount);

  /// Profit per unit (selling price after discount minus purchase price).
  double get profitPerUnit => discountedPrice - purchasePrice;

  /// Money lost per unit at this price and discount; 0 when it still sells at
  /// or above cost.
  double get lossPerUnit => lossFor(
    price: price,
    purchasePrice: purchasePrice,
    discountPercent: discount,
  );

  /// Whether this price and discount sell the item at a loss.
  bool get sellsBelowCost => lossPerUnit > 0;

  /// Whether this product has a brand set.
  bool get hasBrand => brand.isNotEmpty;

  /// Whether this product has an SKU set.
  bool get hasSku => sku.isNotEmpty;

  /// Whether this product has a barcode set (real-world barcode for scanning).
  bool get hasBarcode => barcode.isNotEmpty;

  /// At or below [threshold] and worth restocking. Never for products that
  /// don't track stock.
  bool isLowStock(int threshold) => trackStock && stock <= threshold;

  /// Sold out. Never for products that don't track stock.
  bool get isOutOfStock => trackStock && stock <= 0;

  /// Whether selling it asks for a size or add-ons.
  bool get hasOptions => optionGroups.any((g) => g.options.isNotEmpty);

  /// The line sold for [choice]: same product (stock counts against it),
  /// with the choices in its name and their extras in its price.
  ProductModel withChoice(OptionChoice choice) => choice.isEmpty
      ? this
      : copyWith(name: choice.nameFor(name), price: price + choice.extra);

  /// Whether this product has a photo set.
  bool get hasImage => image != null && image!.isNotEmpty;

  /// Returns a copy with [image] explicitly set (allows clearing to null,
  /// which [copyWith] cannot do).
  ProductModel withImage(String? image) {
    return ProductModel(
      id: id,
      name: name,
      brand: brand,
      category: category,
      price: price,
      purchasePrice: purchasePrice,
      discount: discount,
      stock: stock,
      image: image,
      sku: sku,
      barcode: barcode,
      trackStock: trackStock,
      optionGroups: optionGroups,
    );
  }

  ProductModel copyWith({
    String? id,
    String? name,
    String? brand,
    String? category,
    double? price,
    double? purchasePrice,
    double? discount,
    int? stock,
    String? image,
    String? sku,
    String? barcode,
    bool? trackStock,
    List<ProductOptionGroup>? optionGroups,
  }) {
    return ProductModel(
      id: id ?? this.id,
      name: name ?? this.name,
      brand: brand ?? this.brand,
      category: category ?? this.category,
      price: price ?? this.price,
      purchasePrice: purchasePrice ?? this.purchasePrice,
      discount: discount ?? this.discount,
      stock: stock ?? this.stock,
      image: image ?? this.image,
      sku: sku ?? this.sku,
      barcode: barcode ?? this.barcode,
      trackStock: trackStock ?? this.trackStock,
      optionGroups: optionGroups ?? this.optionGroups,
    );
  }
}
