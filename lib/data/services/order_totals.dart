import 'package:ad_shop_pos/data/models/cart_item_model.dart';
import 'package:ad_shop_pos/data/models/order_type.dart';
import 'package:ad_shop_pos/data/models/shop_settings_model.dart';

/// Money math for the cart and checkout — one implementation, shared by the
/// checkout dialog, the invoice preview and the saved sale record.
///
/// Keeping this in a single place is what guarantees the total the cashier
/// sees is the total that gets stored. The checkout dialog and
/// `SalesController.completeSale` previously did their own arithmetic and
/// disagreed as soon as a checkout discount met tax-exclusive pricing.
class OrderTotals {
  const OrderTotals({
    required this.subtotal,
    required this.cost,
    required this.checkoutDiscountAmount,
    required this.taxAmount,
    this.serviceCharge = 0,
    required this.total,
    required this.savings,
    required this.profit,
  });

  /// Sum of line totals, using each product's own discounted price.
  final double subtotal;

  /// What the items in this sale cost the shop — purchase price × quantity.
  ///
  /// A discount never changes this: it changes what is charged, not what the
  /// stock cost to buy.
  final double cost;

  /// Money taken off the bill by the checkout discount.
  ///
  /// This is an absolute amount, not a percentage — the cashier enters
  /// "100" for Rs 100 off. Callers that need to *reject* an out-of-range
  /// value must validate it themselves; the clamp here is a data-safety
  /// backstop.
  final double checkoutDiscountAmount;

  /// Tax on the goods, as the portion already included in the price when
  /// pricing is tax-inclusive.
  final double taxAmount;

  /// Service charge added to the bill (see [serviceRateFor]); 0 when the
  /// shop charges none or this order doesn't carry it.
  final double serviceCharge;

  /// What the customer pays.
  final double total;

  /// Product-level savings plus the checkout discount.
  final double savings;

  /// Profit after the checkout discount, before tax.
  final double profit;

  /// Computes every figure the checkout flow needs.
  ///
  /// The checkout discount is a **bill-level reduction**: it comes off the
  /// amount due after tax, rather than shrinking the taxable value. A product's
  /// own discount is different — that changes the item's price, so tax is
  /// charged on the reduced price. This is why a Rs 90 checkout discount on an
  /// 1,800 subtotal at 2% tax leaves the tax at 36 and the bill at 1,746.
  ///
  /// [checkoutDiscountAmount] is clamped to the bill so a bad value can never
  /// produce a negative sale record; the UI refuses such input in the first
  /// place.
  ///
  /// A service charge is a percentage of the items' [subtotal], added after
  /// tax and not taxed itself. It is the shop's income, so it counts in
  /// [profit]. [orderType] decides whether a dine-in-only charge applies.
  factory OrderTotals.calculate({
    required Iterable<CartItemModel> items,
    required ShopSettingsModel settings,
    double checkoutDiscountAmount = 0,
    String orderType = '',
  }) {
    var subtotal = 0.0;
    var cost = 0.0;
    var productSavings = 0.0;
    var grossProfit = 0.0;
    for (final item in items) {
      subtotal += item.total;
      cost += item.product.purchasePrice * item.quantity;
      productSavings += item.savings;
      grossProfit += item.profit;
    }

    final rate = settings.taxRate;
    final double tax;
    if (settings.taxInclusive) {
      tax = rate <= 0 ? 0 : subtotal - (subtotal / (1 + rate / 100));
    } else {
      tax = rate <= 0 ? 0 : subtotal * rate / 100;
    }

    final service = subtotal * serviceRateFor(settings, orderType) / 100;

    // Never discount more than the amount actually owed.
    final billBeforeDiscount =
        subtotal + (settings.taxInclusive ? 0 : tax) + service;
    final discount = checkoutDiscountAmount
        .clamp(0.0, billBeforeDiscount)
        .toDouble();
    final total = billBeforeDiscount - discount;

    return OrderTotals(
      subtotal: subtotal,
      cost: cost,
      checkoutDiscountAmount: discount,
      taxAmount: tax,
      serviceCharge: service,
      total: total,
      savings: productSavings + discount,
      // With tax-inclusive prices the tax sits inside each item's price, so
      // it comes out of profit too: it is the government's, not the shop's.
      profit:
          grossProfit + service - discount - (settings.taxInclusive ? tax : 0),
    );
  }

