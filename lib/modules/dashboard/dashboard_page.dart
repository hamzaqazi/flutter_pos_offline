import 'package:ad_shop_pos/modules/cart/cart_controller.dart';
import 'package:ad_shop_pos/modules/suppliers/suppliers_controller.dart';
import 'package:ad_shop_pos/app/widgets/app_update.dart';
import 'package:ad_shop_pos/data/services/shop_profile.dart';
import 'package:ad_shop_pos/data/services/app_update_service.dart';
import 'package:ad_shop_pos/data/services/day_closing.dart';
import 'package:ad_shop_pos/modules/day_closing/day_closing_page.dart';
import 'package:ad_shop_pos/modules/day_closing/day_closings_controller.dart';
import 'package:ad_shop_pos/data/services/access.dart';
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
import 'package:ad_shop_pos/modules/settings/backup_ui.dart';
import 'package:ad_shop_pos/app/widgets/drive_backup_button.dart';
import 'package:ad_shop_pos/data/services/license_service.dart';
import 'package:ad_shop_pos/data/services/settings_service.dart';
import 'package:ad_shop_pos/modules/scanner/barcode_scanner_page.dart';
import 'package:ad_shop_pos/modules/settings/settings_controller.dart';
import 'package:ad_shop_pos/modules/settings/license_key_sheet.dart';
import 'package:flutter/foundation.dart';
import 'package:ad_shop_pos/modules/customers/customers_controller.dart';
import 'package:ad_shop_pos/app/routes/app_routes.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:ad_shop_pos/modules/staff/shift_sheet.dart';
import 'package:ad_shop_pos/modules/staff/shifts_controller.dart';
import 'package:ad_shop_pos/modules/staff/staff_controller.dart';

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
        // Outside the "•••" tray so it is seen; hidden unless needed.
        primaryAction: const _AutoBackupAppBarAction(),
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
                const _WorkingNow(),
                Obx(() => _buildToday(theme, cs)),
                Obx(() {
                  LicenseService.revision.value;
                  return _buildBanners(context);
                }),
                _buildNotifications(theme, cs),
              ];
              final secondary = <Widget>[
                // Rebuilds on a user switch so the locks follow who is working.
                Obx(() {
                  Get.find<StaffController>().activeCashierId.value;
                  Get.find<SettingsController>().settings.value;
                  return _buildShortcuts();
                }),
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
          subtitle: 'Get credit sales, returns, reports and more with Premium.',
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
    final refunds = controller.todayRefunds.value;
    final profit = controller.todayProfit.value;
    final expenses = controller.todayExpenses.value;
    final net = profit - expenses;
    // Cashiers don't see profit (staff sign-in, see Access).
    final seeProfit = Access.can(Perm.viewReports);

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
          trailing: formatDate(controller.day.value),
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
                // With refunds today, show where the figure comes from:
                // refunds of earlier sales can take it below zero.
                if (refunds > 0)
                  Text(
                    'Sales ${Formatters.currency(controller.todayGrossSales.value)}'
                    ' · Refunds −${Formatters.currency(refunds)}',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: AppColors.textSecondary,
                      fontFeatures: AppText.tabular,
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
                    if (seeProfit)
                      figure(
                        'profit',
                        Formatters.currency(profit),
                        tip: FinancialTooltips.todayProfit,
                      ),
                    if (expenses > 0 && seeProfit)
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
                    // Cafés, restaurants and salons sell from the menu, not
                    // by barcode; Scan stays in Products and the cart.
                    if (ShopType.of(
                      Get.find<SettingsController>().settings.value,
                    ).scanOnHome) ...[
                      const SizedBox(width: AppSpacing.sm),
                      OutlinedButton.icon(
                        onPressed: BarcodeScannerHelper.scanToCart,
                        icon: const Icon(
                          Icons.qr_code_scanner_rounded,
                          size: 20,
                        ),
                        label: const Text('Scan'),
                      ),
                    ],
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
            if (Access.can(Perm.viewReports)) ...[
              _ValueRow(
                label: 'Profit',
                value: Formatters.currency(profit),
                tooltip: FinancialTooltips.profit,
              ),
              _ValueRow(label: 'Margin', value: margin),
            ],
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

  // ── Shortcuts ── chosen and ordered by the kind of shop
  Widget _buildShortcuts() {
    final settings = Get.find<SettingsController>().settings.value;
    final type = ShopType.of(settings);
    final shortcuts = [
      for (final s in type.shortcuts)
        if (s != HomeShortcut.tables || settings.tableCount > 0) s,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _GroupHeader('Shortcuts'),
        _Group(children: [for (final s in shortcuts) _shortcutRow(s)]),
      ],
    );
  }

  Widget _shortcutRow(HomeShortcut s) {
    return switch (s) {
      HomeShortcut.reports => _LinkRow(
        icon: Icons.bar_chart_rounded,
        label: 'Reports',
        locked: !Access.can(Perm.viewReports),
        onTap: () => Get.toNamed('/reports'),
      ),
      HomeShortcut.customers => _LinkRow(
        icon: Icons.people_outline_rounded,
        label: 'Customers',
        onTap: () => Get.toNamed('/customers'),
      ),
      HomeShortcut.expenses => _LinkRow(
        icon: Icons.account_balance_wallet_outlined,
        label: 'Expenses',
        locked: !Access.can(Perm.expenses),
        onTap: () => Get.toNamed('/expenses'),
      ),
      HomeShortcut.returns => _LinkRow(
        icon: Icons.assignment_return_outlined,
        label: 'Returns',
        onTap: () => Get.toNamed('/returns'),
      ),
      HomeShortcut.closeDay => _LinkRow(
        icon: Icons.point_of_sale_outlined,
        label: 'Close the day',
        locked: !Access.can(Perm.closeDay),
        onTap: () => Get.toNamed(Routes.dayClosing),
      ),
      HomeShortcut.suppliers => _LinkRow(
        icon: Icons.local_shipping_outlined,
        label: 'Suppliers',
        locked: !Access.can(Perm.purchases),
        onTap: () => Get.toNamed(Routes.suppliers),
      ),
      HomeShortcut.lowStock => _LinkRow(
        icon: Icons.inventory_2_outlined,
        label: 'Low stock',
        onTap: () => Get.toNamed(Routes.lowStock),
      ),
      HomeShortcut.tables => Obx(() {
        final open = Get.find<CartController>().heldCarts
            .where((c) => c.table.isNotEmpty)
            .length;
        return _LinkRow(
          icon: Icons.table_restaurant_outlined,
          label: 'Tables',
          detail: open == 0 ? null : '$open open',
          onTap: () => Get.toNamed(Routes.tables),
        );
      }),
      HomeShortcut.barcodeLabels => _LinkRow(
        icon: Icons.qr_code_2_rounded,
        label: 'Barcode labels',
        locked: !Access.can(Perm.editProducts),
        onTap: () => Get.toNamed(Routes.barcodeLabels),
      ),
    };
  }

  // ── Needs attention ── only shown when stock needs action
  Widget _buildNotifications(ThemeData theme, ColorScheme cs) {
    return Obx(() {
      final productsCtrl = Get.find<ProductsController>();
      final settings = SettingsService.getSettings();
      final lowStock = productsCtrl.products
          .where((p) => p.isLowStock(settings.lowStockThreshold))
          .toList();
      final outOfStock = lowStock.where((p) => p.stock <= 0).length;
      final low = lowStock.where((p) => p.stock > 0).length;
      // Money customers owe on credit (khata).
      final customersCtl = Get.find<CustomersController>();
      final owing = customersCtl.balances;
      final owed = owing.values.fold<double>(0, (a, b) => a + b);
      // Money the shop owes its suppliers.
      final suppliersCtl = Get.find<SuppliersController>();
      final owedSuppliers = suppliersCtl.balances;
      final owedToSuppliers = owedSuppliers.values.fold<double>(
        0,
        (a, b) => a + b,
      );

      // A day with takings that hasn't been closed: today in the evening,
      // or yesterday for a shop that closes its days.
      final now = DateTime.now();
      final closings = Get.find<DayClosingsController>();
      final yesterday = DateTime(now.year, now.month, now.day - 1);
      DateTime? unclosed;
      for (final d in [now, yesterday]) {
        if (DayClosing.needsClosing(
          d,
          now,
          closed: closings.dayIsClosed(d),
          figures: figuresFor(d),
          closedBefore: closings.closings.isNotEmpty,
        )) {
          unclosed = DateUtils.dateOnly(d);
          break;
        }
      }

      // A newer version in the store (a required one replaces the app).
      final update = AppUpdateService.level.value == UpdateLevel.available;
      final updateLabel = updateRowLabel();

      if (lowStock.isEmpty &&
          owing.isEmpty &&
          owedSuppliers.isEmpty &&
          unclosed == null &&
          !update) {
        return const SizedBox.shrink();
      }

      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const _GroupHeader('Needs attention'),
          _Group(
            children: [
              if (update)
                _LinkRow(
                  icon: Icons.system_update_rounded,
                  iconColor: AppColors.info,
                  label: updateLabel,
                  onTap: () => onUpdateRowTap(Get.context!),
                ),
              if (unclosed != null)
                _LinkRow(
                  icon: Icons.point_of_sale_outlined,
                  iconColor: AppColors.warning,
                  label: DateUtils.isSameDay(unclosed, now)
                      ? 'Today isn\'t closed yet'
                      : 'Yesterday wasn\'t closed',
                  locked: !Access.can(Perm.closeDay),
                  onTap: () =>
                      Get.toNamed(Routes.dayClosing, arguments: unclosed),
                ),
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
              if (owing.isNotEmpty)
                _LinkRow(
                  icon: Icons.account_balance_wallet_outlined,
                  iconColor: AppColors.warning,
                  label: owing.length == 1
                      ? '1 customer owes you'
                      : '${owing.length} customers owe you',
                  detail: Formatters.currency(owed),
                  onTap: () {
                    customersCtl.owingOnly.value = true;
                    customersCtl.searchQuery.value = '';
                    Get.toNamed(Routes.customers);
                  },
                ),
              if (owedSuppliers.isNotEmpty)
                _LinkRow(
                  icon: Icons.local_shipping_outlined,
                  iconColor: AppColors.warning,
                  label: owedSuppliers.length == 1
                      ? 'You owe 1 supplier'
                      : 'You owe ${owedSuppliers.length} suppliers',
                  detail: Formatters.currency(owedToSuppliers),
                  locked: !Access.can(Perm.purchases),
                  onTap: () {
                    suppliersCtl.owingOnly.value = true;
                    suppliersCtl.searchQuery.value = '';
                    Get.toNamed(Routes.suppliers);
                  },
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

/// App-bar backup button. Hidden while backups are up to date; appears as
/// soon as anything changes after the last backup, with an amber dot once
/// the change has gone unbacked-up for too long (see
/// [AutoBackupService.needsAttention]). Tapping it opens [_AutoBackupSheet].
class _AutoBackupAppBarAction extends StatelessWidget {
  const _AutoBackupAppBarAction();

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      // Rebuild when a backup completes, the schedule changes, or data
      // changes (markDataChanged bumps revision).
      AutoBackupService.revision.value;
      if (!AutoBackupService.hasPendingChanges) return const SizedBox.shrink();
      final overdue = AutoBackupService.needsAttention;

      return IconButton(
        onPressed: () => showModalBottomSheet(
          context: context,
          showDragHandle: true,
          backgroundColor: Theme.of(context).scaffoldBackgroundColor,
          builder: (_) => const _AutoBackupSheet(),
        ),
        icon: Badge(
          isLabelVisible: overdue,
          smallSize: 8,
          backgroundColor: AppColors.warning,
          child: const _BobbingCloudIcon(),
        ),
        tooltip: 'Back up your data',
      );
    });
  }
}

/// The upload cloud, nudging upward every few seconds so a waiting backup
/// is noticed. Holds still when the system asks for reduced motion.
class _BobbingCloudIcon extends StatefulWidget {
  const _BobbingCloudIcon();

  @override
  State<_BobbingCloudIcon> createState() => _BobbingCloudIconState();
}

class _BobbingCloudIconState extends State<_BobbingCloudIcon>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2600),
  );

  // Two quick nudges up, then a rest.
  late final Animation<double> _lift = TweenSequence<double>([
    TweenSequenceItem(
      tween: Tween(
        begin: 0.0,
        end: -3.0,
      ).chain(CurveTween(curve: Curves.easeOut)),
      weight: 12,
    ),
    TweenSequenceItem(
      tween: Tween(
        begin: -3.0,
        end: 0.0,
      ).chain(CurveTween(curve: Curves.easeIn)),
      weight: 12,
    ),
    TweenSequenceItem(
      tween: Tween(
        begin: 0.0,
        end: -2.0,
      ).chain(CurveTween(curve: Curves.easeOut)),
      weight: 10,
    ),
    TweenSequenceItem(
      tween: Tween(
        begin: -2.0,
        end: 0.0,
      ).chain(CurveTween(curve: Curves.easeIn)),
      weight: 10,
    ),
    TweenSequenceItem(tween: ConstantTween(0.0), weight: 56),
  ]).animate(_controller);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.of(context).disableAnimations) {
      _controller.stop();
      _controller.value = 0;
    } else if (!_controller.isAnimating) {
      _controller.repeat();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _lift,
      builder: (context, child) =>
          Transform.translate(offset: Offset(0, _lift.value), child: child),
      child: const Icon(Icons.cloud_upload_outlined),
    );
  }
}

