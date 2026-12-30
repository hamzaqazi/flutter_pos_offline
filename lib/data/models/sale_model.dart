import 'package:ad_shop_pos/data/models/cart_item_model.dart';
import 'package:ad_shop_pos/data/models/payment_model.dart';
import 'package:ad_shop_pos/data/services/order_totals.dart';

class SaleModel {
  final String id;
  final String invoiceNumber; // e.g. "INV-0001"

  /// The order number called out at the counter ("Token 23"), starting at
  /// 1 each day. 0 when the shop doesn't use tokens.
  final int token;

  /// Dine-in, takeaway or delivery (see OrderType) and the table, for
  /// cafés and restaurants. Empty otherwise.
  final String orderType;
  final String table;

  /// Who served the table ("Ali"); empty when not recorded.
  final String waiter;

  /// Service charge included in [total]; 0 when none was added.
  final double serviceCharge;
  final List<CartItemModel> items;
  final double subtotal;

  /// The checkout discount. Normally an absolute amount in the shop's
  /// currency — read it through [checkoutDiscountAmount], which also handles
  /// older records that stored a percentage here.
  final double checkoutDiscount;

  /// True only for sales recorded back when a checkout discount was entered as
  /// a percentage. New sales always store an amount, so this is false
  /// everywhere going forward; it exists so historical records are still read
  /// with the meaning they were written with.
  final bool checkoutDiscountIsPercent;

  final double taxAmount;
  final double total;
  final double cash;
  final double change;

  /// The part of [total] the customer didn't pay at the till and owes on
  /// credit (their khata). 0 for an ordinary paid sale.
  final double credit;

  /// How the bill was paid: each method's part, cash net of change. Empty
  /// for sales recorded before payment methods (read them through
  /// `Payments.of`, which treats those as cash).
  final List<SalePayment> payments;
  final double discount;
  final double profit;

  /// True for sales whose [profit] already leaves out tax that was inside
  /// tax-inclusive prices. Older sales with tax-inclusive pricing counted that
  /// tax as profit; they keep their figures, read with the meaning they were
  /// written with.
  final bool profitExcludesInclusiveTax;
  final String customerId;

  /// Loyalty points the customer earned on this sale.
  final int pointsEarned;

  /// Loyalty points the customer used on this sale, and the money they took
  /// off it. That money is part of [checkoutDiscount], so totals, profit and
  /// returns treat it like any other discount.
  final int pointsRedeemed;
  final double pointsValue;
  final String cashierId; // staff member who processed this sale
  final DateTime date;

  /// Set when the sale was cancelled (voided). A voided sale stays in the
  /// history, marked, so invoice numbers have no gaps, but it no longer
  /// counts anywhere: its stock went back and it is left out of reports,
  /// the day close, the khata and loyalty points.
  final DateTime? voidedAt;
  final String voidedBy;
  final String voidReason;

  /// Who approved the void when the person doing it needed approval.
  final String voidApprovedBy;

  /// A note added after the sale, and when it was last changed.
  final String note;
  final DateTime? editedAt;

  SaleModel({
    required this.id,
    this.invoiceNumber = '',
    this.token = 0,
    this.orderType = '',
    this.table = '',
    this.waiter = '',
    this.serviceCharge = 0,
    required this.items,
    required this.subtotal,
    this.checkoutDiscount = 0,
    this.checkoutDiscountIsPercent = false,
    this.taxAmount = 0,
    required this.total,
    required this.cash,
    required this.change,
    this.credit = 0,
    this.payments = const [],
    this.discount = 0,
    this.profit = 0,
    this.profitExcludesInclusiveTax = false,
    this.customerId = '',
    this.pointsEarned = 0,
    this.pointsRedeemed = 0,
    this.pointsValue = 0,
    this.cashierId = '',
    required this.date,
    this.voidedAt,
    this.voidedBy = '',
    this.voidReason = '',
    this.voidApprovedBy = '',
    this.note = '',
    this.editedAt,
  });

