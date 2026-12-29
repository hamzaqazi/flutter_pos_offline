import 'package:ad_shop_pos/app/utils/formatters.dart';
import 'package:ad_shop_pos/data/models/audit_entry_model.dart';
import 'package:ad_shop_pos/data/models/payment_model.dart';
import 'package:ad_shop_pos/data/models/product_model.dart';
import 'package:ad_shop_pos/data/models/supplier_model.dart';
import 'package:ad_shop_pos/data/services/access.dart';
import 'package:ad_shop_pos/data/services/auto_backup_service.dart';
import 'package:ad_shop_pos/data/services/change_notes.dart';
import 'package:ad_shop_pos/data/services/hive_service.dart';
import 'package:ad_shop_pos/data/services/supplier_ledger.dart';
import 'package:ad_shop_pos/modules/audit/audit_log_controller.dart';
import 'package:ad_shop_pos/modules/products/products_controller.dart';
import 'package:ad_shop_pos/modules/staff/staff_controller.dart';
import 'package:get/get.dart';

/// A product line on a purchase being recorded.
typedef PurchaseLine = ({ProductModel product, int quantity, double unitCost});

/// Suppliers, the stock bought from them and what was paid to them.
class SuppliersController extends GetxController {
  final suppliers = <SupplierModel>[].obs;
  final purchases = <PurchaseModel>[].obs;
  final payments = <SupplierPaymentModel>[].obs;

  final searchQuery = ''.obs;

  /// Show only suppliers the shop owes money.
  final owingOnly = false.obs;

  @override
  void onInit() {
    load();
    super.onInit();
  }

  void load() {
    Map<dynamic, dynamic> m(dynamic e) => Map<dynamic, dynamic>.from(e);
    suppliers.assignAll(
      HiveService.suppliersBox.values.map((e) => SupplierModel.fromMap(m(e))),
    );
    purchases.assignAll(
      HiveService.purchasesBox.values.map((e) => PurchaseModel.fromMap(m(e))),
    );
    payments.assignAll(
      HiveService.supplierPaymentsBox.values.map(
        (e) => SupplierPaymentModel.fromMap(m(e)),
      ),
    );
  }

  static String _newId() => DateTime.now().microsecondsSinceEpoch.toString();

  /// Who is working now: a staff id, or empty for the owner.
  static String get _who => Get.isRegistered<StaffController>()
      ? Get.find<StaffController>().activeCashierId.value ?? ''
      : '';

  static String get _whoName => Access.currentStaff?.name ?? 'Owner';

  // ─────────────────────────── Suppliers ───────────────────────────

  SupplierModel? findById(String id) =>
      suppliers.firstWhereOrNull((s) => s.id == id);

  /// The supplier's name, or a stand-in once they were deleted.
  String nameOf(String id) => findById(id)?.name ?? 'Removed supplier';

  void addSupplier(SupplierModel supplier) {
    AutoBackupService.markDataChanged(edit: ChangeNotes.editSupplier);
    HiveService.suppliersBox.put(supplier.id, supplier.toMap());
    suppliers.add(supplier);
  }

  void updateSupplier(SupplierModel supplier) {
    final i = suppliers.indexWhere((s) => s.id == supplier.id);
    if (i == -1) return;
    AutoBackupService.markDataChanged(edit: ChangeNotes.editSupplier);
    HiveService.suppliersBox.put(supplier.id, supplier.toMap());
    suppliers[i] = supplier;
  }

  /// Deletes a supplier. Refused (returns false) while the shop still owes
  /// them, so a debt can't silently disappear. Their purchases stay.
  bool deleteSupplier(String id) {
    if (balanceOf(id) > 0) return false;
    final s = findById(id);
    AutoBackupService.markDataChanged();
    AuditLogController.record(
      AuditAction.supplierDeleted,
      s == null
          ? 'A supplier'
          : (s.hasPhone ? '${s.name} · ${s.phone}' : s.name),
      refId: id,
    );
    suppliers.removeWhere((s) => s.id == id);
    HiveService.suppliersBox.delete(id);
    return true;
  }

