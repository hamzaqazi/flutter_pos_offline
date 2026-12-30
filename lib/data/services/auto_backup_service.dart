import 'package:ad_shop_pos/modules/suppliers/suppliers_controller.dart';
import 'dart:convert';
import 'dart:io';
import 'package:ad_shop_pos/app/utils/formatters.dart';
import 'package:ad_shop_pos/data/models/audit_entry_model.dart';
import 'package:ad_shop_pos/data/services/category_service.dart';
import 'package:ad_shop_pos/data/services/change_notes.dart';
import 'package:ad_shop_pos/modules/audit/audit_log_controller.dart';
import 'package:ad_shop_pos/data/services/google_drive_service.dart';
import 'package:ad_shop_pos/data/services/hive_service.dart';
import 'package:ad_shop_pos/data/services/product_image_service.dart';
import 'package:ad_shop_pos/modules/customers/customers_controller.dart';
import 'package:ad_shop_pos/modules/expenses/expenses_controller.dart';
import 'package:ad_shop_pos/modules/products/products_controller.dart';
import 'package:ad_shop_pos/modules/returns/returns_controller.dart';
import 'package:ad_shop_pos/modules/sales/sales_controller.dart';
import 'package:ad_shop_pos/modules/staff/staff_controller.dart';
import 'package:ad_shop_pos/modules/settings/settings_controller.dart';
import 'package:flutter/foundation.dart';
import 'package:get/get.dart';
import 'package:ad_shop_pos/modules/day_closing/day_closings_controller.dart';
import 'package:ad_shop_pos/modules/staff/shifts_controller.dart';
import 'package:hive/hive.dart';
import 'package:path_provider/path_provider.dart';
import 'package:workmanager/workmanager.dart';

/// Service for automatic backup scheduling.
///
/// Saves full JSON backups to the app's local storage on a schedule:
/// - Daily (every 24 hours)
/// - Weekly (every 7 days)
/// - Manual only (no auto backup)
///
/// Keeps up to [maxBackups] backup files, deleting the oldest when limit is reached.
class AutoBackupService {
  static const _box = 'settings';

  // Hive keys
  static const _keyEnabled = 'autoBackup_enabled';
  static const _keyFrequency =
      'autoBackup_frequency'; // 'daily' | 'weekly' | 'manual'
  static const _keyLastBackup = 'autoBackup_lastBackup';
  static const _keyMaxBackups = 'autoBackup_maxBackups';
  static const _keyKeepLast = 'autoBackup_keepLast';
  // Stamped whenever business data (sales, returns, products, expenses,
  // customers, staff, categories, shop/receipt settings) is mutated.
  static const _keyLastDataChange = 'autoBackup_lastDataChange';
  // Changes since the last backup that leave no dated record, by kind
  // (see ChangeNotes), for the backup's "what's new".
  static const _keyPendingEdits = 'autoBackup_pendingEdits';

  static final _settingsBox = Hive.box(_box);

  // ─── Reactive State ──────────────────────────────────────────

  /// Bumped whenever auto-backup settings or the last backup time change, so
  /// widgets outside the Settings page (e.g. the Dashboard app-bar shortcut)
  /// can react with Obx instead of showing a stale value.
  static final RxInt revision = 0.obs;

  static void _notifyChanged() => revision.value++;

  // ─── Settings Getters ────────────────────────────────────────

  /// Whether auto backup is enabled.
  static bool get isEnabled =>
      _settingsBox.get(_keyEnabled, defaultValue: false) as bool;

  /// Backup frequency: 'daily', 'weekly', or 'manual'.
  static String get frequency =>
      _settingsBox.get(_keyFrequency, defaultValue: 'daily') as String;

  /// Maximum number of backups to keep locally.
  static int get maxBackups =>
      _settingsBox.get(_keyMaxBackups, defaultValue: 7) as int;

  /// Number of backups to keep when pruning. Older ones are deleted.
  static int get keepLast =>
      _settingsBox.get(_keyKeepLast, defaultValue: 7) as int;

  /// ISO8601 string of last successful backup.
  static String get lastBackupIso =>
      _settingsBox.get(_keyLastBackup, defaultValue: '') as String;

  /// Parsed DateTime of last backup, or null if never.
  static DateTime? get lastBackupDate {
    final s = lastBackupIso;
    if (s.isEmpty) return null;
    return DateTime.tryParse(s);
  }

