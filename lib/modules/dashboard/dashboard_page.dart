import 'dart:io';

import 'package:ad_shop_pos/data/services/product_image_service.dart';
import 'package:ad_shop_pos/app/shell/app_shell_app_bar.dart';
import 'package:ad_shop_pos/app/theme/app_theme.dart';
import 'package:ad_shop_pos/app/widgets/premium_license_banner.dart';
import 'package:ad_shop_pos/app/widgets/license_gate.dart';
import 'package:ad_shop_pos/app/widgets/tooltip_label.dart';
import 'package:ad_shop_pos/app/utils/formatters.dart';
import 'package:ad_shop_pos/modules/dashboard/dashboard_controlller.dart';
import 'package:ad_shop_pos/modules/products/products_controller.dart';
import 'package:ad_shop_pos/app/shell/shell_controller.dart';
import 'package:ad_shop_pos/data/services/auto_backup_service.dart';
import 'package:ad_shop_pos/data/services/google_drive_service.dart';
import 'package:ad_shop_pos/data/services/license_service.dart';
import 'package:ad_shop_pos/data/services/settings_service.dart';
import 'package:ad_shop_pos/modules/scanner/barcode_scanner_page.dart';
import 'package:ad_shop_pos/modules/settings/settings_controller.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

class DashboardPage extends GetView<DashboardController> {
  const DashboardPage({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    return Scaffold(
      appBar: AppShellAppBar(
        title: const _ShopTitle(),
        helpTopicId: 'getting-started',
        actions: const [_AutoBackupAppBarAction()],
        // Red dot on "•••" while there's data no backup covers yet.
        attention: () {
          AutoBackupService.revision.value;
          return !AutoBackupService.isEnabled &&
              AutoBackupService.hasPendingChanges;
        },
      ),
      body: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          onRefresh: controller.refreshData,
          color: cs.primary,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final width = constraints.maxWidth;
              final wide = width >= 900;
              final gutter = width >= 600 ? AppSpacing.xxl : AppSpacing.lg;

              final primary = <Widget>[
                Obx(() => _buildToday(theme, cs)),
                Obx(() {
                  LicenseService.revision.value;
                  return _buildBanners(context);
                }),
                _buildNotifications(theme, cs),
              ];
              final secondary = <Widget>[
                _buildShortcuts(),
                Obx(() => _buildAllTime(theme)),
              ];

              return ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: EdgeInsets.fromLTRB(
                  gutter,
                  AppSpacing.sm,
                  gutter,
                  AppSpacing.navClearance,
                ),
                children: [
                  Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 1100),
                      child: wide
                          ? Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(child: Column(children: primary)),
                                const SizedBox(width: AppSpacing.xxl),
                                Expanded(child: Column(children: secondary)),
                              ],
                            )
                          : Column(children: [...primary, ...secondary]),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  // ── Banners ──
  Widget _buildBanners(BuildContext context) {
    final banners = <Widget>[];

    void openLicense() {
      Get.toNamed('/license');
    }

    Widget banner({
      required String status,
      required String title,
      required String subtitle,
      required IconData icon,
      required Color accent,
      bool showUpgrade = false,
    }) {
      return PremiumLicenseBanner(
        status: status,
        title: title,
        subtitle: subtitle,
        icon: icon,
        accent: accent,
        onTap: openLicense,
        actionLabel: showUpgrade ? 'Enter Key' : null,
        onAction: showUpgrade ? () => _showUpgradeSheet(context) : null,
      );
    }

    // Sales paused (or about to) until the license is checked online.
    final checkDaysLeft = LicenseService.onlineCheckDaysLeft;
    if (LicenseService.salesBlocked) {
      banners.add(
        PremiumLicenseBanner(
          status: 'SALES PAUSED',
          title: LicenseService.clockLooksWrong
              ? "Check your phone's date and time"
              : 'Connect to the internet to keep selling',
          subtitle: 'Tap to check your license now.',
          icon: LicenseService.clockLooksWrong
              ? Icons.schedule_rounded
              : Icons.wifi_off_rounded,
          accent: AppColors.danger,
          onTap: () => LicenseGate.ensureCanSell(context),
        ),
      );
    } else if (checkDaysLeft != null && checkDaysLeft <= 2) {
      banners.add(
        PremiumLicenseBanner(
          status: 'ONLINE CHECK DUE',
          title: checkDaysLeft == 0
              ? 'Connect to the internet today'
              : 'Connect to the internet within '
                    '$checkDaysLeft day${checkDaysLeft == 1 ? '' : 's'}',
          subtitle: 'Your license needs a quick online check to keep selling.',
          icon: Icons.wifi_rounded,
          accent: AppColors.warning,
          onTap: () => LicenseRefresher.instance.refresh(),
        ),
      );
    }

    if (LicenseService.isTrialActive) {
      final days = LicenseService.trialDaysRemaining;
      final isUrgent = days <= 3;

      banners.add(
        banner(
          status: isUrgent ? 'ENDING SOON' : 'PREMIUM TRIAL',
          title: isUrgent
              ? 'Trial ends in $days day${days == 1 ? '' : 's'}'
              : '$days days of Premium left',
          subtitle: 'Upgrade to keep all your Premium features.',
          icon: isUrgent ? Icons.timer_outlined : Icons.auto_awesome_outlined,
          accent: isUrgent ? AppColors.warning : AppColors.seed,
          showUpgrade: true,
        ),
      );
    }

    if (LicenseService.isFreeTier) {
      banners.add(
        banner(
          status: 'FREE PLAN',
          title: 'Unlock your full potential',
          subtitle: 'Get Returns, Reports, and more with Premium.',
          icon: Icons.workspace_premium_outlined,
          accent: AppColors.seed,
          showUpgrade: true,
        ),
      );
    }

    if (LicenseService.isActivated) {
      final days = LicenseService.daysUntilExpiry;
      final expiresAt = LicenseService.expiresAt;

      if (days == null && LicenseService.storedPlan == 'lifetime') {
        banners.add(
          banner(
            status: 'LIFETIME ACCESS',
            title: 'Premium. Yours forever.',
            subtitle: LicenseService.shopName ?? '',
            icon: Icons.workspace_premium_rounded,
            accent: AppColors.success,
          ),
        );
      } else if (days != null && expiresAt != null) {
        final isCritical = days <= 7;
        final isWarning = days <= 14;

        banners.add(
          banner(
            status: isCritical
                ? 'EXPIRING SOON'
                : isWarning
                ? 'RENEWAL REMINDER'
                : 'PREMIUM ACTIVE',
            title: isWarning
                ? 'License expires in $days day${days == 1 ? '' : 's'}'
                : 'You’re all set',
            subtitle: 'Expires: ${formatDate(expiresAt)}',
            icon: isWarning ? Icons.vpn_key_outlined : Icons.verified_outlined,
            accent: isCritical
                ? AppColors.danger
                : isWarning
                ? AppColors.warning
                : AppColors.success,
          ),
        );
      }
    }

    if (banners.isEmpty) return const SizedBox.shrink();
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: AppSpacing.md),
        for (var i = 0; i < banners.length; i++) ...[
          if (i > 0) const SizedBox(height: AppSpacing.sm),
          banners[i],
        ],
      ],
    );
  }

  // ── Today ──
  Widget _buildToday(ThemeData theme, ColorScheme cs) {
    final sales = controller.todaySales.value;
    final revenue = controller.todayRevenue.value;
    final profit = controller.todayProfit.value;
    final expenses = controller.todayExpenses.value;
    final net = profit - expenses;

    Widget figure(String label, String value, {Color? color, String? tip}) {
      final child = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodyLarge?.copyWith(
              fontWeight: FontWeight.w600,
              color: color,
              fontFeatures: AppText.tabular,
            ),
          ),
          Text(label, style: theme.textTheme.bodySmall),
        ],
      );
      return Expanded(
        child: tip == null
            ? child
            : Tooltip(
                message: tip,
                triggerMode: TooltipTriggerMode.tap,
                child: child,
              ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _GroupHeader(
          'Today',
          trailing: formatDate(DateTime.now()),
          first: true,
        ),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Tooltip(
                  message: FinancialTooltips.todayRevenue,
                  triggerMode: TooltipTriggerMode.tap,
                  child: Text('Revenue', style: theme.textTheme.bodySmall),
                ),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    Formatters.currency(revenue),
                    style: theme.textTheme.displaySmall?.copyWith(
                      fontSize: 34,
                      fontFeatures: AppText.tabular,
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                Row(
                  children: [
                    figure(
                      sales == 1 ? 'sale' : 'sales',
                      '$sales',
                      tip: FinancialTooltips.todaySales,
                    ),
                    figure(
                      'profit',
                      Formatters.currency(profit),
                      tip: FinancialTooltips.todayProfit,
                    ),
                    if (expenses > 0)
                      figure(
                        'net after expenses',
                        Formatters.currency(net),
                        color: net < 0 ? AppColors.danger : null,
                        tip: FinancialTooltips.netProfit,
                      ),
                  ],
                ),
                const SizedBox(height: AppSpacing.lg),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton(
                        onPressed: () => ShellController.to.goCart(),
                        child: const Text('New sale'),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    OutlinedButton.icon(
                      onPressed: () => BarcodeScannerHelper.scanAndLookup(
                        onScanned: (code) =>
                            BarcodeScannerHelper.addSkuToCart(code),
                      ),
                      icon: const Icon(Icons.qr_code_scanner_rounded, size: 20),
                      label: const Text('Scan'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  // ── All time ── plain label / value rows
  Widget _buildAllTime(ThemeData theme) {
    final revenue = controller.totalRevenue.value;
    final profit = controller.totalProfit.value;
    final margin = revenue > 0
        ? '${(profit / revenue * 100).toStringAsFixed(1)}%'
        : '—';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _GroupHeader('All time'),
        _Group(
          children: [
            _ValueRow(label: 'Revenue', value: Formatters.currency(revenue)),
            _ValueRow(
              label: 'Profit',
              value: Formatters.currency(profit),
              tooltip: FinancialTooltips.profit,
            ),
            _ValueRow(label: 'Margin', value: margin),
            _ValueRow(
              label: 'Sales',
              value: '${controller.totalSales.value}',
              onTap: () => ShellController.to.goSales(),
            ),
            _ValueRow(
              label: 'Products',
              value: '${controller.totalProducts.value}',
              onTap: () => ShellController.to.goProducts(),
            ),
            _ValueRow(
              label: 'Refunds',
              value: Formatters.currency(controller.totalRefunds.value),
              onTap: () => Get.toNamed('/returns'),
            ),
            _ValueRow(
              label: 'Returns',
              value: '${controller.totalReturnCount.value}',
              onTap: () => Get.toNamed('/returns'),
            ),
          ],
        ),
      ],
    );
  }

  // ── Shortcuts ──
  Widget _buildShortcuts() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _GroupHeader('Shortcuts'),
        _Group(
          children: [
            _LinkRow(
              icon: Icons.bar_chart_rounded,
              label: 'Reports',
              onTap: () => Get.toNamed('/reports'),
            ),
            _LinkRow(
              icon: Icons.people_outline_rounded,
              label: 'Customers',
              onTap: () => Get.toNamed('/customers'),
            ),
            _LinkRow(
              icon: Icons.account_balance_wallet_outlined,
              label: 'Expenses',
              onTap: () => Get.toNamed('/expenses'),
            ),
            _LinkRow(
              icon: Icons.assignment_return_outlined,
              label: 'Returns',
              onTap: () => Get.toNamed('/returns'),
            ),
          ],
        ),
      ],
    );
  }

  // ── Needs attention ── only shown when stock needs action
  Widget _buildNotifications(ThemeData theme, ColorScheme cs) {
    return Obx(() {
      final productsCtrl = Get.find<ProductsController>();
      final settings = SettingsService.getSettings();
      final lowStock = productsCtrl.products
          .where((p) => p.stock <= settings.lowStockThreshold)
          .toList();
      final outOfStock = lowStock.where((p) => p.stock <= 0).length;
      final low = lowStock.where((p) => p.stock > 0).length;

      if (lowStock.isEmpty) return const SizedBox.shrink();

      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const _GroupHeader('Needs attention'),
          _Group(
            children: [
              if (outOfStock > 0)
                _LinkRow(
                  icon: Icons.error_outline_rounded,
                  iconColor: AppColors.danger,
                  label: '$outOfStock out of stock',
                  onTap: () => Get.toNamed('/low-stock'),
                ),
              if (low > 0)
                _LinkRow(
                  icon: Icons.warning_amber_rounded,
                  iconColor: AppColors.warning,
                  label: '$low running low',
                  detail: '≤ ${settings.lowStockThreshold} left',
                  onTap: () => Get.toNamed('/low-stock'),
                ),
            ],
          ),
        ],
      );
    });
  }

  void _showUpgradeSheet(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => _TrialUpgradeSheet(),
    );
  }
}

