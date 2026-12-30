import 'package:ad_shop_pos/data/models/product_model.dart';
import 'package:get/get.dart';

import 'cart_item_model.dart';

/// A cart that has been put on hold for later retrieval.
class HeldCartModel {
  final String id;
  final List<CartItemModel> items;
  final DateTime heldAt;
  final String label; // e.g. "Customer name" or "3 items"

  /// Dine-in, takeaway or delivery (see OrderType), and the table an open
  /// tab is on ("Table 4"). Empty when not used.
  final String orderType;
  final String table;

  /// Who is serving the table; empty when not set.
  final String waiter;

  HeldCartModel({
    required this.id,
    required this.items,
    required this.heldAt,
    this.label = '',
    this.orderType = '',
    this.table = '',
    this.waiter = '',
  });

  HeldCartModel copyWith({
    List<CartItemModel>? items,
    String? label,
    String? orderType,
    String? table,
    String? waiter,
  }) => HeldCartModel(
    id: id,
    items: items ?? this.items,
    heldAt: heldAt,
    label: label ?? this.label,
    orderType: orderType ?? this.orderType,
    table: table ?? this.table,
    waiter: waiter ?? this.waiter,
  );

  /// [a] with [b]'s lines added: the same dish (same product and picks)
  /// adds up on one line, kitchen counts included; new ones go at the end.
  /// Neither list is changed.
  static List<CartItemModel> combine(
    List<CartItemModel> a,
    List<CartItemModel> b,
  ) {
    final out = [
      for (final i in a)
        CartItemModel(
          product: i.product,
          quantity: i.quantity,
          choices: i.choices,
          sent: i.sent,
        ),
    ];
    for (final i in b) {
      final same = out.firstWhereOrNull(
        (o) =>
            o.product.id == i.product.id &&
            o.product.name == i.product.name &&
            o.product.price == i.product.price,
      );
      if (same != null) {
        same.quantity += i.quantity;
        same.sent += i.sent;
      } else {
        out.add(
          CartItemModel(
            product: i.product,
            quantity: i.quantity,
            choices: i.choices,
            sent: i.sent,
          ),
        );
      }
    }
    return out;
  }

  int get totalItems => items.fold(0, (sum, item) => sum + item.quantity);
  double get totalAmount => items.fold(0, (sum, item) => sum + item.total);

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'items': items
          .map(
            (e) => {
              'productId': e.product.id,
              'name': e.product.name,
              'brand': e.product.brand,
              'sku': e.product.sku,
              'barcode': e.product.barcode,
              'price': e.product.price,
              'purchasePrice': e.product.purchasePrice,
              'discount': e.product.discount,
              'category': e.product.category,
              'stock': e.product.stock,
              'qty': e.quantity,
              if (!e.product.trackStock) 'trackStock': false,
              if (e.choices.isNotEmpty) 'choices': e.choices,
              if (e.sent > 0) 'sent': e.sent,
            },
          )
          .toList(),
      'heldAt': heldAt.toIso8601String(),
      'label': label,
      if (orderType.isNotEmpty) 'orderType': orderType,
      if (table.isNotEmpty) 'table': table,
      if (waiter.isNotEmpty) 'waiter': waiter,
    };
  }

  factory HeldCartModel.fromMap(Map data) {
    final rawItems = (data['items'] as List?) ?? [];
    final items = rawItems.map((item) {
      return CartItemModel(
        product: ProductModel(
          id: item['productId'] ?? '',
          name: item['name'] ?? '',
          brand: item['brand'] ?? '',
          sku: item['sku'] ?? '',
          barcode: item['barcode'] ?? '',
          price: (item['price'] ?? 0).toDouble(),
          purchasePrice: (item['purchasePrice'] ?? 0).toDouble(),
          discount: (item['discount'] ?? 0).toDouble(),
          category: item['category'] ?? '',
          stock: item['stock'] ?? 0,
          trackStock: item['trackStock'] != false,
        ),
        quantity: item['qty'] ?? 1,
        choices: [
          if (item['choices'] is List)
            for (final c in item['choices'] as List) c.toString(),
        ],
        sent: (item['sent'] as num?)?.toInt() ?? 0,
      );
    }).toList();

    return HeldCartModel(
      id: data['id'] ?? '',
      items: items,
      heldAt: DateTime.tryParse(data['heldAt'] ?? '') ?? DateTime.now(),
      label: data['label'] ?? '',
      orderType: (data['orderType'] ?? '').toString(),
      table: (data['table'] ?? '').toString(),
      waiter: (data['waiter'] ?? '').toString(),
    );
  }
}
