import 'package:ad_shop_pos/data/models/audit_entry_model.dart';
import 'package:ad_shop_pos/data/models/sale_model.dart';
import 'package:ad_shop_pos/data/models/shift_model.dart';
import 'package:ad_shop_pos/data/models/shop_settings_model.dart';
import 'package:ad_shop_pos/data/services/customer_history.dart';
import 'package:ad_shop_pos/data/services/day_closing.dart';
import 'package:ad_shop_pos/data/services/khata.dart';
import 'package:ad_shop_pos/data/services/loyalty.dart';
import 'package:ad_shop_pos/data/services/shifts.dart';
import 'package:ad_shop_pos/data/services/staff_report.dart';
import 'package:ad_shop_pos/modules/audit/audit_log_page.dart';
import 'package:ad_shop_pos/modules/sales/sales_controller.dart';
import 'package:flutter_test/flutter_test.dart';

final day = DateTime(2026, 12, 20);

SaleModel sale(
  String id,
  double total, {
  String customer = 'ali',
  double credit = 0,
  int earned = 0,
  int used = 0,
  bool voided = false,
}) {
  final s = SaleModel(
    id: id,
    invoiceNumber: 'INV-$id',
    items: const [],
    subtotal: total,
    checkoutDiscount: 0,
    checkoutDiscountIsPercent: false,
    total: total,
    cash: total - credit,
    change: 0,
    credit: credit,
    customerId: customer,
    cashierId: 'bilal',
    pointsEarned: earned,
    pointsRedeemed: used,
    pointsValue: used.toDouble(),
    date: day.add(const Duration(hours: 12)),
  );
  return voided
      ? s.copyWith(
          voidedAt: day.add(const Duration(hours: 13)),
          voidedBy: 'Owner',
          voidReason: 'Rung up twice',
        )
      : s;
}

void main() {
  final kept = sale('1', 1000, credit: 400, earned: 10);
  final gone = sale('2', 2000, credit: 2000, earned: 20, voided: true);
  final sales = [kept, gone];

  group('a voided sale', () {
    test('owes nothing on the khata', () {
      final b = Khata.balances(sales: sales, returns: [], payments: []);
      expect(b['ali'], 400);
      final ledger = Khata.ledger(
        'ali',
        sales: sales,
        returns: [],
        payments: [],
      );
      expect(ledger, hasLength(1));
    });

    test('earns no points', () {
      expect(Loyalty.balanceFor('ali', sales: sales).earned, 10);
    });

    test('is left out of the day, the shift and the staff report', () {
      final f = DayClosing.figures(day, sales: sales, nameOf: (_) => 'Bilal');
      expect(f.sales, 1);
      expect(f.sold, 1000);
      expect(f.onCredit, 400);

      final shift = ShiftModel(
        id: 'sh',
        personId: 'bilal',
        name: 'Bilal',
        clockIn: day.add(const Duration(hours: 9)),
        clockOut: day.add(const Duration(hours: 18)),
      );
      final sum = Shifts.summary(shift, sales: sales);
      expect(sum.sales, 1);
      expect(sum.sold, 1000);

      final lines = StaffReport.build(
        sales: sales,
        returns: const [],
        allSales: sales,
        shifts: const [],
        start: day,
        end: day,
        nameOf: (_) => 'Bilal',
      );
      expect(lines.single.sales, 1);
      expect(lines.single.sold, 1000);
    });

    test('is left out of the customer\'s purchases', () {
      expect(CustomerHistory.purchases('ali', sales).map((s) => s.id), ['1']);
    });
  });

  test('void and edit details survive saving', () {
    final s = gone.copyWith(note: 'call back', editedAt: day);
    final back = SaleModel.fromMap(s.toMap());
    expect(back.isVoided, isTrue);
    expect(back.voidedBy, 'Owner');
    expect(back.voidReason, 'Rung up twice');
    expect(back.note, 'call back');
    expect(back.editedAt, day);
    expect(back.credit, 2000);
    expect(back.pointsEarned, 20);
    expect(back.total, 2000);

    // Older sales have none of it.
    final old = SaleModel.fromMap(kept.toMap()..remove('voidedAt'));
    expect(old.isVoided, isFalse);
    expect(old.note, '');
  });

  group('changing the customer', () {
    test('is blocked when it would move credit or spent points', () {
      expect(SalesController.whyCantChangeCustomer(sale('a', 500)), isNull);
      expect(
        SalesController.whyCantChangeCustomer(sale('b', 500, credit: 100)),
        isNotNull,
      );
      expect(
        SalesController.whyCantChangeCustomer(sale('c', 500, used: 100)),
        isNotNull,
      );
      expect(SalesController.whyCantChangeCustomer(gone), isNotNull);
    });

    test('moves the points the sale earned', () {
      final s = ShopSettingsModel(loyaltyEnabled: true);
      int after(SaleModel x, String c, {bool on = true}) =>
          SalesController.pointsAfterCustomerChange(
            x,
            c,
            loyaltyOn: on,
            settings: s,
          );
      expect(after(sale('a', 1000, earned: 10), 'sara'), 10);
      expect(after(sale('a', 1000, earned: 10), ''), 0);
      // A walk-in sale given a customer earns now, if points are on.
      expect(after(sale('a', 1000, customer: ''), 'sara'), 10);
      expect(after(sale('a', 1000, customer: ''), 'sara', on: false), 0);
    });
  });

  group('activity log', () {
    test('entries survive saving', () {
      final e = AuditEntryModel(
        id: 'e1',
        at: day,
        action: AuditAction.saleVoided,
        personId: 'bilal',
        personName: 'Bilal',
        approvedBy: 'Owner',
        summary: 'INV-2 · Rs 2,000 · Rung up twice',
        refId: '2',
        amount: 2000,
      );
      final back = AuditEntryModel.fromMap(e.toMap())!;
      expect(back.action, AuditAction.saleVoided);
      expect(back.approvedBy, 'Owner');
      expect(back.at, day);
      expect(back.amount, 2000);
      expect(back.summary, e.summary);
    });

    test('an action from a newer app is skipped', () {
      expect(
        AuditEntryModel.fromMap({
          'id': 'x',
          'at': day.toIso8601String(),
          'action': 'somethingNew',
        }),
        isNull,
      );
    });

    test('every action falls under exactly one filter', () {
      final named = AuditFilter.values.where((f) => f != AuditFilter.all);
      for (final a in AuditAction.values) {
        expect(named.where((f) => f.matches(a)), hasLength(1), reason: a.name);
        expect(AuditFilter.all.matches(a), isTrue);
      }
    });
  });
}
