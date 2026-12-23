import 'package:ad_shop_pos/app/routes/app_routes.dart';
import 'package:ad_shop_pos/data/services/license_service.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

import 'pin_lock_screen.dart';

/// Asks for the PIN again when the app comes back after being in the
/// background for a while.
///
/// The lock screen is pushed on top of whatever was open and simply closes
/// after the right PIN, so a cart or form in progress is not lost.
/// Short trips (sharing a receipt to WhatsApp, the camera) stay unlocked.
class AppLock with WidgetsBindingObserver {
  AppLock._();

  static final AppLock instance = AppLock._();

  /// How long the app may sit in the background before it locks.
  static const grace = Duration(minutes: 1);

  /// Screens that are already a lock, or come before one exists.
  static const _exempt = {
    Routes.pinLock,
    Routes.pinSetup,
    Routes.activation,
    Routes.onboarding,
  };

  bool _attached = false;
  bool _showing = false;
  DateTime? _leftAt;

  void attach() {
    if (_attached) return;
    _attached = true;
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.hidden:
      case AppLifecycleState.paused:
        _leftAt ??= DateTime.now();
      case AppLifecycleState.resumed:
        final leftAt = _leftAt;
        _leftAt = null;
        if (leftAt != null && DateTime.now().difference(leftAt) >= grace) {
          _lock();
        }
      case AppLifecycleState.inactive:
      case AppLifecycleState.detached:
        break;
    }
  }

  Future<void> _lock() async {
    if (_showing || !LicenseService.isPinEnabled) return;
    if (_exempt.contains(Get.currentRoute)) return;
    _showing = true;
    try {
      await Get.to<void>(
        () => const PinLockScreen(closeOnUnlock: true),
        fullscreenDialog: true,
        transition: Transition.fadeIn,
        duration: const Duration(milliseconds: 150),
        popGesture: false,
        preventDuplicates: false,
      );
    } finally {
      _showing = false;
    }
  }
}
