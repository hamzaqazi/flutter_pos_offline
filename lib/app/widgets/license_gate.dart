import 'dart:async';

import 'package:ad_shop_pos/app/routes/app_routes.dart';
import 'package:ad_shop_pos/app/theme/app_theme.dart';
import 'package:ad_shop_pos/data/services/license_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';

/// Pauses new sales when the license has gone too long without an online
/// check, or the phone's clock looks wrong. Everything else keeps working.
class LicenseGate {
  LicenseGate._();

  static Future<bool>? _running;

  /// Call before starting or completing a sale. Returns true when the sale
  /// may go ahead. When sales are paused it tries an online check first, so
  /// a connected phone only sees a short "Checking…" moment.
  static Future<bool> ensureCanSell(BuildContext context) {
    if (!LicenseService.salesBlocked) return Future.value(true);
    return _running ??= _ensure(context).whenComplete(() => _running = null);
  }

  static Future<bool> _ensure(BuildContext context) async {
    while (true) {
      final ok = await _checkWithSpinner();
      if (ok) return true;

      if (!LicenseService.isActivated && !LicenseService.isTrialActive) {
        // The server turned the license off — the activation screen says why.
        Get.offAllNamed(Routes.activation);
        return false;
      }
      if (!context.mounted) return false;
      final retry = await _showPausedSheet(context);
      if (!retry) return false;
    }
  }

  /// Runs a license check behind a small blocking spinner.
  static Future<bool> _checkWithSpinner() async {
    unawaited(
      Get.dialog(
        const PopScope(canPop: false, child: Center(child: _CheckingCard())),
        barrierDismissible: false,
      ),
    );
    try {
      await LicenseService.verifyActiveLicense().timeout(
        const Duration(seconds: 12),
        onTimeout: () => false,
      );
    } catch (_) {
      // Offline or unreachable: handled below.
    } finally {
      if (Get.isDialogOpen ?? false) Get.back();
    }
    return !LicenseService.salesBlocked;
  }

  static Future<bool> _showPausedSheet(BuildContext context) async {
    final clock = LicenseService.clockLooksWrong;
    final days = LicenseService.daysSinceVerified;
    final result = await showModalBottomSheet<bool>(
      context: context,
      showDragHandle: true,
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      builder: (ctx) {
        final text = Theme.of(ctx).textTheme;
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.xl,
              0,
              AppSpacing.xl,
              AppSpacing.lg,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Icon(
                  clock ? Icons.schedule_rounded : Icons.wifi_off_rounded,
                  size: 32,
                  color: AppColors.textSecondary,
                ),
                const SizedBox(height: AppSpacing.md),
                Text(
                  clock
                      ? "Check your phone's date and time"
                      : 'Connect to the internet to keep selling',
                  textAlign: TextAlign.center,
                  style: text.titleLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.3,
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                Text(
                  clock
                      ? "Your phone's clock is behind. Turn on automatic date "
                            'and time in Settings, connect to the internet, '
                            'then try again.'
                      : days == null
                      ? 'Your license needs a quick online check before the '
                            'next sale.'
                      : 'Your license was last checked $days days ago. It '
                            'needs a quick online check every '
                            '${LicenseService.offlineGraceDays} days.',
                  textAlign: TextAlign.center,
                  style: text.bodyMedium?.copyWith(
                    color: AppColors.textSecondary,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                Text(
                  'Your products, sales and reports are safe and still open.',
                  textAlign: TextAlign.center,
                  style: text.bodySmall?.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(height: AppSpacing.xl),
                FilledButton(
                  onPressed: () => Navigator.of(ctx).pop(true),
                  child: const Text('Try again'),
                ),
                const SizedBox(height: AppSpacing.sm),
                OutlinedButton(
                  onPressed: () => Navigator.of(ctx).pop(false),
                  child: const Text('Not now'),
                ),
              ],
            ),
          ),
        );
      },
    );
    return result ?? false;
  }
}

class _CheckingCard extends StatelessWidget {
  const _CheckingCard();

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.card,
      borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.xl,
          vertical: AppSpacing.lg,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2.2),
            ),
            const SizedBox(width: AppSpacing.md),
            Text(
              'Checking your license…',
              style: Theme.of(context).textTheme.bodyLarge,
            ),
          ],
        ),
      ),
    );
  }
}

/// Keeps the license check fresh while the app stays open for days: on
/// resume it notes the clock and, at most once a day, re-checks online in
/// the background so sales never pause for a shop that is connected.
class LicenseRefresher with WidgetsBindingObserver {
  LicenseRefresher._();

  static final LicenseRefresher instance = LicenseRefresher._();
  bool _attached = false;
  bool _busy = false;
  bool _trialSynced = false;

  void attach() {
    if (_attached) return;
    _attached = true;
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) refresh();
  }

  Future<void> refresh() async {
    await LicenseService.noteClock();
    if (_busy) return;
    final activated = LicenseService.isActivated;
    final clockWrong = LicenseService.clockLooksWrong;
    // Trials and the free plan need a check to recover from a clock that
    // looks wrong (the check resets it from server time), and once per
    // session to finish an offline trial registration and keep the trial
    // record up to date.
    final trialSync = !activated && LicenseService.hasUsedTrial && !_trialSynced;
    if (!activated && !clockWrong && !trialSync) return;
    final since = LicenseService.daysSinceVerified;
    if (activated &&
        !clockWrong &&
        since != null &&
        since < 1 &&
        !LicenseService.salesBlocked) {
      return;
    }
    _busy = true;
    try {
      await LicenseService.verifyActiveLicense().timeout(
        const Duration(seconds: 15),
        onTimeout: () => true,
      );
      if (trialSync) _trialSynced = true;
      if (activated &&
          !LicenseService.isActivated &&
          !_exempt.contains(Get.currentRoute)) {
        HapticFeedback.mediumImpact();
        Get.offAllNamed(Routes.activation);
      }
    } catch (_) {
      // Offline — try again next time.
    } finally {
      _busy = false;
    }
  }

  static const _exempt = {
    Routes.activation,
    Routes.onboarding,
    Routes.shopType,
    Routes.pinSetup,
  };
}
