import 'product_model.dart';

class CartItemModel {
  ProductModel product;
  int quantity;

  /// The size and add-ons picked, by name ("Large", "Extra shot"). They are
  /// already in [product]'s name and price; kept so the same picks add to
  /// one line. Empty for products without options.
  final List<String> choices;

  /// How many of [quantity] the kitchen already has a slip for. A tab that
  /// gets more added prints only the rest.
  int sent;

  CartItemModel({
    required this.product,
    required this.quantity,
    this.choices = const [],
    this.sent = 0,
  });

  /// Not on a kitchen slip yet.
  int get unsent => quantity > sent ? quantity - sent : 0;

  /// Total for this line item using the discounted selling price.
  double get total => product.discountedPrice * quantity;

  /// Savings amount for this line item due to discount.
  double get savings => (product.price - product.discountedPrice) * quantity;

  /// Profit for this line item (discounted price minus purchase price * qty).
  double get profit => product.profitPerUnit * quantity;
}
