import 'package:ad_shop_pos/app/theme/app_theme.dart';
import 'package:ad_shop_pos/app/utils/launcher.dart';
import 'package:ad_shop_pos/data/services/license_service.dart';
import 'package:ad_shop_pos/modules/settings/license_devices.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';

class ActivationScreen extends StatefulWidget {
  const ActivationScreen({super.key});

  @override
  State<ActivationScreen> createState() => _ActivationScreenState();
}

class _ActivationScreenState extends State<ActivationScreen> {
  // ── Business logic (UNCHANGED) ──
  final _keyController = TextEditingController();
  bool _loading = false;
  String? _error;

  final _phoneController = TextEditingController();
  bool _phoneLoading = false;
  String? _phoneError;

  bool _trialEligible = true;
  bool _checkingTrialEligibility = true;
  String _step = 'choose';

  @override
  void initState() {
    super.initState();
    _checkTrialEligibility();
  }

  @override
  void dispose() {
    _keyController.dispose();
    _phoneController.dispose();
    super.dispose();
  }

  Future<void> _checkTrialEligibility() async {
    if (LicenseService.hasUsedTrial || LicenseService.isActivated) {
      setState(() {
        _trialEligible = false;
        _checkingTrialEligibility = false;
      });
      return;
    }
    final eligible = await LicenseService.checkDeviceTrialEligibility();
    if (!mounted) return;
    setState(() {
      _trialEligible = eligible != false;
      _checkingTrialEligibility = false;
    });
  }

  Future<void> _activate() async {
    final key = _keyController.text.trim();
    if (key.isEmpty) {
      setState(() => _error = 'Please enter a license key');
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });

    final result = await LicenseService.validateLicense(key);
    if (!mounted) return;
    setState(() => _loading = false);

