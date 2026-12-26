import 'package:ad_shop_pos/modules/audit/audit_log_controller.dart';
import 'package:ad_shop_pos/app/theme/app_theme.dart';
import 'package:ad_shop_pos/data/services/access.dart';
import 'package:ad_shop_pos/modules/activation/pin_lock_screen.dart';
import 'package:ad_shop_pos/modules/activation/pin_pad.dart';
import 'package:ad_shop_pos/modules/staff/staff_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';

/// Lets the action go ahead when whoever is signed in may do [perm];
/// otherwise asks a manager (or the owner, for owner-only things) to
/// approve with their PIN. Returns whether to go ahead.
Future<bool> ensureAccess(BuildContext context, Perm perm) async {
  // Who approves is noted for the activity log; nobody when no approval
  // was needed.
  AuditLogController.pendingApprover = null;
  if (Access.can(perm)) return true;
  final ok = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _ApprovalSheet(perm: perm),
  );
  return ok == true;
}

/// Hands the app to someone else: they enter their own PIN, which signs
/// them in (staff sign-in) or just unlocks for the owner.
Future<void> switchUser() async {
  await Get.to<void>(
    () => const PinLockScreen(closeOnUnlock: true, switchUser: true),
    fullscreenDialog: true,
    transition: Transition.fadeIn,
    duration: const Duration(milliseconds: 150),
  );
}

/// Shows [child] only to someone who may do [perm]. Anyone else sees a
/// locked screen where a manager or the owner can approve this visit.
class AccessGuard extends StatefulWidget {
  const AccessGuard({super.key, required this.perm, required this.child});

  final Perm perm;
  final Widget child;

  @override
  State<AccessGuard> createState() => _AccessGuardState();
}

class _AccessGuardState extends State<AccessGuard> {
  bool _approved = false;

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      // Rebuild on a user switch.
      Get.find<StaffController>().activeCashierId.value;
      if (_approved || Access.can(widget.perm)) return widget.child;
      final theme = Theme.of(context);
      final ownerOnly = widget.perm == Perm.ownerSettings;
      return Scaffold(
        appBar: AppBar(),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.xxl),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.lock_outline_rounded,
                  size: 36,
                  color: AppColors.textSecondary,
                ),
                const SizedBox(height: AppSpacing.lg),
                Text(
                  ownerOnly ? 'Owner only' : 'Needs a manager',
                  style: theme.textTheme.titleLarge,
                ),
                const SizedBox(height: AppSpacing.sm),
                Text(
                  ownerOnly
                      ? 'Ask the owner to enter their PIN to open this.'
                      : 'Ask a manager or the owner to enter their PIN to '
                            'open this.',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(height: AppSpacing.xl),
                FilledButton(
                  onPressed: () async {
                    if (await ensureAccess(context, widget.perm)) {
                      setState(() => _approved = true);
                    }
                  },
                  child: Text(ownerOnly ? 'Enter owner PIN' : 'Enter PIN'),
                ),
              ],
            ),
          ),
        ),
      );
    });
  }
}

class _ApprovalSheet extends StatefulWidget {
  const _ApprovalSheet({required this.perm});
  final Perm perm;

  @override
  State<_ApprovalSheet> createState() => _ApprovalSheetState();
}

class _ApprovalSheetState extends State<_ApprovalSheet> with PinLockoutMixin {
  final _dotsKey = GlobalKey<PinDotsState>();
  String _pin = '';
  bool _checking = false;

  bool get _ownerOnly => widget.perm == Perm.ownerSettings;

  void _onDigit(String d) {
    if (pinLocked || _checking || _pin.length >= 4) return;
    setState(() {
      _pin += d;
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
    if (Access.canApprove(_pin, widget.perm)) {
      final who = Access.identify(_pin);
      AuditLogController.pendingApprover = who == Access.ownerId
          ? 'Owner'
          : Get.find<StaffController>().findById(who ?? '')?.name ?? '';
      HapticFeedback.lightImpact();
      Navigator.of(context).pop(true);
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
    final who = Access.currentStaff?.name;
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.xl,
          0,
          AppSpacing.xl,
          AppSpacing.lg,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              _ownerOnly ? 'Owner approval' : 'Manager approval',
              style: theme.textTheme.titleLarge,
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              '${who == null ? 'This' : '$who, this'} needs '
              '${_ownerOnly ? 'the owner' : 'a manager or the owner'} '
              'to ${widget.perm.action}.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            SizedBox(
              height: 20,
              child: Text(
                pinLocked
                    ? pinLockMessage
                    : (pinError ??
                          (_ownerOnly ? 'Owner PIN' : 'Manager or owner PIN')),
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: pinLocked || pinError != null
                      ? AppColors.danger
                      : AppColors.textSecondary,
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            PinDots(
              key: _dotsKey,
              filled: _pin.length,
              error: pinError != null || pinLocked,
            ),
            const SizedBox(height: AppSpacing.xl),
            AnimatedOpacity(
              duration: const Duration(milliseconds: 200),
              opacity: pinLocked ? 0.35 : 1,
              child: IgnorePointer(
                ignoring: pinLocked,
                child: PinPad(onDigit: _onDigit, onDelete: _onDelete),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
