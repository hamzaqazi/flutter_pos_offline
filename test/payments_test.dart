import 'package:ad_shop_pos/data/models/credit_payment_model.dart';
import 'package:ad_shop_pos/data/models/day_close_model.dart';
import 'package:ad_shop_pos/data/models/payment_model.dart';
import 'package:ad_shop_pos/data/models/sale_model.dart';
import 'package:ad_shop_pos/data/models/shift_model.dart';
import 'package:ad_shop_pos/data/models/shop_settings_model.dart';
import 'package:ad_shop_pos/data/services/day_closing.dart';
import 'package:ad_shop_pos/data/services/khata.dart';
import 'package:ad_shop_pos/data/services/payments.dart';
import 'package:ad_shop_pos/data/services/shifts.dart';
import 'package:flutter_test/flutter_test.dart';

const cash = PaymentMethod.cash;
const card = PaymentMethod.card;
const jazz = PaymentMethod.jazzcash;
const easy = PaymentMethod.easypaisa;

String money(num v) => 'Rs ${v.toStringAsFixed(0)}';

DateTime at(int h) => DateTime(2026, 12, 25, h);

SaleModel sale(
  String id,
  double total, {
  List<SalePayment> payments = const [],
  double credit = 0,
  String by = '',
  int hour = 12,
}) => SaleModel(
  id: id,
  invoiceNumber: 'INV-$id',
  items: const [],
  subtotal: total,
  total: total,
  cash: total - credit,
  change: 0,
  credit: credit,
  cashierId: by,
  date: at(hour),
  payments: payments,
);

