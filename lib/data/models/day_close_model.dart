/// The end-of-day close: the drawer counted once for the whole day, across
/// every shift, with the day's figures as they stood when it was closed.
class DayCloseModel {
  /// The day, as 'yyyy-mm-dd'. One close per day; closing again replaces it.
  final String id;

  /// Cash in the drawer when the day began.
  final double openingCash;

  /// Whether the day's expenses were paid out of the drawer.
  final bool expensesFromDrawer;

  // Figures when the day was closed.
  final int sales;
  final double sold;
  final double onCredit;
  final double paymentsReceived;
  final double cashRefunds;
  final double expenses;

  /// Taken other than cash (card, wallets, bank), by method name, for sales
  /// and khata payments together. Not in the drawer. Empty for closes from
  /// before payment methods.
  final Map<String, double> otherMethods;

  /// Of [sold] and [paymentsReceived], what was paid other than cash.
  final double nonCashSales;
  final double nonCashPayments;

  /// Cash paid to suppliers out of the drawer that day.
  final double paidToSuppliers;

  /// What the drawer should have held.
  final double expected;

  /// What was counted in it.
  final double counted;

  /// Left in the drawer for the next day; the rest was taken out.
  final double floatLeft;
  final String note;

  /// Who closed it: a staff id or 'owner', and their name.
  final String closedById;
  final String closedBy;
  final DateTime closedAt;

  const DayCloseModel({
    required this.id,
    required this.openingCash,
    required this.expensesFromDrawer,
    required this.sales,
    required this.sold,
    required this.onCredit,
    required this.paymentsReceived,
    required this.cashRefunds,
    required this.expenses,
    this.otherMethods = const {},
    this.nonCashSales = 0,
    this.nonCashPayments = 0,
    this.paidToSuppliers = 0,
    required this.expected,
    required this.counted,
    required this.floatLeft,
    this.note = '',
    required this.closedById,
    required this.closedBy,
    required this.closedAt,
  });

  /// 'yyyy-mm-dd' for [day].
  static String idFor(DateTime day) =>
      '${day.year.toString().padLeft(4, '0')}-'
      '${day.month.toString().padLeft(2, '0')}-'
      '${day.day.toString().padLeft(2, '0')}';

  /// The day this close is for, at midnight.
  DateTime get day {
    final p = id.split('-');
    if (p.length != 3) return DateTime(1970);
    return DateTime(
      int.tryParse(p[0]) ?? 1970,
      int.tryParse(p[1]) ?? 1,
      int.tryParse(p[2]) ?? 1,
    );
  }

  /// Counted less expected: below zero is short, above is over.
  double get difference => counted - expected;

  /// Cash taken out of the drawer at close.
  double get takenOut => counted - floatLeft;

  Map<String, dynamic> toMap() => {
    'id': id,
    'openingCash': openingCash,
    'expensesFromDrawer': expensesFromDrawer,
    'sales': sales,
    'sold': sold,
    'onCredit': onCredit,
    'paymentsReceived': paymentsReceived,
    'cashRefunds': cashRefunds,
    'expenses': expenses,
    if (otherMethods.isNotEmpty) 'otherMethods': otherMethods,
    if (nonCashSales != 0) 'nonCashSales': nonCashSales,
    if (nonCashPayments != 0) 'nonCashPayments': nonCashPayments,
    if (paidToSuppliers != 0) 'paidToSuppliers': paidToSuppliers,
    'expected': expected,
    'counted': counted,
    'floatLeft': floatLeft,
    'note': note,
    'closedById': closedById,
    'closedBy': closedBy,
    'closedAt': closedAt.toIso8601String(),
  };

  static double _d(dynamic v) => (v as num?)?.toDouble() ?? 0;

  factory DayCloseModel.fromMap(Map<dynamic, dynamic> map) => DayCloseModel(
    id: map['id'] ?? '',
    openingCash: _d(map['openingCash']),
    expensesFromDrawer: map['expensesFromDrawer'] == true,
    sales: (map['sales'] as num?)?.toInt() ?? 0,
    sold: _d(map['sold']),
    onCredit: _d(map['onCredit']),
    paymentsReceived: _d(map['paymentsReceived']),
    cashRefunds: _d(map['cashRefunds']),
    expenses: _d(map['expenses']),
    otherMethods: {
      if (map['otherMethods'] is Map)
        for (final e in (map['otherMethods'] as Map).entries)
          if (e.value is num) e.key.toString(): (e.value as num).toDouble(),
    },
    nonCashSales: _d(map['nonCashSales']),
    nonCashPayments: _d(map['nonCashPayments']),
    paidToSuppliers: _d(map['paidToSuppliers']),
    expected: _d(map['expected']),
    counted: _d(map['counted']),
    floatLeft: _d(map['floatLeft']),
    note: map['note'] ?? '',
    closedById: map['closedById'] ?? '',
    closedBy: map['closedBy'] ?? '',
    closedAt: DateTime.tryParse(map['closedAt'] ?? '') ?? DateTime.now(),
  );
}
