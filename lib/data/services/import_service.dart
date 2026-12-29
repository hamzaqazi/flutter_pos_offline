import 'package:ad_shop_pos/modules/suppliers/suppliers_controller.dart';
import 'dart:convert';
import 'dart:io';
import 'package:ad_shop_pos/app/theme/app_theme.dart';
import 'package:ad_shop_pos/data/services/category_service.dart';
import 'package:ad_shop_pos/data/services/hive_service.dart';
import 'package:ad_shop_pos/data/services/license_service.dart';
import 'package:ad_shop_pos/data/services/product_image_service.dart';
import 'package:ad_shop_pos/modules/customers/customers_controller.dart';
import 'package:ad_shop_pos/modules/expenses/expenses_controller.dart';
import 'package:ad_shop_pos/modules/products/products_controller.dart';
import 'package:ad_shop_pos/modules/returns/returns_controller.dart';
import 'package:ad_shop_pos/modules/sales/sales_controller.dart';
import 'package:ad_shop_pos/modules/staff/staff_controller.dart';
import 'package:ad_shop_pos/modules/settings/settings_controller.dart';
import 'package:file_picker/file_picker.dart';
import 'package:get/get.dart';
import 'package:ad_shop_pos/modules/day_closing/day_closings_controller.dart';
import 'package:ad_shop_pos/modules/staff/shifts_controller.dart';
import 'package:flutter/foundation.dart';
import 'package:hive/hive.dart';
import 'package:ad_shop_pos/modules/audit/audit_log_controller.dart';
import 'package:ad_shop_pos/data/models/audit_entry_model.dart';

/// Service for importing data from a JSON backup file.
class ImportService {
  /// Pick a JSON backup file and return its parsed content.
  /// Returns null if user cancels or file is invalid.
  // static Future<Map<String, dynamic>?> pickBackupFile() async {
  //   try {
  //     final result = await FilePicker.platform.pickFiles(
  //       type: FileType.any,
  //       // allowedExtensions: ['json'],
  //       dialogTitle: 'Select Backup File',
  //     );

  //     if (result == null || result.files.isEmpty) return null;

  //     final file = File(result.files.single.path!);
  //     final content = await file.readAsString();

  //     final data = jsonDecode(content) as Map<String, dynamic>;

  //     // Validate it's a valid backup
  //     if (data['app'] != 'ad_shop_pos') {
  //       Get.snackbar(
  //         "Invalid file",
  //         "This is not a valid Shop POS backup file",
  //         snackPosition: SnackPosition.BOTTOM,
  //       );
  //       return null;
  //     }

  //     return data;
  //   } catch (e) {
  //     Get.snackbar(
  //       "Error",
  //       "Failed to read backup file: $e",
  //       snackPosition: SnackPosition.BOTTOM,
  //     );
  //     return null;
  //   }
  // }

