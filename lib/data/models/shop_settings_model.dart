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
    );
  }
}
