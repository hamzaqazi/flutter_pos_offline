import 'package:ad_shop_pos/data/models/shift_model.dart';
import 'package:ad_shop_pos/data/services/auto_backup_service.dart';
import 'package:ad_shop_pos/data/services/hive_service.dart';
import 'package:get/get.dart';
import 'package:ad_shop_pos/data/services/shifts.dart';
import 'package:ad_shop_pos/app/utils/formatters.dart';
import 'package:ad_shop_pos/modules/audit/audit_log_controller.dart';
import 'package:ad_shop_pos/data/models/audit_entry_model.dart';

/// Clock-in and clock-out records (the time sheet).
class ShiftsController extends GetxController {
  final shifts = <ShiftModel>[].obs;

  @override
  void onInit() {
    load();
    super.onInit();
  }

  void load() {
    shifts.assignAll(
      HiveService.shiftsBox.values.whereType<Map>().map(
        (e) => ShiftModel.fromMap(Map<dynamic, dynamic>.from(e)),
      ),
    );
  }

  /// [personId]'s shift that is still running, if any.
  ShiftModel? openShiftOf(String personId) {
    for (final s in shifts) {
      if (s.personId == personId && s.isOpen) return s;
    }
    return null;
  }

  /// Everyone on shift right now, earliest first.
  List<ShiftModel> get onShift =>
      shifts.where((s) => s.isOpen).toList()
        ..sort((a, b) => a.clockIn.compareTo(b.clockIn));

  /// Starts a shift for [personId]. Does nothing if one is already running.
  ShiftModel clockIn(String personId, String name, {double? openingCash}) {
    final open = openShiftOf(personId);
    if (open != null) return open;
    final now = DateTime.now();
    final shift = ShiftModel(
      id: now.microsecondsSinceEpoch.toString(),
      personId: personId,
      name: name,
      clockIn: now,
      openingCash: openingCash,
    );
    _save(shift);
    return shift;
  }

  /// Ends [personId]'s running shift now. Null when they were not on shift.
  ShiftModel? clockOut(String personId, {double? countedCash}) {
    final open = openShiftOf(personId);
    if (open == null) return null;
    final closed = open.copyWith(
      clockOut: DateTime.now(),
      countedCash: countedCash,
    );
    _save(closed);
    return closed;
  }

  /// Saves times a manager corrected by hand.
  void updateShift(ShiftModel shift) {
    final before = shifts.firstWhereOrNull((s) => s.id == shift.id);
    _save(shift.copyWith(edited: true));
    String t(DateTime? d) => d == null ? 'still on' : Shifts.time(d);
    AuditLogController.record(
      AuditAction.shiftEdited,
      [
        '${shift.name}, ${Formatters.dateShort(shift.clockIn)}',
        if (before != null)
          '${t(before.clockIn)}–${t(before.clockOut)} → '
              '${t(shift.clockIn)}–${t(shift.clockOut)}',
      ].join(' · '),
      refId: shift.id,
    );
  }

  void deleteShift(String id) {
    AutoBackupService.markDataChanged();
    final s = shifts.firstWhereOrNull((x) => x.id == id);
    if (s != null) {
      AuditLogController.record(
        AuditAction.shiftDeleted,
        '${s.name}, ${Formatters.dateShort(s.clockIn)} · '
        '${Shifts.time(s.clockIn)}–${s.clockOut == null ? 'still on' : Shifts.time(s.clockOut!)}',
        refId: id,
      );
    }
    shifts.removeWhere((s) => s.id == id);
    HiveService.shiftsBox.delete(id);
  }

  void _save(ShiftModel shift) {
    AutoBackupService.markDataChanged();
    HiveService.shiftsBox.put(shift.id, shift.toMap());
    final i = shifts.indexWhere((s) => s.id == shift.id);
    if (i == -1) {
      shifts.add(shift);
    } else {
      shifts[i] = shift;
    }
  }
}