  bool get isVoided => voidedAt != null;

  /// This sale with [changes] applied: every field kept unless given.
  SaleModel copyWith({
    String? customerId,
    int? pointsEarned,
    String? note,
    DateTime? editedAt,
    DateTime? voidedAt,
    String? voidedBy,
    String? voidReason,
    String? voidApprovedBy,
  }) => SaleModel(
    id: id,
    invoiceNumber: invoiceNumber,
    token: token,
    orderType: orderType,
    table: table,
    waiter: waiter,
    serviceCharge: serviceCharge,
    items: items,
    subtotal: subtotal,
    checkoutDiscount: checkoutDiscount,
    checkoutDiscountIsPercent: checkoutDiscountIsPercent,
    taxAmount: taxAmount,
    total: total,
    cash: cash,
    change: change,
    credit: credit,
    payments: payments,
    discount: discount,
    profit: profit,
    profitExcludesInclusiveTax: profitExcludesInclusiveTax,
    customerId: customerId ?? this.customerId,
    pointsEarned: pointsEarned ?? this.pointsEarned,
    pointsRedeemed: pointsRedeemed,
    pointsValue: pointsValue,
    cashierId: cashierId,
    date: date,
    voidedAt: voidedAt ?? this.voidedAt,
    voidedBy: voidedBy ?? this.voidedBy,
    voidReason: voidReason ?? this.voidReason,
    voidApprovedBy: voidApprovedBy ?? this.voidApprovedBy,
    note: note ?? this.note,
    editedAt: editedAt ?? this.editedAt,
  );

  /// The checkout discount the cashier gave, without the points used.
  double get manualDiscountAmount =>
      (checkoutDiscountAmount - pointsValue).clamp(0, double.infinity);

  /// The checkout discount as money, whichever way the record stored it.
  double get checkoutDiscountAmount => checkoutDiscountIsPercent
      ? subtotal * checkoutDiscount / 100
      : checkoutDiscount;

  /// The tax portion of [amount] paid on this sale.
  ///
  /// A refund hands back what the customer paid, tax included, so the tax
  /// charged on those units stops being collected. Taking the share from the
  /// sale's own figures makes a full refund reverse exactly the tax that was
  /// charged, and a partial one reverse its proportion.
  double taxShareOf(double amount) =>
      total <= 0 ? 0 : amount * taxAmount / total;

  /// Units in the whole sale.
  int get totalUnits => items.fold<int>(0, (sum, i) => sum + i.quantity);

  /// The part of each unit's price that was tax to leave out of profit: the
  /// tax share of tax-inclusive prices, for sales recorded that way.
  double get inclusiveTaxShare =>
      profitExcludesInclusiveTax && subtotal > 0 ? taxAmount / subtotal : 0;

  /// What one unit of [item] brought in and earned on this sale, with the
  /// checkout discount spread across every unit. Summed over the items these
  /// come back to [total] and [profit], so per-product and per-category
  /// figures add up to the sale.
  ({double refundPerUnit, double profitPerUnit}) allocationFor(
    CartItemModel item,
  ) => OrderTotals.returnAllocation(
    discountedPrice: item.product.discountedPrice,
    purchasePrice: item.product.purchasePrice,
    saleSubtotal: subtotal,
    saleTotal: total,
    saleCheckoutDiscountAmount: checkoutDiscountAmount,
    saleTotalUnits: totalUnits,
    inclusiveTaxShare: inclusiveTaxShare,
    saleServiceCharge: serviceCharge,
  );

  bool get hasCustomer => customerId.isNotEmpty;
  bool get isCredit => credit > 0;

