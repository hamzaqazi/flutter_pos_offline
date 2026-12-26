import 'package:ad_shop_pos/data/models/return_model.dart';
import 'package:ad_shop_pos/data/models/sale_model.dart';

/// One product a customer buys, over all their purchases.
class BoughtItem {
  BoughtItem({required this.productId, required this.name});

  final String productId;
  final String name;

  /// Units kept: bought less returned.
  int quantity = 0;

  /// Purchases it was in.
  int times = 0;

  /// What they paid for the units kept.
  double spent = 0;
  DateTime? lastBought;
}

/// What a customer buys, worked out from their sales. Pure: no storage.
class CustomerHistory {
  /// [customerId]'s sales, newest first. Voided sales are left out.
  static List<SaleModel> purchases(
    String customerId,
    Iterable<SaleModel> sales,
  ) =>
      sales.where((s) => s.customerId == customerId && !s.isVoided).toList()
        ..sort((a, b) => b.date.compareTo(a.date));

  /// "Basmati Rice ×2, Cooking Oil, +3 more" for a sale's items.
  static String itemsLine(SaleModel sale, {int show = 2}) {
    final parts = [
      for (final i in sale.items.take(show))
        i.quantity > 1 ? '${i.product.name} ×${i.quantity}' : i.product.name,
    ];
    final more = sale.items.length - show;
    if (more > 0) parts.add('+$more more');
    return parts.join(', ');
  }

  /// The products in [purchases], the ones bought most often first (then
  /// most units), after taking off what was returned. Products returned in full drop out.
  static List<BoughtItem> topItems(
    List<SaleModel> purchases, {
    Iterable<ReturnModel> returns = const [],
  }) {
    final byId = <String, BoughtItem>{};
    final ids = {for (final s in purchases) s.id};
    String key(String productId, String name) =>
        productId.isNotEmpty ? productId : 'name:$name';

    for (final s in purchases) {
      final seen = <String>{};
      for (final i in s.items) {
        final k = key(i.product.id, i.product.name);
        final b = byId.putIfAbsent(
          k,
          () => BoughtItem(productId: i.product.id, name: i.product.name),
        );
        b.quantity += i.quantity;
        b.spent += s.allocationFor(i).refundPerUnit * i.quantity;
        if (seen.add(k)) b.times += 1;
        if (b.lastBought == null || s.date.isAfter(b.lastBought!)) {
          b.lastBought = s.date;
        }
      }
    }
    for (final r in returns.where((r) => ids.contains(r.saleId))) {
      for (final i in r.items) {
        final b = byId[key(i.productId, i.name)];
        if (b == null) continue;
        b.quantity -= i.returnQty;
        b.spent -= i.totalRefund;
      }
    }
    return byId.values.where((b) => b.quantity > 0).toList()..sort((a, b) {
      final t = b.times.compareTo(a.times);
      if (t != 0) return t;
      final q = b.quantity.compareTo(a.quantity);
      return q != 0 ? q : b.spent.compareTo(a.spent);
    });
  }
}
