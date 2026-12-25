import 'dart:io';

import 'package:ad_shop_pos/data/models/credit_payment_model.dart';
import 'package:ad_shop_pos/data/models/sale_model.dart';
import 'package:ad_shop_pos/data/models/shift_model.dart';
import 'package:ad_shop_pos/data/services/shifts.dart';
import 'package:ad_shop_pos/modules/staff/shifts_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive_flutter/hive_flutter.dart';

SaleModel sale(
  String id,
  double total,
  DateTime at, {
  String by = 'bilal',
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

void main() {
  final shift = ShiftModel(
    id: 's1',
    personId: 'bilal',
    name: 'Bilal',
    clockIn: at(9),
    clockOut: at(17, 30),
  );

  test('a shift counts only its own person\'s sales, within its times', () {
    final sales = [
      sale('1', 1000, at(10)),
      sale('2', 500, at(12), credit: 200),
      sale('3', 700, at(8, 59)), // before clock-in
      sale('4', 900, at(17, 31)), // after clock-out
      sale('5', 400, at(11), by: 'sana'), // someone else
    ];
    final payments = [
      CreditPaymentModel(
        id: 'p1',
        customerId: 'c',
        amount: 300,
        cashierId: 'bilal',
        date: at(15),
      ),
    ];
    final sum = Shifts.summary(shift, sales: sales, payments: payments);
    expect(sum.sales, 2);
    expect(sum.sold, 1500);
    expect(sum.onCredit, 200);
    expect(sum.cashTaken, 1300);
    expect(sum.paymentsReceived, 300);
    expect(sum.moneyIn, 1600);
  });

  test('the owner\'s sales are the ones with no cashier', () {
    final owner = ShiftModel(
      id: 's2',
      personId: 'owner',
      name: 'Owner',
      clockIn: at(9),
    );
    final sales = [sale('1', 1000, at(10), by: ''), sale('2', 50, at(10))];
    final sum = Shifts.summary(owner, sales: sales, now: at(12));
    expect(sum.sales, 1);
    expect(sum.sold, 1000);
  });

  test('an open shift runs until now', () {
    final open = ShiftModel(
      id: 's3',
      personId: 'bilal',
      name: 'Bilal',
      clockIn: at(9),
    );
    expect(open.length(at(12, 15)), const Duration(hours: 3, minutes: 15));
    expect(Shifts.hours(open.length(at(12, 15))), '3h 15m');
    expect(Shifts.hours(const Duration(minutes: 45)), '45m');
  });

  test('hours add up per person, most first', () {
    final shifts = [
      shift,
      ShiftModel(
        id: 's4',
        personId: 'bilal',
        name: 'Bilal',
        clockIn: at(9, 0, 26),
        clockOut: at(13, 0, 26),
      ),
      ShiftModel(
        id: 's5',
        personId: 'sana',
        name: 'Sana',
        clockIn: at(10, 0, 26),
        clockOut: at(12, 0, 26),
      ),
    ];
    final t = Shifts.totals(shifts);
    expect(t.first.name, 'Bilal');
    expect(t.first.worked, const Duration(hours: 12, minutes: 30));
    expect(t.first.shifts, 2);
    expect(t.last.worked, const Duration(hours: 2));
  });

  test('weeks start on Monday', () {
    // 25 Dec 2026 is a Friday.
    expect(Shifts.weekStart(at(15)), DateTime(2026, 12, 21));
    expect(
      Shifts.weekStart(DateTime(2026, 12, 21, 0, 1)),
      DateTime(2026, 12, 21),
    );
    expect(
      Shifts.weekStart(DateTime(2026, 12, 27, 23)),
      DateTime(2026, 12, 21),
    );
  });

  test('a shift survives a save and load', () {
    final back = ShiftModel.fromMap(shift.copyWith(edited: true).toMap());
    expect(back.personId, 'bilal');
    expect(back.clockIn, at(9));
    expect(back.clockOut, at(17, 30));
    expect(back.edited, isTrue);
    final open = ShiftModel.fromMap(
      shift.copyWith(clearClockOut: true).toMap(),
    );
    expect(open.isOpen, isTrue);
  });

  group('clocking in and out', () {
    late Directory dir;
    late ShiftsController ctl;

    setUpAll(() async {
      dir = await Directory.systemTemp.createTemp('shifts_test');
      Hive.init(dir.path);
      await Hive.openBox('settings');
      await Hive.openBox('shifts');
    });

    setUp(() async {
      await Hive.box('shifts').clear();
      ctl = Get.put(ShiftsController());
    });

    tearDown(Get.reset);

    tearDownAll(() async {
      await Hive.deleteFromDisk();
      await dir.delete(recursive: true);
    });

    test('clocking in twice keeps one open shift', () {
      final a = ctl.clockIn('bilal', 'Bilal');
      final b = ctl.clockIn('bilal', 'Bilal');
      expect(b.id, a.id);
      expect(ctl.shifts.length, 1);
      expect(ctl.onShift.single.personId, 'bilal');
    });

    test('clocking out closes the shift and keeps it after a reload', () {
      ctl.clockIn('bilal', 'Bilal');
      final done = ctl.clockOut('bilal');
      expect(done, isNotNull);
      expect(done!.isOpen, isFalse);
      expect(ctl.openShiftOf('bilal'), isNull);
      expect(ctl.clockOut('bilal'), isNull); // nothing left to close

      ctl.load();
      expect(ctl.shifts.single.clockOut, isNotNull);
    });

    test('a corrected shift is marked edited; deleting removes it', () {
      final s = ctl.clockIn('sana', 'Sana');
      ctl.updateShift(
        s.copyWith(clockOut: s.clockIn.add(const Duration(hours: 8))),
      );
      expect(ctl.shifts.single.edited, isTrue);
      expect(ctl.shifts.single.length(), const Duration(hours: 8));

      ctl.deleteShift(s.id);
      expect(ctl.shifts, isEmpty);
      expect(Hive.box('shifts').isEmpty, isTrue);
    });
  });
}
