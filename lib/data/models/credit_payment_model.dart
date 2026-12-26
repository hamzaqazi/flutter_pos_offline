import 'package:ad_shop_pos/data/models/payment_model.dart';

/// Money a customer paid towards what they owe on credit (their khata).
class CreditPaymentModel {
  final String id;
  final String customerId;
  final double amount;
  final String note;
  final String cashierId;
  final DateTime date;

  /// How it was paid. Payments from before methods were cash.
  final PaymentMethod method;

  /// A transaction id or slip number, for anything but cash.
  final String reference;

  CreditPaymentModel({
    required this.id,
    required this.customerId,
    required this.amount,
    this.note = '',
    this.cashierId = '',
    required this.date,
    this.method = PaymentMethod.cash,
    this.reference = '',
  });

  Map<String, dynamic> toMap() => {
    'id': id,
    'customerId': customerId,
    'amount': amount,
    'note': note,
    'cashierId': cashierId,
    'date': date.toIso8601String(),
    'method': method.name,
    if (reference.isNotEmpty) 'reference': reference,
  };

  factory CreditPaymentModel.fromMap(Map<dynamic, dynamic> map) {
    return CreditPaymentModel(
      id: map['id'] ?? '',
      customerId: map['customerId'] ?? '',
      amount: (map['amount'] ?? 0).toDouble(),
      note: map['note'] ?? '',
      cashierId: map['cashierId'] ?? '',
      date: DateTime.tryParse(map['date'] ?? '') ?? DateTime.now(),
      method:
          PaymentMethod.byName(map['method']?.toString()) ?? PaymentMethod.cash,
      reference: map['reference']?.toString() ?? '',
    );
  }
}
