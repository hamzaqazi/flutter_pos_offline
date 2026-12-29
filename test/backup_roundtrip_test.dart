import 'dart:convert';
import 'dart:io';

import 'package:ad_shop_pos/data/models/cart_item_model.dart';
import 'package:ad_shop_pos/data/models/credit_payment_model.dart';
import 'package:ad_shop_pos/data/models/customer_model.dart';
import 'package:ad_shop_pos/data/models/audit_entry_model.dart';
import 'package:ad_shop_pos/data/models/day_close_model.dart';
import 'package:ad_shop_pos/data/models/product_model.dart';
import 'package:ad_shop_pos/data/models/return_model.dart';
import 'package:ad_shop_pos/data/models/sale_model.dart';
import 'package:ad_shop_pos/data/models/shift_model.dart';
import 'package:ad_shop_pos/data/models/staff_model.dart';
import 'package:ad_shop_pos/data/models/supplier_model.dart';
import 'package:ad_shop_pos/data/models/payment_model.dart';
import 'package:ad_shop_pos/data/services/auto_backup_service.dart';
import 'package:ad_shop_pos/data/services/import_service.dart';
import 'package:ad_shop_pos/data/services/product_image_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';

/// A backup taken on one phone and restored on another brings back the
/// khata, staff, shifts, drawer counts and day closes exactly.
///
/// Builds the backup in memory and restores it into local test storage: no
/// file is written to the backups folder and nothing is uploaded.
void main() {
  late Directory dir;
  const boxes = [
    'settings',
    'products',
    'sales',
    'expenses',
    'returns',
    'customers',
    'credit_payments',
    'shifts',
    'day_closings',
    'audit_log',
    'staff',
    'categories',
    'suppliers',
    'purchases',
    'supplier_payments',
  ];

  setUpAll(() async {
    dir = await Directory.systemTemp.createTemp('backup_roundtrip');
    Hive.init(dir.path);
    for (final b in boxes) {
      await Hive.openBox(b);
    }
    ProductImageService.docsPathForTest = dir.path;
  });

  tearDownAll(() async {
    ProductImageService.docsPathForTest = null;
    await Hive.deleteFromDisk();
    await dir.delete(recursive: true);
  });

  final day = DateTime(2026, 12, 20);
  final tea = CartItemModel(
    product: ProductModel(
      id: 'p1',
      name: 'Green tea',
      category: 'Tea',
      price: 500,
      purchasePrice: 300,
      stock: 0,
    ),
    quantity: 2,
  );
  final sale = SaleModel(
    id: 's1',
    invoiceNumber: 'INV-0042',
    items: [tea],
    subtotal: 1000,
    checkoutDiscount: 50,
    taxAmount: 0,
    total: 950,
    cash: 450,
    change: 0,
    credit: 500,
    discount: 50,
    profit: 350,
    profitExcludesInclusiveTax: true,
    customerId: 'c1',
    cashierId: 'bilal',
    date: day.add(const Duration(hours: 10)),
  );
  final refund = ReturnModel(
    id: 'r1',
    saleId: 's1',
    items: [
      ReturnItemModel(
        productId: 'p1',
        name: 'Green tea',
        price: 500,
        purchasePrice: 300,
        originalQty: 2,
        returnQty: 1,
        refundPerUnit: 475,
        profitPerUnit: 175,
      ),
    ],
    refundAmount: 475,
    refundProfit: 175,
    creditApplied: 300,
    cashierId: 'sana',
    date: day.add(const Duration(hours: 12)),
  );
  final payment = CreditPaymentModel(
    id: 'pay1',
    customerId: 'c1',
    amount: 100,
    note: 'part',
    cashierId: 'bilal',
    date: day.add(const Duration(hours: 15)),
  );
  final closed = ShiftModel(
    id: 'sh1',
    personId: 'bilal',
    name: 'Bilal',
    clockIn: day.add(const Duration(hours: 9)),
    clockOut: day.add(const Duration(hours: 17, minutes: 30)),
    edited: true,
    openingCash: 2000,
    countedCash: 2350,
  );
  final open = ShiftModel(
    id: 'sh2',
    personId: 'owner',
    name: 'Owner',
    clockIn: day.add(const Duration(days: 1, hours: 8)),
  );

  test('khata, staff, shifts and drawer counts survive', () async {
    // ── Phone A ──
    final settings = Hive.box('settings');
    await settings.put('lastInvoiceNumber', 42);
    await settings.put('license_pinHash', 'owner-pin-hash');
    await Hive.box('products').put('p1', {
      'id': 'p1',
      'name': 'Green tea',
      'category': 'Tea',
      'price': 500.0,
      'purchasePrice': 300.0,
      'stock': 8,
    });
    await Hive.box('sales').put(sale.id, sale.toMap());
    await Hive.box('returns').put(refund.id, refund.toMap());
    await Hive.box('customers').put(
      'c1',
      CustomerModel(id: 'c1', name: 'Ali', phone: '0300-1234567').toMap(),
    );
    await Hive.box('credit_payments').put(payment.id, payment.toMap());
    await Hive.box('staff').put(
      'bilal',
      StaffModel(
        id: 'bilal',
        name: 'Bilal',
        role: 'Cashier',
        pinHash: 'staff-pin-hash',
      ).toMap(),
    );
    await Hive.box('shifts').put(closed.id, closed.toMap());
    await Hive.box('shifts').put(open.id, open.toMap());
    final dayClose = DayCloseModel(
      id: DayCloseModel.idFor(day),
      openingCash: 2000,
      expensesFromDrawer: true,
      sales: 1,
      sold: 950,
      onCredit: 500,
      paymentsReceived: 100,
      cashRefunds: 175,
      expenses: 0,
      expected: 2375,
      counted: 2350,
      floatLeft: 1500,
      note: 'short 25',
      closedById: 'bilal',
      closedBy: 'Bilal',
      closedAt: day.add(const Duration(hours: 22)),
    );
    await Hive.box('day_closings').put(dayClose.id, dayClose.toMap());
    await Hive.box('suppliers').put(
      'sup1',
      SupplierModel(id: 'sup1', name: 'Khan Traders', phone: '0300').toMap(),
    );
    await Hive.box('purchases').put(
      'pu1',
      PurchaseModel(
        id: 'pu1',
        supplierId: 'sup1',
        items: const [
          PurchaseItemModel(
            productId: 'p1',
            name: 'Green tea',
            quantity: 10,
            unitCost: 320,
            costBefore: 300,
            costAfter: 310,
          ),
        ],
        total: 3200,
        billNumber: 'KT-77',
        date: day.add(const Duration(hours: 11)),
      ).toMap(),
    );
    await Hive.box('supplier_payments').put(
      'sp1',
      SupplierPaymentModel(
        id: 'sp1',
        supplierId: 'sup1',
        amount: 1200,
        method: PaymentMethod.jazzcash,
        reference: 'TX9',
        fromDrawer: false,
        purchaseId: 'pu1',
        date: day.add(const Duration(hours: 11)),
      ).toMap(),
    );
    await Hive.box('audit_log').put('a1', {
      'id': 'a1',
      'at': day.add(const Duration(hours: 15)).toIso8601String(),
      'action': 'saleVoided',
      'personId': 'bilal',
      'personName': 'Bilal',
      'approvedBy': 'Owner',
      'summary': 'INV-0041 · Rs 950 · Rung up twice',
      'refId': 's0',
      'amount': 950.0,
    });

    final backup = await AutoBackupService.collectForTest();
    // As written to and read back from a file.
    final restored = jsonDecode(jsonEncode(backup)) as Map<String, dynamic>;
    expect(restored['shifts'], hasLength(2));
    expect(restored['dayClosings'], hasLength(1));
    expect(restored['auditLog'], hasLength(1));
    expect(restored['creditPayments'], hasLength(1));
    expect(restored['suppliers'], hasLength(1));
    expect(restored['purchases'], hasLength(1));
    expect(restored['supplierPayments'], hasLength(1));

    // ── Phone B: something else on it, which the restore replaces ──
    for (final b in boxes.where((b) => b != 'settings')) {
      await Hive.box(b).clear();
    }
    await settings.put('lastInvoiceNumber', 3);
    await Hive.box('shifts').put('stray', open.toMap());
    await Hive.box('day_closings').put('2026-01-01', dayClose.toMap());
    await Hive.box('audit_log').put('b1', {
      'id': 'b1',
      'at': day.toIso8601String(),
      'action': 'refund',
      'personId': 'owner',
      'personName': 'Owner',
      'summary': 'on phone B',
    });

    expect(await ImportService.importBackup(restored), isTrue);

    // Sales keep their credit, cashier, items and profit meaning.
    final s = SaleModel.fromMap(
      Map<String, dynamic>.from(Hive.box('sales').get('s1')),
    );
    expect(s.credit, 500);
    expect(s.cashierId, 'bilal');
    expect(s.customerId, 'c1');
    expect(s.profitExcludesInclusiveTax, isTrue);
    expect(s.checkoutDiscountAmount, 50);
    final items = (Hive.box('sales').get('s1')['items'] as List);
    expect(items.single['qty'], 2);
    expect(items.single['purchasePrice'], 300);

    // Refunds keep who gave them and the part taken off the balance.
    final r = ReturnModel.fromMap(Hive.box('returns').get('r1'));
    expect(r.cashierId, 'sana');
    expect(r.creditApplied, 300);
    expect(r.cashRefund, 175);
    expect(r.items.single.profitPerUnit, 175);

    // Khata payments.
    final p = CreditPaymentModel.fromMap(
      Hive.box('credit_payments').get('pay1'),
    );
    expect(p.amount, 100);
    expect(p.cashierId, 'bilal');
    expect(p.note, 'part');

    // Shifts, with the drawer count and the open one still open.
    final shifts = Hive.box('shifts');
    expect(shifts.containsKey('stray'), isFalse);
    final c = ShiftModel.fromMap(shifts.get('sh1'));
    expect(c.clockIn, closed.clockIn);
    expect(c.clockOut, closed.clockOut);
    expect(c.edited, isTrue);
    expect(c.openingCash, 2000);
    expect(c.countedCash, 2350);
    final o = ShiftModel.fromMap(shifts.get('sh2'));
    expect(o.isOpen, isTrue);
    expect(o.openingCash, isNull);

    // The day's close, with its count and what was left in the drawer.
    final closings = Hive.box('day_closings');
    expect(closings.keys, ['2026-12-20']);
    final dc = DayCloseModel.fromMap(closings.get('2026-12-20'));
    expect(dc.counted, 2350);
    expect(dc.difference, -25);
    expect(dc.floatLeft, 1500);
    expect(dc.closedBy, 'Bilal');
    expect(dc.note, 'short 25');

    // The activity log is merged: phone B keeps its own entries, gains the
    // backup's, and the restore itself is logged.
    final log = Hive.box('audit_log');
    expect(log.containsKey('a1'), isTrue);
    expect(log.containsKey('b1'), isTrue);
    final a1 = AuditEntryModel.fromMap(log.get('a1'))!;
    expect(a1.action, AuditAction.saleVoided);
    expect(a1.approvedBy, 'Owner');
    expect(
      log.values.where((e) => e['action'] == 'backupRestored'),
      hasLength(1),
    );

    // Staff keep their PIN and role; the owner's PIN and the invoice
    // counter carry over, so numbering continues after INV-0042.
    final st = StaffModel.fromMap(Hive.box('staff').get('bilal'));
    expect(st.pinHash, 'staff-pin-hash');
    expect(st.role, 'Cashier');
    expect(settings.get('license_pinHash'), 'owner-pin-hash');
    expect(settings.get('lastInvoiceNumber'), 42);
    expect(Hive.box('customers').get('c1')['name'], 'Ali');

    // Suppliers, what was bought and what was paid.
    expect(Hive.box('suppliers').get('sup1')['name'], 'Khan Traders');
    final pu = PurchaseModel.fromMap(Hive.box('purchases').get('pu1'));
    expect(pu.total, 3200);
    expect(pu.billNumber, 'KT-77');
    expect(pu.items.single.costBefore, 300);
    expect(pu.items.single.costAfter, 310);
    final sp = SupplierPaymentModel.fromMap(
      Hive.box('supplier_payments').get('sp1'),
    );
    expect(sp.method, PaymentMethod.jazzcash);
    expect(sp.reference, 'TX9');
    expect(sp.purchaseId, 'pu1');
    expect(sp.outOfDrawer, isFalse);
  });
}
