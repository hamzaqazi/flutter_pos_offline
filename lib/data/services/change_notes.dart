import 'package:ad_shop_pos/data/models/audit_entry_model.dart';
import 'package:ad_shop_pos/data/models/credit_payment_model.dart';
import 'package:ad_shop_pos/data/models/day_close_model.dart';
import 'package:ad_shop_pos/data/models/expense_model.dart';
import 'package:ad_shop_pos/data/models/receipt_settings_model.dart';
import 'package:ad_shop_pos/data/models/return_model.dart';
import 'package:ad_shop_pos/data/models/sale_model.dart';
import 'package:ad_shop_pos/data/models/shop_settings_model.dart';

/// Short descriptions of what changed: for the activity log and for "what's
/// new" in a backup. Pure: no storage.
class ChangeNotes {
  /// What differs between two versions of the shop settings, as the areas a
  /// shop owner knows from Settings, e.g. "Shop name, phone · Tax".
  /// Empty when nothing did.
  static String settings(ShopSettingsModel a, ShopSettingsModel b) {
    final shop = [
      if (a.shopName != b.shopName) 'shop name',
      if (a.address != b.address) 'address',
      if (a.phone != b.phone) 'phone',
      if (a.currencySymbol != b.currencySymbol) 'currency',
      if (a.receiptFooter != b.receiptFooter) 'receipt footer',
      if (a.shopType != b.shopType) 'shop type',
      if (a.orderTokens != b.orderTokens) 'order tokens',
      if (a.orderTypes != b.orderTypes) 'dine-in / takeaway',
      if (a.tableCount != b.tableCount) 'tables',
      if (a.kitchenSlips != b.kitchenSlips) 'kitchen slips',
      if (a.serviceCharge != b.serviceCharge ||
          a.serviceDineInOnly != b.serviceDineInOnly)
        'service charge',
      if (a.waiters.join('\n') != b.waiters.join('\n')) 'waiters',
    ];
    final parts = [
      if (shop.isNotEmpty) 'Shop info: ${shop.join(', ')}',
      if (a.taxRate != b.taxRate || a.taxInclusive != b.taxInclusive)
        'Tax ${_pct(a.taxRate)}${a.taxInclusive ? ' incl.' : ''} → '
            '${_pct(b.taxRate)}${b.taxInclusive ? ' incl.' : ''}',
      if (a.loyaltyEnabled != b.loyaltyEnabled)
        'Loyalty points ${b.loyaltyEnabled ? 'on' : 'off'}'
      else if (a.loyaltySpendPerPoint != b.loyaltySpendPerPoint ||
          a.loyaltyPointValue != b.loyaltyPointValue ||
          a.loyaltyMinRedeem != b.loyaltyMinRedeem)
        'Loyalty rates',
      if (!_sameList(a.paymentMethods, b.paymentMethods))
        b.paymentMethods.isEmpty
            ? 'Payment methods: cash only'
            : 'Payment methods',
      if (a.lowStockThreshold != b.lowStockThreshold)
        'Low stock alert ${a.lowStockThreshold} → ${b.lowStockThreshold}',
    ];
    return parts.join(' · ');
  }

  /// Receipt settings: "Receipt layout", "Printer" or both. Empty when
  /// nothing changed.
  static String receipt(ReceiptSettingsModel a, ReceiptSettingsModel b) {
    final am = a.toMap(), bm = b.toMap();
    final printer = am['pairedPrinterMac'] != bm['pairedPrinterMac'];
    am.remove('pairedPrinterMac');
    bm.remove('pairedPrinterMac');
    final layout = am.entries.any((e) => bm[e.key] != e.value);
    return [if (layout) 'Receipt layout', if (printer) 'Printer'].join(' · ');
  }

  static String _pct(double v) =>
      '${v == v.roundToDouble() ? v.toStringAsFixed(0) : v}%';

  static bool _sameList(List<String> a, List<String> b) =>
      a.length == b.length && a.toSet().containsAll(b);

  /// Kinds of change counted for the backup note, see [backup]'s `edits`.
  static const editProductAdded = 'productAdded';
  static const editProductEdited = 'productEdited';
  static const editCustomerAdded = 'customerAdded';
  static const editCustomerEdited = 'customerEdited';
  static const editCategory = 'category';
  static const editSupplier = 'supplier';

