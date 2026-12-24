import 'package:ad_shop_pos/app/theme/app_theme.dart';
import 'package:ad_shop_pos/data/services/license_service.dart';
import 'package:ad_shop_pos/modules/settings/license_devices.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';

/// Upper-cases a license key and puts a dash after every 4 characters
/// (CNPO-K7ZM-2XN4-PQ9R), however it was typed or pasted.
class LicenseKeyFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    var raw = newValue.text.toUpperCase().replaceAll(RegExp('[^A-Z0-9]'), '');
    if (raw.length > 24) raw = raw.substring(0, 24);
    final buf = StringBuffer();
    for (var i = 0; i < raw.length; i++) {
      if (i > 0 && i % 4 == 0) buf.write('-');
      buf.write(raw[i]);
    }
    final out = buf.toString();
    return TextEditingValue(
      text: out,
      selection: TextSelection.collapsed(offset: out.length),
    );
  }
}

/// Activates [key] on this phone. When the key is already on as many phones
/// as it allows, offers to remove one and tries again. Every place that
/// takes a license key goes through here.
Future<LicenseResult> activateLicenseKey(
  BuildContext context,
  String key,
) async {
  var result = await LicenseService.validateLicense(key);
  while (result.deviceLimitReached) {
    if (!context.mounted) break;
    final removed = await showDeviceLimitSheet(
      context,
      licenseKey: key,
      maxDevices: result.maxDevices,
    );
    if (!removed) break;
    result = await LicenseService.validateLicense(key);
  }
  if (result.success) LicenseService.clearDeactivationReason();
  return result;
}

/// Bottom sheet for entering a license key from inside the app (License &
/// Plans, the dashboard banner). Returns true once a key is activated.
Future<bool> showLicenseKeySheet(BuildContext context) async {
  final ok = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    backgroundColor: Theme.of(context).scaffoldBackgroundColor,
    builder: (_) => const _LicenseKeySheet(),
  );
  if (ok == true) {
    Get.snackbar(
      'License activated',
      'Your ${LicenseService.planDisplayName} plan is active on this phone.',
      snackPosition: SnackPosition.BOTTOM,
    );
  }
  return ok == true;
}

class _LicenseKeySheet extends StatefulWidget {
  const _LicenseKeySheet();

  @override
  State<_LicenseKeySheet> createState() => _LicenseKeySheetState();
}

class _LicenseKeySheetState extends State<_LicenseKeySheet> {
  final _controller = TextEditingController();
  bool _loading = false;
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _activate() async {
    final key = _controller.text.trim();
    if (key.isEmpty) {
      setState(() => _error = 'Enter your license key.');
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _loading = true;
      _error = null;
    });
    final result = await activateLicenseKey(context, key);
    if (!mounted) return;
    if (result.success) {
      Navigator.of(context).pop(true);
      return;
    }
    setState(() {
      _loading = false;
      _error = result.message;
    });
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        AppSpacing.xl,
        0,
        AppSpacing.xl,
        AppSpacing.xl + MediaQuery.of(context).viewInsets.bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Enter your license key',
            style: text.titleLarge?.copyWith(
              fontWeight: FontWeight.w700,
              letterSpacing: -0.3,
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            'You get it on WhatsApp after you buy a plan.',
            style: text.bodyMedium?.copyWith(color: AppColors.textSecondary),
          ),
          const SizedBox(height: AppSpacing.lg),
          TextField(
            controller: _controller,
            autofocus: true,
            enabled: !_loading,
            textCapitalization: TextCapitalization.characters,
            autocorrect: false,
            enableSuggestions: false,
            inputFormatters: [LicenseKeyFormatter()],
            style: text.titleMedium?.copyWith(
              fontFeatures: AppText.tabular,
              letterSpacing: 1,
              fontWeight: FontWeight.w600,
            ),
            decoration: InputDecoration(
              hintText: 'CNPO-XXXX-XXXX-XXXX',
              errorText: _error,
              errorMaxLines: 3,
            ),
            onChanged: (_) {
              if (_error != null) setState(() => _error = null);
            },
            onSubmitted: (_) => _activate(),
          ),
          const SizedBox(height: AppSpacing.lg),
          SizedBox(
            height: 50,
            child: FilledButton(
              onPressed: _loading ? null : _activate,
              child: _loading
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2.2),
                    )
                  : const Text('Activate'),
            ),
          ),
        ],
      ),
    );
  }
}
