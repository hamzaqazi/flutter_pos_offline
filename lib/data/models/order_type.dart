/// How a café or restaurant order is served.
enum OrderType {
  dineIn('Dine-in'),
  takeaway('Takeaway'),
  delivery('Delivery');

  const OrderType(this.label);
  final String label;

  /// The stored name back to a type; null for none or unknown.
  static OrderType? byName(String? name) {
    for (final t in values) {
      if (t.name == name) return t;
    }
    return null;
  }

  /// "Dine-in · Table 4 · Served by Ali", "Takeaway", or "" when none is
  /// set.
  static String describe(String? type, String table, [String waiter = '']) => [
    if (byName(type) != null) byName(type)!.label,
    if (table.isNotEmpty) table,
    if (waiter.isNotEmpty) 'Served by $waiter',
  ].join(' · ');
}