// ═══════════════════════════════════════════════════════════════
//  AUTO BACKUP SHORTCUT — app bar button + status sheet
// ═══════════════════════════════════════════════════════════════

/// Trailing app-bar button that only appears while auto backup is switched
/// on. Tapping it opens [_AutoBackupSheet] with the current status and a
/// "Back up now" action.
class _AutoBackupAppBarAction extends StatelessWidget {
  const _AutoBackupAppBarAction();

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      // Rebuild when auto backup is toggled, a backup completes, or data
      // changes (markDataChanged bumps revision).
      AutoBackupService.revision.value;

      final autoOn = AutoBackupService.isEnabled;
      final pending = AutoBackupService.hasPendingChanges;
      // Show for auto backup, AND whenever there is data not yet covered by
      // a backup — so the user knows they should back up now.
      if (!autoOn && !pending) return const SizedBox.shrink();

      return IconButton(
        onPressed: () {
          showModalBottomSheet(
            context: context,
            builder: (_) => const _AutoBackupSheet(),
          );
        },
        icon: Badge(
          backgroundColor: autoOn
              ? AppColors.warning.withValues(alpha: 0.8)
              : AppColors.danger.withValues(alpha: 0.9),
          label: Text(
            autoOn ? AutoBackupService.lastBackupAgo : 'New',
            style: const TextStyle(fontSize: 9, fontWeight: FontWeight.w600),
          ),
          child: const Icon(Icons.cloud_sync_outlined, size: 28),
        ),
        tooltip: autoOn ? 'Auto backup is on' : 'Data changed — back up now',
      );
    });
  }
}