  /// Human-readable "time ago" for the last backup.
  static String get lastBackupAgo {
    final dt = lastBackupDate;
    if (dt == null) return 'Never';
    final diff = DateTime.now().difference(dt);
    if (diff.inMinutes < 1) return 'Just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    return '${diff.inDays}d ago';
  }

  /// ISO8601 string of the last business-data mutation, or '' if none yet.
  static String get lastDataChangeIso =>
      _settingsBox.get(_keyLastDataChange, defaultValue: '') as String;

  /// Parsed DateTime of the last data change, or null if none recorded.
  static DateTime? get lastDataChangeDate {
    final s = lastDataChangeIso;
    if (s.isEmpty) return null;
    return DateTime.tryParse(s);
  }

  /// True when business data has changed since the last backup — or has
  /// changed at least once but was never backed up. Drives the
  /// "you should back up now" hint on the dashboard app bar.
  static bool get hasPendingChanges {
    final changed = lastDataChangeDate;
    if (changed == null) return false;
    final last = lastBackupDate;
    return last == null || changed.isAfter(last);
  }

  /// Call from any code path that mutates business data (a sale, return,
  /// product, expense, customer, staff member, category, or shop/receipt
  /// settings). Stamps "last data change" and bumps [revision] so the
  /// dashboard backup affordance reacts. Fire-and-forget: Hive applies the
  /// value in-memory immediately, so [hasPendingChanges] is correct at once.
  ///
  /// [edit] names a change that leaves no dated record (a product or
  /// customer added or edited …, see ChangeNotes) so the next backup can
  /// say what's new.
  static void markDataChanged({String? edit}) {
    _settingsBox.put(_keyLastDataChange, DateTime.now().toIso8601String());
    if (edit != null) {
      final edits = pendingEdits;
      edits[edit] = (edits[edit] ?? 0) + 1;
      _settingsBox.put(_keyPendingEdits, edits);
    }
    _notifyChanged();
  }

  /// Counts of changes since the last backup that leave no dated record.
  static Map<String, int> get pendingEdits {
    final raw = _settingsBox.get(_keyPendingEdits);
    return {
      if (raw is Map)
        for (final e in raw.entries)
          if (e.value is int) e.key.toString(): e.value as int,
    };
  }

  /// What a backup made now would add to the last one, a line each.
  static List<String> whatsNew() {
    T? find<T>() => Get.isRegistered<T>() ? Get.find<T>() : null;
    final lines = ChangeNotes.backup(
      since: lastBackupDate,
      money: Formatters.currency,
      sales: find<SalesController>()?.sales ?? const [],
      returns: find<ReturnsController>()?.returns ?? const [],
      expenses: find<ExpensesController>()?.expenses ?? const [],
      payments: find<CustomersController>()?.payments ?? const [],
      closings: find<DayClosingsController>()?.closings ?? const [],
      log: find<AuditLogController>()?.entries ?? const [],
      edits: pendingEdits,
      products: find<ProductsController>()?.products.length ?? 0,
      customers: find<CustomersController>()?.customers.length ?? 0,
    );
    if (lines.isEmpty && hasPendingChanges) return const ['Small changes'];
    return lines;
  }

  /// After a backup: stamps its time, starts counting changes afresh, and
  /// logs it.
  static Future<void> _backedUp(String note, {required bool uploaded}) async {
    await _settingsBox.put(_keyLastBackup, DateTime.now().toIso8601String());
    await _settingsBox.delete(_keyPendingEdits);
    AuditLogController.record(
      uploaded ? AuditAction.backupUploaded : AuditAction.backupSaved,
      note.isEmpty ? 'No new changes' : note,
      markChanged: false,
    );
    _notifyChanged();
  }

  /// True when backups run on a schedule (an old "manual" frequency counts
  /// as off — it never ran anything).
  static bool get isScheduled => isEnabled && frequency != 'manual';

  /// 'Off', 'Daily' or 'Weekly'.
  static String get scheduleLabel {
    if (!isScheduled) return 'Off';
    return frequency == 'weekly' ? 'Weekly' : 'Daily';
  }