  /// The service charge percentage for an order of [orderType]: the shop's
  /// rate, unless it is for dine-in only and this order isn't dine-in. A shop
  /// that doesn't use order types has no dine-in to tell apart, so its rate
  /// applies to every order.
  static double serviceRateFor(ShopSettingsModel settings, String orderType) {
    final rate = settings.serviceCharge;
    if (rate <= 0) return 0;
    if (!settings.serviceDineInOnly || !settings.orderTypes) return rate;
    return orderType == OrderType.dineIn.name ? rate : 0;
  }

  /// Whether the customer is being asked to pay less than these goods cost.
  ///
  /// This is the check a shopkeeper makes by hand — "am I taking in less than
  /// this stock cost me?" — so it compares the payable amount against the
  /// purchase cost, both as they are shown on the checkout screen. A checkout
  /// discount is what usually causes it, but an item priced under its cost
  /// reaches the same place.
  bool get paysBelowCost => belowCostAmount > 0;

  /// How far the payable amount falls short of the goods' cost; 0 when the
  /// sale still covers what the stock cost.
  double get belowCostAmount {
    final shortfall = cost - total;
    return shortfall > moneyTolerance ? shortfall : 0;
  }

  /// A loss as a positive figure: 0 when [profit] broke even or was positive.
  ///
  /// Profit is stored signed, and a card that reads "−Rs 90 loss" is clearer
  /// than one showing a negative profit. Anything within [moneyTolerance] of
  /// break-even counts as break-even.
  static double lossFrom(double profit) =>
      profit < -moneyTolerance ? -profit : 0;

  /// Anything closer together than this counts as the same amount of money, so
  /// a rounding artefact cannot turn a break-even figure into a profit or a
  /// loss. `ProductModel` mirrors this value for its per-unit checks.
  static const double moneyTolerance = 0.005;

  /// Translates a completed sale's stored figures into the per-unit amounts a
  /// return should use.
  ///
  /// A refund must return what the customer actually paid for those units —
  /// not the line's list price. Returning the list price over-refunds whenever
  /// a checkout discount was applied, so the sale's `total`/`subtotal` ratio is
  /// used as the "what they really paid" multiplier.
  ///
  /// The profit figure is the unit's pre-tax margin less its share of the
  /// checkout discount, which makes a full return of every line net the sale's
  /// recorded profit back to zero.
  ///
  /// Returns `(refundPerUnit, profitPerUnit)`.
  static ({double refundPerUnit, double profitPerUnit}) returnAllocation({
    required double discountedPrice,
    required double purchasePrice,
    required double saleSubtotal,
    required double saleTotal,
    required double saleCheckoutDiscountAmount,
    required int saleTotalUnits,
    double inclusiveTaxShare = 0,
    double saleServiceCharge = 0,
  }) {
    final paidRatio = saleSubtotal <= 0 ? 1.0 : saleTotal / saleSubtotal;
    final refundPerUnit = discountedPrice * paidRatio;

    // The checkout discount comes off each unit in proportion to its price,
    // the same share the refund above takes, so what a return takes back in
    // money and in profit always agree.
    final discountPerUnit = saleSubtotal > 0
        ? discountedPrice * saleCheckoutDiscountAmount / saleSubtotal
        : saleTotalUnits > 0
        ? saleCheckoutDiscountAmount / saleTotalUnits
        : 0.0;
    // The service charge was earned on each unit in proportion to its
    // price; the refund above already gives it back, so profit does too.
    final servicePerUnit = saleSubtotal > 0
        ? discountedPrice * saleServiceCharge / saleSubtotal
        : 0.0;
    final profitPerUnit =
        (discountedPrice - purchasePrice) +
        servicePerUnit -
        discountPerUnit -
        discountedPrice * inclusiveTaxShare;

    return (refundPerUnit: refundPerUnit, profitPerUnit: profitPerUnit);
  }
}

/// "Service charge (10%)" for the cart and receipts; [rate] is a percentage.
/// A rate worked back from a past sale's amounts is shown to one decimal at
/// most.
String serviceLabel(double rate) {
  if (rate <= 0) return 'Service charge';
  final r = rate == rate.roundToDouble()
      ? rate.toStringAsFixed(0)
      : rate.toStringAsFixed(1);
  return 'Service charge ($r%)';
}
