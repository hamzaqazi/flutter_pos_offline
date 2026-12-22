import 'package:ad_shop_pos/app/theme/app_theme.dart';
import 'package:ad_shop_pos/data/services/license_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';

import 'pin_pad.dart';

/// Asks for the current PIN before a sensitive change (changing the PIN or
/// turning PIN lock off). Use [PinVerifyScreen.confirm], which resolves to
/// `true` only when the right PIN was entered.
///
/// Wrong tries share the persistent lockout with the unlock screen
/// (see [LicenseService.registerPinFailure]).
class PinVerifyScreen extends StatefulWidget {
  const PinVerifyScreen({
    super.key,
    required this.title,
    required this.message,
  });

  final String title;
  final String message;

  /// Returns true if PIN lock is off (nothing to protect) or the user
  /// entered the current PIN; false if they cancelled.
  static Future<bool> confirm({
    String title = 'Enter current PIN',
    String message = 'Confirm it\'s you before making changes.',
  }) async {
    if (!LicenseService.isPinEnabled) return true;
    final ok = await Get.to<bool>(
      () => PinVerifyScreen(title: title, message: message),
      fullscreenDialog: true,
    );
    return ok == true;
  }

  @override
  State<PinVerifyScreen> createState() => _PinVerifyScreenState();
}

class _PinVerifyScreenState extends State<PinVerifyScreen>
    with PinLockoutMixin {
  static const _length = 4;

  final _dotsKey = GlobalKey<PinDotsState>();
  String _pin = '';
  bool _checking = false;

  void _onDigit(String d) {
    if (pinLocked || _checking || _pin.length >= _length) return;
    setState(() {
      _pin += d;
      pinError = null;
    });
    if (_pin.length == _length) {
      Future.delayed(const Duration(milliseconds: 120), _verify);
    }
  }

  void _onDelete() {
    if (pinLocked || _pin.isEmpty) return;
    setState(() => _pin = _pin.substring(0, _pin.length - 1));
  }

  Future<void> _verify() async {
    if (!mounted) return;
    _checking = true;
    if (LicenseService.verifyPin(_pin)) {
      await LicenseService.resetPinFailures();
      Get.back(result: true);
      return;
    }
    _dotsKey.currentState?.shake();
    setState(() => _pin = '');
    await onWrongPin();
    _checking = false;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    final String message;
    final Color color;
    if (pinLocked) {
      message = pinLockMessage;
      color = AppColors.danger;
    } else if (pinError != null) {
      message = pinError!;
      color = AppColors.danger;
    } else {
      message = widget.message;
      color = AppColors.textSecondary;
    }

    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        systemOverlayStyle: theme.brightness == Brightness.dark
            ? SystemUiOverlayStyle.light
            : SystemUiOverlayStyle.dark,
        actions: [
          TextButton(
            onPressed: () => Get.back(result: false),
            child: const Text('Cancel'),
          ),
          const SizedBox(width: AppSpacing.sm),
        ],
      ),
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            const Spacer(),
            Icon(
              Icons.lock_outline_rounded,
              size: 32,
              color: AppColors.textSecondary,
            ),
            const SizedBox(height: AppSpacing.lg),
            Text(
              widget.title,
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w700,
                letterSpacing: -0.3,
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            SizedBox(
              height: 20,
              child: Text(
                message,
                style: theme.textTheme.bodyMedium?.copyWith(color: color),
              ),
            ),
            const SizedBox(height: AppSpacing.xl),
            PinDots(
              key: _dotsKey,
              filled: _pin.length,
              length: _length,
              error: pinError != null || pinLocked,
            ),
            const Spacer(flex: 2),
            AnimatedOpacity(
              duration: const Duration(milliseconds: 200),
              opacity: pinLocked ? 0.35 : 1,
              child: IgnorePointer(
                ignoring: pinLocked,
                child: PinPad(onDigit: _onDigit, onDelete: _onDelete),
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
          ],
        ),
      ),
    );
  }
}
