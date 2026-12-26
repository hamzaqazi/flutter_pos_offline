import 'package:ad_shop_pos/app/theme/app_theme.dart';
import 'package:ad_shop_pos/app/utils/formatters.dart';
import 'package:ad_shop_pos/data/services/import_service.dart';
import 'package:flutter/material.dart';

/// Shared pieces for the backup screens (Google Drive and on-device), so
/// both look and behave the same.

/// "Today, 12:29 AM" / "Yesterday, 4:10 PM" / "08 Oct 2026, 02:45 PM".
String backupWhen(DateTime? date) {
  if (date == null) return 'Unknown date';
  final d = date.toLocal();
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final day = DateTime(d.year, d.month, d.day);
  final diff = today.difference(day).inDays;
  final full = Formatters.dateTime(d);
  final time = full.substring(full.indexOf(', ') + 2);
  if (diff == 0) return 'Today, $time';
  if (diff == 1) return 'Yesterday, $time';
  return full;
}

/// Grouped white block with hairline dividers between [children].
class BackupGroup extends StatelessWidget {
  const BackupGroup({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    // Material (not a decorated Container) so rows' tap ripples show.
    return Material(
      color: AppColors.card,
      clipBehavior: Clip.antiAlias,
      borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
      child: Column(
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0)
              Divider(
                height: 1,
                thickness: 0.5,
                indent: AppSpacing.lg,
                color: AppColors.border,
              ),
            children[i],
          ],
        ],
      ),
    );
  }
}

/// Small grey caption above a group, like iOS Settings.
class BackupGroupLabel extends StatelessWidget {
  const BackupGroupLabel(this.text, {super.key});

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

/// Grey explanatory text under a group.
class BackupFootnote extends StatelessWidget {
  const BackupFootnote(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.sm,
        AppSpacing.lg,
        0,
      ),
      child: Text(
        text,
        style: Theme.of(context).textTheme.bodySmall?.copyWith(
          color: AppColors.textSecondary,
          height: 1.4,
        ),
      ),
    );
  }
}

/// One option in a [showBackupActions] sheet.
class BackupAction {
  const BackupAction(
    this.icon,
    this.label, {
    required this.onTap,
    this.destructive = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool destructive;
}

/// Bottom sheet listing what can be done with one backup. The chosen
/// action runs after the sheet has closed.
Future<void> showBackupActions(
  BuildContext context, {
  required String title,
  required String subtitle,
  required List<BackupAction> actions,
}) async {
  final chosen = await showModalBottomSheet<BackupAction>(
    context: context,
    useSafeArea: true,
    backgroundColor: Theme.of(context).scaffoldBackgroundColor,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
    ),
    builder: (ctx) {
      final theme = Theme.of(ctx);
      return Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg,
          AppSpacing.md,
          AppSpacing.lg,
          AppSpacing.lg,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const _Handle(),
            const SizedBox(height: AppSpacing.md),
            Text(
              title,
              textAlign: TextAlign.center,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            BackupGroup(
              children: [
                for (final a in actions)
                  ListTile(
                    leading: Icon(
                      a.icon,
                      color: a.destructive
                          ? AppColors.danger
                          : AppColors.textSecondary,
                    ),
                    title: Text(
                      a.label,
                      style: TextStyle(
                        color: a.destructive ? AppColors.danger : null,
                      ),
                    ),
                    onTap: () => Navigator.of(ctx).pop(a),
                  ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            OutlinedButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Cancel'),
            ),
          ],
        ),
      );
    },
  );
  chosen?.onTap();
}

/// Asks before a restore, showing what the backup contains. Returns true
/// when the user confirms.
Future<bool> confirmBackupRestore(
  BuildContext context, {
  required String when,
  String? size,
  required BackupSummary summary,
}) async {
  final over = summary.productsOverFreeLimit;
  final counts = [
    ('Products', summary.productCount),
    ('Sales', summary.saleCount),
    ('Expenses', summary.expenseCount),
    ('Returns', summary.returnCount),
    ('Customers', summary.customerCount),
    ('Staff', summary.staffCount),
    ('Categories', summary.categoryCount),
  ].where((e) => e.$2 > 0).toList();

  final ok = await showModalBottomSheet<bool>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    backgroundColor: Theme.of(context).scaffoldBackgroundColor,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
    ),
    builder: (ctx) {
      final theme = Theme.of(ctx);
      return SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg,
          AppSpacing.md,
          AppSpacing.lg,
          AppSpacing.lg,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const _Handle(),
            const SizedBox(height: AppSpacing.lg),
            Text('Restore this backup?', style: theme.textTheme.titleLarge),
            const SizedBox(height: AppSpacing.xs),
            Text(
              size == null ? when : '$when · $size',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            BackupGroup(
              children: counts.isEmpty
                  ? [
                      const ListTile(
                        dense: true,
                        title: Text('This backup has no records'),
                      ),
                    ]
                  : [
                      for (final c in counts)
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.lg,
                            vertical: AppSpacing.md,
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  c.$1,
                                  style: theme.textTheme.bodyMedium,
                                ),
                              ),
                              Text(
                                '${c.$2}',
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  color: AppColors.textSecondary,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
            ),
            if (over > 0) ...[
              const SizedBox(height: AppSpacing.md),
              Text(
                'Free plan: ${summary.productCount - over} of '
                '${summary.productCount} products will be restored. Upgrade '
                'to Premium, then restore again to get them all back.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: AppColors.warning,
                  fontWeight: FontWeight.w500,
                  height: 1.4,
                ),
              ),
            ],
            const SizedBox(height: AppSpacing.md),
            Text(
              'Everything on this phone will be replaced with this backup. '
              "Sales and products added since then will be lost. This can't "
              'be undone.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: AppColors.textSecondary,
                height: 1.4,
              ),
            ),
            const SizedBox(height: AppSpacing.xl),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.of(ctx).pop(false),
                    child: const Text('Cancel'),
                  ),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: FilledButton(
                    onPressed: () => Navigator.of(ctx).pop(true),
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.danger,
                    ),
                    child: const Text('Restore'),
                  ),
                ),
              ],
            ),
          ],
        ),
      );
    },
  );
  return ok == true;
}

