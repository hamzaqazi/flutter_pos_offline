import 'package:ad_shop_pos/data/services/shop_profile.dart';

/// A product a shop of some kind usually sells, offered as a tap-to-fill
/// chip under "Product name" when adding a product. Built in, so it works
/// offline; prices are left to the shop, since they differ a lot.
class ProductSuggestion {
  const ProductSuggestion(this.name, this.category, {this.tracksStock});

  final String name;

  /// One of the shop type's own categories (see [ShopType.categories]).
  final String category;

  /// Overrides the shop type's stock default, for the odd packaged item in a
  /// made-to-order shop (bottled water in a café). Null keeps the default.
  final bool? tracksStock;
}

/// The built-in suggestions for [type]; empty for [ShopType.other].
List<ProductSuggestion> productSuggestionsFor(ShopType type) =>
    _suggestions[type] ?? const [];

/// What to offer while the name field holds [query]: the type's suggestions
/// the shop hasn't added yet ([existingNames]), those whose words start with
/// what's typed first, then those containing it. Nothing once the name is
/// exactly a suggestion (it was just picked).
List<ProductSuggestion> matchProductSuggestions({
  required ShopType type,
  required String query,
  required Iterable<String> existingNames,
  int limit = 12,
}) {
  final taken = {for (final n in existingNames) _key(n)};
  final q = _key(query);
  final all = [
    for (final s in productSuggestionsFor(type))
      if (!taken.contains(_key(s.name))) s,
  ];
  if (q.isEmpty) return all.take(limit).toList();
  if (all.any((s) => _key(s.name) == q)) return const [];
  bool wordStart(ProductSuggestion s) =>
      _key(s.name).split(' ').any((w) => w.startsWith(q)) ||
      _key(s.name).startsWith(q);
  final first = all.where(wordStart);
  final rest = all.where((s) => !wordStart(s) && _key(s.name).contains(q));
  return [...first, ...rest].take(limit).toList();
}

String _key(String s) => s.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');

const _water = 'Mineral water';