  /// Suppliers matching the search, and only those owed when [owingOnly].
  List<SupplierModel> get filteredSuppliers {
    Iterable<SupplierModel> out = suppliers;
    if (owingOnly.value) {
      final owed = balances;
      out = out.where((s) => owed.containsKey(s.id));
    }
    final q = searchQuery.value.trim().toLowerCase();
    if (q.isNotEmpty) {
      out = out.where(
        (s) =>
            s.name.toLowerCase().contains(q) ||
            s.company.toLowerCase().contains(q) ||
            s.phone.toLowerCase().contains(q),
      );
    }
    final list = out.toList()
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return list;
  }

  // ─────────────────────────── Balances ───────────────────────────

  /// What the shop owes each supplier, keyed by supplier id.
  Map<String, double> get balances =>
      SupplierLedger.balances(purchases: purchases, payments: payments);

  /// What the shop owes [supplierId] now.
  double balanceOf(String supplierId) => SupplierLedger.balanceOf(
    supplierId,
    purchases: purchases,
    payments: payments,
  );

  /// Owed to every supplier together.
  double get totalOwed => balances.values.fold(0, (a, b) => a + b);

  /// [supplierId]'s account, newest first.
  List<SupplierEntry> ledgerFor(String supplierId) => SupplierLedger.ledger(
    supplierId,
    purchases: purchases,
    payments: payments,
  ).reversed.toList();

  PurchaseModel? purchaseById(String id) =>
      purchases.firstWhereOrNull((p) => p.id == id);

  /// Paid towards [purchaseId] when it was recorded.
  double paidWith(String purchaseId) => payments
      .where((p) => p.purchaseId == purchaseId)
      .fold(0, (a, p) => a + p.amount);

  /// Every price paid for [productId], newest first.
  List<CostPoint> costHistory(String productId) =>
      SupplierLedger.costHistory(productId, purchases);

  // ─────────────────────────── Purchases ───────────────────────────

  /// Records stock bought from [supplierId]: each line's stock goes up and
  /// its cost price becomes the average of the old stock and the new.
  /// [paidNow] (up to the total) is recorded as a payment with it; the rest
  /// is owed to the supplier.
  PurchaseModel recordPurchase({
    required String supplierId,
    required List<PurchaseLine> lines,
    double paidNow = 0,
    PaymentMethod method = PaymentMethod.cash,
    String reference = '',
    bool fromDrawer = true,
    String billNumber = '',
    String note = '',
  }) {
    final products = Get.find<ProductsController>();
    final now = DateTime.now();
    final items = <PurchaseItemModel>[];
    for (final l in lines) {
      if (l.quantity <= 0) continue;
      // The product as it is now, not as it was when the line was added.
      final p =
          products.products.firstWhereOrNull((x) => x.id == l.product.id) ??
          l.product;
      final cost = SupplierLedger.averageCost(
        stockBefore: p.stock,
        costBefore: p.purchasePrice,
        quantity: l.quantity,
        unitCost: l.unitCost,
      );
      items.add(
        PurchaseItemModel(
          productId: p.id,
          name: p.name,
          quantity: l.quantity,
          unitCost: l.unitCost,
          costBefore: p.purchasePrice,
          costAfter: cost,
        ),
      );
      products.applyPurchase(p.id, l.quantity, cost: cost);
    }
    final total = items.fold<double>(0, (a, i) => a + i.total);
    final purchase = PurchaseModel(
      id: _newId(),
      supplierId: supplierId,
      items: items,
      total: total,
      billNumber: billNumber.trim(),
      note: note.trim(),
      cashierId: _who,
      date: now,
    );
    AutoBackupService.markDataChanged();
    HiveService.purchasesBox.put(purchase.id, purchase.toMap());
    purchases.add(purchase);

    final paid = SupplierLedger.payableNow(paidNow, total);
    if (paid >= SupplierLedger.epsilon) {
      _savePayment(
        SupplierPaymentModel(
          id: '${_newId()}p',
          supplierId: supplierId,
          amount: paid,
          method: method,
          reference: method.isCash ? '' : reference.trim(),
          fromDrawer: method.isCash && fromDrawer,
          purchaseId: purchase.id,
          cashierId: _who,
          date: now,
        ),
      );
    }

    final owedNow = total - paid;
    AuditLogController.record(
      AuditAction.purchaseRecorded,
      [
        nameOf(supplierId),
        '${items.length} ${items.length == 1 ? 'item' : 'items'}',
        Formatters.currency(total),
        if (owedNow < SupplierLedger.epsilon)
          'paid in full'
        else if (paid > 0)
          '${Formatters.currency(paid)} paid'
        else
          'on credit',
        if (purchase.billNumber.isNotEmpty) 'Bill ${purchase.billNumber}',
      ].join(' · '),
      refId: purchase.id,
      amount: total,
    );
    return purchase;
  }