  /// Log entries the backup note leaves out: backups themselves, and what
  /// the record counts already cover.
  static const _notInBackupNote = {
    AuditAction.backupSaved,
    AuditAction.backupUploaded,
    AuditAction.refund,
    AuditAction.discount,
    AuditAction.dayClosed,
  };

  /// What a backup made now holds that the one made at [since] didn't, a
  /// line each: "3 sales · Rs 4,500", "PIN lock turned off" …
  ///
  /// [edits] counts changes that leave no dated record (products added or
  /// edited, customers, categories), by kind ([editProductAdded] …). Records and
  /// entries from before [since] are left out. With no [since] (the first
  /// backup) it says what the backup holds.
  static List<String> backup({
    required DateTime? since,
    required String Function(num) money,
    Iterable<SaleModel> sales = const [],
    Iterable<ReturnModel> returns = const [],
    Iterable<ExpenseModel> expenses = const [],
    Iterable<CreditPaymentModel> payments = const [],
    Iterable<DayCloseModel> closings = const [],
    Iterable<AuditEntryModel> log = const [],
    Map<String, int> edits = const {},
    int products = 0,
    int customers = 0,
  }) {
    String n(int count, String one, [String? many]) =>
        '$count ${count == 1 ? one : (many ?? '${one}s')}';

    if (since == null) {
      final count = sales.where((s) => !s.isVoided).length;
      return [
        'First backup: ${n(count, 'sale')}, ${n(products, 'product')}, '
            '${n(customers, 'customer')}',
      ];
    }
    bool after(DateTime t) => t.isAfter(since);
    final lines = <String>[];

    final newSales = sales.where((s) => after(s.date) && !s.isVoided).toList();
    if (newSales.isNotEmpty) {
      final total = newSales.fold<double>(0, (a, s) => a + s.total);
      lines.add('${n(newSales.length, 'sale')} · ${money(total)}');
    }
    final refunds = returns.where((r) => after(r.date)).toList();
    if (refunds.isNotEmpty) {
      final total = refunds.fold<double>(0, (a, r) => a + r.refundAmount);
      lines.add('${n(refunds.length, 'refund')} · ${money(total)}');
    }
    final spent = expenses.where((e) => after(e.date)).toList();
    if (spent.isNotEmpty) {
      final total = spent.fold<double>(0, (a, e) => a + e.amount);
      lines.add('${n(spent.length, 'expense')} · ${money(total)}');
    }
    final paid = payments.where((p) => after(p.date)).toList();
    if (paid.isNotEmpty) {
      final total = paid.fold<double>(0, (a, p) => a + p.amount);
      lines.add('${n(paid.length, 'khata payment')} · ${money(total)}');
    }
    final closed = closings.where((c) => after(c.closedAt)).length;
    if (closed > 0) {
      lines.add(closed == 1 ? 'Day closed' : '$closed days closed');
    }

    for (final e in edits.entries) {
      if (e.value <= 0) continue;
      final (one, verb) = switch (e.key) {
        editProductAdded => ('product', 'added'),
        editProductEdited => ('product', 'edited'),
        editCustomerAdded => ('customer', 'added'),
        editCustomerEdited => ('customer', 'edited'),
        editCategory => ('category change', ''),
        editSupplier => ('supplier change', ''),
        _ => (e.key, ''),
      };
      final noun = one == 'category change' && e.value == 1
          ? 'Category changed'
          : n(e.value, one);
      lines.add(verb.isEmpty ? noun : '$noun $verb');
    }

    // Everything else the log saw, oldest first, once per action; settings
    // changes keep what changed.
    final seen = <AuditAction, int>{};
    final settings = <String>[];
    for (final e in log.toList().reversed) {
      if (!after(e.at) || _notInBackupNote.contains(e.action)) continue;
      if (e.action == AuditAction.settingsChanged) {
        for (final part in e.summary.split(' · ')) {
          if (part.isNotEmpty && !settings.contains(part)) settings.add(part);
        }
        continue;
      }
      seen[e.action] = (seen[e.action] ?? 0) + 1;
    }
    for (final a in seen.entries) {
      lines.add(a.value == 1 ? a.key.label : '${a.key.label} × ${a.value}');
    }
    if (settings.isNotEmpty) lines.add('Settings: ${settings.join(', ')}');
    return lines;
  }
}