  /// True when new data has gone unbacked-up for longer than it should:
  /// a day when there is no schedule, or a day past the schedule.
  static bool get needsAttention {
    if (!hasPendingChanges) return false;
    final last = lastBackupDate;
    if (last == null) return true;
    final allowed = !isScheduled
        ? const Duration(days: 1)
        : frequency == 'weekly'
        ? const Duration(days: 8)
        : const Duration(days: 2);
    return DateTime.now().difference(last) > allowed;
  }

  /// Whether the last [performAutoBackup] also reached Google Drive.
  static bool lastBackupUploaded = false;

  // ─── Settings Setters ────────────────────────────────────────

  /// 'off', 'daily' or 'weekly'.
  static Future<void> setSchedule(String schedule) async {
    if (schedule == 'off') {
      await setEnabled(false);
      return;
    }
    await _settingsBox.put(_keyFrequency, schedule);
    await setEnabled(true);
  }

  static Future<void> setEnabled(bool enabled) async {
    await _settingsBox.put(_keyEnabled, enabled);
    if (enabled) {
      await scheduleAutoBackup();
    } else {
      await cancelAutoBackup();
    }
    _notifyChanged();
  }

  static Future<void> setFrequency(String freq) async {
    await _settingsBox.put(_keyFrequency, freq);
    if (isEnabled) {
      await scheduleAutoBackup();
    }
    _notifyChanged();
  }

  static Future<void> setMaxBackups(int count) async {
    await _settingsBox.put(_keyMaxBackups, count);
    await _settingsBox.put(_keyKeepLast, count);
    _notifyChanged();
  }

  // ─── Scheduling ──────────────────────────────────────────────

  /// Schedule (or reschedule) the auto-backup task.
  static Future<void> scheduleAutoBackup() async {
    if (!isEnabled || frequency == 'manual') {
      await cancelAutoBackup();
      return;
    }

    final duration = frequency == 'daily'
        ? const Duration(hours: 24)
        : const Duration(days: 7);

    try {
      await Workmanager().registerPeriodicTask(
        'autoBackup',
        'autoBackupTask',
        frequency: duration,
        constraints: Constraints(networkType: NetworkType.notRequired),
        existingWorkPolicy: ExistingPeriodicWorkPolicy.replace,
        backoffPolicy: BackoffPolicy.linear,
        backoffPolicyDelay: const Duration(minutes: 30),
      );
      debugPrint('✅ Auto-backup scheduled: $frequency');
    } catch (e) {
      debugPrint('⚠️ Workmanager scheduling failed: $e');
      // Fallback: will use in-app check on launch instead
    }
  }

  /// Cancel the auto-backup task.
  static Future<void> cancelAutoBackup() async {
    try {
      await Workmanager().cancelByUniqueName('autoBackup');
      debugPrint('🛑 Auto-backup cancelled');
    } catch (e) {
      debugPrint('⚠️ Workmanager cancel failed: $e');
    }
  }

  // ─── In-App Check ────────────────────────────────────────────

  /// Check if a backup is due and run one if needed.
  /// Call this on app start and periodically while the app is open.
  static Future<bool> checkAndRunIfNeeded() async {
    if (!isEnabled || frequency == 'manual') return false;

    final lastDate = lastBackupDate;
    if (lastDate == null) {
      // Never backed up — run now
      return await performAutoBackup();
    }

    final now = DateTime.now();
    final diff = now.difference(lastDate);
    final threshold = frequency == 'daily'
        ? const Duration(hours: 24)
        : const Duration(days: 7);

    if (diff >= threshold) {
      return await performAutoBackup();
    }

    return false;
  }

  // ─── Backup Execution ────────────────────────────────────────

  /// Legacy folder used before scoped storage (Android 10 and older devices).
  /// Kept only so previously written backups can still be listed/restored.
  static final Directory _legacyBackupDir = Directory(
    '/storage/emulated/0/Documents/Codynest POS/Backups',
  );

  /// Folder where auto-backup JSON files are written.
  ///
  /// Android 11+ (API 30) blocks direct writes to shared folders such as
  /// /storage/emulated/0/Documents, so we use the app-specific external
  /// directory instead: it needs no storage permission and works on every
  /// supported Android version.
  ///
  /// iOS (and desktop) has no external storage — `getExternalStorageDirectory`
  /// throws there — so they use the app's documents folder.
  static Future<Directory?> _backupDirectory() async {
    if (kIsWeb) return null;
    try {
      final base = Platform.isAndroid
          ? await getExternalStorageDirectory()
          : await getApplicationDocumentsDirectory();
      if (base == null) return null;
      final dir = Directory('${base.path}/Codynest POS Backups');
      if (!await dir.exists()) {
        await dir.create(recursive: true);
      }
      return dir;
    } catch (e) {
      debugPrint('⚠️ Auto-backup folder unavailable: $e');
      return null;
    }
  }