  static Future<Map<String, dynamic>?> pickBackupFile() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.any,
        // allowedExtensions: ['json'],
        withData: true,
        dialogTitle: 'Select Backup File',
      );

      // if not a json file, show error and return null
      if (result != null &&
          result.files.single.extension?.toLowerCase() != 'json') {
        Get.snackbar(
          "Invalid file",
          backgroundColor: AppColors.snackBar,
          "Please select a valid JSON backup file.",
          snackPosition: SnackPosition.BOTTOM,
        );
        return null;
      }

      if (result == null || result.files.isEmpty) {
        return null;
      }

      final platformFile = result.files.single;

      // Read file using bytes.
      // This works on Flutter Web as well as mobile/desktop.
      final bytes = platformFile.bytes;

      if (bytes == null) {
        Get.snackbar(
          "Error",
          "Unable to read the selected backup file.",
          snackPosition: SnackPosition.BOTTOM,
        );
        return null;
      }

      final content = utf8.decode(bytes);

      final decoded = jsonDecode(content);

      if (decoded is! Map<String, dynamic>) {
        Get.snackbar(
          "Invalid file",
          "The selected file is not a valid JSON backup.",
          snackPosition: SnackPosition.BOTTOM,
        );
        return null;
      }

      final data = decoded;

      // Validate it's a valid backup
      if (data['app'] != 'ad_shop_pos') {
        Get.snackbar(
          "Invalid file",
          "This is not a valid Shop POS backup file",
          snackPosition: SnackPosition.BOTTOM,
        );
        return null;
      }

      return data;
    } catch (e) {
      Get.snackbar(
        "Error",
        "Failed to read backup file: $e",
        snackPosition: SnackPosition.BOTTOM,
      );

      return null;
    }
  }

  /// Analyze a backup and return a summary of what's in it.
  static BackupSummary analyzeBackup(Map<String, dynamic> data) {
    return BackupSummary(
      exportedAt: data['exportedAt'] as String? ?? 'Unknown',
      version: data['version'] as int? ?? 1,
      productCount: (data['products'] as List?)?.length ?? 0,
      saleCount: (data['sales'] as List?)?.length ?? 0,
      expenseCount: (data['expenses'] as List?)?.length ?? 0,
      returnCount: (data['returns'] as List?)?.length ?? 0,
      customerCount: (data['customers'] as List?)?.length ?? 0,
      staffCount: (data['staff'] as List?)?.length ?? 0,
      categoryCount: (data['categories'] as List?)?.length ?? 0,
      hasSettings: data.containsKey('settings'),
    );
  }

  /// Import all data from a backup, replacing existing data.
  /// Returns true on success.
  static Future<bool> importBackup(
    Map<String, dynamic> data, {
    bool replaceExisting = true,
  }) async {
    try {
      if (replaceExisting) {
        await _clearAllData();
      }

      // Photos and logo first, so products show them as soon as they load.
      // Backups made before images were included simply have none.
      await ProductImageService.restoreFromBackup(data['images']);

      // Import products. The free plan's product limit applies to a
      // restore just as it does to adding products by hand: products past
      // the limit are left out (the confirmation sheet says so up front).
      // Sales keep their own copy of each item, so history is unaffected.
      final products = (data['products'] as List?) ?? [];
      final productBox = HiveService.productBox;
      final limit = LicenseService.isPremium
          ? null
          : LicenseService.freeMaxProducts;
      for (final p in products) {
        final map = Map<String, dynamic>.from(p);
        if (limit != null &&
            !productBox.containsKey(map['id']) &&
            productBox.length >= limit) {
          continue;
        }
        productBox.put(map['id'], map);
      }

      // Import sales
      final sales = (data['sales'] as List?) ?? [];
      final salesBox = HiveService.salesBox;
      for (final s in sales) {
        final map = Map<String, dynamic>.from(s);
        // Ensure items list is properly stored
        if (map['items'] != null) {
          map['items'] = List<Map<String, dynamic>>.from(
            (map['items'] as List).map((e) => Map<String, dynamic>.from(e)),
          );
        }
        salesBox.put(map['id'], map);
      }

      // Import expenses
      final expenses = (data['expenses'] as List?) ?? [];
      final expensesBox = Hive.box('expenses');
      for (final e in expenses) {
        final map = Map<String, dynamic>.from(e);
        expensesBox.put(map['id'], map);
      }

      // Import returns
      final returns = (data['returns'] as List?) ?? [];
      final returnsBox = HiveService.returnsBox;
      for (final r in returns) {
        final map = Map<String, dynamic>.from(r);
        // Ensure items list is properly stored
        if (map['items'] != null) {
          map['items'] = List<Map<String, dynamic>>.from(
            (map['items'] as List).map((e) => Map<String, dynamic>.from(e)),
          );
        }
        returnsBox.put(map['id'], map);
      }

      // Import customers
      final customers = (data['customers'] as List?) ?? [];
      final customersBox = HiveService.customersBox;
      for (final c in customers) {
        final map = Map<String, dynamic>.from(c);
        customersBox.put(map['id'], map);
      }

      // Import credit payments (khata). Older backups have none.
      final payments = (data['creditPayments'] as List?) ?? [];
      final paymentsBox = HiveService.creditPaymentsBox;
      for (final p in payments) {
        final map = Map<String, dynamic>.from(p);
        paymentsBox.put(map['id'], map);
      }

      // Import shifts (time sheet). Older backups have none.
      final shifts = (data['shifts'] as List?) ?? [];
      final shiftsBox = HiveService.shiftsBox;
      for (final s in shifts) {
        final map = Map<String, dynamic>.from(s);
        shiftsBox.put(map['id'], map);
      }

      // Import end-of-day closes. Older backups have none.
      final closings = (data['dayClosings'] as List?) ?? [];
      final closingsBox = HiveService.dayClosingsBox;
      for (final c in closings) {
        final map = Map<String, dynamic>.from(c);
        closingsBox.put(map['id'], map);
      }

      // Import suppliers, purchases and supplier payments. Older backups
      // have none.
      for (final (key, box) in [
        ('suppliers', HiveService.suppliersBox),
        ('purchases', HiveService.purchasesBox),
        ('supplierPayments', HiveService.supplierPaymentsBox),
      ]) {
        for (final e in (data[key] as List?) ?? const []) {
          final map = Map<String, dynamic>.from(e);
          box.put(map['id'], map);
        }
      }

      // The activity log is merged, not replaced: the backup's entries are
      // added to this phone's, so a restore can't wipe out the record.
      final log = (data['auditLog'] as List?) ?? [];
      for (final e in log) {
        final map = Map<String, dynamic>.from(e);
        HiveService.auditLogBox.put(map['id'], map);
      }

      // Import staff
      final staff = (data['staff'] as List?) ?? [];
      final staffBox = HiveService.staffBox;
      for (final s in staff) {
        final map = Map<String, dynamic>.from(s);
        staffBox.put(map['id'], map);
      }

      // Import active cashier
      if (data['activeCashierId'] != null) {
        staffBox.put('activeCashierId', data['activeCashierId']);
      }

      // Import settings
      if (data['settings'] != null) {
        final settingsBox = Hive.box('settings');
        settingsBox.put('shop', Map<String, dynamic>.from(data['settings']));
      }

      // Import receipt settings
      if (data['receiptSettings'] != null) {
        final settingsBox = Hive.box('settings');
        settingsBox.put(
          'receipt',
          Map<String, dynamic>.from(data['receiptSettings']),
        );
      }

      // Import categories — normalise each entry so Hive stores plain maps
      // (JSON decoding produces _Map<String, dynamic>, which CategoryModel
      // reads back fine, but explicit conversion keeps the box consistent).
      final categories = (data['categories'] as List?) ?? [];
      final catBox = Hive.box('categories');
      if (categories.isEmpty) {
        // Old backup without categories: drop whatever is in the box so
        // CategoryController re-seeds its defaults on reload instead of
        // keeping categories that weren't part of the backup.
        await catBox.delete('items');
      } else {
        await catBox.put(
          'items',
          categories.map((c) => Map<String, dynamic>.from(c as Map)).toList(),
        );
      }

      // Import last invoice number
      if (data['lastInvoiceNumber'] != null) {
        final settingsBox = Hive.box('settings');
        settingsBox.put('lastInvoiceNumber', data['lastInvoiceNumber']);
      }

      // ── Prevent trial reset exploit ──
      // If the backup has an earlier (expired) trial_startDate, it means the
      // user exported from an expired trial, cleared data, started a fresh trial,
      // and is now importing the backup. We override the fresh trial with the
      // older expired one so the exploit fails.
      final settingsBox = Hive.box('settings');
      final currentTrialStart = settingsBox.get('trial_startDate') as String?;
      final backupTrialStart = data['trial_startDate'] as String?;
      if (currentTrialStart != null && backupTrialStart != null) {
        final currentDate = DateTime.tryParse(currentTrialStart);
        final backupDate = DateTime.tryParse(backupTrialStart);
        if (currentDate != null &&
            backupDate != null &&
            backupDate.isBefore(currentDate)) {
          // Backup trial is older (expired) — use it instead of fresh one
          await settingsBox.put('trial_startDate', backupTrialStart);
          final backupExpired = data['trial_expired'] as bool?;
          await settingsBox.put('trial_expired', backupExpired ?? true);
          debugPrint(
            '🔒 Trial reset exploit blocked — older trial date restored from backup',
          );
        }
      } else if (backupTrialStart != null) {
        // Backup has trial data but current doesn't — restore from backup
        await settingsBox.put('trial_startDate', backupTrialStart);
        await settingsBox.put('trial_expired', data['trial_expired'] ?? false);
        if (data['trial_customerPhone'] != null) {
          await settingsBox.put(
            'trial_customerPhone',
            data['trial_customerPhone'],
          );
        }
      }

      // Reload all controllers
      await _reloadAllControllers();

      AuditLogController.record(
        AuditAction.backupRestored,
        [
          '${(data['sales'] as List?)?.length ?? 0} sales',
          '${(data['products'] as List?)?.length ?? 0} products',
          '${(data['customers'] as List?)?.length ?? 0} customers',
        ].join(' · '),
      );

      return true;
    } catch (e) {
      Get.snackbar(
        "Import failed",
        "Could not import backup: $e",
        snackPosition: SnackPosition.BOTTOM,
        duration: const Duration(seconds: 5),
      );
      return false;
    }
  }

  /// Clear all data from Hive boxes (used before replace import).
  /// Preserves license and auto-backup data so the app stays activated.
  static Future<void> _clearAllData() async {
    // Save license data before wiping settings box
    final settingsBox = Hive.box('settings');
    final preservedKeys = <String, dynamic>{};
    for (final key in [
      'license_activated',
      'license_key',
      'license_shopName',
      'license_expiresAt',
      'license_plan',
      'license_lastVerified',
      'license_clockHigh',
      'license_pin',
      'license_pinHash',
      'license_pinEnabled',
      'license_deactivationReason',
      'license_cert',
      'trial_startDate',
      'trial_expired',
      'trial_customerPhone',
      'trial_registrationPending',
      'trial_days',
      'autoBackup_enabled',
      'autoBackup_frequency',
      'autoBackup_lastBackup',
      'autoBackup_maxBackups',
      'autoBackup_keepLast',
      'web_deviceId', // Preserve web browser fingerprint across imports
      // A restore must not make this phone look like a new device.
      'device_androidId',
      'local_deviceId',
      // Keep the Google Drive connection intact across a restore,
      // otherwise the account tile shows an empty name/photo/email.
      'driveBackup_enabled',
      'driveBackup_email',
      'driveBackup_name',
      'driveBackup_photo',
      'driveBackup_lastBackup',
    ]) {
      final value = settingsBox.get(key);
      if (value != null) {
        preservedKeys[key] = value;
      }
    }

    await HiveService.productBox.clear();
    await HiveService.salesBox.clear();
    await Hive.box('expenses').clear();
    await HiveService.returnsBox.clear();
    await HiveService.customersBox.clear();
    await HiveService.creditPaymentsBox.clear();
    await HiveService.shiftsBox.clear();
    await HiveService.dayClosingsBox.clear();
    await HiveService.suppliersBox.clear();
    await HiveService.purchasesBox.clear();
    await HiveService.supplierPaymentsBox.clear();
    await HiveService.staffBox.clear();
    await Hive.box('categories').clear();
    await settingsBox.clear();

    // Restore preserved license + auto-backup data
    for (final entry in preservedKeys.entries) {
      await settingsBox.put(entry.key, entry.value);
    }
  }

  /// Reload all controllers so they pick up the imported data.
  static Future<void> _reloadAllControllers() async {
    try {
      Get.find<ProductsController>().loadProducts();
    } catch (_) {}
    try {
      Get.find<SalesController>().loadSales();
    } catch (_) {}
    try {
      Get.find<ExpensesController>().loadExpenses();
    } catch (_) {}
    try {
      Get.find<ReturnsController>().loadReturns();
    } catch (_) {}
    try {
      Get.find<CustomersController>().loadCustomers();
    } catch (_) {}
    try {
      Get.find<SuppliersController>().load();
    } catch (_) {}
    try {
      Get.find<StaffController>().loadStaff();
    } catch (_) {}
    try {
      Get.find<ShiftsController>().load();
    } catch (_) {}
    try {
      Get.find<DayClosingsController>().load();
    } catch (_) {}
    try {
      Get.find<AuditLogController>().load();
    } catch (_) {}
    try {
      Get.find<SettingsController>().loadSettings();
    } catch (_) {}
    try {
      Get.find<CategoryController>().loadCategories();
    } catch (_) {}
  }
}