/// Status sheet: what auto backup is doing right now + a manual trigger.
class _AutoBackupSheet extends StatefulWidget {
  const _AutoBackupSheet();

  @override
  State<_AutoBackupSheet> createState() => _AutoBackupSheetState();
}

class _AutoBackupSheetState extends State<_AutoBackupSheet> {
  bool _busy = false;

  Future<void> _backupNow() async {
    setState(() => _busy = true);
    final success = await AutoBackupService.backupNow();
    if (!mounted) return;
    setState(() => _busy = false);

    Get.snackbar(
      success ? 'Backup complete' : 'Backup failed',
      success
          ? 'Saved to this device'
          : 'Could not create the backup. Please try again.',
      snackPosition: SnackPosition.BOTTOM,
      backgroundColor: AppColors.snackBar,
      colorText: Colors.white,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    return Padding(
      padding: EdgeInsets.only(
        left: AppSpacing.xl,
        right: AppSpacing.xl,
        top: AppSpacing.xl,
        bottom: MediaQuery.of(context).viewInsets.bottom + AppSpacing.xl,
      ),
      child: Obx(() {
        // Keeps the sheet in sync while it is open.
        AutoBackupService.revision.value;

        final autoOn = AutoBackupService.isEnabled;
        final frequency = switch (AutoBackupService.frequency) {
          'weekly' => 'Every week',
          'manual' => 'Manual only',
          _ => 'Every day',
        };
        final driveOn =
            GoogleDriveService.isEnabled && GoogleDriveService.isSignedIn;

        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Handle
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: cs.outlineVariant,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.lg),

            Icon(Icons.backup_outlined, size: 40, color: cs.primary),
            const SizedBox(height: AppSpacing.md),
            Text(
              autoOn ? 'Auto backup is on' : 'Back up your data',
              textAlign: TextAlign.center,
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              autoOn
                  ? (AutoBackupService.frequency == 'manual'
                        ? 'Scheduling is set to manual — run a backup '
                              'whenever you like.'
                        : 'Your data is being saved automatically. '
                              'You can also run a backup right now.')
                  : 'New sales, returns or edits since your last backup. '
                        'Auto backup is off — run one now to keep them safe.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                color: cs.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: AppSpacing.lg),

            // Status rows
            Container(
              padding: const EdgeInsets.all(AppSpacing.md),
              decoration: BoxDecoration(
                color: cs.primary.withValues(alpha: 0.06),
                borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
              ),
              child: Column(
                children: [
                  _BackupInfoRow(
                    icon: Icons.schedule_outlined,
                    label: 'Schedule',
                    value: frequency,
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  _BackupInfoRow(
                    icon: Icons.history_toggle_off_outlined,
                    label: 'Last backup',
                    value: AutoBackupService.lastBackupAgo,
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  _BackupInfoRow(
                    icon: Icons.inventory_2_outlined,
                    label: 'Backups kept',
                    value: '${AutoBackupService.keepLast} latest',
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  _BackupInfoRow(
                    icon: Icons.cloud_outlined,
                    label: 'Google Drive',
                    value: driveOn ? 'Also uploading' : 'Off',
                    valueColor: driveOn ? AppColors.success : null,
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.lg),

            // Primary action
            SizedBox(
              height: 48,
              child: FilledButton.icon(
                onPressed: _busy ? null : _backupNow,
                icon: _busy
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.backup_outlined, size: 20),
                label: Text(_busy ? 'Backing up…' : 'Back up now'),
                style: FilledButton.styleFrom(backgroundColor: cs.primary),
              ),
            ),
            const SizedBox(height: AppSpacing.sm),

            TextButton.icon(
              onPressed: () {
                Navigator.of(context).pop();
                ShellController.to.goSettings();
              },
              icon: const Icon(Icons.settings_outlined, size: 18),
              label: const Text('Manage backup settings'),
            ),
          ],
        );
      }),
    );
  }
}

/// Label/value row used by [_AutoBackupSheet].
class _BackupInfoRow extends StatelessWidget {
  const _BackupInfoRow({
    required this.icon,
    required this.label,
    required this.value,
    this.valueColor,
  });

  final IconData icon;
  final String label;
  final String value;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    return Row(
      children: [
        Icon(icon, size: 18, color: cs.onSurfaceVariant),
        const SizedBox(width: AppSpacing.sm),
        Expanded(
          child: Text(
            label,
            style: theme.textTheme.bodySmall?.copyWith(
              color: cs.onSurfaceVariant,
            ),
          ),
        ),
        Text(
          value,
          style: theme.textTheme.bodySmall?.copyWith(
            fontWeight: FontWeight.w700,
            color: valueColor ?? cs.onSurface,
          ),
        ),
      ],
    );
  }
}

// ═══════════════════════════════════════════════════════════════
//  BUILDING BLOCKS — grouped list, native style
// ═══════════════════════════════════════════════════════════════

class _ShopTitle extends StatelessWidget {
  const _ShopTitle();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    return Row(
      children: [
        SizedBox(
          width: 28,
          height: 28,
          child: Obx(() {
            final settings = Get.find<SettingsController>();
            final logoPath = settings.receiptSettings.value.logoPath;
            if (logoPath.isNotEmpty && !kIsWeb) {
              return ClipRRect(
                borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                child: Image.file(
                  File(ProductImageService.resolve(logoPath) ?? ''),
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => Icon(
                    Icons.storefront_rounded,
                    size: 22,
                    color: cs.primary,
                  ),
                ),
              );
            }
            return Image.asset(
              'lib/assets/images/cn_pos_logo_rm.png',
              color: cs.primary,
            );
          }),
        ),
        const SizedBox(width: AppSpacing.sm + 2),
        Flexible(
          child: Obx(() {
            final settings = Get.find<SettingsController>();
            return Text(
              settings.shopName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            );
          }),
        ),
      ],
    );
  }
}

/// Small grey caption above a group, like an iOS section header.
class _GroupHeader extends StatelessWidget {
  const _GroupHeader(this.title, {this.trailing, this.first = false});
  final String title;
  final String? trailing;
  final bool first;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(
        AppSpacing.xs,
        first ? AppSpacing.xs : AppSpacing.xxl,
        AppSpacing.xs,
        AppSpacing.sm,
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              style: theme.textTheme.titleMedium?.copyWith(fontSize: 17),
            ),
          ),
          if (trailing != null)
            Text(trailing!, style: theme.textTheme.bodySmall),
        ],
      ),
    );
  }
}