/// Asks before deleting a backup. Returns true when confirmed.
Future<bool> confirmBackupDelete(
  BuildContext context, {
  required String title,
  required String message,
}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(false),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(true),
          style: TextButton.styleFrom(foregroundColor: AppColors.danger),
          child: const Text('Delete'),
        ),
      ],
    ),
  );
  return ok == true;
}

/// Shows a small non-dismissible "working" dialog. Call the returned
/// function to close it.
VoidCallback showBackupBusy(BuildContext context, String message) {
  final navigator = Navigator.of(context, rootNavigator: true);
  showDialog(
    context: context,
    barrierDismissible: false,
    useRootNavigator: true,
    builder: (ctx) => PopScope(
      canPop: false,
      child: Dialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 80),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.xl,
            vertical: AppSpacing.xl,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2.4),
              ),
              const SizedBox(width: AppSpacing.lg),
              Flexible(child: Text(message)),
            ],
          ),
        ),
      ),
    ),
  );
  return () {
    if (navigator.mounted) navigator.pop();
  };
}

class _Handle extends StatelessWidget {
  const _Handle();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        width: 36,
        height: 5,
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.outlineVariant,
          borderRadius: BorderRadius.circular(3),
        ),
      ),
    );
  }
}

/// "What's new in this backup": the changes since the last one, a line
/// each, the first few shown.
class WhatsNewInBackup extends StatelessWidget {
  const WhatsNewInBackup({
    super.key,
    required this.lines,
    this.max = 6,
    this.boxed = true,
  });

  final List<String> lines;
  final int max;

  /// On its own white block; false inside a group that already is one.
  final bool boxed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final shown = lines.take(max).toList();
    final more = lines.length - shown.length;
    final style = theme.textTheme.bodyMedium;
    return Container(
      width: double.infinity,
      padding: boxed ? const EdgeInsets.all(AppSpacing.lg) : EdgeInsets.zero,
      decoration: boxed
          ? BoxDecoration(
              color: AppColors.card,
              borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
            )
          : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text("What's new in this backup", style: theme.textTheme.titleSmall),
          const SizedBox(height: AppSpacing.sm),
          for (final l in shown)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '•  ',
                    style: style?.copyWith(color: AppColors.textSecondary),
                  ),
                  Expanded(child: Text(l, style: style)),
                ],
              ),
            ),
          if (more > 0)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                'and $more more',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
