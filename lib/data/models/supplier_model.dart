import 'package:ad_shop_pos/data/models/payment_model.dart';

/// Someone the shop buys stock from.
class SupplierModel {
  final String id;
  final String name;
  final String phone;

  /// The firm or distributor, when it isn't the person's own name.
  final String company;
  final String note;
  final DateTime createdAt;

  SupplierModel({
    required this.id,
    required this.name,
    this.phone = '',
    this.company = '',
    this.note = '',
    DateTime? createdAt,
  }) : createdAt = createdAt ?? DateTime.now();

  bool get hasPhone => phone.trim().isNotEmpty;

  SupplierModel copyWith({
    String? name,
    String? phone,
    String? company,
    String? note,
  }) => SupplierModel(
    id: id,
    name: name ?? this.name,
    phone: phone ?? this.phone,
    company: company ?? this.company,
    note: note ?? this.note,
    createdAt: createdAt,
  );

  Map<String, dynamic> toMap() => {
    'id': id,
    'name': name,
    'phone': phone,
    'company': company,
    'note': note,
    'createdAt': createdAt.toIso8601String(),
  };

  factory SupplierModel.fromMap(Map<dynamic, dynamic> map) => SupplierModel(
    id: map['id']?.toString() ?? '',
    name: map['name']?.toString() ?? '',
    phone: map['phone']?.toString() ?? '',
    company: map['company']?.toString() ?? '',
    note: map['note']?.toString() ?? '',
    createdAt: DateTime.tryParse(map['createdAt']?.toString() ?? ''),
  );
}

/// One product on a purchase: how many came in and what each cost.
class PurchaseItemModel {
  final String productId;

  /// The product's name when it was bought.
  final String name;
  final int quantity;

  /// What the shop paid for one.
  final double unitCost;

  /// The product's cost price before and after this purchase, so voiding the
  /// purchase can put the old cost back.
  final double costBefore;
  final double costAfter;

  const PurchaseItemModel({
    required this.productId,
    required this.name,
    required this.quantity,
    required this.unitCost,
    this.costBefore = 0,
    this.costAfter = 0,
  });

  double get total => unitCost * quantity;

  Map<String, dynamic> toMap() => {
    'productId': productId,
    'name': name,
    'quantity': quantity,
    'unitCost': unitCost,
    'costBefore': costBefore,
    'costAfter': costAfter,
  };

  static double _d(dynamic v) => (v as num?)?.toDouble() ?? 0;

  factory PurchaseItemModel.fromMap(Map<dynamic, dynamic> map) =>
      PurchaseItemModel(
        productId: map['productId']?.toString() ?? '',
        name: map['name']?.toString() ?? '',
        quantity: (map['quantity'] as num?)?.toInt() ?? 0,
        unitCost: _d(map['unitCost']),
        costBefore: _d(map['costBefore']),
        costAfter: _d(map['costAfter']),
      );
}

/// Stock bought from a supplier. Its total goes on what the shop owes them;
/// anything paid at the time is a [SupplierPaymentModel] linked to it.
class PurchaseModel {
  final String id;
  final String supplierId;
  final List<PurchaseItemModel> items;
  final double total;

  /// The supplier's bill or invoice number, if any.
  final String billNumber;
  final String note;

  /// Who recorded it: a staff id, or empty for the owner.
  final String cashierId;
  final DateTime date;

  /// Set when the purchase was undone: its stock was taken back out and it
  /// no longer counts towards what's owed.
  final DateTime? voidedAt;
  final String voidedBy;
  final String voidReason;

  const PurchaseModel({
    required this.id,
    required this.supplierId,
    required this.items,
    required this.total,
    this.billNumber = '',
    this.note = '',
    this.cashierId = '',
    required this.date,
    this.voidedAt,
    this.voidedBy = '',
    this.voidReason = '',
  });

  bool get isVoided => voidedAt != null;

  /// Units that came in, across every product.
  int get units => items.fold(0, (a, i) => a + i.quantity);

