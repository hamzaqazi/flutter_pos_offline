class ShopSettingsModel {
  final String shopName;
  final String address;
  final String phone;
  final String receiptFooter;
  final String currencySymbol;
  final double taxRate;           // Tax percentage (e.g. 16.0 for 16%)
  final bool taxInclusive;        // true = price includes tax, false = tax added on top
  final int lowStockThreshold;    // Alert when stock <= this value (default 5)

  /// Loyalty points: named customers earn points on what they spend and use
  /// them as money off a later bill.
  final bool loyaltyEnabled;

  /// Spend this much to earn one point (Rs 100 by default).
  final double loyaltySpendPerPoint;

  /// What one point is worth off a bill (Rs 1 by default).
  final double loyaltyPointValue;

  /// Points a customer must have before they can use them.
  final int loyaltyMinRedeem;

  /// Ways of paying offered at checkout besides cash, by name
  /// (see PaymentMethod). Cash is always offered. With none, checkout asks
  /// only for cash.
  final List<String> paymentMethods;

  /// What kind of shop this is (see ShopType), chosen on first run or in
  /// More → Shop type. Empty = not chosen: the app works as a general shop.
  final String shopType;

  /// Give each sale an order number for the counter ("Token 23"), printed
  /// big on the receipt. On for cafés, restaurants and bakeries.
  final bool orderTokens;

  /// Ask Dine-in / Takeaway / Delivery on each order.
  final bool orderTypes;

  /// Tables for dine-in tabs (Table 1 … Table N). 0 = no tables.
  final int tableCount;

  /// Print a kitchen slip (items, no prices) from the cart and when an
  /// order is sent to a table.
  final bool kitchenSlips;

  /// The ways of paying offered at checkout, by default all of them.
  static const allPaymentMethods = ['card', 'jazzcash', 'easypaisa', 'bank'];

  ShopSettingsModel({
    this.shopName = 'My Shop',
    this.address = '',
    this.phone = '',
    this.receiptFooter = 'Thank you for shopping!',
    this.currencySymbol = 'Rs',
    this.taxRate = 0,
    this.taxInclusive = false,
    this.lowStockThreshold = 5,
    this.loyaltyEnabled = false,
    this.loyaltySpendPerPoint = 100,
    this.loyaltyPointValue = 1,
    this.loyaltyMinRedeem = 100,
    this.paymentMethods = allPaymentMethods,
    this.shopType = '',
    this.orderTokens = false,
    this.orderTypes = false,
    this.tableCount = 0,
    this.kitchenSlips = false,
  });

  Map<String, dynamic> toMap() => {
        'shopName': shopName,
        'address': address,
        'phone': phone,
        'receiptFooter': receiptFooter,
        'currencySymbol': currencySymbol,
        'taxRate': taxRate,
        'taxInclusive': taxInclusive,
        'lowStockThreshold': lowStockThreshold,
        'loyaltyEnabled': loyaltyEnabled,
        'loyaltySpendPerPoint': loyaltySpendPerPoint,
        'loyaltyPointValue': loyaltyPointValue,
        'loyaltyMinRedeem': loyaltyMinRedeem,
        'paymentMethods': paymentMethods,
        'shopType': shopType,
        'orderTokens': orderTokens,
        'orderTypes': orderTypes,
        'tableCount': tableCount,
        'kitchenSlips': kitchenSlips,
      };

  factory ShopSettingsModel.fromMap(Map<dynamic, dynamic> map) {
    return ShopSettingsModel(
      shopName: map['shopName'] ?? 'My Shop',
      address: map['address'] ?? '',
      phone: map['phone'] ?? '',
      receiptFooter: map['receiptFooter'] ?? 'Thank you for shopping!',
      currencySymbol: map['currencySymbol'] ?? 'Rs',
      taxRate: (map['taxRate'] ?? 0).toDouble(),
      taxInclusive: map['taxInclusive'] ?? false,
      lowStockThreshold: map['lowStockThreshold'] ?? 5,
      loyaltyEnabled: map['loyaltyEnabled'] == true,
      loyaltySpendPerPoint:
          (map['loyaltySpendPerPoint'] as num?)?.toDouble() ?? 100,
      loyaltyPointValue: (map['loyaltyPointValue'] as num?)?.toDouble() ?? 1,
      loyaltyMinRedeem: (map['loyaltyMinRedeem'] as num?)?.toInt() ?? 100,
      paymentMethods: map['paymentMethods'] is List
          ? [for (final m in map['paymentMethods'] as List) m.toString()]
          : allPaymentMethods,
      shopType: (map['shopType'] ?? '').toString(),
      orderTokens: map['orderTokens'] == true,
      orderTypes: map['orderTypes'] == true,
      tableCount: (map['tableCount'] as num?)?.toInt() ?? 0,
      kitchenSlips: map['kitchenSlips'] == true,
    );
  }

  ShopSettingsModel copyWith({
    String? shopName,
    String? address,
    String? phone,
    String? receiptFooter,
    String? currencySymbol,
    double? taxRate,
    bool? taxInclusive,
    int? lowStockThreshold,
    bool? loyaltyEnabled,
    double? loyaltySpendPerPoint,
    double? loyaltyPointValue,
    int? loyaltyMinRedeem,
    List<String>? paymentMethods,
    String? shopType,
    bool? orderTokens,
    bool? orderTypes,
    int? tableCount,
    bool? kitchenSlips,
  }) {
    return ShopSettingsModel(
      shopName: shopName ?? this.shopName,
      address: address ?? this.address,
      phone: phone ?? this.phone,
      receiptFooter: receiptFooter ?? this.receiptFooter,
      currencySymbol: currencySymbol ?? this.currencySymbol,
      taxRate: taxRate ?? this.taxRate,
      taxInclusive: taxInclusive ?? this.taxInclusive,
      lowStockThreshold: lowStockThreshold ?? this.lowStockThreshold,
      loyaltyEnabled: loyaltyEnabled ?? this.loyaltyEnabled,
      loyaltySpendPerPoint: loyaltySpendPerPoint ?? this.loyaltySpendPerPoint,
      loyaltyPointValue: loyaltyPointValue ?? this.loyaltyPointValue,
      loyaltyMinRedeem: loyaltyMinRedeem ?? this.loyaltyMinRedeem,
      paymentMethods: paymentMethods ?? this.paymentMethods,
      shopType: shopType ?? this.shopType,
      orderTokens: orderTokens ?? this.orderTokens,
      orderTypes: orderTypes ?? this.orderTypes,
      tableCount: tableCount ?? this.tableCount,
      kitchenSlips: kitchenSlips ?? this.kitchenSlips,
    );
  }
}
