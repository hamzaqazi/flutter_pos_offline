import 'package:ad_shop_pos/data/models/credit_payment_model.dart';
import 'package:ad_shop_pos/data/models/day_close_model.dart';
import 'package:ad_shop_pos/data/models/expense_model.dart';
import 'package:ad_shop_pos/data/models/return_model.dart';
import 'package:ad_shop_pos/data/models/sale_model.dart';
import 'package:ad_shop_pos/data/models/shift_model.dart';
import 'package:ad_shop_pos/data/services/day_closing.dart';
import 'package:flutter_test/flutter_test.dart';

SaleModel sale(
  String id,
  double total,
  DateTime at, {
  String by = '',
  double credit = 0,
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
  date: at,
);

DateTime at(int h, [int m = 0, int day = 25]) => DateTime(2026, 12, day, h, m);

String nameOf(String id) => id == 'owner' ? 'Owner' : id;

DayCloseModel close(String id, {double floatLeft = 0}) => DayCloseModel(
  id: id,
  openingCash: 0,
  expensesFromDrawer: true,
  sales: 0,
  sold: 0,
  onCredit: 0,
  paymentsReceived: 0,
  cashRefunds: 0,
  expenses: 0,
  expected: 0,
  counted: floatLeft,
  floatLeft: floatLeft,
  closedById: 'owner',
  closedBy: 'Owner',
  closedAt: DateTime(2026, 12, 24, 22),
);

void main() {
  final day = DateTime(2026, 12, 25);

  group('day figures', () {
    final sales = [
      sale('1', 1000, at(0, 0)), // exactly midnight counts
      sale('2', 500, at(12), by: 'sana', credit: 200),
      sale('3', 800, at(20), by: 'bilal'),
      sale('4', 9999, at(23, 59, 24)), // the day before
      sale('5', 9999, at(0, 0, 26)), // the day after
    ];
    final payments = [
      CreditPaymentModel(
        id: 'p1',
        customerId: 'c',
        amount: 300,
        cashierId: 'sana',
        date: at(15),
      ),
    ];
    final returns = [
      ReturnModel(
        id: 'r1',
        saleId: '1',
        items: const [],
        refundAmount: 250,
        refundProfit: 50,
        creditApplied: 100, // 150 back in cash
        date: at(16),
      ),
    ];
    final expenses = [
      ExpenseModel(
        id: 'e1',
        amount: 400,
        category: 'Tea',
        description: '',
        date: day, // expenses are often dated at midnight
      ),
      ExpenseModel(
        id: 'e2',
        amount: 777,
        category: 'Rent',
        description: '',
        date: at(10, 0, 24),
      ),
    ];
    final f = DayClosing.figures(
      day,
      sales: sales,
      payments: payments,
      returns: returns,
      expenses: expenses,
      nameOf: nameOf,
    );

    test('counts the whole calendar day across everyone', () {
      expect(f.sales, 3);
      expect(f.sold, 2300);
      expect(f.onCredit, 200);
      expect(f.cashFromSales, 2100);
      expect(f.paymentsReceived, 300);
      expect(f.refunds, 250);
      expect(f.cashRefunds, 150);
      expect(f.expenses, 400);
      // 2100 + 300 - 150
      expect(f.moneyIn, 2250);
    });

    test('expected drawer: opening plus money in, less drawer expenses', () {
      expect(f.expected(1000, expensesFromDrawer: true), 2850);
      expect(f.expected(1000, expensesFromDrawer: false), 3250);
    });

    test('people add up to the day', () {
      final byId = {for (final p in f.people) p.personId: p};
      expect(byId.keys.toSet(), {'owner', 'sana', 'bilal'});
      expect(byId['owner']!.moneyIn, 1000 - 150);
      expect(byId['sana']!.moneyIn, 300 + 300);
      expect(byId['bilal']!.moneyIn, 800);
      expect(f.people.fold<double>(0, (a, p) => a + p.moneyIn), f.moneyIn);
      // Most money in first.
      expect(f.people.first.personId, 'owner');
    });
  });

  group('opening cash', () {
    final closings = [
      close('2026-12-20', floatLeft: 500),
      close('2026-12-23', floatLeft: 2000),
      close('2026-12-25', floatLeft: 9999), // the same day: not "before"
    ];

    test('carries what the last close before the day left in the drawer', () {
      expect(DayClosing.previousBefore(day, closings)!.id, '2026-12-23');
      expect(DayClosing.openingFor(day, closings: closings), 2000);
    });

    test('falls back to the first clock-in\'s starting cash, then 0', () {
      final shifts = [
        ShiftModel(
          id: 'b',
          personId: 'bilal',
          name: 'Bilal',
          clockIn: at(13),
          openingCash: 800,
        ),
        ShiftModel(
          id: 'a',
          personId: 'sana',
          name: 'Sana',
          clockIn: at(9),
          openingCash: 1500,
        ),
        ShiftModel(
          id: 'z',
          personId: 'sana',
          name: 'Sana',
          clockIn: at(9, 0, 24),
          openingCash: 50,
        ),
      ];
      expect(DayClosing.openingFor(day, closings: [], shifts: shifts), 1500);
      expect(DayClosing.openingFor(day, closings: []), 0);
    });
  });

  test('a close keeps its numbers through save and load', () {
    final c = DayCloseModel(
      id: DayCloseModel.idFor(day),
      openingCash: 1000,
      expensesFromDrawer: false,
      sales: 3,
      sold: 2300,
      onCredit: 200,
      paymentsReceived: 300,
      cashRefunds: 150,
      expenses: 400,
      expected: 3250,
      counted: 3050,
      floatLeft: 1000,
      note: 'Rs 200 short, Sana to check',
      closedById: 'sana',
      closedBy: 'Sana',
      closedAt: at(22),
    );
    final back = DayCloseModel.fromMap(c.toMap());
    expect(back.id, '2026-12-25');
    expect(back.day, day);
    expect(back.difference, -200);
    expect(back.takenOut, 2050);
    expect(back.expensesFromDrawer, isFalse);
    expect(back.note, c.note);
    expect(back.closedBy, 'Sana');
    expect(back.closedAt, c.closedAt);
  });

  test('ids sort as dates, with padding', () {
    expect(DayCloseModel.idFor(DateTime(2026, 3, 7)), '2026-03-07');
    expect(
      DayCloseModel.idFor(
        DateTime(2026, 3, 7),
      ).compareTo(DayCloseModel.idFor(DateTime(2026, 12, 1))),
      lessThan(0),
    );
  });

  group('Home reminder', () {
    final busy = DayClosing.figures(
      day,
      sales: [sale('1', 100, at(10))],
      nameOf: nameOf,
    );
    final quiet = DayClosing.figures(day, sales: const [], nameOf: nameOf);

    test('today, only in the evening, only with takings, only unclosed', () {
      bool ask(DateTime now, {bool closed = false, DayFigures? f}) =>
          DayClosing.needsClosing(day, now, closed: closed, figures: f ?? busy);
      expect(ask(at(17, 59)), isFalse);
      expect(ask(at(18)), isTrue);
      expect(ask(at(18), closed: true), isFalse);
      expect(ask(at(21), f: quiet), isFalse);
    });

    test('yesterday, only for a shop that closes its days', () {
      final next = at(9, 0, 26);
      expect(
        DayClosing.needsClosing(day, next, closed: false, figures: busy),
        isFalse,
      );
      expect(
        DayClosing.needsClosing(
          day,
          next,
          closed: false,
          figures: busy,
          closedBefore: true,
        ),
        isTrue,
      );
    });
  });

  test('a day\'s shifts include one that ran past midnight into it', () {
    final shifts = [
      ShiftModel(
        id: 'night',
        personId: 'x',
        name: 'X',
        clockIn: at(22, 0, 24),
        clockOut: at(2),
      ),
      ShiftModel(
        id: 'day',
        personId: 'y',
        name: 'Y',
        clockIn: at(9),
        clockOut: at(17),
      ),
      ShiftModel(
        id: 'old',
        personId: 'z',
        name: 'Z',
        clockIn: at(9, 0, 24),
        clockOut: at(17, 0, 24),
      ),
    ];
    expect(DayClosing.shiftsOn(day, shifts, now: at(23)).map((s) => s.id), [
      'night',
      'day',
    ]);
  });
}
