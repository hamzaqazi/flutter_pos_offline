import 'product_model.dart';

class CartItemModel {
  ProductModel product;
  int quantity;

  /// The size and add-ons picked, by name ("Large", "Extra shot"). They are
  /// already in [product]'s name and price; kept so the same picks add to
  /// one line. Empty for products without options.
  final List<String> choices;

  CartItemModel({
    required this.product,
    required this.quantity,
    this.choices = const [],
  });

  /// Total for this line item using the discounted selling price.
  double get total => product.discountedPrice * quantity;

  /// Savings amount for this line item due to discount.
  double get savings => (product.price - product.discountedPrice) * quantity;

  /// Profit for this line item (discounted price minus purchase price * qty).
  double get profit => product.profitPerUnit * quantity;
}
