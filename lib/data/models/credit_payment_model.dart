/// Money a customer paid towards what they owe on credit (their khata).
class CreditPaymentModel {
  final String id;
  final String customerId;
  final double amount;
  final String note;
  final String cashierId;
  final DateTime date;

  CreditPaymentModel({
    required this.id,
    required this.customerId,
    required this.amount,
    this.note = '',
    this.cashierId = '',
    required this.date,
  });

  Map<String, dynamic> toMap() => {
    'id': id,
    'customerId': customerId,
    'amount': amount,
    'note': note,
    'cashierId': cashierId,
    'date': date.toIso8601String(),
  };

  factory CreditPaymentModel.fromMap(Map<dynamic, dynamic> map) {
    return CreditPaymentModel(
      id: map['id'] ?? '',
      customerId: map['customerId'] ?? '',
      amount: (map['amount'] ?? 0).toDouble(),
      note: map['note'] ?? '',
      cashierId: map['cashierId'] ?? '',
      date: DateTime.tryParse(map['date'] ?? '') ?? DateTime.now(),
    );
  }
}
