import 'package:ad_shop_pos/data/models/audit_entry_model.dart';
import 'package:ad_shop_pos/data/models/credit_payment_model.dart';
import 'package:ad_shop_pos/data/models/receipt_settings_model.dart';
import 'package:ad_shop_pos/data/models/sale_model.dart';
import 'package:ad_shop_pos/data/models/shop_settings_model.dart';
import 'package:ad_shop_pos/data/services/change_notes.dart';
import 'package:flutter_test/flutter_test.dart';

String money(num v) => 'Rs ${v.toStringAsFixed(0)}';

final since = DateTime(2026, 12, 25, 12);
DateTime at(int h) => DateTime(2026, 12, 25, h);

SaleModel sale(String id, double total, int hour, {bool voided = false}) =>
    SaleModel(
      id: id,
      invoiceNumber: 'INV-$id',
      items: const [],
      subtotal: total,
      total: total,
      cash: total,
      change: 0,
      date: at(hour),
      voidedAt: voided ? at(hour) : null,
    );

AuditEntryModel log(AuditAction a, int hour, [String summary = '']) =>
    AuditEntryModel(
      id: '$hour-${a.name}',
      at: at(hour),
      action: a,
      personId: 'owner',
      personName: 'Owner',
      summary: summary,
    );

void main() {
  group('settings', () {
    final base = ShopSettingsModel.fromMap({});

    test('nothing changed says nothing', () {
      expect(ChangeNotes.settings(base, base), '');
    });

    test('names what changed, by area', () {
      final next = base.copyWith(
        shopName: 'Zauq',
        phone: '0300',
        taxRate: 17,
        paymentMethods: const [],
        lowStockThreshold: 3,
      );
      expect(
        ChangeNotes.settings(base, next),
        'Shop info: shop name, phone · Tax 0% → 17% · '
        'Payment methods: cash only · Low stock alert 5 → 3',
      );
    });

    test('loyalty on, or only its rates', () {
      expect(
        ChangeNotes.settings(base, base.copyWith(loyaltyEnabled: true)),
        'Loyalty points on',
      );
      expect(
        ChangeNotes.settings(base, base.copyWith(loyaltyPointValue: 2)),
        'Loyalty rates',
      );
    });

    test('receipt layout and printer', () {
      final r = ReceiptSettingsModel.fromMap({});
      final r2 = ReceiptSettingsModel.fromMap({
        ...r.toMap(),
        'showSku': !r.showSku,
        'pairedPrinterMac': 'AA:BB',
      });
      expect(ChangeNotes.receipt(r, r), '');
      expect(ChangeNotes.receipt(r, r2), 'Receipt layout · Printer');
    });
  });

  group('backup note', () {
    test('the first backup says what it holds', () {
      expect(
        ChangeNotes.backup(
          since: null,
          money: money,
          sales: [sale('1', 100, 10)],
          products: 12,
          customers: 1,
        ),
        ['First backup: 1 sale, 12 products, 1 customer'],
      );
    });

    test('counts only what came after the last backup', () {
      final lines = ChangeNotes.backup(
        since: since,
        money: money,
        sales: [
          sale('old', 999, 9),
          sale('1', 1500, 13),
          sale('2', 500, 14),
          sale('v', 700, 15, voided: true),
        ],
        payments: [
          CreditPaymentModel(
            id: 'p',
            customerId: 'c',
            amount: 300,
            date: at(16),
          ),
        ],
        edits: const {
          ChangeNotes.editProductAdded: 2,
          ChangeNotes.editCustomerEdited: 1,
          ChangeNotes.editCategory: 1,
        },
        // Newest first, as the log keeps them.
        log: [
          log(AuditAction.backupSaved, 18),
          log(AuditAction.settingsChanged, 17, 'Tax 0% → 17%'),
          log(AuditAction.pinOff, 16),
          log(
            AuditAction.settingsChanged,
            15,
            'Shop info: phone · Tax 0% → 5%',
          ),
          log(AuditAction.saleVoided, 15),
          log(AuditAction.pinOff, 11), // before the last backup
        ],
      );
      expect(lines, [
        '2 sales · Rs 2000',
        '1 khata payment · Rs 300',
        '2 products added',
        '1 customer edited',
        'Category changed',
        'Sale voided',
        'PIN lock turned off',
        'Settings: Shop info: phone, Tax 0% → 5%, Tax 0% → 17%',
      ]);
    });

    test('nothing new says nothing', () {
      expect(
        ChangeNotes.backup(
          since: since,
          money: money,
          sales: [sale('old', 10, 9)],
          log: [log(AuditAction.backupUploaded, 13)],
        ),
        isEmpty,
      );
    });
  });

  test('new log actions survive a round trip', () {
    for (final a in [
      AuditAction.pinOff,
      AuditAction.backupUploaded,
      AuditAction.settingsChanged,
      AuditAction.staffRemoved,
      AuditAction.priceChanged,
    ]) {
      final e = log(a, 10, 'x');
      expect(AuditEntryModel.fromMap(e.toMap())!.action, a);
    }
  });
}
