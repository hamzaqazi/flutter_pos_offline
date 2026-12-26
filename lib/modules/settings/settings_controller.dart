import 'package:ad_shop_pos/data/services/change_notes.dart';
import 'package:ad_shop_pos/modules/audit/audit_log_controller.dart';
import 'package:ad_shop_pos/data/models/audit_entry_model.dart';
import 'package:get/get.dart';

import '../../data/models/shop_settings_model.dart';
import '../../data/models/receipt_settings_model.dart';
import '../../data/services/settings_service.dart';
import 'package:ad_shop_pos/data/services/auto_backup_service.dart';

class SettingsController extends GetxController {
  final settings = ShopSettingsModel().obs;
  final receiptSettings = ReceiptSettingsModel().obs;

  @override
  void onInit() {
    loadSettings();
    super.onInit();
  }

  void loadSettings() {
    settings.value = SettingsService.getSettings();
    receiptSettings.value = SettingsService.getReceiptSettings();
  }

  void updateSettings(ShopSettingsModel newSettings) {
    final what = ChangeNotes.settings(settings.value, newSettings);
    AutoBackupService.markDataChanged();
    SettingsService.saveSettings(newSettings);
    settings.value = newSettings;
    if (what.isNotEmpty) {
      AuditLogController.record(AuditAction.settingsChanged, what);
    }
  }

  void updateReceiptSettings(ReceiptSettingsModel newSettings) {
    final what = ChangeNotes.receipt(receiptSettings.value, newSettings);
    AutoBackupService.markDataChanged();
    SettingsService.saveReceiptSettings(newSettings);
    receiptSettings.value = newSettings;
    if (what.isNotEmpty) {
      AuditLogController.record(AuditAction.settingsChanged, what);
    }
  }

  String get shopName => settings.value.shopName;
  String get address => settings.value.address;
  String get phone => settings.value.phone;
  String get receiptFooter => settings.value.receiptFooter;
  String get currencySymbol => settings.value.currencySymbol;
  double get taxRate => settings.value.taxRate;
  bool get taxInclusive => settings.value.taxInclusive;
}
