import 'package:ad_shop_pos/modules/audit/audit_log_controller.dart';
import 'package:ad_shop_pos/data/models/audit_entry_model.dart';
import 'package:ad_shop_pos/data/models/staff_model.dart';
import 'package:ad_shop_pos/data/services/hive_service.dart';
import 'package:get/get.dart';
import 'package:ad_shop_pos/data/services/auto_backup_service.dart';

class StaffController extends GetxController {
  final staff = <StaffModel>[].obs;
  final Rx<String?> activeCashierId = Rx<String?>(null);

  @override
  void onInit() {
    loadStaff();
    _loadActiveCashier();
    super.onInit();
  }

  void loadStaff() {
    final data = HiveService.staffBox.values.toList();
    staff.assignAll(
      data.whereType<Map>().map(
            (e) => StaffModel.fromMap(Map<dynamic, dynamic>.from(e)),
          ),
    );
    _loadActiveCashier();
  }

  void _loadActiveCashier() {
    final id = HiveService.staffBox.get('activeCashierId');
    if (id != null) {
      activeCashierId.value = id.toString();
    }
  }

  void setActiveCashier(String id) {
    activeCashierId.value = id;
    HiveService.staffBox.put('activeCashierId', id);
  }

  void clearActiveCashier() {
    activeCashierId.value = null;
    HiveService.staffBox.delete('activeCashierId');
  }

  StaffModel? get activeCashier {
    if (activeCashierId.value == null) return null;
    try {
      return staff.firstWhere((s) => s.id == activeCashierId.value);
    } catch (_) {
      return null;
    }
  }

  void addStaff(StaffModel member) {
    AutoBackupService.markDataChanged();
    HiveService.staffBox.put(member.id, member.toMap());
    staff.add(member);
    AuditLogController.record(
      AuditAction.staffAdded,
      '${member.name} · ${member.role}',
      refId: member.id,
    );
  }

  void updateStaff(StaffModel member) {
    AutoBackupService.markDataChanged();
    final index = staff.indexWhere((s) => s.id == member.id);
    if (index != -1) {
      final old = staff[index];
      final what = [
        if (old.name != member.name) 'name ${old.name} → ${member.name}',
        if (old.role != member.role) 'role ${old.role} → ${member.role}',
        if (old.pinHash != member.pinHash)
          member.pinHash.isEmpty ? 'PIN removed' : 'PIN changed',
        if (old.phone != member.phone) 'phone',
      ];
      if (what.isNotEmpty) {
        AuditLogController.record(
          AuditAction.staffChanged,
          '${member.name} · ${what.join(', ')}',
        );
      }
      staff[index] = member;
      HiveService.staffBox.put(member.id, member.toMap());
    }
  }

  void deleteStaff(String id) {
    AutoBackupService.markDataChanged();
    if (activeCashierId.value == id) {
      clearActiveCashier();
    }
    final gone = findById(id);
    if (gone != null) {
      AuditLogController.record(
        AuditAction.staffRemoved,
        '${gone.name} · ${gone.role}',
        refId: id,
      );
    }
    staff.removeWhere((s) => s.id == id);
    HiveService.staffBox.delete(id);
  }

  StaffModel? findById(String id) {
    try {
      return staff.firstWhere((s) => s.id == id);
    } catch (_) {
      return null;
    }
  }

  int get totalStaff => staff.length;
}
