import 'package:flutter/material.dart';

/// How a customer paid. Only cash goes into the drawer.
enum PaymentMethod {
  cash('Cash', Icons.payments_outlined),
  card('Card', Icons.credit_card_rounded),
  jazzcash('JazzCash', Icons.phone_android_rounded),
  easypaisa('Easypaisa', Icons.phone_android_rounded),
  bank('Bank transfer', Icons.account_balance_outlined);

  const PaymentMethod(this.label, this.icon);
  final String label;
  final IconData icon;

  bool get isCash => this == PaymentMethod.cash;

  /// Short name for tight spaces (chips, receipts).
  String get short => this == PaymentMethod.bank ? 'Bank' : label;

  static PaymentMethod? byName(String? name) {
    for (final m in values) {
      if (m.name == name) return m;
    }
    return null;
  }
}

/// One payment towards a sale: the [amount] that went to the bill (for
/// cash, what was kept, so change is already taken off) and an optional
/// [reference] such as a JazzCash transaction id.
class SalePayment {
  const SalePayment(this.method, this.amount, {this.reference = ''});

  final PaymentMethod method;
  final double amount;
  final String reference;

  Map<String, dynamic> toMap() => {
    'method': method.name,
    'amount': amount,
    if (reference.isNotEmpty) 'reference': reference,
  };

  /// Null for a method this version doesn't know.
  static SalePayment? fromMap(Map m) {
    final method = PaymentMethod.byName(m['method']?.toString());
    if (method == null) return null;
    return SalePayment(
      method,
      (m['amount'] as num?)?.toDouble() ?? 0,
      reference: m['reference']?.toString() ?? '',
    );
  }

  static List<SalePayment> listFrom(Object? raw) => [
    if (raw is List)
      for (final e in raw)
        if (e is Map) ?SalePayment.fromMap(e),
  ];
}