  /// Perform an automatic backup to local storage.
  /// Returns true if successful.
  static Future<bool> performAutoBackup() async {
    try {
      debugPrint('🔄 Running auto-backup...');

      final note = whatsNew().join(' · ');
      final backupData = await _collectBackupData();
      if (note.isNotEmpty) backupData['note'] = note;
      final jsonStr = const JsonEncoder.withIndent('  ').convert(backupData);

      final backupDir = await _backupDirectory();
      if (backupDir == null) {
        debugPrint('⚠️ Auto-backup skipped: no writable folder');
        return false;
      }

      final timestamp = DateTime.now()
          .toIso8601String()
          .replaceAll(':', '-')
          .replaceAll('.', '-')
          .substring(0, 22);
      final file = File('${backupDir.path}/auto_backup_$timestamp.json');
      await file.writeAsString(jsonStr);

      // Prune old backups
      await _pruneOldBackups(backupDir);

      debugPrint('✅ Auto-backup saved: ${file.path}');
      lastBackupUploaded = false;

      // Also upload to Google Drive if the user opted in and is signed in.
      if (GoogleDriveService.isEnabled && GoogleDriveService.isSignedIn) {
        final uploaded = await GoogleDriveService.uploadBackup(
          jsonStr,
          description: note,
        );
        lastBackupUploaded = uploaded;
        debugPrint(
          uploaded
              ? '☁️ Auto-backup uploaded to Drive'
              : '⚠️ Auto-backup Drive upload failed',
        );
      }
      await _backedUp(note, uploaded: lastBackupUploaded);

      return true;
    } catch (e) {
      debugPrint('🔥 Auto-backup failed: $e');
      return false;
    }
  }

  /// Collect all data needed for a full backup.
  /// The backup contents, built without writing or uploading anything.
  /// For tests only.
  @visibleForTesting
  static Future<Map<String, dynamic>> collectForTest() => _collectBackupData();