/// Short sheet behind the reminder: why it showed, Back up now, and the way
/// to every backup option.
class _AutoBackupSheet extends StatefulWidget {
  const _AutoBackupSheet();

  @override
  State<_AutoBackupSheet> createState() => _AutoBackupSheetState();
}

class _AutoBackupSheetState extends State<_AutoBackupSheet> {
  String _doneLabel = 'Saved on this phone';

  Future<bool> _backUp() async {
    final ok = await AutoBackupService.performAutoBackup();
    if (mounted) {
      setState(() {
        _doneLabel = AutoBackupService.lastBackupUploaded
            ? 'Saved on this phone and Drive'
            : 'Saved on this phone';
      });
    }
    return ok;
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final last = AutoBackupService.lastBackupDate;
    final news = AutoBackupService.whatsNew();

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
            Text(
              'Back up your data',
              textAlign: TextAlign.center,
              style: text.titleLarge?.copyWith(
                fontWeight: FontWeight.w700,
                letterSpacing: -0.3,
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              last == null
                  ? "Your sales and products haven't been backed up yet."
                  : 'Last backup ${backupWhen(last)}.',
              textAlign: TextAlign.center,
              style: text.bodyMedium?.copyWith(
                color: AppColors.textSecondary,
                height: 1.4,
              ),
            ),
            if (news.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.lg),
              WhatsNewInBackup(lines: news),
            ],
            const SizedBox(height: AppSpacing.xl),
            DriveBackupButton(
              onBackup: _backUp,
              doneLabel: _doneLabel,
              doneIcon: Icons.check_circle_rounded,
              failTitle: 'Backup failed',
              failMessage:
                  "Couldn't save the backup on this phone. Please try again.",
              // Let the "Saved" state show for a moment, then close.
              onFinished: () =>
                  Future.delayed(const Duration(milliseconds: 1400), () {
                    if (mounted) Navigator.of(context).maybePop();
                  }),
            ),
            const SizedBox(height: AppSpacing.sm),
            TextButton(
              onPressed: () {
                Navigator.of(context).pop();
                Get.toNamed('/backup-history');
              },
              child: Text(
                AutoBackupService.isScheduled
                    ? 'All backup options'
                    : 'Turn on automatic backups',
              ),
            ),
          ],
        ),
      ),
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
    this.locked = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  /// The signed-in person needs approval to open it: a small lock shows.
  final bool locked;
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
              if (locked)
                Padding(
                  padding: const EdgeInsets.only(right: AppSpacing.xs),
                  child: Icon(
                    Icons.lock_outline_rounded,
                    size: 16,
                    color: AppColors.textTertiary,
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

/// Who is working and whether they are clocked in, shown at the top of Home
/// while staff sign in with their own PINs. Tap to clock in or out, or to
/// hand the till to someone else.
class _WorkingNow extends StatelessWidget {
  const _WorkingNow();

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      Get.find<StaffController>().activeCashierId.value;
      if (!Access.staffMode) return const SizedBox.shrink();
      final theme = Theme.of(context);
      final cs = theme.colorScheme;
      final name = Access.currentStaff?.name ?? 'Owner';
      // Clock-in state of whoever is signed in.
      final open = Get.find<ShiftsController>().openShiftOf(currentPersonId());
      final status = open == null
          ? 'Not clocked in'
          : 'On shift since ${shiftTimeLabel(open.clockIn)}';
      final initial = name.trim().isEmpty ? '?' : name.trim()[0].toUpperCase();

      return Padding(
        padding: const EdgeInsets.only(bottom: AppSpacing.md),
        child: Material(
          color: AppColors.card,
          borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => showShiftSheet(context),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.lg,
                vertical: AppSpacing.md,
              ),
              child: Row(
                children: [
                  Container(
                    width: 32,
                    height: 32,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: AppColors.muted,
                      shape: BoxShape.circle,
                    ),
                    child: Text(
                      initial,
                      style: theme.textTheme.titleSmall?.copyWith(
                        color: AppColors.textSecondary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodyLarge?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Text(
                          '${Access.role.label} · $status',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (open == null)
                    Text(
                      'Clock in',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: cs.primary,
                        fontWeight: FontWeight.w600,
                      ),
                    )
                  else
                    Icon(
                      Icons.chevron_right_rounded,
                      size: 20,
                      color: AppColors.textTertiary,
                    ),
                ],
              ),
            ),
          ),
        ),
      );
    });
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
    final result = await activateLicenseKey(context, key);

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