void main() {
  group('settle', () {
    test('cash only: change comes back from cash', () {
      final s = Payments.settle([PaymentEntry(cash, 1000)], 640);
      expect(s.change, 360);
      expect(s.cashTendered, 1000);
      expect(s.short, 0);
      expect(s.covers, isTrue);
      expect(s.applied.single.method, cash);
      expect(s.applied.single.amount, 640);
    });

    test('a wallet pays the full bill', () {
      final s = Payments.settle([PaymentEntry(jazz, 640, ' TX123 ')], 640);
      expect(s.change, 0);
      expect(s.covers, isTrue);
      expect(s.applied.single.method, jazz);
      expect(s.applied.single.reference, 'TX123');
    });

    test('split: card first, the rest in cash with change', () {
      final s = Payments.settle([
        PaymentEntry(card, 500),
        PaymentEntry(cash, 200),
      ], 640);
      expect(s.change, 60);
      expect(s.paid, 640);
      expect(s.applied.map((p) => (p.method, p.amount)), [
        (card, 500.0),
        (cash, 140.0),
      ]);
    });

    test('card or wallet over the bill is refused: no change from a card', () {
      final s = Payments.settle([
        PaymentEntry(card, 700),
        PaymentEntry(cash, 100),
      ], 640);
      expect(s.nonCashOver, isTrue);
      expect(s.covers, isFalse);
    });

    test('short of the bill: the rest is owed', () {
      final s = Payments.settle([PaymentEntry(easy, 400)], 640);
      expect(s.short, 240);
      expect(s.covers, isFalse);
      expect(s.change, 0);
    });

    test('empty and zero entries are left out', () {
      final s = Payments.settle([
        PaymentEntry(card, 0),
        PaymentEntry(cash, 640),
      ], 640);
      expect(s.applied.single.method, cash);
    });
  });

  group('a sale\'s payments', () {
    test('a sale from before payment methods was cash', () {
      final old = sale('1', 1000, credit: 300);
      expect(Payments.of(old).single.method, cash);
      expect(Payments.of(old).single.amount, 700);
      expect(Payments.nonCash(old), 0);
      expect(Payments.label(old), 'Cash');
    });

    test('wholly on credit has no payments', () {
      expect(Payments.of(sale('1', 500, credit: 500)), isEmpty);
      expect(Payments.label(sale('1', 500, credit: 500)), '');
    });

    test('label, paidBy and totals', () {
      final split = sale(
        '1',
        1000,
        payments: const [SalePayment(card, 600), SalePayment(cash, 400)],
      );
      final bank = sale(
        '2',
        300,
        payments: const [SalePayment(PaymentMethod.bank, 300)],
      );
      expect(Payments.label(split), 'Card + Cash');
      expect(Payments.label(bank), 'Bank');
      expect(Payments.paidBy(split, card), 600);
      expect(Payments.nonCash(split), 600);
      final t = Payments.totals([split, bank, sale('3', 200)]);
      expect(t, {cash: 600.0, card: 600.0, PaymentMethod.bank: 300.0});
    });
  });

  group('round trips', () {
    test('SalePayment keeps its reference; an unknown method is dropped', () {
      const p = SalePayment(jazz, 250, reference: 'TX9');
      expect(SalePayment.fromMap(p.toMap())!.reference, 'TX9');
      expect(
        const SalePayment(cash, 5).toMap().containsKey('reference'),
        false,
      );
      final list = SalePayment.listFrom([
        p.toMap(),
        {'method': 'crypto', 'amount': 1},
        'junk',
      ]);
      expect(list.single.method, jazz);
      expect(SalePayment.listFrom(null), isEmpty);
    });

    test('a sale keeps its payments', () {
      final s = sale(
        '1',
        900,
        payments: const [
          SalePayment(card, 500, reference: '4242'),
          SalePayment(cash, 400),
        ],
      );
      final back = SaleModel.fromMap(s.toMap());
      expect(back.payments.length, 2);
      expect(back.payments.first.reference, '4242');
      expect(back.payments.last.amount, 400);
    });

    test('a khata payment keeps its method; old ones were cash', () {
      final p = CreditPaymentModel(
        id: 'p',
        customerId: 'c',
        amount: 100,
        date: at(10),
        method: easy,
        reference: 'EP1',
      );
      final back = CreditPaymentModel.fromMap(p.toMap());
      expect(back.method, easy);
      expect(back.reference, 'EP1');
      expect(CreditPaymentModel.fromMap({'id': 'x', 'amount': 5}).method, cash);
    });

    test('settings: all methods on by default, the choice is kept', () {
      final fresh = ShopSettingsModel.fromMap({});
      expect(fresh.paymentMethods, ShopSettingsModel.allPaymentMethods);
      final cashOnly = fresh.copyWith(paymentMethods: const []);
      expect(ShopSettingsModel.fromMap(cashOnly.toMap()).paymentMethods, []);
      final some = fresh.copyWith(paymentMethods: const ['jazzcash']);
      expect(ShopSettingsModel.fromMap(some.toMap()).paymentMethods, [
        'jazzcash',
      ]);
    });

    test('a day close keeps what was paid other ways', () {
      final c = DayCloseModel(
        id: '2026-12-25',
        openingCash: 0,
        expensesFromDrawer: true,
        sales: 1,
        sold: 1000,
        onCredit: 0,
        paymentsReceived: 0,
        cashRefunds: 0,
        expenses: 0,
        otherMethods: const {'jazzcash': 600},
        nonCashSales: 600,
        expected: 400,
        counted: 400,
        floatLeft: 0,
        closedById: 'owner',
        closedBy: 'Owner',
        closedAt: at(22),
      );
      final back = DayCloseModel.fromMap(c.toMap());
      expect(back.otherMethods, {'jazzcash': 600.0});
      expect(back.nonCashSales, 600);
      // Closes from before payment methods.
      final old = c.toMap()
        ..remove('otherMethods')
        ..remove('nonCashSales');
      expect(DayCloseModel.fromMap(old).otherMethods, isEmpty);
      expect(DayCloseModel.fromMap(old).nonCashSales, 0);
    });
  });

  group('receipt lines', () {
    test('old sales print as before', () {
      expect(
        Payments.receiptLines(
          payments: const [],
          cash: 1000,
          change: 360,
          credit: 0,
          money: money,
        ),
        [('Cash', 'Rs 1000'), ('Change', 'Rs 360')],
      );
      expect(
        Payments.receiptLines(
          payments: const [],
          cash: 300,
          change: 0,
          credit: 200,
          money: money,
        ),
        [('Paid', 'Rs 300'), ('On credit', 'Rs 200')],
      );
    });

    test('a split shows each method, its reference, cash and change', () {
      expect(
        Payments.receiptLines(
          payments: const [
            SalePayment(jazz, 500, reference: 'TX1'),
            SalePayment(cash, 140),
          ],
          cash: 200,
          change: 60,
          credit: 0,
          money: money,
        ),
        [
          ('JazzCash', 'Rs 500'),
          ('  Ref', 'TX1'),
          ('Cash', 'Rs 200'),
          ('Change', 'Rs 60'),
        ],
      );
    });

    test('card with the rest on credit has no cash line', () {
      expect(
        Payments.receiptLines(
          payments: const [SalePayment(card, 400)],
          cash: 0,
          change: 0,
          credit: 240,
          money: money,
        ),
        [('Card', 'Rs 400'), ('On credit', 'Rs 240')],
      );
    });
  });

  group('the drawer counts cash only', () {
    final sales = [
      sale('1', 1000), // old sale: cash
      sale(
        '2',
        800,
        by: 'sana',
        payments: const [SalePayment(jazz, 500), SalePayment(cash, 300)],
      ),
      sale(
        '3',
        600,
        by: 'sana',
        credit: 100,
        payments: const [SalePayment(card, 500)],
      ),
    ];
    final payments = [
      CreditPaymentModel(
        id: 'p1',
        customerId: 'c',
        amount: 200,
        cashierId: 'sana',
        date: at(15),
        method: easy,
      ),
      CreditPaymentModel(id: 'p2', customerId: 'c', amount: 50, date: at(16)),
    ];

    test('close the day', () {
      final f = DayClosing.figures(
        DateTime(2026, 12, 25),
        sales: sales,
        payments: payments,
        nameOf: (id) => id,
      );
      expect(f.sold, 2400);
      expect(f.nonCashSales, 1000);
      expect(f.cashFromSales, 2400 - 100 - 1000);
      expect(f.nonCashPayments, 200);
      expect(f.cashPaymentsReceived, 50);
      expect(f.moneyIn, 1300 + 50);
      expect(f.otherMethods, {card: 500.0, jazz: 500.0, easy: 200.0});
      final sana = f.people.firstWhere((p) => p.personId == 'sana');
      expect(sana.nonCash, 1200);
      expect(sana.moneyIn, 300);
      expect(f.people.fold<double>(0, (a, p) => a + p.moneyIn), f.moneyIn);
    });

    test('a shift', () {
      final shift = ShiftModel(
        id: 's',
        personId: 'sana',
        name: 'Sana',
        clockIn: at(9),
        clockOut: at(18),
      );
      final sum = Shifts.summary(shift, sales: sales, payments: payments);
      expect(sum.cashTaken, 300);
      expect(sum.nonCashSales, 1000);
      expect(sum.nonCashPayments, 200);
      expect(sum.otherWays, 1200);
      expect(sum.moneyIn, 300);
    });
  });

  test('the khata ledger says how a payment was made', () {
    final entries = Khata.ledger(
      'c',
      sales: const [],
      returns: const [],
      payments: [
        CreditPaymentModel(
          id: 'p',
          customerId: 'c',
          amount: 100,
          date: at(10),
          method: jazz,
          reference: 'TX7',
          note: 'Thanks',
        ),
      ],
    );
    expect(entries.single.note, 'JazzCash TX7 · Thanks');
  });
}
