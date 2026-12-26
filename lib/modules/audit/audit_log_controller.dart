import 'package:hive/hive.dart';
import 'package:ad_shop_pos/data/models/audit_entry_model.dart';
import 'package:ad_shop_pos/data/services/access.dart';
import 'package:ad_shop_pos/data/services/auto_backup_service.dart';
import 'package:ad_shop_pos/data/services/hive_service.dart';
import 'package:get/get.dart';

/// The activity log: voids, refunds, discounts, deletions and other
/// sensitive actions, with who did them and who approved them.
///
/// Add-only. Nothing in the app edits or removes an entry, and restoring a
/// backup adds the backup's entries to the log instead of replacing it.
class AuditLogController extends GetxController {
  final entries = <AuditEntryModel>[].obs;

  /// Who approved the action being recorded next, set by the approval sheet
  /// and used once. An approval only counts for a few minutes, so it can't
  /// end up on some unrelated action later.
  static String? _approver;
  static DateTime? _approvedAt;

  static set pendingApprover(String? name) {
    _approver = name;
    _approvedAt = name == null ? null : DateTime.now();
  }

  /// The approver for the action about to be recorded, without using it up.
  static String peekApprover() {
    final fresh =
        _approvedAt != null &&
        DateTime.now().difference(_approvedAt!) < const Duration(minutes: 5);
    return fresh ? (_approver ?? '') : '';
  }

  static String _takeApprover() {
    final fresh =
        _approvedAt != null &&
        DateTime.now().difference(_approvedAt!) < const Duration(minutes: 5);
    final name = fresh ? (_approver ?? '') : '';
    pendingApprover = null;
    return name;
  }

  @override
  void onInit() {
    load();
    super.onInit();
  }

  void load() {
    entries.assignAll(
      HiveService.auditLogBox.values
          .whereType<Map>()
          .map(AuditEntryModel.fromMap)
          .whereType<AuditEntryModel>(),
    );
    entries.sort((a, b) => b.at.compareTo(a.at));
  }

  /// Adds an entry for whoever is signed in now.
  ///
  /// A settings or staff change with the same summary by the same person
  /// within two minutes is written once, so editing a setting field by field doesn't
  /// fill the log. [markChanged] is false for entries about backups
  /// themselves, which would otherwise ask for another backup at once.
  static void record(
    AuditAction action,
    String summary, {
    String refId = '',
    double amount = 0,
    bool markChanged = true,
  }) {
    final staff = Access.currentStaff;
    final now = DateTime.now();
    final personId = staff?.id ?? Access.ownerId;
    if (Get.isRegistered<AuditLogController>() &&
        (action == AuditAction.settingsChanged ||
            action == AuditAction.staffChanged)) {
      final recent = Get.find<AuditLogController>().entries.firstWhereOrNull(
        (e) => now.difference(e.at) < const Duration(minutes: 2),
      );
      if (recent != null &&
          recent.action == action &&
          recent.summary == summary &&
          recent.personId == personId) {
        return;
      }
    }
    final approver = _takeApprover();
    final entry = AuditEntryModel(
      id: '${now.microsecondsSinceEpoch}-${action.name}',
      at: now,
      action: action,
      personId: personId,
      personName: staff?.name ?? 'Owner',
      // The owner approving their own action is no approval worth showing.
      approvedBy: approver == (staff?.name ?? 'Owner') ? '' : approver,
      summary: summary,
      refId: refId,
      amount: amount,
    );
    if (!Hive.isBoxOpen('audit_log')) return;
    HiveService.auditLogBox.put(entry.id, entry.toMap());
    if (markChanged) AutoBackupService.markDataChanged();
    if (Get.isRegistered<AuditLogController>()) {
      Get.find<AuditLogController>().entries.insert(0, entry);
    }
  }
}
