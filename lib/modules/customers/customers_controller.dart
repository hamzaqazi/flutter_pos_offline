import 'package:ad_shop_pos/data/services/change_notes.dart';
import 'package:ad_shop_pos/data/models/payment_model.dart';
import 'package:ad_shop_pos/data/models/credit_payment_model.dart';
import 'package:ad_shop_pos/data/models/customer_model.dart';
import 'package:ad_shop_pos/data/services/hive_service.dart';
import 'package:ad_shop_pos/data/services/khata.dart';
import 'package:ad_shop_pos/data/services/loyalty.dart';
import 'package:ad_shop_pos/modules/returns/returns_controller.dart';
import 'package:ad_shop_pos/modules/sales/sales_controller.dart';
import 'package:get/get.dart';
import 'package:ad_shop_pos/data/services/auto_backup_service.dart';
import 'package:ad_shop_pos/app/utils/formatters.dart';
import 'package:ad_shop_pos/modules/audit/audit_log_controller.dart';
import 'package:ad_shop_pos/data/models/audit_entry_model.dart';

class CustomersController extends GetxController {
  final customers = <CustomerModel>[].obs;
  final searchQuery = ''.obs;

  /// Show only customers who owe money.
  final owingOnly = false.obs;

  /// Payments towards credit balances (the khata).
  final payments = <CreditPaymentModel>[].obs;

  @override
  void onInit() {
    loadCustomers();
    super.onInit();
  }

  void loadCustomers() {
    final data = HiveService.customersBox.values.toList();
    customers.assignAll(
      data.map((e) => CustomerModel.fromMap(Map<dynamic, dynamic>.from(e))),
    );
    payments.assignAll(
      HiveService.creditPaymentsBox.values.map(
        (e) => CreditPaymentModel.fromMap(Map<dynamic, dynamic>.from(e)),
      ),
    );
  }

  void addCustomer(CustomerModel customer) {
    AutoBackupService.markDataChanged(edit: ChangeNotes.editCustomerAdded);
    HiveService.customersBox.put(customer.id, customer.toMap());
    customers.add(customer);
  }

  void updateCustomer(CustomerModel customer) {
    AutoBackupService.markDataChanged(edit: ChangeNotes.editCustomerEdited);
    final index = customers.indexWhere((c) => c.id == customer.id);
    if (index != -1) {
      customers[index] = customer;
      HiveService.customersBox.put(customer.id, customer.toMap());
    }
  }

  /// Notes that [customerId] was just sent their points on WhatsApp.
  void markPointsMessaged(String customerId) {
    final c = findById(customerId);
    if (c == null) return;
    updateCustomer(c.copyWith(pointsMessagedAt: DateTime.now()));
  }

  /// Deletes a customer. Refused (returns false) while they still owe
  /// money, so a balance can't silently disappear.
  bool deleteCustomer(String id) {
    if (balanceOf(id) > 0) return false;
    AutoBackupService.markDataChanged();
    final c = findById(id);
    AuditLogController.record(
      AuditAction.customerDeleted,
      c == null
          ? 'A customer'
          : (c.phone.isEmpty ? c.name : '${c.name} · ${c.phone}'),
      refId: id,
    );
    customers.removeWhere((c) => c.id == id);
    HiveService.customersBox.delete(id);
    return true;
  }

  CustomerModel? findById(String id) {
    try {
      return customers.firstWhere((c) => c.id == id);
    } catch (_) {
      return null;
    }
  }

  // ─────────────────────────── Khata ───────────────────────────

  // Sales and returns live in their own controllers. These read their Rx
  // lists, so any Obx that shows a balance rebuilds when they change.

  /// Balances of everyone who owes money, keyed by customer id.
  Map<String, double> get balances => Khata.balances(
    sales: Get.find<SalesController>().sales,
    returns: Get.find<ReturnsController>().returns,
    payments: payments,
  );

  /// What [customerId] owes now (0 when settled).
  double balanceOf(String customerId) => Khata.balanceOf(
    customerId,
    sales: Get.find<SalesController>().sales,
    returns: Get.find<ReturnsController>().returns,
    payments: payments,
  );

  /// [customerId]'s loyalty points and their history.
  PointsBalance pointsOf(String customerId) => Loyalty.balanceFor(
    customerId,
    sales: Get.find<SalesController>().sales,
    returns: Get.isRegistered<ReturnsController>()
        ? Get.find<ReturnsController>().returns
        : const [],
  );

  /// [customerId]'s khata, newest first.
  List<KhataEntry> ledgerFor(String customerId) => Khata.ledger(
    customerId,
    sales: Get.find<SalesController>().sales,
    returns: Get.find<ReturnsController>().returns,
    payments: payments,
  ).reversed.toList();

  /// Total owed to the shop across all customers.
  double get totalOwed => balances.values.fold(0, (a, b) => a + b);

  /// Records a payment towards [customerId]'s balance. The amount is capped
  /// at what they owe. Returns the amount recorded (0 if nothing was owed).
  double receivePayment(
    String customerId,
    double amount, {
    String note = '',
    String cashierId = '',
    PaymentMethod method = PaymentMethod.cash,
    String reference = '',
  }) {
    final owed = balanceOf(customerId);
    final take = amount > owed ? owed : amount;
    if (take < Khata.epsilon) return 0;
    AutoBackupService.markDataChanged();
    final payment = CreditPaymentModel(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      customerId: customerId,
      amount: take,
      note: note,
      cashierId: cashierId,
      date: DateTime.now(),
      method: method,
      reference: reference.trim(),
    );
    HiveService.creditPaymentsBox.put(payment.id, payment.toMap());
    payments.add(payment);
    return take;
  }

  /// Removes a payment recorded by mistake; the balance goes back up.
  void deletePayment(String id) {
    AutoBackupService.markDataChanged();
    final p = payments.firstWhereOrNull((x) => x.id == id);
    if (p != null) {
      AuditLogController.record(
        AuditAction.paymentDeleted,
        '${findById(p.customerId)?.name ?? 'A customer'} · '
        '${Formatters.currency(p.amount)} from ${Formatters.dateShort(p.date)}',
        refId: id,
        amount: p.amount,
      );
    }
    payments.removeWhere((p) => p.id == id);
    HiveService.creditPaymentsBox.delete(id);
  }

  /// Search customers by name, phone, or email.
  List<CustomerModel> get filteredCustomers {
    Iterable<CustomerModel> result = customers;
    if (owingOnly.value) {
      final owing = balances;
      result = result.where((c) => owing.containsKey(c.id));
    }
    if (searchQuery.value.isNotEmpty) {
      final query = searchQuery.value.toLowerCase();
      result = result.where((c) {
        return c.name.toLowerCase().contains(query) ||
            c.phone.toLowerCase().contains(query) ||
            c.email.toLowerCase().contains(query);
      });
    }
    return result.toList();
  }

  /// Total number of customers.
  int get totalCustomers => customers.length;
}
