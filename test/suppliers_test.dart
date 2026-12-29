import 'package:ad_shop_pos/data/models/day_close_model.dart';
import 'package:ad_shop_pos/data/models/payment_model.dart';
import 'package:ad_shop_pos/data/models/supplier_model.dart';
import 'package:ad_shop_pos/data/services/day_closing.dart';
import 'package:ad_shop_pos/data/services/supplier_ledger.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final day = DateTime(2026, 12, 30);

  PurchaseModel buy(
    String id,
    double total, {
    String supplier = 's1',
    int hour = 10,
    bool voided = false,
    List<PurchaseItemModel> items = const [],
  }) {
    final p = PurchaseModel(
      id: id,
      supplierId: supplier,
      items: items,
      total: total,
      date: day.add(Duration(hours: hour)),
    );
    return voided ? p.voided(by: 'Owner', reason: 'twice') : p;
  }

  SupplierPaymentModel pay(
    String id,
    double amount, {
    String supplier = 's1',
    int hour = 12,
    PaymentMethod method = PaymentMethod.cash,
    bool fromDrawer = true,
    String purchaseId = '',
  }) => SupplierPaymentModel(
    id: id,
    supplierId: supplier,
    amount: amount,
    method: method,
    fromDrawer: fromDrawer,
    purchaseId: purchaseId,
    date: day.add(Duration(hours: hour)),
  );

  group('what the shop owes', () {
    test('purchases add, payments take away, voided purchases count for '
        'nothing', () {
      final purchases = [
        buy('a', 10000),
        buy('b', 4000, supplier: 's2'),
        buy('c', 999, voided: true),
      ];
      final payments = [pay('x', 2500), pay('y', 4000, supplier: 's2')];
      final owed = SupplierLedger.balances(
        purchases: purchases,
        payments: payments,
      );
      expect(owed, {'s1': 7500});
      expect(
        SupplierLedger.balanceOf(
          's1',
          purchases: purchases,
          payments: payments,
        ),
        7500,
      );
      expect(
        SupplierLedger.balanceOf(
          's2',
          purchases: purchases,
          payments: payments,
        ),
        0,
      );
    });

    test('the account runs oldest first; a purchase comes before the '
        'payment made with it', () {
      final purchases = [buy('a', 5000, hour: 9), buy('b', 3000, hour: 15)];
      final payments = [
        pay('x', 2000, hour: 9, purchaseId: 'a'),
        pay(
          'y',
          1000,
          hour: 16,
          method: PaymentMethod.jazzcash,
          fromDrawer: false,
        ),
      ];
      final ledger = SupplierLedger.ledger(
        's1',
        purchases: purchases,
        payments: payments,
      );
      expect(ledger.map((e) => e.refId), ['a', 'x', 'b', 'y']);
      expect(ledger.map((e) => e.balanceAfter), [5000, 3000, 6000, 5000]);
      expect(ledger.last.detail, 'JazzCash');
      expect(ledger.first.isPurchase, isTrue);
    });
  });

  group('cost price', () {
    test('averages the stock on hand with what was just bought', () {
      // 10 at Rs 100 plus 30 at Rs 120 → 40 at Rs 115.
      expect(
        SupplierLedger.averageCost(
          stockBefore: 10,
          costBefore: 100,
          quantity: 30,
          unitCost: 120,
        ),
        115,
      );
    });

    test(
      'takes the new price when nothing was in stock or no cost was set',
      () {
        expect(
          SupplierLedger.averageCost(
            stockBefore: 0,
            costBefore: 100,
            quantity: 5,
            unitCost: 130,
          ),
          130,
        );
        expect(
          SupplierLedger.averageCost(
            stockBefore: -3,
            costBefore: 100,
            quantity: 5,
            unitCost: 130,
          ),
          130,
        );
        expect(
          SupplierLedger.averageCost(
            stockBefore: 8,
            costBefore: 0,
            quantity: 5,
            unitCost: 130,
          ),
          130,
        );
      },
    );

    test('rounds to whole paisa', () {
      // (3 × 10 + 1 × 11) / 4 = 10.25; (2 × 10 + 1 × 11) / 3 = 10.333…
      expect(
        SupplierLedger.averageCost(
          stockBefore: 2,
          costBefore: 10,
          quantity: 1,
          unitCost: 11,
        ),
        10.33,
      );
    });

    test('history lists every price paid, newest first, without voided '
        'purchases', () {
      PurchaseItemModel tea(double cost, int qty) => PurchaseItemModel(
        productId: 'tea',
        name: 'Tea',
        quantity: qty,
        unitCost: cost,
      );
      final history = SupplierLedger.costHistory('tea', [
        buy('a', 1000, hour: 8, items: [tea(100, 10)]),
        buy('b', 1100, hour: 14, supplier: 's2', items: [tea(110, 10)]),
        buy('c', 900, hour: 16, voided: true, items: [tea(90, 10)]),
        buy('d', 500, hour: 18, items: const []),
      ]);
      expect(history.map((h) => h.unitCost), [110, 100]);
      expect(history.first.supplierId, 's2');
      expect(history.first.quantity, 10);
    });
  });

  test('totals bought and paid in a range', () {
    final purchases = [
      buy('a', 1000),
      buy('b', 2000, voided: true),
      PurchaseModel(
        id: 'old',
        supplierId: 's1',
        items: const [],
        total: 500,
        date: day.subtract(const Duration(days: 3)),
      ),
    ];
    expect(SupplierLedger.boughtBetween(purchases, day, day), 1000);
    expect(
      SupplierLedger.boughtBetween(
        purchases,
        day.subtract(const Duration(days: 7)),
        day,
      ),
      1500,
    );
    expect(SupplierLedger.paidBetween([pay('x', 300)], day, day), 300);
    expect(SupplierLedger.payableNow(5000, 3000), 3000);
    expect(SupplierLedger.payableNow(-1, 3000), 0);
  });

  test('records survive saving and loading', () {
    final p = PurchaseModel(
      id: 'p',
      supplierId: 's1',
      items: const [
        PurchaseItemModel(
          productId: 'tea',
          name: 'Tea',
          quantity: 4,
          unitCost: 120.5,
          costBefore: 100,
          costAfter: 110.25,
        ),
      ],
      total: 482,
      billNumber: 'B-1',
      note: 'monthly',
      cashierId: 'bilal',
      date: day,
    ).voided(by: 'Sana', reason: 'entered twice');
    final back = PurchaseModel.fromMap(p.toMap());
    expect(back.isVoided, isTrue);
    expect(back.voidedBy, 'Sana');
    expect(back.items.single.unitCost, 120.5);
    expect(back.items.single.costAfter, 110.25);
    expect(back.units, 4);

    final pm = SupplierPaymentModel.fromMap(
      pay('x', 50, method: PaymentMethod.card, fromDrawer: true).toMap(),
    );
    // Only cash can leave the drawer.
    expect(pm.outOfDrawer, isFalse);
    expect(SupplierPaymentModel.fromMap({'id': 'old'}).fromDrawer, isTrue);

    final s = SupplierModel.fromMap(
      SupplierModel(
        id: 's1',
        name: 'Khan Traders',
        company: 'KT Distributors',
      ).toMap(),
    );
    expect(s.company, 'KT Distributors');
  });

  group('close the day', () {
    test('cash paid to suppliers from the drawer comes off what it should '
        'hold', () {
      final f = DayClosing.figures(
        day,
        sales: const [],
        supplierPayments: [
          pay('drawer', 1500),
          pay('pocket', 700, fromDrawer: false),
          pay('wallet', 900, method: PaymentMethod.easypaisa),
          pay('yesterday', 400, hour: -5),
        ],
        nameOf: (_) => 'Owner',
      );
      expect(f.paidToSuppliers, 1500);
      expect(f.expected(5000, expensesFromDrawer: true), 3500);
    });

    test('the close keeps it, and older closes read as nothing paid', () {
      final close = DayCloseModel(
        id: DayCloseModel.idFor(day),
        openingCash: 5000,
        expensesFromDrawer: true,
        sales: 0,
        sold: 0,
        onCredit: 0,
        paymentsReceived: 0,
        cashRefunds: 0,
        expenses: 0,
        paidToSuppliers: 1500,
        expected: 3500,
        counted: 3500,
        floatLeft: 3500,
        closedById: 'owner',
        closedBy: 'Owner',
        closedAt: day,
      );
      expect(DayCloseModel.fromMap(close.toMap()).paidToSuppliers, 1500);
      final old = close.toMap()..remove('paidToSuppliers');
      expect(DayCloseModel.fromMap(old).paidToSuppliers, 0);
    });
  });
}
