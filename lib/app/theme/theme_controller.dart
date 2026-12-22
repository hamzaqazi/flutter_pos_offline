import 'package:ad_shop_pos/app/theme/app_accent.dart';
import 'package:ad_shop_pos/app/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// Controls the app's light/dark mode and its main (accent) color.
class ThemeController extends GetxController {
  final isDark = false.obs;

  /// Id of the selected [AppAccent]; observe it to rebuild color pickers.
  final accentId = AppAccent.current.id.obs;

  ThemeMode get themeMode => isDark.value ? ThemeMode.dark : ThemeMode.light;

  void toggle() {
    isDark.value = !isDark.value;
    Get.changeThemeMode(themeMode);
  }

  /// Switch the app's main color, save it, and repaint every screen.
  Future<void> setAccent(AppAccent accent) async {
    if (accent.id == AppAccent.current.id) return;
    await AppAccent.save(accent);
    accentId.value = accent.id;

    // Both themes are rebuilt for the new accent. Set them on the root
    // controller directly (Get.changeTheme only swaps one of the two), then
    // force a full rebuild so widgets reading AppColors.seed directly pick
    // up the new color too.
    final root = Get.rootController;
    root.theme = AppTheme.lightTheme;
    root.darkTheme = AppTheme.darkTheme;
    await Get.forceAppUpdate();
  }
}
