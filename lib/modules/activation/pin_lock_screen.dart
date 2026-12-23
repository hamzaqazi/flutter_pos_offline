import 'package:ad_shop_pos/app/theme/app_theme.dart';
import 'package:ad_shop_pos/data/services/license_service.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

import 'pin_pad.dart';
import 'pin_reset_sheet.dart';

class PinLockScreen extends StatefulWidget {
  const PinLockScreen({super.key, this.closeOnUnlock = false});

  /// True when shown over the app after it was in the background: the
  /// right PIN just closes this screen and leaves what was open in place.
  final bool closeOnUnlock;

  @override
  State<PinLockScreen> createState() => _PinLockScreenState();
}

class _PinLockScreenState extends State<PinLockScreen> with PinLockoutMixin {
  final _dotsKey = GlobalKey<PinDotsState>();
  String _pin = '';
  bool _checking = false;

  void _onDigit(String digit) {
    if (pinLocked || _checking || _pin.length >= 4) return;
    setState(() {
      _pin += digit;
      pinError = null;
    });
    if (_pin.length == 4) {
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
      if (!mounted) return;
      if (widget.closeOnUnlock) {
        Navigator.of(context).pop();
      } else {
        Get.offAllNamed('/');
      }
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

    return PopScope(
      canPop: false,
      child: Scaffold(
        body: SafeArea(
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
                LicenseService.shopName.isNotEmpty
                    ? LicenseService.shopName
                    : 'Codynest POS',
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.3,
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              SizedBox(
                height: 20,
                child: Text(
                  pinLocked ? pinLockMessage : (pinError ?? 'Enter your PIN'),
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: pinLocked || pinError != null
                        ? AppColors.danger
                        : AppColors.textSecondary,
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.xl),
              PinDots(
                key: _dotsKey,
                filled: _pin.length,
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
              // Always available, even during a lockout.
              TextButton(
                onPressed: () => showPinResetSheet(context),
                child: Text(
                  'Forgot PIN?',
                  style: TextStyle(color: AppColors.textSecondary),
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
            ],
          ),
        ),
      ),
    );
  }
}