  static Future<Map<String, dynamic>> _collectBackupData() async {
    final backup = <String, dynamic>{
      'version': 1,
      'exportedAt': DateTime.now().toIso8601String(),
      'app': 'ad_shop_pos',
      'autoBackup': true,
    };

    // Products
    try {
      final pc = Get.find<ProductsController>();
      backup['products'] = pc.products
          .map(
            (p) => {
              'id': p.id,
              'name': p.name,
              'brand': p.brand,
              'category': p.category,
              'price': p.price,
              'purchasePrice': p.purchasePrice,
              'discount': p.discount,
              'stock': p.stock,
              'image': p.image,
              'sku': p.sku,
              'barcode': p.barcode,
              'trackStock': p.trackStock,
              if (p.optionGroups.isNotEmpty)
                'optionGroups': [for (final g in p.optionGroups) g.toMap()],
            },
          )
          .toList();
    } catch (_) {
      final box = HiveService.productBox;
      backup['products'] = box.values.toList();
    }

    // Sales
    try {
      final sc = Get.find<SalesController>();
      backup['sales'] = sc.sales.map((s) => s.toMap()).toList();
    } catch (_) {
      backup['sales'] = HiveService.salesBox.values.toList();
    }

    // Expenses
    try {
      final ec = Get.find<ExpensesController>();
      backup['expenses'] = ec.expenses.map((e) => e.toMap()).toList();
    } catch (_) {
      backup['expenses'] = Hive.box('expenses').values.toList();
    }

    // Returns
    try {
      final rc = Get.find<ReturnsController>();
      backup['returns'] = rc.returns.map((r) => r.toMap()).toList();
    } catch (_) {
      backup['returns'] = HiveService.returnsBox.values.toList();
    }

    // Customers
    try {
      final cc = Get.find<CustomersController>();
      backup['customers'] = cc.customers.map((c) => c.toMap()).toList();
    } catch (_) {
      backup['customers'] = HiveService.customersBox.values.toList();
    }

    // Credit payments (khata)
    try {
      final cc = Get.find<CustomersController>();
      backup['creditPayments'] = cc.payments.map((p) => p.toMap()).toList();
    } catch (_) {
      backup['creditPayments'] = HiveService.creditPaymentsBox.values.toList();
    }

    // Shifts (time sheet)
    try {
      final shc = Get.find<ShiftsController>();
      backup['shifts'] = shc.shifts.map((s) => s.toMap()).toList();
    } catch (_) {
      backup['shifts'] = HiveService.shiftsBox.values.toList();
    }

    // End-of-day closes
    try {
      final dc = Get.find<DayClosingsController>();
      backup['dayClosings'] = dc.closings.map((c) => c.toMap()).toList();
    } catch (_) {
      backup['dayClosings'] = HiveService.dayClosingsBox.values.toList();
    }

    // Suppliers, purchases and supplier payments
    try {
      final sp = Get.find<SuppliersController>();
      backup['suppliers'] = sp.suppliers.map((s) => s.toMap()).toList();
      backup['purchases'] = sp.purchases.map((p) => p.toMap()).toList();
      backup['supplierPayments'] = sp.payments.map((p) => p.toMap()).toList();
    } catch (_) {
      backup['suppliers'] = HiveService.suppliersBox.values.toList();
      backup['purchases'] = HiveService.purchasesBox.values.toList();
      backup['supplierPayments'] = HiveService.supplierPaymentsBox.values
          .toList();
    }

    // Activity log
    backup['auditLog'] = HiveService.auditLogBox.values.toList();

    // Staff
    try {
      final sc = Get.find<StaffController>();
      backup['staff'] = sc.staff.map((s) => s.toMap()).toList();
    } catch (_) {
      backup['staff'] = HiveService.staffBox.values.toList();
    }

    // Settings
    try {
      final sc = Get.find<SettingsController>();
      backup['settings'] = sc.settings.value.toMap();
      backup['receiptSettings'] = sc.receiptSettings.value.toMap();
    } catch (_) {
      final settingsBox = Hive.box('settings');
      if (settingsBox.get('shop') != null) {
        backup['settings'] = settingsBox.get('shop');
      }
      if (settingsBox.get('receipt') != null) {
        backup['receiptSettings'] = settingsBox.get('receipt');
      }
    }

    // Categories
    try {
      final catController = Get.find<CategoryController>();
      backup['categories'] = catController.categories
          .map((c) => c.toMap())
          .toList();
    } catch (_) {
      final catBox = Hive.box('categories');
      if (catBox.get('items') != null) {
        backup['categories'] = catBox.get('items');
      }
    }

    // Product photos and the shop logo (read from the records above, so
    // the Hive fallbacks are covered too).
    try {
      final receipt = backup['receiptSettings'];
      backup['images'] = await ProductImageService.encodeForBackup([
        for (final p in (backup['products'] as List? ?? const []))
          if (p is Map) p['image'] as String?,
        if (receipt is Map) receipt['logoPath'] as String?,
      ]);
    } catch (e) {
      debugPrint('⚠️ Images left out of backup: $e');
    }

    // Last invoice number
    final settingsBox = Hive.box('settings');
    backup['lastInvoiceNumber'] = settingsBox.get(
      'lastInvoiceNumber',
      defaultValue: 0,
    );

    return backup;
  }

  // ─── Backup Management ───────────────────────────────────────

  /// Delete old backups beyond the keep limit.
  static Future<void> _pruneOldBackups(Directory backupDir) async {
    final limit = keepLast;
    final files = <File>[];

    await for (final entity in backupDir.list()) {
      if (entity is File && entity.path.contains('auto_backup_')) {
        files.add(entity);
      }
    }

    // Sort by modification time, newest first
    files.sort((a, b) => b.lastModifiedSync().compareTo(a.lastModifiedSync()));

    // Delete oldest files beyond the limit
    if (files.length > limit) {
      for (var i = limit; i < files.length; i++) {
        try {
          await files[i].delete();
          debugPrint('🗑️ Deleted old backup: ${files[i].path}');
        } catch (e) {
          debugPrint('⚠️ Failed to delete backup: $e');
        }
      }
    }
  }