    if (result.success) {
      LicenseService.clearDeactivationReason();
      Get.offAllNamed('/pin-setup');
    } else if (result.deviceLimitReached) {
      // Let the owner free a place on the spot, then try again.
      final removed = await showDeviceLimitSheet(
        context,
        licenseKey: key,
        maxDevices: result.maxDevices,
      );
      if (!mounted) return;
      if (removed) {
        await _activate();
      } else {
        setState(() => _error = result.message);
      }
    } else {
      setState(() => _error = result.message);
    }
  }

  bool _isValidPhone(String phone) {
    final digits = phone.replaceAll(RegExp(r'[^\d]'), '');
    return digits.length >= 8 && digits.length <= 15;
  }

  String _phoneToInternational(String phone) {
    final digits = phone.replaceAll(RegExp(r'[^\d]'), '');
    if (digits.startsWith('03')) return '92${digits.substring(1)}';
    return digits;
  }

  Future<void> _startTrialWithPhone() async {
    final phone = _phoneController.text.trim();
    if (phone.isEmpty) {
      setState(() => _phoneError = 'Please enter your phone number');
      return;
    }
    if (!_isValidPhone(phone)) {
      setState(
        () => _phoneError = 'Enter a valid phone number (e.g. 0315-3507075)',
      );
      return;
    }

    setState(() {
      _phoneLoading = true;
      _phoneError = null;
    });

    final eligible = await LicenseService.checkDeviceTrialEligibility();
    if (eligible == false) {
      if (!mounted) return;
      await LicenseService.markTrialAlreadyUsed();
      setState(() {
        _trialEligible = false;
        _phoneLoading = false;
        _step = 'choose';
      });
      Get.snackbar(
        'Trial Already Used',
        'This device has already used a free trial. Activate a license or continue with the free plan.',
        snackPosition: SnackPosition.BOTTOM,
      );
      return;
    }

    final intlPhone = _phoneToInternational(phone);
    await LicenseService.startTrial(customerPhone: intlPhone);

    if (!mounted) return;
    setState(() => _phoneLoading = false);
    LicenseService.clearDeactivationReason();
    Get.offAllNamed('/pin-setup');
  }

  // ── UI ──────────────────────────────────────────────────────────

  static const _supportPhone = '923153507075';
  static const _supportDisplay = '0315-3507075';

  bool get _trialEnded =>
      LicenseService.trialStartDate != null &&
      !LicenseService.isTrialActive &&
      !LicenseService.isActivated;

  bool get _canStartTrial => _trialEligible && !LicenseService.isActivated;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.lg,
              AppSpacing.xxl,
              AppSpacing.lg,
              AppSpacing.xxl,
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: AnimatedSwitcher(
                duration: AppDuration.normal,
                switchInCurve: Curves.easeOutCubic,
                switchOutCurve: Curves.easeInCubic,
                transitionBuilder: (child, animation) => FadeTransition(
                  opacity: animation,
                  child: SlideTransition(
                    position: Tween<Offset>(
                      begin: const Offset(0, 0.03),
                      end: Offset.zero,
                    ).animate(animation),
                    child: child,
                  ),
                ),
                child: _step == 'phone'
                    ? KeyedSubtree(
                        key: const ValueKey('phone'),
                        child: _buildPhoneStep(context),
                      )
                    : KeyedSubtree(
                        key: const ValueKey('choose'),
                        child: _buildChooseStep(context),
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  // ── Step 1: trial or license ──

  Widget _buildChooseStep(BuildContext context) {
    final text = Theme.of(context).textTheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Center(
          child: Image.asset('lib/assets/images/cn_pos_logo_rm.png', width: 64),
        ),
        const SizedBox(height: AppSpacing.lg),
        Text(
          _canStartTrial ? 'Try Codynest POS free' : 'Activate Codynest POS',
          textAlign: TextAlign.center,
          style: text.headlineSmall?.copyWith(
            fontWeight: FontWeight.w700,
            letterSpacing: -0.5,
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        Text(
          _canStartTrial
              ? 'Every feature for 14 days. No card needed.'
              : 'Enter your license key to unlock every feature.',
          textAlign: TextAlign.center,
          style: text.bodyMedium?.copyWith(
            color: AppColors.textSecondary,
            height: 1.4,
          ),
        ),
        const SizedBox(height: AppSpacing.xxl),

        if (LicenseService.hasDeactivationReason) ...[
          _Notice(
            icon: Icons.error_outline_rounded,
            color: AppColors.danger,
            title: 'License deactivated',
            message: LicenseService.deactivationReason,
          ),
          const SizedBox(height: AppSpacing.lg),
        ] else if (_trialEnded) ...[
          _Notice(
            icon: Icons.schedule_rounded,
            color: AppColors.warning,
            title: 'Your free trial has ended',
            message:
                'Activate a license, or keep using the free plan '
                '(up to ${LicenseService.freeMaxProducts} products).',
          ),
          const SizedBox(height: AppSpacing.lg),
        ],

        if (_canStartTrial) ...[
          FilledButton(
            onPressed: _checkingTrialEligibility
                ? null
                : () => setState(() => _step = 'phone'),
            child: _checkingTrialEligibility
                ? const _ButtonSpinner()
                : const Text('Start 14-day free trial'),
          ),
          const SizedBox(height: AppSpacing.sm),
        ],

        // ── License key ──
        _GroupLabel(_canStartTrial ? 'Have a license key?' : 'License key'),
        _Group(
          children: [
            Padding(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    controller: _keyController,
                    textCapitalization: TextCapitalization.characters,
                    autocorrect: false,
                    enableSuggestions: false,
                    inputFormatters: [_LicenseKeyFormatter()],
                    textInputAction: TextInputAction.done,
                    style: text.bodyLarge?.copyWith(
                      fontWeight: FontWeight.w600,
                      letterSpacing: 1.2,
                      fontFeatures: AppText.tabular,
                    ),
                    decoration: const InputDecoration(
                      hintText: 'CNPO-XXXX-XXXX-XXXX',
                    ),
                    onChanged: (_) {
                      if (_error != null) setState(() => _error = null);
                    },
                    onSubmitted: (_) => _activate(),
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: AppSpacing.sm),
                    _FieldError(_error!),
                  ],
                  const SizedBox(height: AppSpacing.md),
                  _canStartTrial
                      ? OutlinedButton(
                          onPressed: _loading ? null : _activate,
                          child: _loading
                              ? const _ButtonSpinner(dark: true)
                              : const Text('Activate'),
                        )
                      : FilledButton(
                          onPressed: _loading ? null : _activate,
                          child: _loading
                              ? const _ButtonSpinner()
                              : const Text('Activate'),
                        ),
                ],
              ),
            ),
          ],
        ),

        if (_trialEnded) ...[
          const SizedBox(height: AppSpacing.md),
          TextButton(
            onPressed: () => Get.offAllNamed('/'),
            child: Text(
              'Continue with free plan',
              style: TextStyle(color: AppColors.textSecondary),
            ),
          ),
        ],

        // ── Help ──
        const _GroupLabel('Need help?'),
        _Group(
          children: [
            _Row(
              leading: Image.asset(
                'lib/assets/images/whatsapp-logo1.png',
                width: 22,
                height: 22,
              ),
              title: 'Buy a license on WhatsApp',
              onTap: () => Launcher.openWhatsApp(
                _supportPhone,
                'Hi! I want to buy a Codynest POS license key. ',
              ),
            ),
            _Row(
              leading: Icon(
                Icons.call_outlined,
                size: 22,
                color: AppColors.textSecondary,
              ),
              title: 'Call support',
              value: _supportDisplay,
              onTap: () => Launcher.makeCall(_supportPhone),
            ),
            _DeviceIdRow(),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
          child: Text(
            'Support may ask for your Device ID when you buy or move a license.',
            style: text.bodySmall?.copyWith(color: AppColors.textSecondary),
          ),
        ),
      ],
    );
  }

  // ── Step 2: phone number for the trial ──

  Widget _buildPhoneStep(BuildContext context) {
    final text = Theme.of(context).textTheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: _phoneLoading
                ? null
                : () => setState(() {
                    _step = 'choose';
                    _phoneError = null;
                  }),
            icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 16),
            label: const Text('Back'),
            style: TextButton.styleFrom(
              foregroundColor: AppColors.textSecondary,
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.xl),
        Text(
          'Your phone number',
          textAlign: TextAlign.center,
          style: text.headlineSmall?.copyWith(
            fontWeight: FontWeight.w700,
            letterSpacing: -0.5,
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        Text(
          "We'll use it to reach you about your trial and license.",
          textAlign: TextAlign.center,
          style: text.bodyMedium?.copyWith(
            color: AppColors.textSecondary,
            height: 1.4,
          ),
        ),
        const SizedBox(height: AppSpacing.xxl),
        _Group(
          children: [
            Padding(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    controller: _phoneController,
                    autofocus: true,
                    keyboardType: TextInputType.phone,
                    textInputAction: TextInputAction.done,
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(RegExp(r'[0-9+\- ]')),
                    ],
                    style: text.bodyLarge?.copyWith(
                      fontWeight: FontWeight.w600,
                      fontFeatures: AppText.tabular,
                    ),
                    decoration: const InputDecoration(hintText: '03XX-XXXXXXX'),
                    onChanged: (_) {
                      if (_phoneError != null) {
                        setState(() => _phoneError = null);
                      }
                    },
                    onSubmitted: (_) => _startTrialWithPhone(),
                  ),
                  if (_phoneError != null) ...[
                    const SizedBox(height: AppSpacing.sm),
                    _FieldError(_phoneError!),
                  ],
                  const SizedBox(height: AppSpacing.md),
                  FilledButton(
                    onPressed: _phoneLoading ? null : _startTrialWithPhone,
                    child: _phoneLoading
                        ? const _ButtonSpinner()
                        : const Text('Start free trial'),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
          child: Text(
            'Your trial starts now and ends in 14 days. One trial per device.',
            style: text.bodySmall?.copyWith(color: AppColors.textSecondary),
          ),
        ),
      ],
    );
  }
}