  /// What the customer paid at the till for this sale.
  double get paidNow => total - credit;
  bool get hasCashier => cashierId.isNotEmpty;
  bool get hasInvoiceNumber => invoiceNumber.isNotEmpty;

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'invoiceNumber': invoiceNumber,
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
              'discountedPrice': e.product.discountedPrice,
              'qty': e.quantity,
              'category': e.product.category,
              if (e.choices.isNotEmpty) 'choices': e.choices,
            },
          )
          .toList(),
      'subtotal': subtotal,
      'checkoutDiscount': checkoutDiscount,
      // Marks the meaning of the field above and is always written, so a
      // backup/restore round-trip keeps it. A *missing* key is what identifies
      // records written before checkout discounts became fixed amounts.
      'checkoutDiscountIsPercent': checkoutDiscountIsPercent,
      'taxAmount': taxAmount,
      'total': total,
      'cash': cash,
      'change': change,
      'credit': credit,
      'payments': payments.map((p) => p.toMap()).toList(),
      'discount': discount,
      'profit': profit,
      'profitExcludesInclusiveTax': profitExcludesInclusiveTax,
      'customerId': customerId,
      'pointsEarned': pointsEarned,
      'pointsRedeemed': pointsRedeemed,
      'pointsValue': pointsValue,
      'cashierId': cashierId,
      'date': date.toIso8601String(),
      'voidedAt': voidedAt?.toIso8601String(),
      'voidedBy': voidedBy,
      'voidReason': voidReason,
      'voidApprovedBy': voidApprovedBy,
      'note': note,
      'editedAt': editedAt?.toIso8601String(),
      if (token > 0) 'token': token,
      if (orderType.isNotEmpty) 'orderType': orderType,
      if (table.isNotEmpty) 'table': table,
      if (waiter.isNotEmpty) 'waiter': waiter,
      if (serviceCharge > 0) 'serviceCharge': serviceCharge,
    };
  }

  factory SaleModel.fromMap(Map data) {
    return SaleModel(
      id: data['id'],
      invoiceNumber: data['invoiceNumber'] ?? '',
      token: (data['token'] as num?)?.toInt() ?? 0,
      orderType: (data['orderType'] ?? '').toString(),
      table: (data['table'] ?? '').toString(),
      waiter: (data['waiter'] ?? '').toString(),
      serviceCharge: (data['serviceCharge'] as num?)?.toDouble() ?? 0,
      items: [],
      subtotal: (data['subtotal'] ?? data['total'] ?? 0).toDouble(),
      checkoutDiscount: (data['checkoutDiscount'] ?? 0).toDouble(),
      // Legacy records have no flag and stored a percentage; everything
      // written from now on stores an amount.
      checkoutDiscountIsPercent: data['checkoutDiscountIsPercent'] ?? true,
      taxAmount: (data['taxAmount'] ?? 0).toDouble(),
      total: data['total'],
      cash: data['cash'],
      change: data['change'],
      credit: (data['credit'] ?? 0).toDouble(),
      payments: SalePayment.listFrom(data['payments']),
      discount: (data['discount'] ?? 0).toDouble(),
      profit: (data['profit'] ?? 0).toDouble(),
      profitExcludesInclusiveTax: data['profitExcludesInclusiveTax'] == true,
      customerId: data['customerId'] ?? '',
      pointsEarned: (data['pointsEarned'] as num?)?.toInt() ?? 0,
      pointsRedeemed: (data['pointsRedeemed'] as num?)?.toInt() ?? 0,
      pointsValue: (data['pointsValue'] as num?)?.toDouble() ?? 0,
      cashierId: data['cashierId'] ?? '',
      date: DateTime.parse(data['date']),
      voidedAt: DateTime.tryParse(data['voidedAt'] ?? ''),
      voidedBy: data['voidedBy'] ?? '',
      voidReason: data['voidReason'] ?? '',
      voidApprovedBy: data['voidApprovedBy'] ?? '',
      note: data['note'] ?? '',
      editedAt: DateTime.tryParse(data['editedAt'] ?? ''),
    );
  }
}