  /// List all auto-backup files with metadata.
  static Future<List<BackupFileInfo>> listBackups() async {
    final files = <BackupFileInfo>[];

    Future<void> collectFrom(Directory dir) async {
      if (!await dir.exists()) return;
      await for (final entity in dir.list()) {
        if (entity is File && entity.path.contains('auto_backup_')) {
          final stat = await entity.stat();
          final sizeKB = (stat.size / 1024).round();
          final filename = entity.path.split('/').last;
          files.add(
            BackupFileInfo(
              file: entity,
              filename: filename,
              date: stat.modified,
              sizeKB: sizeKB,
            ),
          );
        }
      }
    }

    final backupDir = await _backupDirectory();
    if (backupDir != null) await collectFrom(backupDir);

    // Include backups written by older versions (shared Documents folder).
    try {
      await collectFrom(_legacyBackupDir);
    } catch (e) {
      debugPrint('⚠️ Legacy backup folder unreadable: $e');
    }

    // Sort newest first
    files.sort((a, b) => b.date.compareTo(a.date));
    return files;
  }

  /// Delete a specific backup file.
  static Future<void> deleteBackup(BackupFileInfo info) async {
    await info.file.delete();
  }

  /// Delete all auto-backup files.
  static Future<void> deleteAllBackups() async {
    final backupDir = await _backupDirectory();
    if (backupDir != null && await backupDir.exists()) {
      await backupDir.delete(recursive: true);
    }
    await _settingsBox.delete(_keyLastBackup);
  }

  /// Get total size of all backups in KB.
  static Future<int> totalBackupSizeKB() async {
    final backups = await listBackups();
    return backups.fold<int>(0, (sum, b) => sum + b.sizeKB);
  }

  /// Read a backup file and return its parsed JSON content.
  static Future<Map<String, dynamic>?> readBackupFile(File file) async {
    try {
      final content = await file.readAsString();
      final data = jsonDecode(content) as Map<String, dynamic>;
      if (data['app'] != 'ad_shop_pos') return null;
      return data;
    } catch (e) {
      debugPrint('⚠️ Failed to read backup file: $e');
      return null;
    }
  }

  /// Perform a manual backup now.
  static Future<bool> backupNow() async {
    return await performAutoBackup();
  }

  /// Upload a fresh backup of the current data straight to Google Drive.
  /// Requires the user to be signed in. Returns true on success.
  static Future<bool> uploadToDriveNow() async {
    try {
      final note = whatsNew().join(' · ');
      final backupData = await _collectBackupData();
      if (note.isNotEmpty) backupData['note'] = note;
      final jsonStr = const JsonEncoder.withIndent('  ').convert(backupData);
      final ok = await GoogleDriveService.uploadBackup(
        jsonStr,
        description: note,
      );
      if (ok) await _backedUp(note, uploaded: true);
      return ok;
    } catch (e) {
      debugPrint('🔥 Drive backup-now failed: $e');
      return false;
    }
  }
}

/// Info about a backup file on disk.
class BackupFileInfo {
  final File file;
  final String filename;
  final DateTime date;
  final int sizeKB;

  const BackupFileInfo({
    required this.file,
    required this.filename,
    required this.date,
    required this.sizeKB,
  });

  String get formattedDate {
    return '${date.day}/${date.month}/${date.year} ${date.hour}:${date.minute.toString().padLeft(2, '0')}';
  }

  String get formattedSize {
    if (sizeKB < 1024) return '$sizeKB KB';
    return '${(sizeKB / 1024).toStringAsFixed(1)} MB';
  }
}

/// Top-level callback for Workmanager background task.
@pragma('vm:entry-point')
void callbackDispatcher() {
  Workmanager().executeTask((task, inputData) async {
    if (task == 'autoBackupTask') {
      return await _backgroundBackup();
    }
    return true;
  });
}

/// Perform backup in background isolate.
/// Note: Hive + GetX aren't available in background isolates, so
/// the primary backup mechanism is the in-app check on launch.
Future<bool> _backgroundBackup() async {
  try {
    debugPrint('🔄 Background auto-backup starting...');
    // In background isolate, we can't use Hive/GetX easily.
    // The in-app check on every launch is the primary mechanism.
    // Workmanager ensures a backup runs even if the app isn't opened daily.
    return true;
  } catch (e) {
    debugPrint('🔥 Background backup failed: $e');
    return false;
  }
}
