import 'package:ad_shop_pos/modules/audit/audit_log_controller.dart';
import 'package:ad_shop_pos/data/models/audit_entry_model.dart';
import 'package:ad_shop_pos/app/theme/app_theme.dart';
import 'package:ad_shop_pos/data/services/license_service.dart';
import 'package:ad_shop_pos/modules/staff/staff_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';

import 'pin_pad.dart';

/// Create or change the app PIN.
///
/// Two ways in:
/// * First run (after activation) — nothing to go back to, so the top-right
///   action is "Skip", which continues without a PIN.
/// * From More → PIN lock — a Cancel button returns to Settings and leaves
///   the existing PIN untouched; on success the screen pops with `true`.
class PinSetupScreen extends StatefulWidget {
  const PinSetupScreen({super.key});

  @override
  State<PinSetupScreen> createState() => _PinSetupScreenState();
}

class _PinSetupScreenState extends State<PinSetupScreen> {
  static const _length = 4;

  final _dotsKey = GlobalKey<PinDotsState>();
  String _pin = '';
  String _confirmPin = '';
  bool _isConfirmStep = false;
  bool _mismatch = false;
  bool _saving = false;

  /// The PIN typed is already a staff member's (each PIN must say who is
  /// signing in, so the owner's can't be the same as a staff PIN).
  bool _taken = false;

  bool _staffUses(String pin) {
    if (!Get.isRegistered<StaffController>()) return false;
    return Get.find<StaffController>().staff.any(
      (s) => s.hasPin && LicenseService.pinMatchesHash(pin, s.pinHash),
    );
  }

  /// True when opened from Settings (there's a screen to go back to).
  bool get _fromSettings => Navigator.of(context).canPop();
  final bool _isChange = LicenseService.isPinEnabled;

  void _onDigit(String digit) {
    if (_saving) return;
    setState(() {
      _mismatch = false;
      _taken = false;
      if (!_isConfirmStep) {
        if (_pin.length < _length) _pin += digit;
        if (_pin.length == _length && _staffUses(_pin)) {
          _taken = true;
          _dotsKey.currentState?.shake();
          _pin = '';
          return;
        }
        if (_pin.length == _length) {
          // Short pause so the 4th dot is seen filling before the step changes.
          Future.delayed(const Duration(milliseconds: 150), () {
            if (mounted && _pin.length == _length) {
              setState(() => _isConfirmStep = true);
            }
          });
        }
      } else {
        if (_confirmPin.length < _length) _confirmPin += digit;
        if (_confirmPin.length == _length) _submit();
      }
    });
  }

  void _onDelete() {
    setState(() {
      _mismatch = false;
      if (!_isConfirmStep) {
        if (_pin.isNotEmpty) _pin = _pin.substring(0, _pin.length - 1);
      } else if (_confirmPin.isNotEmpty) {
        _confirmPin = _confirmPin.substring(0, _confirmPin.length - 1);
      } else {
        // Deleting past the start of the confirm step goes back to step 1.
        _isConfirmStep = false;
        _pin = _pin.substring(0, _pin.length - 1);
      }
    });
  }

  Future<void> _submit() async {
    if (_pin != _confirmPin) {
      _dotsKey.currentState?.shake();
      setState(() => _mismatch = true);
      await Future.delayed(const Duration(milliseconds: 450));
      if (!mounted) return;
      setState(() {
        _pin = '';
        _confirmPin = '';
        _isConfirmStep = false;
      });
      return;
    }

    _saving = true;
    await LicenseService.setPin(_pin);
    if (_fromSettings) {
      AuditLogController.record(
        _isChange ? AuditAction.pinChanged : AuditAction.pinOn,
        _isChange ? 'App PIN changed' : 'App opens with a PIN',
      );
    }

    if (_fromSettings) {
      Get.back(result: true);
      Get.snackbar(
        _isChange ? 'PIN changed' : 'PIN lock is on',
        _isChange
            ? 'Use your new PIN next time you open the app.'
            : "You'll be asked for this PIN each time you open the app.",
        snackPosition: SnackPosition.BOTTOM,
        backgroundColor: AppColors.snackBar,
        colorText: Colors.white,
      );
    } else {
      Get.offAllNamed('/');
    }
  }

  Future<void> _skip() async {
    await LicenseService.setPin('');
    Get.offAllNamed('/');
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final fromSettings = _fromSettings;
    final current = _isConfirmStep ? _confirmPin : _pin;

    final title = _isConfirmStep
        ? 'Confirm your PIN'
        : (_isChange ? 'Enter a new PIN' : 'Create a PIN');

    final String message;
    final Color messageColor;
    if (_mismatch) {
      message = "PINs didn't match. Try again.";
      messageColor = AppColors.danger;
    } else if (_taken) {
      message = 'A staff member uses this PIN. Pick another.';
      messageColor = AppColors.danger;
    } else if (_isConfirmStep) {
      message = 'Enter the same 4 digits again.';
      messageColor = AppColors.textSecondary;
    } else {
      message = "You'll enter it each time you open the app.";
      messageColor = AppColors.textSecondary;
    }

    return PopScope(
      canPop: fromSettings,
      child: Scaffold(
        appBar: AppBar(
          automaticallyImplyLeading: false,
          backgroundColor: Colors.transparent,
          surfaceTintColor: Colors.transparent,
          systemOverlayStyle: theme.brightness == Brightness.dark
              ? SystemUiOverlayStyle.light
              : SystemUiOverlayStyle.dark,
          actions: [
            if (fromSettings)
              TextButton(
                onPressed: () => Get.back(),
                child: const Text('Cancel'),
              )
            else
              TextButton(
                onPressed: _skip,
                child: Text(
                  'Skip',
                  style: TextStyle(color: AppColors.textSecondary),
                ),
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
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 180),
                child: Text(
                  title,
                  key: ValueKey(title),
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.3,
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              SizedBox(
                height: 20,
                child: Text(
                  message,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: messageColor,
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.xl),
              PinDots(
                key: _dotsKey,
                filled: current.length,
                length: _length,
                error: _mismatch || _taken,
              ),
              const SizedBox(height: AppSpacing.md),
              // Step indicator: which of the two entries this is.
              Text(
                'Step ${_isConfirmStep ? 2 : 1} of 2',
                style: theme.textTheme.labelMedium?.copyWith(
                  color: AppColors.textTertiary,
                ),
              ),
              const Spacer(flex: 2),
              PinPad(onDigit: _onDigit, onDelete: _onDelete),
              const SizedBox(height: AppSpacing.lg),
            ],
          ),
        ),
      ),
    );
  }
}
