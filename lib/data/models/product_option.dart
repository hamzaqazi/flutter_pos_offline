/// One choice in a group: "Large" (+Rs 100), "Extra shot" (+Rs 80).
class ProductOption {
  final String name;

  /// Added to the product's price when chosen. 0 for no extra charge.
  final double price;

  const ProductOption({required this.name, this.price = 0});

  Map<String, dynamic> toMap() => {'name': name, 'price': price};

  factory ProductOption.fromMap(Map<dynamic, dynamic> map) => ProductOption(
    name: (map['name'] ?? '').toString(),
    price: (map['price'] as num?)?.toDouble() ?? 0,
  );

  @override
  bool operator ==(Object other) =>
      other is ProductOption && other.name == name && other.price == price;

  @override
  int get hashCode => Object.hash(name, price);
}

/// A set of choices asked when the product is sold: "Size" (pick one) or
/// "Add-ons" (pick any).
class ProductOptionGroup {
  final String name;

  /// Pick any number (add-ons) rather than exactly one (size).
  final bool multiple;
  final List<ProductOption> options;

  const ProductOptionGroup({
    required this.name,
    this.multiple = false,
    this.options = const [],
  });

  /// What's chosen when nobody picks: the first option of a pick-one group,
  /// nothing from a pick-any group.
  List<ProductOption> get defaults =>
      multiple || options.isEmpty ? const [] : [options.first];

  ProductOptionGroup copyWith({
    String? name,
    bool? multiple,
    List<ProductOption>? options,
  }) => ProductOptionGroup(
    name: name ?? this.name,
    multiple: multiple ?? this.multiple,
    options: options ?? this.options,
  );

  Map<String, dynamic> toMap() => {
    'name': name,
    'multiple': multiple,
    'options': [for (final o in options) o.toMap()],
  };

  factory ProductOptionGroup.fromMap(Map<dynamic, dynamic> map) =>
      ProductOptionGroup(
        name: (map['name'] ?? '').toString(),
        multiple: map['multiple'] == true,
        options: [
          if (map['options'] is List)
            for (final o in map['options'] as List)
              if (o is Map) ProductOption.fromMap(o),
        ],
      );

  /// Groups stored on a product (absent or malformed = none).
  static List<ProductOptionGroup> listFrom(Object? raw) => [
    if (raw is List)
      for (final g in raw)
        if (g is Map) ProductOptionGroup.fromMap(g),
  ];

  /// Ready-made groups offered in the product form.
  static const templates = [
    ProductOptionGroup(
      name: 'Size',
      options: [
        ProductOption(name: 'Small'),
        ProductOption(name: 'Medium', price: 50),
        ProductOption(name: 'Large', price: 100),
      ],
    ),
    ProductOptionGroup(
      name: 'Add-ons',
      multiple: true,
      options: [
        ProductOption(name: 'Extra shot', price: 80),
        ProductOption(name: 'Whipped cream', price: 60),
        ProductOption(name: 'Caramel', price: 60),
      ],
    ),
    ProductOptionGroup(
      name: 'Milk',
      options: [
        ProductOption(name: 'Regular milk'),
        ProductOption(name: 'Oat milk', price: 150),
        ProductOption(name: 'Almond milk', price: 150),
      ],
    ),
    ProductOptionGroup(
      name: 'Sugar',
      options: [
        ProductOption(name: 'Normal sugar'),
        ProductOption(name: 'Less sugar'),
        ProductOption(name: 'No sugar'),
      ],
    ),
  ];
}

/// What was picked for one sale line, in the product's group order.
class OptionChoice {
  final List<ProductOption> picked;

  const OptionChoice(this.picked);

  static const none = OptionChoice([]);

  /// Defaults for [groups] (see [ProductOptionGroup.defaults]).
  factory OptionChoice.defaultsFor(List<ProductOptionGroup> groups) =>
      OptionChoice([for (final g in groups) ...g.defaults]);

  bool get isEmpty => picked.isEmpty;

  /// Added to the unit price.
  double get extra => picked.fold(0, (sum, o) => sum + o.price);

  /// "Large, Extra shot": what goes after the product name.
  String get label => picked.map((o) => o.name).join(', ');

  /// The name a sale line carries: "Latte · Large, Extra shot".
  String nameFor(String productName) =>
      isEmpty ? productName : '$productName · $label';

  /// Same picks, so the lines can be one line with a bigger quantity.
  bool sameAs(List<String> labels) {
    if (labels.length != picked.length) return false;
    for (var i = 0; i < labels.length; i++) {
      if (labels[i] != picked[i].name) return false;
    }
    return true;
  }

  List<String> get names => [for (final o in picked) o.name];
}