/// White rounded group with hairline separators between rows.
class _Group extends StatelessWidget {
  const _Group({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0) const Divider(height: 0.5, thickness: 0.5, indent: 16),
            children[i],
          ],
        ],
      ),
    );
  }
}

/// Navigation row: icon · label · optional detail · chevron.
class _LinkRow extends StatelessWidget {
  const _LinkRow({
    required this.icon,
    required this.label,
    required this.onTap,
    this.iconColor,
    this.detail,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final Color? iconColor;
  final String? detail;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    return InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 50),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
          child: Row(
            children: [
              Icon(icon, size: 22, color: iconColor ?? cs.onSurfaceVariant),
              const SizedBox(width: AppSpacing.md),
              Expanded(child: Text(label, style: theme.textTheme.bodyLarge)),
              if (detail != null)
                Padding(
                  padding: const EdgeInsets.only(right: AppSpacing.xs),
                  child: Text(
                    detail!,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: cs.onSurfaceVariant,
                    ),
                  ),
                ),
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

/// Label on the left, tabular value on the right.
class _ValueRow extends StatelessWidget {
  const _ValueRow({
    required this.label,
    required this.value,
    this.onTap,
    this.tooltip,
  });

  final String label;
  final String value;
  final VoidCallback? onTap;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    Widget labelText = Text(label, style: theme.textTheme.bodyLarge);
    if (tooltip != null) {
      labelText = Tooltip(
        message: tooltip!,
        triggerMode: TooltipTriggerMode.tap,
        child: labelText,
      );
    }
    return InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Padding(
          padding: EdgeInsets.only(
            left: AppSpacing.lg,
            right: onTap == null ? AppSpacing.lg : AppSpacing.sm,
          ),
          child: Row(
            children: [
              Expanded(child: labelText),
              Text(
                value,
                style: theme.textTheme.bodyLarge?.copyWith(
                  color: cs.onSurfaceVariant,
                  fontFeatures: AppText.tabular,
                ),
              ),
              if (onTap != null) ...[
                const SizedBox(width: 2),
                Icon(
                  Icons.chevron_right_rounded,
                  size: 20,
                  color: AppColors.textTertiary,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════
//  UPGRADE SHEET — Quick license key entry
// ═══════════════════════════════════════════════════════════════

class _TrialUpgradeSheet extends StatefulWidget {
  @override
  State<_TrialUpgradeSheet> createState() => _TrialUpgradeSheetState();
}

class _TrialUpgradeSheetState extends State<_TrialUpgradeSheet> {
  final _keyController = TextEditingController();
  bool _loading = false;

  @override
  void dispose() {
    _keyController.dispose();
    super.dispose();
  }

  Future<void> _activate() async {
    final key = _keyController.text.trim();
    if (key.isEmpty) return;

    setState(() => _loading = true);
    final result = await LicenseService.validateLicense(key);

    if (!mounted) return;
    setState(() => _loading = false);

    if (result.success) {
      Navigator.of(context).pop();
      Get.snackbar(
        'Activated! 🎉',
        'Your ${result.plan ?? 'premium'} plan is now active.',
        snackPosition: SnackPosition.BOTTOM,
      );
    } else {
      Get.snackbar(
        'Activation Failed',
        result.message,
        snackPosition: SnackPosition.BOTTOM,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    return Padding(
      padding: EdgeInsets.only(
        left: AppSpacing.xl,
        right: AppSpacing.xl,
        top: AppSpacing.xl,
        bottom: MediaQuery.of(context).viewInsets.bottom + AppSpacing.xl,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: cs.outlineVariant,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          Icon(Icons.vpn_key_outlined, size: 40, color: cs.primary),
          const SizedBox(height: AppSpacing.md),
          Text(
            'Activate Your License',
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            'Enter the license key you received from Codynest',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: cs.onSurfaceVariant,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: AppSpacing.xl),
          TextField(
            controller: _keyController,
            textCapitalization: TextCapitalization.characters,
            autofocus: true,
            decoration: InputDecoration(
              hintText: 'CNPO-XXXX-XXXX-XXXX',
              prefixIcon: const Icon(Icons.vpn_key_outlined, size: 20),
              filled: true,
              isDense: true,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
              ),
            ),
            onSubmitted: (_) => _activate(),
          ),
          const SizedBox(height: AppSpacing.md),
          SizedBox(
            width: double.infinity,
            height: 48,
            child: FilledButton(
              onPressed: _loading ? null : _activate,
              child: _loading
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Text(
                      'Activate License',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          Text(
            'Need a key? Contact: 0315-3507075',
            style: theme.textTheme.bodySmall?.copyWith(
              color: cs.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════
//  UTILITY
// ═══════════════════════════════════════════════════════════════

String formatDate(DateTime date) {
  const months = [
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ];
  return '${date.day} ${months[date.month - 1]} ${date.year}';
}