/// Summary of a backup file's contents.
class BackupSummary {
  final String exportedAt;
  final int version;
  final int productCount;
  final int saleCount;
  final int expenseCount;
  final int returnCount;
  final int customerCount;
  final int staffCount;
  final int categoryCount;
  final bool hasSettings;

  BackupSummary({
    required this.exportedAt,
    required this.version,
    required this.productCount,
    required this.saleCount,
    required this.expenseCount,
    required this.returnCount,
    required this.customerCount,
    required this.staffCount,
    required this.categoryCount,
    required this.hasSettings,
  });

  int get totalRecords =>
      productCount +
      saleCount +
      expenseCount +
      returnCount +
      categoryCount +
      customerCount +
      staffCount;

  /// Products the free plan will leave out of a restore (0 on Premium).
  int get productsOverFreeLimit {
    if (LicenseService.isPremium) return 0;
    final over = productCount - LicenseService.freeMaxProducts;
    return over > 0 ? over : 0;
  }

  /// When the backup was made, or null if the file doesn't say.
  DateTime? get exportedDate => DateTime.tryParse(exportedAt);

  String get formattedDate {
    try {
      final dt = DateTime.parse(exportedAt);
      return '${dt.day}/${dt.month}/${dt.year} ${dt.hour}:${dt.minute.toString().padLeft(2, '0')}';
    } catch (_) {
      return exportedAt;
    }
  }
}
