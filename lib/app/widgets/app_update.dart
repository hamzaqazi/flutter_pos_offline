import 'package:ad_shop_pos/app/theme/app_theme.dart';
import 'package:ad_shop_pos/data/services/app_update_service.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// Shows [child], or the "Update required" screen while this build is below
/// the minimum the admin set.
class UpdateGate extends StatelessWidget {
  const UpdateGate({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Obx(
      () => AppUpdateService.level.value == UpdateLevel.required
          ? const _UpdateRequiredScreen()
          : child,
    );
  }
}

/// Title for the "update available" rows: what to tap and what happens.
String updateRowLabel() {
  if (AppUpdateService.downloaded.value) return 'Update ready · Tap to restart';
  if (AppUpdateService.downloading.value) return 'Downloading update…';
  final v = AppUpdateService.latestVersion;
  return v.isEmpty ? 'New version available' : 'Version $v is available';
}

/// What tapping an "update available" row does.
void onUpdateRowTap(BuildContext context) {
  if (AppUpdateService.downloaded.value) {
    AppUpdateService.installDownloaded();
  } else if (!AppUpdateService.downloading.value) {
    showUpdateSheet(context);
  }
}

/// "A new version is ready" with the admin's note and an Update button.
Future<void> showUpdateSheet(BuildContext context) {
  return showModalBottomSheet(
    context: context,
    useSafeArea: true,
    showDragHandle: true,
    builder: (ctx) {
      final theme = Theme.of(ctx);
      final cs = theme.colorScheme;
      final v = AppUpdateService.latestVersion;
      final current = AppUpdateService.currentVersion;
      return Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.xl,
          0,
          AppSpacing.xl,
          AppSpacing.xl,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('A new version is ready', style: theme.textTheme.titleLarge),
            const SizedBox(height: 2),
            Text(
              [
                if (v.isNotEmpty) 'Version $v',
                if (current.isNotEmpty) 'you have $current',
              ].join(' · '),
              style: theme.textTheme.bodySmall?.copyWith(
                color: cs.onSurfaceVariant,
              ),
            ),
            if (AppUpdateService.message.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.lg),
              Text(AppUpdateService.message, style: theme.textTheme.bodyMedium),
            ],
            const SizedBox(height: AppSpacing.lg),
            Text(
              'Your shop data stays on this phone. Updating doesn\'t remove '
              'anything.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: cs.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: AppSpacing.xl),
            FilledButton(
              onPressed: () {
                Navigator.of(ctx).pop();
                AppUpdateService.startUpdate();
              },
              child: const Text('Update'),
            ),
            const SizedBox(height: AppSpacing.sm),
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Later'),
            ),
          ],
        ),
      );
    },
  );
}

class _UpdateRequiredScreen extends StatelessWidget {
  const _UpdateRequiredScreen();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final v = AppUpdateService.latestVersion;
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.xl),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Spacer(),
              Icon(
                Icons.system_update_rounded,
                size: 56,
                color: cs.onSurfaceVariant,
              ),
              const SizedBox(height: AppSpacing.lg),
              Text(
                'Please update the app',
                textAlign: TextAlign.center,
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                AppUpdateService.message.isNotEmpty
                    ? AppUpdateService.message
                    : 'This version has a problem that is fixed in the new '
                          'one. Update to keep using Codynest POS.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: cs.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              Text(
                'Your shop data stays on this phone.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: cs.onSurfaceVariant,
                ),
              ),
              const Spacer(),
              Obx(() {
                final ready = AppUpdateService.downloaded.value;
                final busy = AppUpdateService.downloading.value;
                return FilledButton(
                  onPressed: busy
                      ? null
                      : ready
                      ? AppUpdateService.installDownloaded
                      : AppUpdateService.startUpdate,
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(52),
                  ),
                  child: Text(
                    ready
                        ? 'Restart to finish'
                        : busy
                        ? 'Downloading…'
                        : v.isEmpty
                        ? 'Update now'
                        : 'Update to $v',
                  ),
                );
              }),
              const SizedBox(height: AppSpacing.sm),
              TextButton(
                onPressed: () => AppUpdateService.check(force: true),
                child: const Text('Check again'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
