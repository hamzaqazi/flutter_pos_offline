import 'package:ad_shop_pos/data/models/day_close_model.dart';
import 'package:ad_shop_pos/data/services/auto_backup_service.dart';
import 'package:ad_shop_pos/data/services/hive_service.dart';
import 'package:get/get.dart';
import 'package:ad_shop_pos/app/utils/formatters.dart';
import 'package:ad_shop_pos/modules/audit/audit_log_controller.dart';
import 'package:ad_shop_pos/data/models/audit_entry_model.dart';

/// Saved end-of-day closes, one per day.
class DayClosingsController extends GetxController {
  final closings = <DayCloseModel>[].obs;

  @override
  void onInit() {
    load();
    super.onInit();
  }

  void load() {
    closings.assignAll(
      HiveService.dayClosingsBox.values.whereType<Map>().map(
        (e) => DayCloseModel.fromMap(Map<dynamic, dynamic>.from(e)),
      ),
    );
    _sort();
  }

  /// [day]'s close, if it was closed.
  DayCloseModel? closeOf(DateTime day) {
    final id = DayCloseModel.idFor(day);
    for (final c in closings) {
      if (c.id == id) return c;
    }
    return null;
  }

  bool dayIsClosed(DateTime day) => closeOf(day) != null;

  /// Saves [close], replacing any earlier close of the same day.
  void save(DayCloseModel close) {
    AutoBackupService.markDataChanged();
    final again = closeOf(close.day) != null;
    final diff = close.difference;
    AuditLogController.record(
      AuditAction.dayClosed,
      [
        '${again ? 'Counted again' : 'Closed'} ${Formatters.dateShort(close.day)}',
        'counted ${Formatters.currency(close.counted)}',
        diff.abs() < 1
            ? 'matches'
            : diff < 0
            ? '${Formatters.currency(-diff)} short'
            : '${Formatters.currency(diff)} over',
      ].join(' · '),
      refId: close.id,
      amount: close.counted,
    );
    HiveService.dayClosingsBox.put(close.id, close.toMap());
    closings.removeWhere((c) => c.id == close.id);
    closings.add(close);
    _sort();
  }

  /// Reopens a day by removing its close.
  void remove(String id) {
    AutoBackupService.markDataChanged();
    closings.removeWhere((c) => c.id == id);
    HiveService.dayClosingsBox.delete(id);
  }

  /// Newest day first.
  void _sort() => closings.sort((a, b) => b.id.compareTo(a.id));
}
