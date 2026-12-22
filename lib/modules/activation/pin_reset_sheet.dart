import 'package:ad_shop_pos/app/theme/app_theme.dart';
import 'package:ad_shop_pos/app/utils/launcher.dart';
import 'package:ad_shop_pos/data/services/license_service.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// "Forgot PIN?" from the unlock screen.
///
/// Activated devices verify ownership with their license key; on success
/// PIN lock is turned off and the owner is taken to set a new PIN.
/// Trial / free devices have no key, so they're pointed to support.
Future<void> showPinResetSheet(BuildContext context) {
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
    ),
    builder: (_) => const _PinResetSheet(),
  );
}

const _supportPhone = '923153507075';

class _PinResetSheet extends StatefulWidget {
  const _PinResetSheet();

  @override
  State<_PinResetSheet> createState() => _PinResetSheetState();
}

class _PinResetSheetState extends State<_PinResetSheet> {
  final _key = TextEditingController();
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _key.dispose();
    super.dispose();
  }

  Future<void> _reset() async {
    if (_busy) return;
    if (_key.text.trim().isEmpty) {
      setState(() => _error = 'Enter your license key.');
      return;
    }
    setState(() => _busy = true);
    final ok = await LicenseService.resetPinWithLicenseKey(_key.text);
    if (!mounted) return;
    if (!ok) {
      setState(() {
        _busy = false;
        _error = "That key doesn't match this device's license.";
      });
      return;
    }
    Navigator.of(context).pop();
    // Straight to setting a new PIN; "Skip" there leaves the lock off.
    Get.offAllNamed('/pin-setup');
    Get.snackbar(
      'PIN lock turned off',
      'Set a new PIN, or skip to keep the app unlocked.',
      snackPosition: SnackPosition.BOTTOM,
      backgroundColor: AppColors.snackBar,
      colorText: Colors.white,
    );
  }

  void _contactSupport() {
    Launcher.openWhatsApp(
      _supportPhone,
      'Hi, I forgot the PIN for Codynest POS on my device.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final canUseKey = LicenseService.canResetPinWithKey;

    return Padding(
      padding: EdgeInsets.only(
        left: AppSpacing.lg,
        right: AppSpacing.lg,
        bottom: MediaQuery.of(context).viewInsets.bottom + AppSpacing.lg,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Container(
              width: 36,
              height: 4,
              margin: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
              decoration: BoxDecoration(
                color: theme.colorScheme.outlineVariant,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            'Forgot PIN',
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w700,
              letterSpacing: -0.3,
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            canUseKey
                ? 'Enter the license key you used to activate this app. '
                      'PIN lock will be turned off and you can set a new PIN. '
                      'Your shop data stays as it is.'
                : "This app isn't activated with a license key, so the PIN "
                      "can't be reset here. Contact Codynest support and "
                      "we'll help you get back in.",
            style: theme.textTheme.bodyMedium?.copyWith(
              color: AppColors.textSecondary,
              height: 1.4,
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          if (canUseKey) ...[
            TextField(
              controller: _key,
              autofocus: true,
              textCapitalization: TextCapitalization.characters,
              autocorrect: false,
              enableSuggestions: false,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _reset(),
              onChanged: (_) {
                if (_error != null) setState(() => _error = null);
              },
              decoration: InputDecoration(
                labelText: 'License key',
                hintText: 'CNPO-XXXX-XXXX-XXXX',
                errorText: _error,
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Cancel'),
                  ),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  flex: 2,
                  child: FilledButton(
                    onPressed: _busy ? null : _reset,
                    child: const Text('Reset PIN'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            TextButton(
              onPressed: _contactSupport,
              child: const Text("Don't have your key? Contact support"),
            ),
          ] else
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Cancel'),
                  ),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  flex: 2,
                  child: FilledButton(
                    onPressed: _contactSupport,
                    child: const Text('Contact support'),
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }
}
