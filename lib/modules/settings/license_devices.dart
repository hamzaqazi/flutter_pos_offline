import 'package:ad_shop_pos/app/theme/app_theme.dart';
import 'package:ad_shop_pos/data/services/license_service.dart';
import 'package:ad_shop_pos/modules/settings/backup_ui.dart';
import 'package:flutter/material.dart';

/// The phones registered on a license, with "Remove" on each one except this
/// phone. Lets the owner free a place for a new phone without calling
/// support. Reads from the server, so it needs the internet.
class LicenseDevicesSection extends StatefulWidget {
  const LicenseDevicesSection({
    super.key,
    required this.licenseKey,
    this.onRemoved,
    this.showFootnote = true,
  });

  final String licenseKey;
  final bool showFootnote;

  /// Called after a phone was removed.
  final VoidCallback? onRemoved;

  @override
  State<LicenseDevicesSection> createState() => _LicenseDevicesSectionState();
}

class _LicenseDevicesSectionState extends State<LicenseDevicesSection> {
  LicenseDevices? _data;
  bool _loading = true;
  bool _failed = false;
  String? _removing;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final data = await LicenseService.fetchDevices(
        widget.licenseKey,
      ).timeout(const Duration(seconds: 10));
      if (!mounted) return;
      setState(() {
        _data = data;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _failed = true;
      });
    }
  }

  Future<void> _remove(LicenseDevice device) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Remove ${device.name}?'),
        content: const Text(
          'Its place on this license is freed. That phone stops using the '
          'license the next time it goes online. Its data stays on it.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.danger),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;

    setState(() => _removing = device.id);
    try {
      await LicenseService.removeDevice(
        widget.licenseKey,
        device.id,
      ).timeout(const Duration(seconds: 10));
      if (!mounted) return;
      setState(() => _removing = null);
      widget.onRemoved?.call();
      if (mounted) await _load();
    } catch (_) {
      if (!mounted) return;
      setState(() => _removing = null);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("Couldn't remove it. Check your internet and try again."),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final data = _data;
    final count = data == null
        ? ''
        : ' · ${data.devices.length} of ${data.maxDevices}';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        BackupGroupLabel('Phones on this license$count'),
        BackupGroup(children: _rows(context)),
        if (widget.showFootnote && data != null && data.devices.isNotEmpty)
          const BackupFootnote(
            'Remove a phone you no longer use to make room for a new one.',
          ),
      ],
    );
  }

  List<Widget> _rows(BuildContext context) {
    final text = Theme.of(context).textTheme;
    if (_loading && _data == null) {
      return const [
        Padding(
          padding: EdgeInsets.all(AppSpacing.xl),
          child: Center(
            child: SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2.2),
            ),
          ),
        ),
      ];
    }
    if (_failed && _data == null) {
      return [
        ListTile(
          leading: Icon(
            Icons.wifi_off_rounded,
            color: AppColors.textSecondary,
          ),
          title: const Text('Connect to the internet to see them'),
          trailing: TextButton(onPressed: _load, child: const Text('Retry')),
        ),
      ];
    }
    final devices = _data?.devices ?? const <LicenseDevice>[];
    if (devices.isEmpty) {
      return [
        ListTile(
          title: Text(
            'No phones yet',
            style: text.bodyLarge?.copyWith(color: AppColors.textSecondary),
          ),
        ),
      ];
    }
    return [
      for (final d in devices)
        ListTile(
          leading: Icon(_iconFor(d), color: AppColors.textSecondary),
          title: Text(d.name, maxLines: 1, overflow: TextOverflow.ellipsis),
          subtitle: Text(
            d.isThisPhone
                ? 'This phone'
                : d.lastUsed != null
                ? 'Last used ${backupWhen(d.lastUsed)}'
                : d.addedAt != null
                ? 'Added ${backupWhen(d.addedAt)}'
                : 'Not used recently',
            style: text.bodySmall?.copyWith(color: AppColors.textSecondary),
          ),
          trailing: d.isThisPhone
              ? null
              : _removing == d.id
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : TextButton(
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.danger,
                  ),
                  onPressed: _removing == null ? () => _remove(d) : null,
                  child: const Text('Remove'),
                ),
        ),
    ];
  }

  static IconData _iconFor(LicenseDevice d) {
    if (d.id.startsWith('ios_')) return Icons.phone_iphone_rounded;
    if (d.id.startsWith('android_')) return Icons.phone_android_rounded;
    if (d.id.startsWith('web_')) return Icons.language_rounded;
    return Icons.computer_rounded;
  }
}

/// Shown when a key is already on as many phones as it allows. Returns true
/// once a phone was removed, so the caller can try activating again.
Future<bool> showDeviceLimitSheet(
  BuildContext context, {
  required String licenseKey,
  required int? maxDevices,
}) async {
  final removed = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    backgroundColor: Theme.of(context).scaffoldBackgroundColor,
    builder: (ctx) {
      final text = Theme.of(ctx).textTheme;
      final max = maxDevices ?? 0;
      return SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg,
          0,
          AppSpacing.lg,
          AppSpacing.xl,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'This key is on too many phones',
              textAlign: TextAlign.center,
              style: text.titleLarge?.copyWith(
                fontWeight: FontWeight.w700,
                letterSpacing: -0.3,
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              max > 0
                  ? 'It works on $max ${max == 1 ? 'phone' : 'phones'}. '
                        "Remove one you don't use any more to use it here."
                  : "Remove a phone you don't use any more to use it here.",
              textAlign: TextAlign.center,
              style: text.bodyMedium?.copyWith(
                color: AppColors.textSecondary,
                height: 1.4,
              ),
            ),
            LicenseDevicesSection(
              licenseKey: licenseKey,
              showFootnote: false,
              onRemoved: () => Navigator.of(ctx).pop(true),
            ),
            const SizedBox(height: AppSpacing.lg),
            OutlinedButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Cancel'),
            ),
          ],
        ),
      );
    },
  );
  return removed ?? false;
}