  PurchaseModel voided({required String by, required String reason}) =>
      PurchaseModel(
        id: id,
        supplierId: supplierId,
        items: items,
        total: total,
        billNumber: billNumber,
        note: note,
        cashierId: cashierId,
        date: date,
        voidedAt: DateTime.now(),
        voidedBy: by,
        voidReason: reason,
      );

  Map<String, dynamic> toMap() => {
    'id': id,
    'supplierId': supplierId,
    'items': items.map((i) => i.toMap()).toList(),
    'total': total,
    'billNumber': billNumber,
    'note': note,
    'cashierId': cashierId,
    'date': date.toIso8601String(),
    if (voidedAt != null) 'voidedAt': voidedAt!.toIso8601String(),
    if (voidedBy.isNotEmpty) 'voidedBy': voidedBy,
    if (voidReason.isNotEmpty) 'voidReason': voidReason,
  };

  factory PurchaseModel.fromMap(Map<dynamic, dynamic> map) => PurchaseModel(
    id: map['id']?.toString() ?? '',
    supplierId: map['supplierId']?.toString() ?? '',
    items: [
      for (final i in (map['items'] as List?) ?? const [])
        if (i is Map) PurchaseItemModel.fromMap(i),
    ],
    total: (map['total'] as num?)?.toDouble() ?? 0,
    billNumber: map['billNumber']?.toString() ?? '',
    note: map['note']?.toString() ?? '',
    cashierId: map['cashierId']?.toString() ?? '',
    date: DateTime.tryParse(map['date']?.toString() ?? '') ?? DateTime.now(),
    voidedAt: DateTime.tryParse(map['voidedAt']?.toString() ?? ''),
    voidedBy: map['voidedBy']?.toString() ?? '',
    voidReason: map['voidReason']?.toString() ?? '',
  );
}

/// Money the shop paid a supplier.
class SupplierPaymentModel {
  final String id;
  final String supplierId;
  final double amount;
  final PaymentMethod method;

  /// A transaction id or slip number, for anything but cash.
  final String reference;
  final String note;

  /// Whether cash was taken out of the till's drawer for it, rather than
  /// paid from somewhere else. Only cash can come from the drawer.
  final bool fromDrawer;

  /// The purchase it was paid with, when paid at the time of buying.
  final String purchaseId;
  final String cashierId;
  final DateTime date;

  const SupplierPaymentModel({
    required this.id,
    required this.supplierId,
    required this.amount,
    this.method = PaymentMethod.cash,
    this.reference = '',
    this.note = '',
    this.fromDrawer = true,
    this.purchaseId = '',
    this.cashierId = '',
    required this.date,
  });

  /// Cash that left the drawer, which Close the day expects to be missing.
  bool get outOfDrawer => method.isCash && fromDrawer;

  Map<String, dynamic> toMap() => {
    'id': id,
    'supplierId': supplierId,
    'amount': amount,
    'method': method.name,
    if (reference.isNotEmpty) 'reference': reference,
    if (note.isNotEmpty) 'note': note,
    'fromDrawer': fromDrawer,
    if (purchaseId.isNotEmpty) 'purchaseId': purchaseId,
    'cashierId': cashierId,
    'date': date.toIso8601String(),
  };

  factory SupplierPaymentModel.fromMap(
    Map<dynamic, dynamic> map,
  ) => SupplierPaymentModel(
    id: map['id']?.toString() ?? '',
    supplierId: map['supplierId']?.toString() ?? '',
    amount: (map['amount'] as num?)?.toDouble() ?? 0,
    method:
        PaymentMethod.byName(map['method']?.toString()) ?? PaymentMethod.cash,
    reference: map['reference']?.toString() ?? '',
    note: map['note']?.toString() ?? '',
    fromDrawer: map['fromDrawer'] != false,
    purchaseId: map['purchaseId']?.toString() ?? '',
    cashierId: map['cashierId']?.toString() ?? '',
    date: DateTime.tryParse(map['date']?.toString() ?? '') ?? DateTime.now(),
  );
}