  /// Undoes a purchase recorded by mistake: its stock goes back out, the
  /// product's old cost comes back (unless it was changed again since), the
  /// money paid with it is removed, and it no longer counts towards what's
  /// owed. It stays in the list, marked voided.
  void voidPurchase(String purchaseId, String reason) {
    final i = purchases.indexWhere((p) => p.id == purchaseId);
    if (i == -1 || purchases[i].isVoided) return;
    final p = purchases[i];
    final products = Get.find<ProductsController>();
    for (final item in p.items) {
      final now = products.products.firstWhereOrNull(
        (x) => x.id == item.productId,
      );
      if (now == null) continue;
      final costUnchanged =
          (now.purchasePrice - item.costAfter).abs() < SupplierLedger.epsilon;
      products.applyPurchase(
        item.productId,
        -item.quantity,
        cost: costUnchanged ? item.costBefore : null,
      );
    }
    final voided = p.voided(by: _whoName, reason: reason.trim());
    AutoBackupService.markDataChanged();
    HiveService.purchasesBox.put(voided.id, voided.toMap());
    purchases[i] = voided;
    for (final pay in payments.where((x) => x.purchaseId == p.id).toList()) {
      HiveService.supplierPaymentsBox.delete(pay.id);
      payments.remove(pay);
    }
    AuditLogController.record(
      AuditAction.purchaseVoided,
      [
        nameOf(p.supplierId),
        Formatters.currency(p.total),
        'from ${Formatters.dateShort(p.date)}',
        if (reason.trim().isNotEmpty) reason.trim(),
      ].join(' · '),
      refId: p.id,
      amount: p.total,
    );
  }

  // ─────────────────────────── Payments ───────────────────────────

  void _savePayment(SupplierPaymentModel payment) {
    AutoBackupService.markDataChanged();
    HiveService.supplierPaymentsBox.put(payment.id, payment.toMap());
    payments.add(payment);
  }

  /// Pays [supplierId] towards what the shop owes them, capped at that.
  /// Returns the amount recorded (0 if nothing was owed).
  double paySupplier(
    String supplierId,
    double amount, {
    PaymentMethod method = PaymentMethod.cash,
    String reference = '',
    String note = '',
    bool fromDrawer = true,
  }) {
    final owed = balanceOf(supplierId);
    final take = amount > owed ? owed : amount;
    if (take < SupplierLedger.epsilon) return 0;
    final payment = SupplierPaymentModel(
      id: _newId(),
      supplierId: supplierId,
      amount: take,
      method: method,
      reference: method.isCash ? '' : reference.trim(),
      note: note.trim(),
      fromDrawer: method.isCash && fromDrawer,
      cashierId: _who,
      date: DateTime.now(),
    );
    _savePayment(payment);
    AuditLogController.record(
      AuditAction.supplierPaid,
      [
        nameOf(supplierId),
        Formatters.currency(take),
        if (!method.isCash) method.label,
        if (method.isCash)
          fromDrawer ? 'from the drawer' : 'not from the drawer',
      ].join(' · '),
      refId: payment.id,
      amount: take,
    );
    return take;
  }

  /// Removes a payment recorded by mistake; what's owed goes back up.
  void deletePayment(String id) {
    final p = payments.firstWhereOrNull((x) => x.id == id);
    if (p == null) return;
    AutoBackupService.markDataChanged();
    AuditLogController.record(
      AuditAction.supplierPaymentDeleted,
      '${nameOf(p.supplierId)} · ${Formatters.currency(p.amount)} from '
      '${Formatters.dateShort(p.date)}',
      refId: id,
      amount: p.amount,
    );
    payments.remove(p);
    HiveService.supplierPaymentsBox.delete(id);
  }
}
