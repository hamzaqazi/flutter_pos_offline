import 'package:ad_shop_pos/app/utils/launcher.dart';
import 'package:ad_shop_pos/data/models/credit_payment_model.dart';
import 'package:ad_shop_pos/data/models/return_model.dart';
import 'package:ad_shop_pos/data/models/sale_model.dart';
import 'package:ad_shop_pos/data/services/khata.dart';
import 'package:ad_shop_pos/modules/sales/sales_controller.dart';
import 'package:flutter_test/flutter_test.dart';

SaleModel sale(
  String id,
  double total, {
  double credit = 0,
  String customer = 'c1',
  int day = 1,
}) => SaleModel(
  id: id,
  invoiceNumber: 'INV-$id',
  items: const [],
  subtotal: total,
  total: total,
  cash: total - credit,
  change: 0,
  credit: credit,
  customerId: customer,
  date: DateTime(2026, 12, day),
);

CreditPaymentModel pay(String id, double amount, {int day = 1}) =>
    CreditPaymentModel(
      id: id,
      customerId: 'c1',
      amount: amount,
      date: DateTime(2026, 12, day, 12),
    );

ReturnModel ret(String saleId, double refund, double credit, {int day = 1}) =>
    ReturnModel(
      id: 'r-$saleId',
      saleId: saleId,
      items: const [],
      refundAmount: refund,
      refundProfit: 0,
      creditApplied: credit,
      date: DateTime(2026, 12, day, 18),
    );

void main() {
  test('balance adds credit sales and takes off payments and returns', () {
    final sales = [
      sale('1', 1000, credit: 1000, day: 1),
      sale('2', 500, credit: 200, day: 3),
      sale('3', 300, day: 4), // paid in full: no effect
      sale('4', 900, credit: 900, customer: 'c2', day: 2),
    ];
    final payments = [pay('p1', 400, day: 5)];
    final returns = [ret('2', 150, 150, day: 6)];

    expect(
      Khata.balanceOf('c1', sales: sales, returns: returns, payments: payments),
      closeTo(650, 1e-9),
    );
    expect(Khata.balances(sales: sales, returns: returns, payments: payments), {
      'c1': closeTo(650, 1e-9),
      'c2': closeTo(900, 1e-9),
    });

    final ledger = Khata.ledger(
      'c1',
      sales: sales,
      returns: returns,
      payments: payments,
    );
    expect(ledger.map((e) => e.kind), [
      KhataKind.creditSale,
      KhataKind.creditSale,
      KhataKind.payment,
      KhataKind.returnCredit,
    ]);
    expect(ledger.map((e) => e.balanceAfter), [1000, 1200, 800, 650]);
    expect(ledger.last.invoiceNumber, 'INV-2');
  });

  test('settled customers are left out of the balances', () {
    final sales = [sale('1', 500, credit: 500)];
    final payments = [pay('p1', 500, day: 2)];
    expect(
      Khata.balances(sales: sales, returns: const [], payments: payments),
      isEmpty,
    );
    expect(
      Khata.balanceOf(
        'c1',
        sales: sales,
        returns: const [],
        payments: payments,
      ),
      0,
    );
  });

  test('a cash refund does not change the balance', () {
    final sales = [sale('1', 500, credit: 500), sale('2', 300)];
    final returns = [ret('2', 300, 0)];
    expect(
      Khata.balanceOf('c1', sales: sales, returns: returns, payments: const []),
      500,
    );
  });

  test('refunds come off the balance first, up to what is owed', () {
    expect(Khata.creditForRefund(300, 1000), 300);
    expect(Khata.creditForRefund(300, 120), 120);
    expect(Khata.creditForRefund(300, 0), 0);
    expect(Khata.creditForRefund(0, 500), 0);
  });

  test('walk-in sales never count towards anyone', () {
    final sales = [sale('1', 500, credit: 500, customer: '')];
    expect(
      Khata.balances(sales: sales, returns: const [], payments: const []),
      isEmpty,
    );
    expect(
      Khata.ledger('', sales: sales, returns: const [], payments: const []),
      isEmpty,
    );
  });

  test('credit survives a save and load', () {
    final s = sale('1', 800, credit: 300);
    final back = SaleModel.fromMap(s.toMap());
    expect(back.credit, 300);
    expect(back.paidNow, 500);
    expect(back.isCredit, isTrue);
    // Sales saved before credit existed load as fully paid.
    final legacy = s.toMap()..remove('credit');
    expect(SaleModel.fromMap(legacy).credit, 0);

    final r = ReturnModel.fromMap(ret('1', 200, 150).toMap());
    expect(r.creditApplied, 150);
    expect(r.cashRefund, 50);

    final p = CreditPaymentModel.fromMap(pay('p1', 250).toMap());
    expect(p.amount, 250);
    expect(p.customerId, 'c1');
  });

  test('phone numbers are turned into WhatsApp numbers', () {
    expect(Launcher.whatsAppNumber('0300-1234567'), '923001234567');
    expect(Launcher.whatsAppNumber('+92 300 1234567'), '923001234567');
    expect(Launcher.whatsAppNumber('3001234567'), '923001234567');
    expect(Launcher.whatsAppNumber('0092 300 1234567'), '923001234567');
    expect(Launcher.whatsAppNumber('12345'), '');
    expect(Launcher.whatsAppNumber(''), '');
  });

  test('credit sales need Premium and a named customer', () {
    double allowed(double c, {String who = 'c1', bool premium = true}) =>
        SalesController.allowedCredit(
          c,
          total: 1000,
          customerId: who,
          premium: premium,
        );

    expect(allowed(400), 400);
    expect(allowed(400, premium: false), 0); // free plan: no new credit
    expect(allowed(400, who: ''), 0); // walk-in customer
    expect(allowed(1500), 1000); // never more than the bill
    expect(allowed(-50), 0);
  });
}