// ── Pieces ────────────────────────────────────────────────────────

/// Upper-cases the key and adds a dash every 4 characters:
/// "cnpok7zm2xn4" → "CNPO-K7ZM-2XN4". Pasted keys with dashes keep working.
class _LicenseKeyFormatter extends TextInputFormatter {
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

class _GroupLabel extends StatelessWidget {
  const _GroupLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.xl,
        AppSpacing.lg,
        AppSpacing.sm,
      ),
      child: Text(
        text,
        style: Theme.of(context).textTheme.bodySmall?.copyWith(
          color: AppColors.textSecondary,
          fontWeight: FontWeight.w500,
        ),
      ),
    );
  }
}

class _Group extends StatelessWidget {
  const _Group({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[];
    for (var i = 0; i < children.length; i++) {
      if (i > 0) {
        rows.add(
          Divider(
            height: 0.5,
            thickness: 0.5,
            indent: AppSpacing.lg,
            color: AppColors.border,
          ),
        );
      }
      rows.add(children[i]);
    }
    return Material(
      color: AppColors.card,
      borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
      clipBehavior: Clip.antiAlias,
      child: Column(mainAxisSize: MainAxisSize.min, children: rows),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({
    required this.leading,
    required this.title,
    this.value,
    this.trailing,
    this.onTap,
  });

  final Widget leading;
  final String title;
  final String? value;
  final Widget? trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 52),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.lg,
            vertical: AppSpacing.md,
          ),
          child: Row(
            children: [
              SizedBox(width: 24, child: Center(child: leading)),
              const SizedBox(width: AppSpacing.md),
              Expanded(child: Text(title, style: text.bodyLarge)),
              if (value != null) ...[
                const SizedBox(width: AppSpacing.sm),
                Flexible(
                  child: Text(
                    value!,
                    overflow: TextOverflow.ellipsis,
                    style: text.bodyMedium?.copyWith(
                      color: AppColors.textSecondary,
                      fontFeatures: AppText.tabular,
                    ),
                  ),
                ),
              ],
              const SizedBox(width: AppSpacing.xs),
              trailing ??
                  Icon(
                    Icons.chevron_right_rounded,
                    size: 20,
                    color: AppColors.textTertiary,
                  ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DeviceIdRow extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return FutureBuilder<String>(
      future: LicenseService.deviceId,
      builder: (context, snapshot) {
        final id = snapshot.data;
        return _Row(
          leading: Icon(
            Icons.phone_iphone_rounded,
            size: 22,
            color: AppColors.textSecondary,
          ),
          title: 'Device ID',
          value: id ?? '…',
          trailing: Icon(
            Icons.copy_rounded,
            size: 18,
            color: AppColors.textTertiary,
          ),
          onTap: id == null
              ? null
              : () {
                  Clipboard.setData(ClipboardData(text: id));
                  HapticFeedback.selectionClick();
                  Get.snackbar(
                    'Device ID copied',
                    id,
                    snackPosition: SnackPosition.BOTTOM,
                    backgroundColor: AppColors.snackBar,
                    colorText: Colors.white,
                    margin: const EdgeInsets.all(AppSpacing.md),
                    duration: const Duration(seconds: 2),
                  );
                },
        );
      },
    );
  }
}

class _Notice extends StatelessWidget {
  const _Notice({
    required this.icon,
    required this.color,
    required this.title,
    required this.message,
  });

  final IconData icon;
  final Color color;
  final String title;
  final String message;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return _Group(
      children: [
        Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, color: color, size: 22),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: text.bodyLarge?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      message,
                      style: text.bodyMedium?.copyWith(
                        color: AppColors.textSecondary,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _FieldError extends StatelessWidget {
  const _FieldError(this.message);

  final String message;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 1),
          child: Icon(
            Icons.error_outline_rounded,
            size: 16,
            color: AppColors.danger,
          ),
        ),
        const SizedBox(width: AppSpacing.xs + 2),
        Expanded(
          child: Text(
            message,
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: AppColors.danger),
          ),
        ),
      ],
    );
  }
}

class _ButtonSpinner extends StatelessWidget {
  const _ButtonSpinner({this.dark = false});

  final bool dark;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return SizedBox(
      width: 20,
      height: 20,
      child: CircularProgressIndicator(
        strokeWidth: 2.2,
        color: dark ? cs.onSurface : cs.onPrimary,
      ),
    );
  }
}