const _suggestions = <ShopType, List<ProductSuggestion>>{
  ShopType.cafe: [
    ProductSuggestion('Doodh patti', 'Hot drinks'),
    ProductSuggestion('Karak chai', 'Hot drinks'),
    ProductSuggestion('Green tea', 'Hot drinks'),
    ProductSuggestion('Kashmiri chai', 'Hot drinks'),
    ProductSuggestion('Cappuccino', 'Hot drinks'),
    ProductSuggestion('Cafe latte', 'Hot drinks'),
    ProductSuggestion('Americano', 'Hot drinks'),
    ProductSuggestion('Espresso', 'Hot drinks'),
    ProductSuggestion('Hot chocolate', 'Hot drinks'),
    ProductSuggestion('Cold coffee', 'Cold drinks'),
    ProductSuggestion('Iced latte', 'Cold drinks'),
    ProductSuggestion('Mint margarita', 'Cold drinks'),
    ProductSuggestion('Fresh lime', 'Cold drinks'),
    ProductSuggestion('Mango shake', 'Cold drinks'),
    ProductSuggestion('Banana shake', 'Cold drinks'),
    ProductSuggestion('Fresh orange juice', 'Cold drinks'),
    ProductSuggestion(_water, 'Cold drinks', tracksStock: true),
    ProductSuggestion('Soft drink can', 'Cold drinks', tracksStock: true),
    ProductSuggestion('Club sandwich', 'Snacks'),
    ProductSuggestion('Chicken sandwich', 'Snacks'),
    ProductSuggestion('French fries', 'Snacks'),
    ProductSuggestion('Samosa', 'Snacks'),
    ProductSuggestion('Bun kabab', 'Snacks'),
    ProductSuggestion('Chicken roll', 'Snacks'),
    ProductSuggestion('Paratha', 'Snacks'),
    ProductSuggestion('Omelette', 'Snacks'),
    ProductSuggestion('Brownie', 'Desserts'),
    ProductSuggestion('Chocolate cake slice', 'Desserts'),
    ProductSuggestion('Cookie', 'Desserts', tracksStock: true),
    ProductSuggestion('Ice cream scoop', 'Desserts'),
  ],
  ShopType.restaurant: [
    ProductSuggestion('Chicken karahi', 'Main course'),
    ProductSuggestion('Mutton karahi', 'Main course'),
    ProductSuggestion('Chicken biryani', 'Main course'),
    ProductSuggestion('Chicken handi', 'Main course'),
    ProductSuggestion('Daal makhni', 'Main course'),
    ProductSuggestion('Daal mash', 'Main course'),
    ProductSuggestion('Nihari', 'Main course'),
    ProductSuggestion('Haleem', 'Main course'),
    ProductSuggestion('Palak paneer', 'Main course'),
    ProductSuggestion('Roghni naan', 'Main course'),
    ProductSuggestion('Plain naan', 'Main course'),
    ProductSuggestion('Garlic naan', 'Main course'),
    ProductSuggestion('Tandoori roti', 'Main course'),
    ProductSuggestion('Raita', 'Main course'),
    ProductSuggestion('Fresh salad', 'Main course'),
    ProductSuggestion('Zinger burger', 'Fast food'),
    ProductSuggestion('Beef burger', 'Fast food'),
    ProductSuggestion('Chicken shawarma', 'Fast food'),
    ProductSuggestion('Club sandwich', 'Fast food'),
    ProductSuggestion('French fries', 'Fast food'),
    ProductSuggestion('Chicken broast', 'Fast food'),
    ProductSuggestion('Pizza', 'Fast food'),
    ProductSuggestion('Chicken tikka', 'BBQ'),
    ProductSuggestion('Seekh kabab', 'BBQ'),
    ProductSuggestion('Malai boti', 'BBQ'),
    ProductSuggestion('Chicken wings', 'BBQ'),
    ProductSuggestion('Reshmi kabab', 'BBQ'),
    ProductSuggestion('Mutton chops', 'BBQ'),
    ProductSuggestion('Soft drink', 'Drinks', tracksStock: true),
    ProductSuggestion(_water, 'Drinks', tracksStock: true),
    ProductSuggestion('Sweet lassi', 'Drinks'),
    ProductSuggestion('Salted lassi', 'Drinks'),
    ProductSuggestion('Doodh patti', 'Drinks'),
    ProductSuggestion('Fresh lime', 'Drinks'),
    ProductSuggestion('Kheer', 'Desserts'),
    ProductSuggestion('Gulab jamun', 'Desserts'),
    ProductSuggestion('Gajar ka halwa', 'Desserts'),
    ProductSuggestion('Kulfi', 'Desserts'),
  ],
  ShopType.bakery: [
    ProductSuggestion('Chocolate cake', 'Cakes'),
    ProductSuggestion('Black forest cake', 'Cakes'),
    ProductSuggestion('Pineapple cake', 'Cakes'),
    ProductSuggestion('Red velvet cake', 'Cakes'),
    ProductSuggestion('Cupcake', 'Cakes'),
    ProductSuggestion('Pastry', 'Cakes'),
    ProductSuggestion('Brownie', 'Cakes'),
    ProductSuggestion('Gulab jamun', 'Mithai'),
    ProductSuggestion('Barfi', 'Mithai'),
    ProductSuggestion('Ladoo', 'Mithai'),
    ProductSuggestion('Jalebi', 'Mithai'),
    ProductSuggestion('Rasmalai', 'Mithai'),
    ProductSuggestion('Kalakand', 'Mithai'),
    ProductSuggestion('Patisa', 'Mithai'),
    ProductSuggestion('Bread', 'Bread'),
    ProductSuggestion('Brown bread', 'Bread'),
    ProductSuggestion('Bun', 'Bread'),
    ProductSuggestion('Rusk', 'Bread'),
    ProductSuggestion('Croissant', 'Bread'),
    ProductSuggestion('Chicken patty', 'Bread'),
    ProductSuggestion('Naan khatai', 'Biscuits'),
    ProductSuggestion('Zeera biscuit', 'Biscuits'),
    ProductSuggestion('Almond biscuit', 'Biscuits'),
    ProductSuggestion('Cake rusk', 'Biscuits'),
    ProductSuggestion('Nimko mix', 'Nimko'),
    ProductSuggestion('Dal moth', 'Nimko'),
    ProductSuggestion('Salted peanuts', 'Nimko'),
    ProductSuggestion('Chips', 'Nimko'),
  ],
  ShopType.grocery: [
    ProductSuggestion('Basmati rice', 'Daal & rice'),
    ProductSuggestion('Sella rice', 'Daal & rice'),
    ProductSuggestion('Daal chana', 'Daal & rice'),
    ProductSuggestion('Daal mash', 'Daal & rice'),
    ProductSuggestion('Daal moong', 'Daal & rice'),
    ProductSuggestion('Daal masoor', 'Daal & rice'),
    ProductSuggestion('Atta', 'Daal & rice'),
    ProductSuggestion('Sugar', 'Daal & rice'),
    ProductSuggestion('Salt', 'Daal & rice'),
    ProductSuggestion('Cooking oil', 'Oil & ghee'),
    ProductSuggestion('Banaspati ghee', 'Oil & ghee'),
    ProductSuggestion('Desi ghee', 'Oil & ghee'),
    ProductSuggestion('Mustard oil', 'Oil & ghee'),
    ProductSuggestion('Soft drink', 'Drinks'),
    ProductSuggestion(_water, 'Drinks'),
    ProductSuggestion('Juice pack', 'Drinks'),
    ProductSuggestion('Milk pack', 'Drinks'),
    ProductSuggestion('Tea pack', 'Drinks'),
    ProductSuggestion('Chips', 'Snacks'),
    ProductSuggestion('Biscuits', 'Snacks'),
    ProductSuggestion('Nimko', 'Snacks'),
    ProductSuggestion('Chocolate', 'Snacks'),
    ProductSuggestion('Noodles', 'Snacks'),
    ProductSuggestion('Bath soap', 'Soap & cleaning'),
    ProductSuggestion('Washing powder', 'Soap & cleaning'),
    ProductSuggestion('Dishwash bar', 'Soap & cleaning'),
    ProductSuggestion('Shampoo', 'Soap & cleaning'),
    ProductSuggestion('Toothpaste', 'Soap & cleaning'),
    ProductSuggestion('Floor cleaner', 'Soap & cleaning'),
  ],
  ShopType.clothing: [
    ProductSuggestion('Shalwar kameez', 'Men'),
    ProductSuggestion('Kurta', 'Men'),
    ProductSuggestion('T-shirt', 'Men'),
    ProductSuggestion('Polo shirt', 'Men'),
    ProductSuggestion('Dress shirt', 'Men'),
    ProductSuggestion('Jeans', 'Men'),
    ProductSuggestion('Trousers', 'Men'),
    ProductSuggestion('Waistcoat', 'Men'),
    ProductSuggestion('Lawn suit', 'Women'),
    ProductSuggestion('Kurti', 'Women'),
    ProductSuggestion('Dupatta', 'Women'),
    ProductSuggestion('Shawl', 'Women'),
    ProductSuggestion('Abaya', 'Women'),
    ProductSuggestion('Ladies trouser', 'Women'),
    ProductSuggestion('Kids suit', 'Kids'),
    ProductSuggestion('Frock', 'Kids'),
    ProductSuggestion('School uniform', 'Kids'),
    ProductSuggestion('Sneakers', 'Shoes'),
    ProductSuggestion('Chappal', 'Shoes'),
    ProductSuggestion('Khussa', 'Shoes'),
    ProductSuggestion('Sandals', 'Shoes'),
    ProductSuggestion('Formal shoes', 'Shoes'),
    ProductSuggestion('Belt', 'Accessories'),
    ProductSuggestion('Wallet', 'Accessories'),
    ProductSuggestion('Socks', 'Accessories'),
    ProductSuggestion('Cap', 'Accessories'),
  ],
  ShopType.pharmacy: [
    ProductSuggestion('Panadol', 'Tablets'),
    ProductSuggestion('Panadol Extra', 'Tablets'),
    ProductSuggestion('Brufen', 'Tablets'),
    ProductSuggestion('Disprin', 'Tablets'),
    ProductSuggestion('Flagyl', 'Tablets'),
    ProductSuggestion('Augmentin', 'Tablets'),
    ProductSuggestion('Risek', 'Tablets'),
    ProductSuggestion('Vitamin C', 'Tablets'),
    ProductSuggestion('Calpol syrup', 'Syrups'),
    ProductSuggestion('Cough syrup', 'Syrups'),
    ProductSuggestion('Brufen syrup', 'Syrups'),
    ProductSuggestion('Antacid syrup', 'Syrups'),
    ProductSuggestion('Insulin', 'Injections'),
    ProductSuggestion('Syringe', 'Injections'),
    ProductSuggestion('Drip set', 'Injections'),
    ProductSuggestion('Baby diapers', 'Baby care'),
    ProductSuggestion('Baby milk', 'Baby care'),
    ProductSuggestion('Baby wipes', 'Baby care'),
    ProductSuggestion('Feeder', 'Baby care'),
    ProductSuggestion('ORS', 'Personal care'),
    ProductSuggestion('Bandage', 'Personal care'),
    ProductSuggestion('Cotton', 'Personal care'),
    ProductSuggestion('Face mask', 'Personal care'),
    ProductSuggestion('Hand sanitizer', 'Personal care'),
    ProductSuggestion('Thermometer', 'Personal care'),
  ],
  ShopType.electronics: [
    ProductSuggestion('Smartphone', 'Phones'),
    ProductSuggestion('Keypad phone', 'Phones'),
    ProductSuggestion('Used phone', 'Phones'),
    ProductSuggestion('Fast charger', 'Chargers & cables'),
    ProductSuggestion('USB-C cable', 'Chargers & cables'),
    ProductSuggestion('Lightning cable', 'Chargers & cables'),
    ProductSuggestion('Car charger', 'Chargers & cables'),
    ProductSuggestion('Power bank', 'Chargers & cables'),
    ProductSuggestion('Back cover', 'Covers'),
    ProductSuggestion('Glass protector', 'Covers'),
    ProductSuggestion('Flip cover', 'Covers'),
    ProductSuggestion('Handsfree', 'Audio'),
    ProductSuggestion('Earbuds', 'Audio'),
    ProductSuggestion('Bluetooth speaker', 'Audio'),
    ProductSuggestion('Headphones', 'Audio'),
    ProductSuggestion('Screen replacement', 'Repairs', tracksStock: false),
    ProductSuggestion('Battery replacement', 'Repairs', tracksStock: false),
    ProductSuggestion('Charging port repair', 'Repairs', tracksStock: false),
    ProductSuggestion('Software update', 'Repairs', tracksStock: false),
  ],
  ShopType.salon: [
    ProductSuggestion('Haircut', 'Hair'),
    ProductSuggestion('Kids haircut', 'Hair'),
    ProductSuggestion('Hair colour', 'Hair'),
    ProductSuggestion('Hair wash', 'Hair'),
    ProductSuggestion('Blow dry', 'Hair'),
    ProductSuggestion('Hair treatment', 'Hair'),
    ProductSuggestion('Facial', 'Face'),
    ProductSuggestion('Cleansing', 'Face'),
    ProductSuggestion('Threading', 'Face'),
    ProductSuggestion('Waxing', 'Face'),
    ProductSuggestion('Shave', 'Shave'),
    ProductSuggestion('Beard trim', 'Shave'),
    ProductSuggestion('Beard styling', 'Shave'),
    ProductSuggestion('Party makeup', 'Makeup'),
    ProductSuggestion('Bridal makeup', 'Makeup'),
    ProductSuggestion('Mehndi', 'Makeup'),
    ProductSuggestion('Manicure', 'Makeup'),
    ProductSuggestion('Pedicure', 'Makeup'),
    ProductSuggestion('Shampoo', 'Products', tracksStock: true),
    ProductSuggestion('Hair oil', 'Products', tracksStock: true),
    ProductSuggestion('Hair gel', 'Products', tracksStock: true),
    ProductSuggestion('Face wash', 'Products', tracksStock: true),
  ],
};
