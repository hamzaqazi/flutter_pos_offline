import 'dart:io';

import 'package:ad_shop_pos/app/shell/app_shell_app_bar.dart';
import 'package:ad_shop_pos/app/shell/shell_controller.dart';
import 'package:ad_shop_pos/modules/products/products_controller.dart';
import 'package:ad_shop_pos/app/theme/app_theme.dart';
import 'package:ad_shop_pos/app/theme/theme_controller.dart';
import 'package:ad_shop_pos/app/theme/app_accent.dart';
import 'package:ad_shop_pos/app/widgets/custom_color_picker.dart';
import 'package:ad_shop_pos/data/services/category_service.dart';
import 'package:ad_shop_pos/data/models/receipt_settings_model.dart';
import 'package:ad_shop_pos/data/models/shop_settings_model.dart';
import 'package:ad_shop_pos/data/services/export_service.dart';
import 'package:ad_shop_pos/data/services/app_signature.dart';
import 'package:ad_shop_pos/data/services/auto_backup_service.dart';
import 'package:ad_shop_pos/data/services/google_drive_service.dart';
import 'package:ad_shop_pos/data/services/import_service.dart';
import 'package:ad_shop_pos/data/services/license_service.dart';
import 'package:ad_shop_pos/app/widgets/premium_gate.dart';
import 'package:ad_shop_pos/app/widgets/app_widgets.dart';
import 'package:ad_shop_pos/app/utils/launcher.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:ad_shop_pos/modules/activation/pin_verify_screen.dart';
import 'package:ad_shop_pos/modules/manual/manual_nav.dart';
import 'package:ad_shop_pos/modules/printer/thermal_printer_service.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:image_picker/image_picker.dart';
import 'package:get/get.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:print_bluetooth_thermal/print_bluetooth_thermal.dart';

import 'backup_history_page.dart';
import 'settings_controller.dart';

class SettingsPage extends GetView<SettingsController> {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    // Sections are clustered into labeled groups (General, Receipts &
    // Printing, Data & Backup, Security & Plan) instead of one flat list of
    // 11 accordions — improves scannability without touching any logic.
    final groups = <(String, List<Widget>)>[
      (
        'Plan',
        [
          // Obx: refreshes immediately after activation/deactivation instead
          // of showing the stale "Free Plan" title until restart.
          Obx(() {
            LicenseService.revision.value;
            return AppActionTile(
              icon: LicenseService.isPremium
                  ? Icons.workspace_premium_outlined
                  : Icons.lock_outline,
              color: AppColors.seed,
              title: LicenseService.planDisplayName,
              subtitle: LicenseService.isTrialActive
                  ? '${LicenseService.trialDaysRemaining} days remaining'
                  : (LicenseService.isActivated &&
                        LicenseService.shopName.isNotEmpty)
                  ? LicenseService.shopName
                  : LicenseService.isFreeTier
                  ? '${LicenseService.freeMaxProducts} products max'
                  : 'License & activation',
              onTap: () => Get.toNamed('/license'),
            );
          }),
        ],
      ),
      (
        'Business',
        [
          AppActionTile(
            icon: Icons.bar_chart_rounded,
            title: "Reports",
            subtitle: "Revenue, profit, top products & charts",
            color: AppColors.seed,
            onTap: () => Get.toNamed('/reports'),
          ),
          AppActionTile(
            icon: Icons.people_outline_rounded,
            title: "Customers",
            subtitle: "Customer list & purchase history",
            color: AppColors.seed,
            onTap: () => Get.toNamed('/customers'),
          ),
          AppActionTile(
            icon: Icons.account_balance_wallet_outlined,
            title: "Expenses",
            subtitle: "Rent, bills & other shop costs",
            color: AppColors.seed,
            onTap: () => Get.toNamed('/expenses'),
          ),
          AppActionTile(
            icon: Icons.assignment_return_outlined,
            title: "Returns",
            subtitle: "Refunds & returned items",
            color: AppColors.seed,
            onTap: () => Get.toNamed('/returns'),
          ),
          AppActionTile(
            icon: Icons.groups_outlined,
            title: "Staff",
            subtitle: "Staff accounts, roles & active cashier",
            color: AppColors.seed,
            onTap: () => Get.toNamed('/staff'),
          ),
        ],
      ),
      (
        'Inventory',
        [
          AppActionTile(
            icon: Icons.inventory_2_outlined,
            title: "Products",
            subtitle: "Add, edit & search your products",
            color: AppColors.seed,
            onTap: () => ShellController.to.goProducts(),
          ),
          AppActionTile(
            icon: Icons.warning_amber_rounded,
            title: "Low stock",
            subtitle: "Items that need restocking",
            color: AppColors.seed,
            onTap: () => Get.toNamed('/low-stock'),
            trailing: const _LowStockCount(),
          ),
        ],
      ),
      ('Appearance', [const _AccentRow()]),
      (
        'Shop settings',
        [
          _SectionTile(
            icon: Icons.storefront,
            title: "Shop Information",
            subtitle: "Name, address, phone & currency",
            color: AppColors.seed,
            children: [
              Obx(() => _ShopInfoForm(settings: controller.settings.value)),
            ],
          ),
          _SectionTile(
            icon: Icons.category_outlined,
            title: "Categories",
            subtitle: "Manage product categories & colors",
            color: AppColors.seedDark,
            children: [_CategoryManagementSection()],
          ),
          _SectionTile(
            icon: Icons.receipt_outlined,
            title: "Tax Settings",
            subtitle: "Tax rate & inclusive pricing",
            color: AppColors.accent,
            children: [
              Obx(() => _TaxForm(settings: controller.settings.value)),
            ],
          ),
          _SectionTile(
            icon: Icons.warning_amber_rounded,
            title: "Low Stock Alert",
            subtitle: "Alert threshold & notifications",
            color: AppColors.warning,
            children: [
              Obx(
                () =>
                    _LowStockThresholdForm(settings: controller.settings.value),
              ),
            ],
          ),
        ],
      ),
      (
        'Receipts & Printing',
        [
          _SectionTile(
            icon: Icons.receipt_long_outlined,
            title: "Receipt Customization",
            subtitle: "Paper size, font, visibility & preview",
            color: AppColors.seed,
            children: [
              Obx(
                () => _ReceiptCustomizationWithPreview(
                  receiptSettings: controller.receiptSettings.value,
                  shopSettings: controller.settings.value,
                  onChanged: (s) => controller.updateReceiptSettings(s),
                ),
              ),
            ],
          ),
          _SectionTile(
            icon: Icons.print_outlined,
            title: "Thermal Printer",
            subtitle: "Scan, pair & test your printer",
            color: AppColors.accent,
            children: [_PrinterSettingsSection()],
          ),
        ],
      ),
      (
        'Data & Backup',
        [
          _SectionTile(
            icon: Icons.file_download_outlined,
            title: "Export & Backup",
            subtitle: "Download CSV or full JSON backup",
            color: AppColors.success,
            children: [
              AppActionTile(
                icon: Icons.inventory_2_outlined,
                title: "Export Products",
                subtitle: "Download all products as CSV",
                color: AppColors.seed,
                onTap: () => ExportService.exportProducts(),
              ),
              const Divider(height: 1, indent: 52),
              AppActionTile(
                icon: Icons.receipt_long_outlined,
                title: "Export Sales",
                subtitle: "Download all sales records as CSV",
                color: AppColors.success,
                onTap: () => ExportService.exportSales(),
              ),
              const Divider(height: 1, indent: 52),
              AppActionTile(
                icon: Icons.account_balance_wallet_outlined,
                title: "Export Expenses",
                subtitle: "Download all expenses as CSV",
                color: AppColors.danger,
                onTap: () => ExportService.exportExpenses(),
              ),
              const Divider(height: 1, indent: 52),
              AppActionTile(
                icon: Icons.folder_zip_outlined,
                title: "Full Backup",
                subtitle: "Export all data as restorable JSON backup",
                color: AppColors.accent,
                onTap: () => ExportService.exportFullBackup(),
              ),
            ],
          ),
          _SectionTile(
            icon: Icons.file_upload_outlined,
            title: "Import & Restore",
            subtitle: "Restore data from a backup file",
            color: AppColors.warning,
            children: [
              AppActionTile(
                icon: Icons.restore_outlined,
                title: "Restore from Backup",
                subtitle: "Import data from a previously exported backup file",
                color: AppColors.warning,
                onTap: () => _showImportDialog(context),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.xs,
                  AppSpacing.xs,
                  AppSpacing.xs,
                  0,
                ),
                child: Text(
                  "Restoring replaces everything on this device with the "
                  "contents of the backup. Export a backup first if you "
                  "want to keep your current data.",
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: AppColors.textSecondary,
                    height: 1.4,
                  ),
                ),
              ),
            ],
          ),
          _SectionTile(
            icon: Icons.schedule_outlined,
            title: "Auto Backup",
            subtitle: "Automatic scheduled backups to local storage",
            color: AppColors.seed,
            children: [_AutoBackupSection()],
          ),
          _SectionTile(
            icon: Icons.cloud_outlined,
            title: "Google Drive Backup",
            subtitle: "Back up to your own Google Drive account",
            color: AppColors.seedDark,
            children: [_DriveBackupSection()],
          ),
        ],
      ),
      (
        'Security',
        [
          _SectionTile(
            icon: Icons.lock_outline,
            title: "PIN lock",
            subtitle: "Require a PIN to open the app",
            color: AppColors.seedDark,
            children: [_PinLockSection()],
          ),
        ],
      ),
      (
        'Help & Guides',
        [
          AppActionTile(
            icon: Icons.menu_book_outlined,
            title: "User Manual",
            subtitle: "Step-by-step guides for every feature",
            color: AppColors.seed,
            onTap: ManualNav.openHub,
          ),
          const Divider(height: 1, indent: 52),
          AppActionTile(
            icon: Icons.build_outlined,
            title: "Troubleshooting",
            subtitle: "Fixes for the most common problems",
            color: AppColors.warning,
            onTap: () => ManualNav.openGuide('troubleshooting'),
          ),
        ],
      ),
      (
        'About & Legal',
        [
          AppActionTile(
            icon: Icons.privacy_tip_outlined,
            title: "Privacy Policy",
            subtitle: "How your shop data is stored & protected",
            color: AppColors.seed,
            onTap: () => Launcher.launch(
              Uri.parse('https://pos.codynest.com/privacy-policy.html'),
              mode: LaunchMode.externalApplication,
            ),
          ),
          const Divider(height: 1, indent: 52),
          AppActionTile(
            icon: Icons.support_agent_outlined,
            title: "Support & WhatsApp",
            subtitle: "0315-3507075 / 0345-3333316",
            color: AppColors.success,
            onTap: () => Launcher.openWhatsApp(
              '923153507075',
              'Hi, I need help with Codynest POS',
            ),
          ),
        ],
      ),
    ];

    // Each group renders as ONE grouped card (rows separated by thin
    // dividers) instead of a card per row — a monochrome, iOS-Settings-style
    // list rather than a stack of colorful bordered tiles. The header +
    // rows still get the stagger-in animation; only the group card and its
    // internal dividers are static.
    final theme = Theme.of(context);
    final children = <Widget>[];
    for (final (title, sections) in groups) {
      children.add(
        AppSectionHeader(
          title: title,
          style: theme.textTheme.labelLarge?.copyWith(
            color: AppColors.textSecondary,
            fontWeight: FontWeight.w600,
          ),
        ),
      );
      children.add(const SizedBox(height: AppSpacing.sm));
      children.add(
        Card(
          clipBehavior: Clip.antiAlias,
          margin: EdgeInsets.zero,
          child: Column(
            children: [
              for (var i = 0; i < sections.length; i++) ...[
                sections[i],
                if (i != sections.length - 1)
                  Divider(
                    height: 1,
                    indent: AppSpacing.lg + 20 + AppSpacing.md,
                  ),
              ],
            ],
          ),
        ),
      );
      children.add(const SizedBox(height: AppSpacing.xl));
    }
    children.removeLast();

    // ── App version footer (showcased at the bottom of Settings) ──
    children.add(const _AppVersionFooter());

    return Scaffold(
      appBar: const AppShellAppBar(
        title: Text("More"),
        showSettingsAction: false,
        helpTopicId: 'shop-information',
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg,
          AppSpacing.lg,
          AppSpacing.lg,
          AppSpacing.navClearance,
        ),
        child: Column(children: children),
      ),
    );
  }

  void _showImportDialog(BuildContext context) async {
    final data = await ImportService.pickBackupFile();
    if (data == null) return;

    final summary = ImportService.analyzeBackup(data);

    if (!context.mounted) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => _ImportConfirmDialog(summary: summary),
    );

    if (confirmed != true) return;

    if (!context.mounted) return;
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => const Center(
        child: Card(
          child: Padding(
            padding: EdgeInsets.all(AppSpacing.xl),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                CircularProgressIndicator(),
                SizedBox(height: AppSpacing.lg),
                Text("Restoring backup..."),
              ],
            ),
          ),
        ),
      ),
    );

    final success = await ImportService.importBackup(data);

    if (context.mounted) Navigator.of(context).pop();

    if (success) {
      Get.snackbar(
        "Restore Complete",
        "All data has been successfully restored from backup",
        snackPosition: SnackPosition.BOTTOM,
        duration: const Duration(seconds: 4),
        backgroundColor: AppColors.snackBar,
        colorText: Colors.white,
      );
    }
  }
}

// =================== Category Management Section ===================

class _CategoryManagementSection extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final catController = Get.find<CategoryController>();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Add category row
        Row(
          children: [
            Expanded(
              child: FilledButton.tonalIcon(
                onPressed: () => _showAddCategoryDialog(context, catController),
                icon: const Icon(Icons.add, size: 18),
                label: const Text("Add Category"),
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.md),

        // Category list
        Obx(() {
          if (catController.categories.isEmpty) {
            return Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Text(
                "No categories yet. Add one to get started.",
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                textAlign: TextAlign.center,
              ),
            );
          }
          return Column(
            children: catController.categories.map((cat) {
              return Card(
                margin: const EdgeInsets.only(bottom: AppSpacing.sm),
                child: ListTile(
                  dense: true,
                  leading: Container(
                    width: 28,
                    height: 28,
                    decoration: BoxDecoration(
                      color: cat.color,
                      borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                    ),
                    child: Center(
                      child: Icon(
                        Icons.category_outlined,
                        color:
                            ThemeData.estimateBrightnessForColor(cat.color) ==
                                Brightness.dark
                            ? Colors.white
                            : Colors.black87,
                        size: 16,
                      ),
                    ),
                  ),
                  title: Text(
                    cat.name,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        onPressed: () => _showEditCategoryDialog(
                          context,
                          catController,
                          cat,
                        ),
                        icon: const Icon(Icons.edit_outlined, size: 18),
                        tooltip: "Edit",
                      ),
                      IconButton(
                        onPressed: () => _confirmDeleteCategory(
                          context,
                          catController,
                          cat.name,
                        ),
                        icon: Icon(
                          Icons.delete_outline,
                          size: 18,
                          color: AppColors.danger,
                        ),
                        tooltip: "Delete",
                      ),
                    ],
                  ),
                ),
              );
            }).toList(),
          );
        }),
      ],
    );
  }

  void _showAddCategoryDialog(
    BuildContext context,
    CategoryController catController,
  ) {
    final nameController = TextEditingController();
    Color selectedColor = AppColors.seed;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text("Add Category"),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameController,
                textCapitalization: TextCapitalization.words,
                autofocus: true,
                decoration: const InputDecoration(
                  labelText: "Category name",
                  prefixIcon: Icon(Icons.category_outlined),
                  hintText: "e.g. Shoes, Electronics, Jewelry",
                ),
              ),
              const SizedBox(height: AppSpacing.lg),
              Text(
                "Color",
                style: Theme.of(
                  ctx,
                ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: AppSpacing.sm),
              _ColorPickerGrid(
                selectedColor: selectedColor,
                onColorSelected: (color) =>
                    setDialogState(() => selectedColor = color),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text("Cancel"),
            ),
            FilledButton(
              onPressed: () {
                final name = nameController.text.trim();
                if (name.isEmpty) return;
                final added = catController.addCategory(name, selectedColor);
                if (!added) {
                  Get.snackbar(
                    "Duplicate",
                    "Category \"$name\" already exists",
                    snackPosition: SnackPosition.BOTTOM,
                  );
                  return;
                }
                Navigator.of(ctx).pop();
              },
              child: const Text("Add"),
            ),
          ],
        ),
      ),
    );
  }

  void _showEditCategoryDialog(
    BuildContext context,
    CategoryController catController,
    CategoryModel cat,
  ) {
    final nameController = TextEditingController(text: cat.name);
    Color selectedColor = cat.color;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text("Edit Category"),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameController,
                textCapitalization: TextCapitalization.words,
                autofocus: true,
                decoration: const InputDecoration(
                  labelText: "Category name",
                  prefixIcon: Icon(Icons.category_outlined),
                ),
              ),
              const SizedBox(height: AppSpacing.lg),
              Text(
                "Color",
                style: Theme.of(
                  ctx,
                ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: AppSpacing.sm),
              _ColorPickerGrid(
                selectedColor: selectedColor,
                onColorSelected: (color) =>
                    setDialogState(() => selectedColor = color),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text("Cancel"),
            ),
            FilledButton(
              onPressed: () {
                final name = nameController.text.trim();
                if (name.isEmpty) return;
                final updated = catController.updateCategory(
                  cat.name,
                  name,
                  selectedColor,
                );
                if (!updated) {
                  Get.snackbar(
                    "Duplicate",
                    "Category \"$name\" already exists",
                    snackPosition: SnackPosition.BOTTOM,
                  );
                  return;
                }
                Navigator.of(ctx).pop();
              },
              child: const Text("Save"),
            ),
          ],
        ),
      ),
    );
  }

  void _confirmDeleteCategory(
    BuildContext context,
    CategoryController catController,
    String name,
  ) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(
          children: [
            Icon(Icons.warning_amber_rounded, color: AppColors.danger),
            const SizedBox(width: AppSpacing.sm),
            const Text("Delete Category"),
          ],
        ),
        content: Text(
          "Are you sure you want to delete \"$name\"? Products in this category will still keep their category name.",
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text("Cancel"),
          ),
          FilledButton(
            onPressed: () {
              catController.deleteCategory(name);
              Navigator.of(ctx).pop();
            },
            style: FilledButton.styleFrom(backgroundColor: AppColors.danger),
            child: const Text("Delete"),
          ),
        ],
      ),
    );
  }
}

class _ColorPickerGrid extends StatelessWidget {
  final Color selectedColor;
  final ValueChanged<Color> onColorSelected;

  const _ColorPickerGrid({
    required this.selectedColor,
    required this.onColorSelected,
  });

  static const _colors = [
    Color(0xFF6366F1), // Indigo
    Color(0xFF0EA5E9), // Sky
    Color(0xFFEC4899), // Pink
    Color(0xFF14B8A6), // Teal
    Color(0xFF8B5CF6), // Violet
    Color(0xFFF59E0B), // Amber
    Color(0xFF10B981), // Emerald
    Color(0xFFEF4444), // Red
    Color(0xFF3B82F6), // Blue
    Color(0xFFF97316), // Orange
    Color(0xFF06B6D4), // Cyan
    Color(0xFF84CC16), // Lime
    Color(0xFFD946EF), // Fuchsia
    Color(0xFF64748B), // Slate
    Color(0xFF78716C), // Stone
    Color(0xFFA3E635), // Lime bright
  ];

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: _colors.map((color) {
        final isSelected = color.toARGB32() == selectedColor.toARGB32();
        return GestureDetector(
          onTap: () => onColorSelected(color),
          child: Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: color,
              shape: BoxShape.circle,
              border: isSelected
                  ? Border.all(color: Colors.black87, width: 3)
                  : Border.all(color: Colors.black12, width: 1),
              boxShadow: isSelected
                  ? [
                      BoxShadow(
                        color: color.withValues(alpha: 0.4),
                        blurRadius: 6,
                      ),
                    ]
                  : null,
            ),
            child: isSelected
                ? Icon(
                    Icons.check,
                    color:
                        ThemeData.estimateBrightnessForColor(color) ==
                            Brightness.dark
                        ? Colors.white
                        : Colors.black87,
                    size: 20,
                  )
                : null,
          ),
        );
      }).toList(),
    );
  }
}

// =================== App Version Footer ===================

/// Showcases the app version (and build number) at the bottom of Settings.
///
/// Read from [PackageInfo.fromPlatform] so it always reflects the actual
/// installed version/build from pubspec — never a stale hardcoded string.
class _AppVersionFooter extends StatefulWidget {
  const _AppVersionFooter();

  @override
  State<_AppVersionFooter> createState() => _AppVersionFooterState();
}

class _AppVersionFooterState extends State<_AppVersionFooter> {
  PackageInfo? _info;

  @override
  void initState() {
    super.initState();
    PackageInfo.fromPlatform()
        .then((info) {
          if (mounted) setState(() => _info = info);
        })
        .catchError((_) {});
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final info = _info;
    final version = info?.version ?? '';
    final build = info?.buildNumber ?? '';
    final detail = build.isEmpty
        ? 'Version $version'
        : 'Version $version · Build $build';

    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
        child: Column(
          children: [
            Text(
              'Codynest POS',
              style: theme.textTheme.labelLarge?.copyWith(
                fontWeight: FontWeight.w700,
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              detail,
              style: theme.textTheme.bodySmall?.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// =================== Expandable Section Tile ===================

/// Live count of products at or below the alert threshold, shown before the
/// chevron on the "Low stock" row. Hidden when nothing needs restocking.
class _LowStockCount extends StatelessWidget {
  const _LowStockCount();

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      final count = Get.find<ProductsController>().lowStockProducts.length;
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (count > 0)
            Text(
              '$count',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: AppColors.warning,
                fontWeight: FontWeight.w600,
                fontFeatures: AppText.tabular,
              ),
            ),
          const SizedBox(width: AppSpacing.xs),
          Icon(
            Icons.chevron_right_rounded,
            size: 20,
            color: AppColors.textTertiary,
          ),
        ],
      );
    });
  }
}

/// "App color" row on the More tab: shows the current accent and opens the
/// picker sheet.
class _AccentRow extends StatelessWidget {
  const _AccentRow();

  @override
  Widget build(BuildContext context) {
    final themeCtrl = Get.find<ThemeController>();
    return Obx(() {
      final accent = AppAccent.byId(themeCtrl.accentId.value);
      return AppActionTile(
        icon: Icons.palette_outlined,
        title: "App color",
        subtitle: "Buttons, links and the selected tab",
        color: AppColors.seed,
        onTap: () => _showAccentSheet(context),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              accent.name,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Container(
              width: 18,
              height: 18,
              decoration: BoxDecoration(
                color: Get.isDarkMode ? accent.dark : accent.light,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: AppSpacing.xs),
            Icon(
              Icons.chevron_right_rounded,
              size: 20,
              color: AppColors.textTertiary,
            ),
          ],
        ),
      );
    });
  }
}

void _showAccentSheet(BuildContext context) {
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
    ),
    builder: (_) => const _AccentSheet(),
  );
}

class _AccentSheet extends StatelessWidget {
  const _AccentSheet();

  @override
  Widget build(BuildContext context) {
    final themeCtrl = Get.find<ThemeController>();
    final theme = Theme.of(context);
    final isDark = Get.isDarkMode;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        0,
        AppSpacing.lg,
        AppSpacing.lg,
      ),
      child: Obx(() {
        final selectedId = themeCtrl.accentId.value;
        return Column(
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
              "App color",
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w700,
                letterSpacing: -0.3,
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              "Used for buttons, links and the selected tab. Stock and "
              "money warnings keep their own colors.",
              style: theme.textTheme.bodyMedium?.copyWith(
                color: AppColors.textSecondary,
                height: 1.4,
              ),
            ),
            const SizedBox(height: AppSpacing.xl),
            LayoutBuilder(
              builder: (context, c) {
                const perRow = 5;
                final w = (c.maxWidth - AppSpacing.sm * (perRow - 1)) / perRow;
                final current = AppAccent.byId(selectedId);
                return Wrap(
                  spacing: AppSpacing.sm,
                  runSpacing: AppSpacing.md,
                  children: [
                    for (final a in AppAccent.all)
                      SizedBox(
                        width: w,
                        child: _AccentSwatch(
                          accent: a,
                          isDark: isDark,
                          selected: a.id == selectedId,
                          onTap: () => themeCtrl.setAccent(a),
                        ),
                      ),
                    SizedBox(
                      width: w,
                      child: _CustomSwatch(
                        current: current.isCustom ? current : null,
                        isDark: isDark,
                        onTap: () async {
                          final picked = await showCustomColorPicker(
                            context,
                            initial: current.light,
                          );
                          if (picked != null) {
                            await themeCtrl.setAccent(
                              AppAccent.fromColor(picked),
                            );
                          }
                        },
                      ),
                    ),
                  ],
                );
              },
            ),
            const SizedBox(height: AppSpacing.xl),
            // Live preview of the main controls in the chosen color.
            Container(
              padding: const EdgeInsets.all(AppSpacing.md),
              decoration: BoxDecoration(
                color: AppColors.muted,
                borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          "Preview",
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: AppColors.textSecondary,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          "View all",
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.primary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                  FilledButton(
                    onPressed: () {},
                    child: const Text("Charge"),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text("Done"),
            ),
          ],
        );
      }),
    );
  }
}

class _AccentSwatch extends StatelessWidget {
  const _AccentSwatch({
    required this.accent,
    required this.isDark,
    required this.selected,
    required this.onTap,
  });

  final AppAccent accent;
  final bool isDark;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = isDark ? accent.dark : accent.light;
    return Semantics(
      button: true,
      selected: selected,
      label: '${accent.name} color',
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
          child: Column(
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                width: 48,
                height: 48,
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: selected ? color : Colors.transparent,
                    width: 2,
                  ),
                ),
                child: Container(
                  decoration: BoxDecoration(
                    color: color,
                    shape: BoxShape.circle,
                  ),
                  child: selected
                      ? Icon(
                          Icons.check_rounded,
                          size: 22,
                          color: isDark ? accent.onDark : Colors.white,
                        )
                      : null,
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                accent.name,
                style: theme.textTheme.bodySmall?.copyWith(
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                  color: selected ? null : AppColors.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Last tile in the color grid: a color wheel until a custom color is in
/// use, then that color with a check.
class _CustomSwatch extends StatelessWidget {
  const _CustomSwatch({
    required this.current,
    required this.isDark,
    required this.onTap,
  });

  final AppAccent? current;
  final bool isDark;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final selected = current != null;
    final color = selected ? (isDark ? current!.dark : current!.light) : null;
    return Semantics(
      button: true,
      selected: selected,
      label: 'Custom color',
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
          child: Column(
            children: [
              Container(
                width: 48,
                height: 48,
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: color ?? Colors.transparent,
                    width: 2,
                  ),
                ),
                child: Container(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: color,
                    gradient: color == null
                        ? const SweepGradient(
                            colors: [
                              Color(0xFFEF4444),
                              Color(0xFFF59E0B),
                              Color(0xFF84CC16),
                              Color(0xFF10B981),
                              Color(0xFF06B6D4),
                              Color(0xFF3B82F6),
                              Color(0xFF8B5CF6),
                              Color(0xFFEC4899),
                              Color(0xFFEF4444),
                            ],
                          )
                        : null,
                  ),
                  child: Icon(
                    selected ? Icons.check_rounded : Icons.add_rounded,
                    size: 22,
                    color: selected
                        ? (isDark ? current!.onDark : Colors.white)
                        : Colors.white,
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                'Custom',
                style: theme.textTheme.bodySmall?.copyWith(
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                  color: selected ? null : AppColors.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SectionTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final Color color;
  final bool initiallyExpanded;
  final List<Widget> children;

  const _SectionTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.color,
    this.initiallyExpanded = false,
    required this.children,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    // Icon carries a restrained accent from the brand palette (not flat
    // gray) — same bare-row treatment as AppActionTile so both sit in the
    // same grouped card.
    return RepaintBoundary(
      child: Theme(
        data: theme.copyWith(
          dividerColor: Colors.transparent,
          // Match AppActionTile: 22px icon, then a md gap before the title.
          listTileTheme: theme.listTileTheme.copyWith(
            minLeadingWidth: 22,
            horizontalTitleGap: AppSpacing.md,
          ),
        ),
        child: ExpansionTile(
          initiallyExpanded: initiallyExpanded,
          tilePadding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.lg,
            vertical: AppSpacing.xs,
          ),
          childrenPadding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            0,
            AppSpacing.lg,
            AppSpacing.lg,
          ),
          leading: Icon(icon, size: 22, color: AppColors.textSecondary),
          title: Text(
            title,
            style: theme.textTheme.bodyLarge?.copyWith(
              fontWeight: FontWeight.w500,
            ),
          ),
          subtitle: Text(
            subtitle,
            style: theme.textTheme.bodySmall?.copyWith(
              color: AppColors.textSecondary,
            ),
          ),
          children: children,
        ),
      ),
    );
  }
}

// =================== Shop Info Form ===================

class _ShopInfoForm extends StatefulWidget {
  final ShopSettingsModel settings;
  const _ShopInfoForm({required this.settings});

  @override
  State<_ShopInfoForm> createState() => _ShopInfoFormState();
}

class _ShopInfoFormState extends State<_ShopInfoForm> {
  late final _shopNameController = TextEditingController(
    text: widget.settings.shopName,
  );
  late final _addressController = TextEditingController(
    text: widget.settings.address,
  );
  late final _phoneController = TextEditingController(
    text: widget.settings.phone,
  );
  late final _footerController = TextEditingController(
    text: widget.settings.receiptFooter,
  );
  late final _currencyController = TextEditingController(
    text: widget.settings.currencySymbol,
  );

  @override
  void dispose() {
    _shopNameController.dispose();
    _addressController.dispose();
    _phoneController.dispose();
    _footerController.dispose();
    _currencyController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = Get.find<SettingsController>();

    return Column(
      children: [
        const SizedBox(height: AppSpacing.xs),
        TextField(
          controller: _shopNameController,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(
            labelText: "Shop name",
            prefixIcon: Icon(Icons.store_outlined),
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        TextField(
          controller: _addressController,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(
            labelText: "Address",
            prefixIcon: Icon(Icons.location_on_outlined),
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        TextField(
          controller: _phoneController,
          keyboardType: TextInputType.phone,
          decoration: const InputDecoration(
            labelText: "Phone number",
            prefixIcon: Icon(Icons.phone_outlined),
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        TextField(
          controller: _currencyController,
          decoration: const InputDecoration(
            labelText: "Currency symbol",
            prefixIcon: Icon(Icons.attach_money),
            hintText: "Rs, \$, €, £, etc.",
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        TextField(
          controller: _footerController,
          textCapitalization: TextCapitalization.sentences,
          maxLines: 2,
          decoration: const InputDecoration(
            labelText: "Receipt footer message",
            prefixIcon: Icon(Icons.description_outlined),
            hintText: "e.g. No refunds after 7 days",
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        SizedBox(
          width: double.infinity,
          child: FilledButton.icon(
            onPressed: () {
              controller.updateSettings(
                ShopSettingsModel(
                  shopName: _shopNameController.text.trim().isEmpty
                      ? 'My Shop'
                      : _shopNameController.text.trim(),
                  address: _addressController.text.trim(),
                  phone: _phoneController.text.trim(),
                  receiptFooter: _footerController.text.trim().isEmpty
                      ? 'Thank you for shopping!'
                      : _footerController.text.trim(),
                  currencySymbol: _currencyController.text.trim().isEmpty
                      ? 'Rs'
                      : _currencyController.text.trim(),
                  taxRate: controller.settings.value.taxRate,
                  taxInclusive: controller.settings.value.taxInclusive,
                ),
              );
              Get.snackbar(
                "Saved",
                "Shop information updated",
                snackPosition: SnackPosition.BOTTOM,
              );
              // Dismiss keyboard after saving
              FocusScope.of(context).unfocus();
            },
            icon: const Icon(Icons.save_outlined, size: 18),
            label: const Text("Save Shop Info"),
            style: FilledButton.styleFrom(backgroundColor: AppColors.seed),
          ),
        ),
      ],
    );
  }
}

// =================== Tax Form ===================

class _TaxForm extends StatefulWidget {
  final ShopSettingsModel settings;
  const _TaxForm({required this.settings});

  @override
  State<_TaxForm> createState() => _TaxFormState();
}

class _TaxFormState extends State<_TaxForm> {
  late final _taxRateController = TextEditingController(
    text: widget.settings.taxRate.toStringAsFixed(1),
  );
  late bool _taxInclusive = widget.settings.taxInclusive;

  @override
  void dispose() {
    _taxRateController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = Get.find<SettingsController>();
    final theme = Theme.of(context);

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 8.0),
          child: TextField(
            controller: _taxRateController,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(
              labelText: "Tax rate",
              prefixIcon: Icon(Icons.percent_outlined),
              suffixText: "%",
              hintText: "e.g. 16 for 16% VAT",
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        StatefulBuilder(
          builder: (context, setInnerState) {
            return SwitchListTile(
              value: _taxInclusive,
              onChanged: (val) => setInnerState(() => _taxInclusive = val),
              title: const Text("Tax-inclusive pricing"),
              subtitle: Text(
                _taxInclusive
                    ? "Product prices already include tax"
                    : "Tax is added on top of product prices",
                style: TextStyle(
                  color: _taxInclusive ? AppColors.success : AppColors.warning,
                  fontSize: 12,
                ),
              ),
              secondary: Icon(
                _taxInclusive
                    ? Icons.check_circle_outline
                    : Icons.add_circle_outline,
                color: _taxInclusive ? AppColors.success : AppColors.warning,
              ),
            );
          },
        ),
        const SizedBox(height: AppSpacing.lg),
        SizedBox(
          width: double.infinity,
          child: FilledButton.icon(
            onPressed: () {
              controller.updateSettings(
                controller.settings.value.copyWith(
                  taxRate: double.tryParse(_taxRateController.text) ?? 0,
                  taxInclusive: _taxInclusive,
                ),
              );
              Get.snackbar(
                "Saved",
                "Tax settings updated",
                snackPosition: SnackPosition.BOTTOM,
              );
            },
            icon: const Icon(Icons.save_outlined, size: 18),
            label: const Text("Save Tax Settings"),
            style: FilledButton.styleFrom(backgroundColor: AppColors.seed),
          ),
        ),
      ],
    );
  }
}

// =================== Receipt Customization with Preview ===================

class _ReceiptCustomizationWithPreview extends StatefulWidget {
  final ReceiptSettingsModel receiptSettings;
  final ShopSettingsModel shopSettings;
  final ValueChanged<ReceiptSettingsModel> onChanged;

  const _ReceiptCustomizationWithPreview({
    required this.receiptSettings,
    required this.shopSettings,
    required this.onChanged,
  });

  @override
  State<_ReceiptCustomizationWithPreview> createState() =>
      _ReceiptCustomizationWithPreviewState();
}

class _ReceiptCustomizationWithPreviewState
    extends State<_ReceiptCustomizationWithPreview> {
  late ReceiptSettingsModel _settings;

  @override
  void didUpdateWidget(covariant _ReceiptCustomizationWithPreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    _settings = widget.receiptSettings;
  }

  @override
  void initState() {
    super.initState();
    _settings = widget.receiptSettings;
  }

  Future<void> _pickLogo() async {
    final picker = ImagePicker();
    final picked = await picker.pickImage(
      source: ImageSource.gallery,
      maxWidth: 600,
      maxHeight: 600,
      imageQuality: 85,
    );
    if (picked != null) {
      final newPath = picked.path;
      widget.onChanged(_settings.copyWith(logoPath: newPath, showLogo: true));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Shop Logo
        _SettingLabel("Shop Logo"),
        const SizedBox(height: AppSpacing.xs),
        if (_settings.hasLogo) ...[
          Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: AppColors.seed.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                  border: Border.all(
                    color: AppColors.seed.withValues(alpha: 0.3),
                  ),
                ),
                child: kIsWeb
                    ? const SizedBox.shrink()
                    : ClipRRect(
                        borderRadius: BorderRadius.circular(
                          AppSpacing.radiusSm,
                        ),
                        child: Image.file(
                          File(_settings.logoPath),
                          fit: BoxFit.contain,
                          errorBuilder: (_, __, ___) =>
                              const Icon(Icons.broken_image_outlined, size: 24),
                        ),
                      ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      "Logo set",
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: AppColors.success,
                      ),
                    ),
                    Text(
                      _settings.logoPath.split('/').last,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              IconButton.filledTonal(
                onPressed: () => widget.onChanged(
                  _settings.copyWith(logoPath: '', showLogo: false),
                ),
                icon: Icon(
                  Icons.delete_outline,
                  size: 18,
                  color: AppColors.danger,
                ),
                tooltip: "Remove logo",
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          SwitchListTile(
            value: _settings.showLogo,
            onChanged: (v) => widget.onChanged(_settings.copyWith(showLogo: v)),
            title: const Text("Show logo on receipt"),
            dense: true,
            contentPadding: EdgeInsets.zero,
          ),
        ] else ...[
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: _pickLogo,
              icon: const Icon(Icons.add_photo_alternate_outlined, size: 18),
              label: const Text("Choose Logo"),
            ),
          ),
        ],
        const SizedBox(height: AppSpacing.lg),

        // Paper width
        _SettingLabel("Paper Width"),
        const SizedBox(height: AppSpacing.xs),
        Row(
          children: [
            _ChoiceChip(
              label: "58mm",
              selected: _settings.paperWidth == 58,
              onTap: () => widget.onChanged(_settings.copyWith(paperWidth: 58)),
            ),
            const SizedBox(width: AppSpacing.sm),
            _ChoiceChip(
              label: "80mm",
              selected: _settings.paperWidth == 80,
              onTap: () => widget.onChanged(_settings.copyWith(paperWidth: 80)),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.md),

        // Font size
        _SettingLabel("Font Size"),
        const SizedBox(height: AppSpacing.xs),
        Row(
          children: [
            _ChoiceChip(
              label: "Small",
              selected: _settings.fontSize == 0,
              onTap: () => widget.onChanged(_settings.copyWith(fontSize: 0)),
            ),
            const SizedBox(width: AppSpacing.sm),
            _ChoiceChip(
              label: "Normal",
              selected: _settings.fontSize == 1,
              onTap: () => widget.onChanged(_settings.copyWith(fontSize: 1)),
            ),
            const SizedBox(width: AppSpacing.sm),
            _ChoiceChip(
              label: "Large",
              selected: _settings.fontSize == 2,
              onTap: () => widget.onChanged(_settings.copyWith(fontSize: 2)),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.lg),

        // Show/hide toggles grouped
        _SettingLabel("Show on Receipt"),
        const SizedBox(height: AppSpacing.xs),
        _ToggleGroup(settings: _settings, onChanged: widget.onChanged),
        const SizedBox(height: AppSpacing.lg),

        // Preview
        _SettingLabel("Live Preview"),
        const SizedBox(height: AppSpacing.xs),
        _ReceiptPreview(
          receiptSettings: _settings,
          shopSettings: widget.shopSettings,
        ),
      ],
    );
  }
}

class _SettingLabel extends StatelessWidget {
  final String text;
  const _SettingLabel(this.text);

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: Theme.of(
        context,
      ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
    );
  }
}

class _ChoiceChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;
  const _ChoiceChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      onSelected: (_) => onTap(),
    );
  }
}

class _ToggleGroup extends StatelessWidget {
  final ReceiptSettingsModel settings;
  final ValueChanged<ReceiptSettingsModel> onChanged;

  const _ToggleGroup({required this.settings, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        // Header section
        _ToggleRow(
          Icons.store_outlined,
          "Shop name",
          settings.showShopName,
          (v) => onChanged(settings.copyWith(showShopName: v)),
        ),
        _ToggleRow(
          Icons.location_on_outlined,
          "Address",
          settings.showAddress,
          (v) => onChanged(settings.copyWith(showAddress: v)),
        ),
        _ToggleRow(
          Icons.phone_outlined,
          "Phone",
          settings.showPhone,
          (v) => onChanged(settings.copyWith(showPhone: v)),
        ),
        _ToggleRow(
          Icons.access_time,
          "Date & Time",
          settings.showDate,
          (v) => onChanged(settings.copyWith(showDate: v)),
        ),

        const Divider(height: AppSpacing.lg),

        // Transaction section
        _ToggleRow(
          Icons.badge_outlined,
          "Cashier name",
          settings.showCashier,
          (v) => onChanged(settings.copyWith(showCashier: v)),
        ),
        _ToggleRow(
          Icons.person_outline,
          "Customer name",
          settings.showCustomer,
          (v) => onChanged(settings.copyWith(showCustomer: v)),
        ),

        const Divider(height: AppSpacing.lg),

        // Product details section
        _ToggleRow(
          Icons.tag,
          "SKU",
          settings.showSku,
          (v) => onChanged(settings.copyWith(showSku: v)),
        ),
        _ToggleRow(
          Icons.branding_watermark,
          "Brand",
          settings.showBrand,
          (v) => onChanged(settings.copyWith(showBrand: v)),
        ),
        _ToggleRow(
          Icons.qr_code,
          "Barcode",
          settings.showBarcode,
          (v) => onChanged(settings.copyWith(showBarcode: v)),
        ),

        const Divider(height: AppSpacing.lg),

        // Pricing section
        _ToggleRow(
          Icons.local_offer_outlined,
          "Discount details",
          settings.showDiscountDetails,
          (v) => onChanged(settings.copyWith(showDiscountDetails: v)),
        ),
        _ToggleRow(
          Icons.percent_outlined,
          "Tax details",
          settings.showTaxDetails,
          (v) => onChanged(settings.copyWith(showTaxDetails: v)),
        ),

        const Divider(height: AppSpacing.lg),

        // Footer
        _ToggleRow(
          Icons.description_outlined,
          "Footer message",
          settings.showFooter,
          (v) => onChanged(settings.copyWith(showFooter: v)),
        ),
      ],
    );
  }

  Widget _ToggleRow(
    IconData icon,
    String label,
    bool value,
    ValueChanged<bool> onChanged,
  ) {
    return SwitchListTile(
      activeThumbColor: AppColors.seed,
      activeTrackColor: AppColors.seed.withValues(alpha: 0.2),

      value: value,
      onChanged: onChanged,
      title: Row(
        children: [
          Icon(icon, size: 18, color: value ? AppColors.seed : null),
          const SizedBox(width: AppSpacing.sm),
          Text(label),
        ],
      ),
      dense: true,
      contentPadding: EdgeInsets.zero,
    );
  }
}

// =================== Receipt Preview ===================

class _ReceiptPreview extends StatelessWidget {
  final ReceiptSettingsModel receiptSettings;
  final ShopSettingsModel shopSettings;

  const _ReceiptPreview({
    required this.receiptSettings,
    required this.shopSettings,
  });

  String _dotLine(String left, String right, int width) {
    final gap = width - left.length - right.length;
    if (gap <= 0) return '$left $right';
    return '$left${'.' * gap}$right';
  }

  @override
  Widget build(BuildContext context) {
    final width = receiptSettings.paperWidth == 58 ? 220.0 : 300.0;
    final scale = receiptSettings.fontSize == 0
        ? 0.85
        : receiptSettings.fontSize == 2
        ? 1.15
        : 1.0;
    final cur = shopSettings.currencySymbol;
    final cw = receiptSettings.paperWidth == 58 ? 32 : 48;

    return Center(
      child: Container(
        width: width,
        constraints: const BoxConstraints(maxHeight: 480),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
          border: Border.all(color: AppColors.accent.withValues(alpha: 0.3)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.08),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: SingleChildScrollView(
          padding: EdgeInsets.all(8 * scale),
          child: DefaultTextStyle(
            style: TextStyle(
              color: Colors.black87,
              fontSize: 10 * scale,
              fontFamily: 'monospace',
              height: 1.4,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // ── LOGO ──
                if (receiptSettings.showLogo && receiptSettings.hasLogo)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Container(
                      height: 32,
                      decoration: BoxDecoration(
                        color: Colors.grey.shade100,
                        borderRadius: BorderRadius.circular(2),
                      ),
                      child: Center(
                        child: Text(
                          "LOGO",
                          style: TextStyle(
                            fontSize: 8 * scale,
                            color: Colors.grey,
                          ),
                        ),
                      ),
                    ),
                  ),

                // ── SHOP NAME ──
                if (receiptSettings.showShopName)
                  Text(
                    shopSettings.shopName.toUpperCase(),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 11 * scale,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                if (receiptSettings.showAddress &&
                    shopSettings.address.isNotEmpty)
                  Text(
                    shopSettings.address,
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 8 * scale),
                  ),
                if (receiptSettings.showPhone && shopSettings.phone.isNotEmpty)
                  Text(
                    shopSettings.phone,
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 8 * scale),
                  ),

                // ═══ RECEIPT INFO ═══
                const _PreviewDoubleLine(),
                Text(
                  _dotLine('No: R2847391', '19/06/2026 14:30', cw),
                  style: TextStyle(fontSize: 8 * scale),
                ),
                if (receiptSettings.showCustomer)
                  Text(
                    'Customer: Ahmed',
                    style: TextStyle(fontSize: 8 * scale),
                  ),
                if (receiptSettings.showCashier)
                  Text('Cashier: Ali', style: TextStyle(fontSize: 8 * scale)),
                const _PreviewDashedLine(),

                // ── ITEMS ──
                _PreviewItem(
                  name: "Casio Watch",
                  qty: 2,
                  price: 3500,
                  cur: cur,
                  discount: 10,
                  showDiscount: receiptSettings.showDiscountDetails,
                  showSku: receiptSettings.showSku,
                  showBrand: receiptSettings.showBrand,
                  showBarcode: receiptSettings.showBarcode,
                  sku: "W0001",
                  brand: "Casio",
                  barcode: "8901234567890",
                  scale: scale,
                  cw: cw,
                  isLast: false,
                ),
                _PreviewItem(
                  name: "Perfume",
                  qty: 1,
                  price: 2000,
                  cur: cur,
                  discount: 0,
                  showDiscount: receiptSettings.showDiscountDetails,
                  showSku: receiptSettings.showSku,
                  showBrand: receiptSettings.showBrand,
                  showBarcode: receiptSettings.showBarcode,
                  sku: "P0002",
                  brand: "",
                  barcode: "",
                  scale: scale,
                  cw: cw,
                  isLast: true,
                ),

                // ═══ TOTALS ═══
                const _PreviewDoubleLine(),
                Text(_dotLine('Subtotal', '$cur 8,300', cw)),
                if (receiptSettings.showDiscountDetails) ...[
                  Text(_dotLine('Product disc', '-$cur 700', cw)),
                  Text(_dotLine('Checkout 5% disc', '-$cur 415', cw)),
                ],
                if (receiptSettings.showTaxDetails)
                  Text(_dotLine('Tax 16.0%', '$cur 1,328', cw)),
                const _PreviewDashedLine(),
                Text(
                  _dotLine('TOTAL', '$cur 8,513', cw),
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 11 * scale,
                  ),
                ),
                const SizedBox(height: 2),
                Text(_dotLine('Cash', '$cur 9,000', cw)),
                Text(_dotLine('Change', '$cur 487', cw)),

                // ── FOOTER ──
                if (receiptSettings.showFooter) ...[
                  const SizedBox(height: 4),
                  const _PreviewDashedLine(),
                  Text(
                    shopSettings.receiptFooter,
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ],

                // ── CODYNEST ──
                const SizedBox(height: 4),
                const _PreviewDashedLine(),
                Text(
                  "Powered by Codynest.com",
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 8 * scale),
                ),
                Text(
                  "Support / WhatsApp:",
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 8 * scale),
                ),
                Text(
                  "0315-3507075",
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 8 * scale),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PreviewDoubleLine extends StatelessWidget {
  const _PreviewDoubleLine();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final w = constraints.maxWidth > 0 ? constraints.maxWidth : 200.0;
          return Column(
            children: [
              Row(
                children: List.generate(
                  (w / 3).floor(),
                  (_) => Expanded(
                    child: Container(
                      height: 0.8,
                      color: Colors.black54,
                      margin: const EdgeInsets.symmetric(horizontal: 0.5),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 1),
              Row(
                children: List.generate(
                  (w / 3).floor(),
                  (_) => Expanded(
                    child: Container(
                      height: 0.8,
                      color: Colors.black54,
                      margin: const EdgeInsets.symmetric(horizontal: 0.5),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _PreviewDashedLine extends StatelessWidget {
  const _PreviewDashedLine();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final w = constraints.maxWidth > 0 ? constraints.maxWidth : 200.0;
          return Row(
            children: List.generate(
              (w / 6).floor(),
              (_) => Expanded(
                child: Container(
                  height: 0.5,
                  color: Colors.black26,
                  margin: const EdgeInsets.symmetric(horizontal: 1),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _PreviewItem extends StatelessWidget {
  final String name;
  final int qty;
  final int price;
  final String cur;
  final double discount;
  final bool showDiscount;
  final bool showSku;
  final bool showBrand;
  final bool showBarcode;
  final String sku;
  final String brand;
  final String barcode;
  final double scale;
  final int cw;
  final bool isLast;

  const _PreviewItem({
    required this.name,
    required this.qty,
    required this.price,
    required this.cur,
    required this.discount,
    required this.showDiscount,
    required this.showSku,
    required this.showBrand,
    required this.showBarcode,
    required this.sku,
    required this.brand,
    required this.barcode,
    required this.scale,
    required this.cw,
    this.isLast = false,
  });

  String _dotLine(String left, String right) {
    final gap = cw - left.length - right.length;
    if (gap <= 0) return '$left $right';
    return '$left${'.' * gap}$right';
  }

  @override
  Widget build(BuildContext context) {
    final discountedPrice = discount > 0
        ? (price * (1 - discount / 100)).round()
        : price;
    final itemTotal = qty * discountedPrice;

    final details = <String>[];
    if (showBrand && brand.isNotEmpty) details.add(brand);
    if (showSku && sku.isNotEmpty) details.add('SKU:$sku');
    if (showBarcode && barcode.isNotEmpty) details.add('BC:$barcode');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Name (bold)
        Text(name, style: TextStyle(fontWeight: FontWeight.bold)),

        // Brand | SKU | Barcode on one line (small)
        if (details.isNotEmpty)
          Text(
            '  ${details.join(' | ')}',
            style: TextStyle(fontSize: 8 * scale, color: Colors.black54),
          ),

        // Qty x Price ......... Total
        Text(_dotLine('  $qty x $cur$discountedPrice', '$cur$itemTotal')),

        // Discount savings
        if (showDiscount && discount > 0)
          Text(
            '  Save ${discount.toStringAsFixed(0)}% (was $cur$price)',
            style: TextStyle(fontSize: 8 * scale, color: Colors.black54),
          ),

        // Dotted separator between items
        if (!isLast)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final w = constraints.maxWidth > 0
                    ? constraints.maxWidth / 2
                    : 100.0;
                return Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: List.generate(
                    (w / 4).floor(),
                    (_) => Container(
                      width: 2,
                      height: 0.3,
                      color: Colors.black26,
                      margin: const EdgeInsets.symmetric(horizontal: 2),
                    ),
                  ),
                );
              },
            ),
          ),
      ],
    );
  }
}

// =================== Printer Settings Section ===================

class _PrinterSettingsSection extends StatefulWidget {
  @override
  State<_PrinterSettingsSection> createState() =>
      _PrinterSettingsSectionState();
}

class _PrinterSettingsSectionState extends State<_PrinterSettingsSection> {
  bool _scanning = false;
  List<BluetoothPrinter> _printers = [];

  @override
  void initState() {
    super.initState();
    _scanPrinters();
  }

  Future<void> _scanPrinters() async {
    setState(() => _scanning = true);

    // Request necessary permissions before scanning
    // No location permission: BLUETOOTH_SCAN is declared with
    // neverForLocation, and requesting location here would trigger extra
    // Google Play policy review for no functional benefit.
    final statuses = await [
      Permission.bluetoothConnect,
      Permission.bluetoothScan,
    ].request();

    final allGranted = statuses.values.every((s) => s.isGranted);

    if (!allGranted) {
      if (mounted) {
        setState(() => _scanning = false);
        Get.snackbar(
          "Permission Required",
          "Please grant Bluetooth permissions to scan for printers",
          snackPosition: SnackPosition.BOTTOM,
          duration: const Duration(seconds: 4),
          backgroundColor: AppColors.snackBar,
          colorText: Colors.white,
        );
      }
      return;
    }

    // Check if Bluetooth is enabled
    final btEnabled = await PrintBluetoothThermal.bluetoothEnabled;
    if (btEnabled == false) {
      if (mounted) {
        setState(() => _scanning = false);
        Get.snackbar(
          "Bluetooth Off",
          "Please turn on Bluetooth to scan for printers",
          snackPosition: SnackPosition.BOTTOM,
          duration: const Duration(seconds: 4),
          backgroundColor: AppColors.snackBar,
          colorText: Colors.white,
        );
      }
      return;
    }

    final printers = await ThermalPrinterService.getAvailablePrinters();
    if (mounted) {
      setState(() {
        _printers = printers;
        _scanning = false;
      });
    }
  }

  Future<void> _pairPrinter(String mac) async {
    final controller = Get.find<SettingsController>();
    final connected = await ThermalPrinterService.connect(mac);
    if (connected) {
      controller.updateReceiptSettings(
        controller.receiptSettings.value.copyWith(pairedPrinterMac: mac),
      );
      Get.snackbar(
        "Printer Paired",
        "Successfully connected to printer",
        snackPosition: SnackPosition.BOTTOM,
        backgroundColor: AppColors.snackBar,
        colorText: Colors.white,
      );
      await Future.delayed(const Duration(seconds: 1));
      await ThermalPrinterService.disconnect();
    } else {
      Get.snackbar(
        "Connection Failed",
        "Could not connect to printer. Make sure it's turned on and in range.",
        snackPosition: SnackPosition.BOTTOM,
        backgroundColor: AppColors.snackBar,
        colorText: Colors.white,
      );
    }
  }

  Future<void> _testPrint() async {
    final controller = Get.find<SettingsController>();
    final receiptSettings = controller.receiptSettings.value;

    if (!receiptSettings.hasPrinter) {
      Get.snackbar(
        "No printer",
        "Please pair a printer first",
        snackPosition: SnackPosition.BOTTOM,
      );
      return;
    }

    final connected = await ThermalPrinterService.connect(
      receiptSettings.pairedPrinterMac,
    );
    if (!connected) {
      Get.snackbar(
        "Error",
        "Could not connect to printer",
        snackPosition: SnackPosition.BOTTOM,
      );
      return;
    }

    Get.snackbar(
      "Test Print",
      "Sending test receipt...",
      snackPosition: SnackPosition.BOTTOM,
      duration: const Duration(seconds: 2),
    );

    await ThermalPrinterService.disconnect();
    Get.snackbar(
      "Test Print",
      "Test completed",
      snackPosition: SnackPosition.BOTTOM,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Scan button
        SizedBox(
          width: double.infinity,
          child: FilledButton.tonalIcon(
            onPressed: _scanning ? null : _scanPrinters,
            icon: _scanning
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.bluetooth_searching, size: 18),
            label: Text(_scanning ? "Scanning..." : "Scan for Printers"),
          ),
        ),
        const SizedBox(height: AppSpacing.md),

        // Currently paired printer
        Obx(() {
          final controller = Get.find<SettingsController>();
          final mac = controller.receiptSettings.value.pairedPrinterMac;
          if (mac.isEmpty) {
            return Container(
              padding: const EdgeInsets.all(AppSpacing.md),
              decoration: BoxDecoration(
                color: AppColors.warning.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                border: Border.all(
                  color: AppColors.warning.withValues(alpha: 0.3),
                ),
              ),
              child: Row(
                children: [
                  Icon(Icons.info_outline, size: 16, color: AppColors.warning),
                  const SizedBox(width: AppSpacing.sm),
                  Text(
                    "No printer paired yet",
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: AppColors.warning,
                    ),
                  ),
                ],
              ),
            );
          }

          return Container(
            padding: const EdgeInsets.all(AppSpacing.md),
            decoration: BoxDecoration(
              color: AppColors.success.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
              border: Border.all(
                color: AppColors.success.withValues(alpha: 0.3),
              ),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.check_circle_outline,
                  size: 18,
                  color: AppColors.success,
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        "Paired Printer",
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: AppColors.success,
                        ),
                      ),
                      Text(
                        mac,
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontFamily: 'monospace',
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: () {
                    controller.updateReceiptSettings(
                      controller.receiptSettings.value.copyWith(
                        pairedPrinterMac: '',
                      ),
                    );
                  },
                  icon: Icon(
                    Icons.delete_outline,
                    size: 18,
                    color: AppColors.danger,
                  ),
                  tooltip: "Remove printer",
                ),
              ],
            ),
          );
        }),

        const SizedBox(height: AppSpacing.md),

        // Discovered printers
        if (_printers.isNotEmpty) ...[
          Text(
            "Discovered Printers",
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          ..._printers.map(
            (printer) => Card(
              margin: const EdgeInsets.only(bottom: AppSpacing.sm),
              child: ListTile(
                dense: true,
                leading: Icon(Icons.print, color: AppColors.accent, size: 20),
                title: Text(printer.name, style: theme.textTheme.bodyMedium),
                subtitle: Text(
                  printer.mac,
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontFamily: 'monospace',
                  ),
                ),
                trailing: SizedBox(
                  width: 82,
                  child: FilledButton.tonal(
                    onPressed: () => _pairPrinter(printer.mac),
                    child: const Text("Pair", style: TextStyle(fontSize: 12)),
                  ),
                ),
              ),
            ),
          ),
        ] else if (!_scanning) ...[
          Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Text(
              "No printers found. Make sure your thermal printer is turned on and Bluetooth is enabled.",
              style: theme.textTheme.bodySmall?.copyWith(
                color: cs.onSurfaceVariant,
              ),
              textAlign: TextAlign.center,
            ),
          ),
        ],

        const SizedBox(height: AppSpacing.md),

        // Test print
        Obx(() {
          final controller = Get.find<SettingsController>();
          if (!controller.receiptSettings.value.hasPrinter)
            return const SizedBox.shrink();
          return SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: _testPrint,
              icon: const Icon(Icons.receipt_outlined, size: 18),
              label: const Text("Test Print"),
            ),
          );
        }),
      ],
    );
  }
}

// =================== Import Confirm Dialog ===================

class _ImportConfirmDialog extends StatelessWidget {
  final BackupSummary summary;

  const _ImportConfirmDialog({required this.summary});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return AlertDialog(
      title: Row(
        children: [
          Icon(Icons.warning_amber_rounded, color: AppColors.warning),
          const SizedBox(width: AppSpacing.sm),
          const Text("Confirm Restore"),
        ],
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            "This will replace ALL your current data with the backup data.",
            style: theme.textTheme.bodyMedium?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: AppSpacing.lg),

          // Backup info
          Container(
            padding: const EdgeInsets.all(AppSpacing.md),
            decoration: BoxDecoration(
              color: theme.colorScheme.primary.withValues(alpha: 0.06),
              borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  "Backup Details",
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                _SummaryRow(
                  icon: Icons.calendar_today_outlined,
                  label: "Exported",
                  value: summary.formattedDate,
                ),
                _SummaryRow(
                  icon: Icons.tag,
                  label: "Version",
                  value: "v${summary.version}",
                ),
              ],
            ),
          ),

          const SizedBox(height: AppSpacing.md),

          // Data counts
          Container(
            padding: const EdgeInsets.all(AppSpacing.md),
            decoration: BoxDecoration(
              color: AppColors.accent.withValues(alpha: 0.06),
              borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  "Data to Restore",
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                if (summary.productCount > 0)
                  _SummaryRow(
                    icon: Icons.inventory_2_outlined,
                    label: "Products",
                    value: "${summary.productCount}",
                  ),
                if (summary.saleCount > 0)
                  _SummaryRow(
                    icon: Icons.receipt_long_outlined,
                    label: "Sales",
                    value: "${summary.saleCount}",
                  ),
                if (summary.expenseCount > 0)
                  _SummaryRow(
                    icon: Icons.account_balance_wallet_outlined,
                    label: "Expenses",
                    value: "${summary.expenseCount}",
                  ),
                if (summary.returnCount > 0)
                  _SummaryRow(
                    icon: Icons.undo_outlined,
                    label: "Returns",
                    value: "${summary.returnCount}",
                  ),
                if (summary.customerCount > 0)
                  _SummaryRow(
                    icon: Icons.person_outline,
                    label: "Customers",
                    value: "${summary.customerCount}",
                  ),
                if (summary.staffCount > 0)
                  _SummaryRow(
                    icon: Icons.badge_outlined,
                    label: "Staff",
                    value: "${summary.staffCount}",
                  ),
                if (summary.categoryCount > 0)
                  _SummaryRow(
                    icon: Icons.category_outlined,
                    label: "Categories",
                    value: "${summary.categoryCount}",
                  ),
                if (summary.hasSettings)
                  _SummaryRow(
                    icon: Icons.settings_outlined,
                    label: "Settings",
                    value: "Included",
                  ),
                if (summary.totalRecords == 0 && !summary.hasSettings)
                  Padding(
                    padding: const EdgeInsets.only(top: AppSpacing.sm),
                    child: Text(
                      "Backup appears to be empty",
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: AppColors.warning,
                        fontStyle: FontStyle.italic,
                      ),
                    ),
                  ),
              ],
            ),
          ),

          const SizedBox(height: AppSpacing.md),

          // Warning
          Container(
            padding: const EdgeInsets.all(AppSpacing.md),
            decoration: BoxDecoration(
              color: AppColors.danger.withValues(alpha: 0.06),
              borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
              border: Border.all(
                color: AppColors.danger.withValues(alpha: 0.2),
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.error_outline, size: 18, color: AppColors.danger),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Text(
                    "Your current data will be permanently deleted and replaced with the backup data. This action cannot be undone.",
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: AppColors.danger,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text("Cancel"),
        ),
        FilledButton.icon(
          onPressed: () => Navigator.of(context).pop(true),
          icon: const Icon(Icons.restore_outlined, size: 18),
          label: const Text("Restore"),
          style: FilledButton.styleFrom(
            backgroundColor: AppColors.danger,
            minimumSize: const Size(120, 44),
          ),
        ),
      ],
    );
  }
}

class _SummaryRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;

  const _SummaryRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Icon(icon, size: 14, color: AppColors.accent),
          const SizedBox(width: AppSpacing.sm),
          Text(label, style: Theme.of(context).textTheme.bodySmall),
          const Spacer(),
          Text(
            value,
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );
  }
}

// =================== Low Stock Threshold Form ===================
class _LowStockThresholdForm extends StatefulWidget {
  final ShopSettingsModel settings;
  const _LowStockThresholdForm({required this.settings});

  @override
  State<_LowStockThresholdForm> createState() => _LowStockThresholdFormState();
}

class _LowStockThresholdFormState extends State<_LowStockThresholdForm> {
  late final _thresholdController = TextEditingController(
    text: widget.settings.lowStockThreshold.toString(),
  );

  @override
  void dispose() {
    _thresholdController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = Get.find<SettingsController>();
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          "Products at or below this stock level will trigger a low stock alert on the dashboard.",
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _thresholdController,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: "Low stock threshold",
                  hintText: "e.g. 5",
                  prefixIcon: Icon(Icons.warning_amber_rounded),
                  suffixText: "units",
                ),
              ),
            ),
            const SizedBox(width: AppSpacing.md),
            SizedBox(
              width: 90,
              child: FilledButton(
                onPressed: () {
                  final threshold =
                      int.tryParse(_thresholdController.text.trim()) ?? 5;
                  if (threshold < 0) return;
                  controller.updateSettings(
                    controller.settings.value.copyWith(
                      lowStockThreshold: threshold,
                    ),
                  );
                  Get.snackbar(
                    "Updated",
                    "Low stock threshold set to $threshold units",
                    snackPosition: SnackPosition.BOTTOM,
                  );
                },
                child: const Text("Save"),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

// =================== PIN Lock Section ===================
class _PinLockSection extends StatefulWidget {
  const _PinLockSection();

  @override
  State<_PinLockSection> createState() => _PinLockSectionState();
}

class _PinLockSectionState extends State<_PinLockSection> {
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isPinEnabled = LicenseService.isPinEnabled;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          "Require a 4-digit PIN when opening the app. This prevents unauthorized access on shared devices.",
          style: theme.textTheme.bodySmall?.copyWith(
            color: cs.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        SwitchListTile(
          value: isPinEnabled,
          onChanged: (enabled) async {
            if (enabled) {
              // Navigate to PIN setup
              await Get.toNamed('/pin-setup');
              setState(() {});
            } else {
              // Turning the lock off needs the current PIN.
              final ok = await PinVerifyScreen.confirm(
                message: 'Confirm it\'s you to turn PIN lock off.',
              );
              if (!ok) return;
              await LicenseService.togglePin(false);
              setState(() {});
              Get.snackbar(
                "PIN lock is off",
                "The app will open without a PIN.",
                snackPosition: SnackPosition.BOTTOM,
                backgroundColor: AppColors.snackBar,
                colorText: Colors.white,
              );
            }
          },
          title: const Text("Enable PIN lock"),
          subtitle: Text(
            isPinEnabled ? "PIN required on app launch" : "App opens directly",
            style: theme.textTheme.bodySmall?.copyWith(
              color: cs.onSurfaceVariant,
            ),
          ),
          secondary: Icon(
            isPinEnabled ? Icons.lock : Icons.lock_open,
            color: isPinEnabled ? AppColors.seedDark : cs.onSurfaceVariant,
          ),
        ),
        if (isPinEnabled) ...[
          const SizedBox(height: AppSpacing.sm),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: () async {
                // Changing the PIN needs the current PIN first.
                final ok = await PinVerifyScreen.confirm();
                if (!ok) return;
                await Get.toNamed('/pin-setup');
                setState(() {});
              },
              icon: const Icon(Icons.edit_outlined, size: 18),
              label: const Text("Change PIN"),
            ),
          ),
        ],
      ],
    );
  }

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
}

// =================== Auto Backup Section ===================
class _AutoBackupSection extends StatefulWidget {
  const _AutoBackupSection();

  @override
  State<_AutoBackupSection> createState() => _AutoBackupSectionState();
}

class _AutoBackupSectionState extends State<_AutoBackupSection> {
  bool _backingUp = false;

  Future<void> _backupNow() async {
    setState(() => _backingUp = true);
    final success = await AutoBackupService.backupNow();
    if (!mounted) return;
    setState(() => _backingUp = false);

    if (success) {
      Get.snackbar(
        'Backup Complete',
        'Auto-backup saved successfully',
        snackPosition: SnackPosition.BOTTOM,
        backgroundColor: AppColors.snackBar,
        colorText: Colors.white,
      );
    } else {
      Get.snackbar(
        'Backup Failed',
        'Could not create backup. Try again.',
        snackPosition: SnackPosition.BOTTOM,
        backgroundColor: AppColors.snackBar,
        colorText: Colors.white,
      );
    }
    setState(() {}); // Refresh last backup time
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isEnabled = AutoBackupService.isEnabled;
    final frequency = AutoBackupService.frequency;
    final maxBackups = AutoBackupService.maxBackups;
    final lastBackup = AutoBackupService.lastBackupAgo;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          "Automatically save backups to this device on a schedule. "
          "Backups are stored locally and can be restored anytime.",
          style: theme.textTheme.bodySmall?.copyWith(
            color: cs.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: AppSpacing.md),

        // Enable toggle
        SwitchListTile(
          value: isEnabled,
          onChanged: (enabled) async {
            await AutoBackupService.setEnabled(enabled);
            setState(() {});
          },
          title: const Text("Enable Auto Backup"),
          subtitle: Text(
            isEnabled ? "Backups saved automatically" : "Manual backup only",
            style: theme.textTheme.bodySmall?.copyWith(
              color: cs.onSurfaceVariant,
            ),
          ),
          secondary: Icon(
            isEnabled ? Icons.backup_outlined : Icons.backup_outlined,
            color: isEnabled ? AppColors.seed : cs.onSurfaceVariant,
          ),
        ),

        if (isEnabled) ...[
          const SizedBox(height: AppSpacing.md),

          // Frequency selector
          Text(
            "Backup Frequency",
            style: theme.textTheme.bodySmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          Row(
            children: [
              _FreqChip(
                label: "Daily",
                selected: frequency == 'daily',
                onTap: () async {
                  await AutoBackupService.setFrequency('daily');
                  setState(() {});
                },
              ),
              const SizedBox(width: AppSpacing.sm),
              _FreqChip(
                label: "Weekly",
                selected: frequency == 'weekly',
                onTap: () async {
                  await AutoBackupService.setFrequency('weekly');
                  setState(() {});
                },
              ),
              const SizedBox(width: AppSpacing.sm),
              _FreqChip(
                label: "Manual",
                selected: frequency == 'manual',
                onTap: () async {
                  await AutoBackupService.setFrequency('manual');
                  setState(() {});
                },
              ),
            ],
          ),

          const SizedBox(height: AppSpacing.md),

          // Keep last N backups
          Row(
            children: [
              Expanded(
                child: Text(
                  "Keep last $maxBackups backups",
                  style: theme.textTheme.bodySmall,
                ),
              ),
              IconButton(
                onPressed: maxBackups > 1
                    ? () async {
                        await AutoBackupService.setMaxBackups(maxBackups - 1);
                        setState(() {});
                      }
                    : null,
                icon: const Icon(Icons.remove_circle_outline, size: 20),
              ),
              IconButton(
                onPressed: maxBackups < 30
                    ? () async {
                        await AutoBackupService.setMaxBackups(maxBackups + 1);
                        setState(() {});
                      }
                    : null,
                icon: const Icon(Icons.add_circle_outline, size: 20),
              ),
            ],
          ),

          const SizedBox(height: AppSpacing.md),

          // Last backup info
          Container(
            padding: const EdgeInsets.all(AppSpacing.md),
            decoration: BoxDecoration(
              color: cs.surfaceContainerHighest.withValues(alpha: 0.5),
              borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.schedule_outlined,
                  size: 16,
                  color: cs.onSurfaceVariant,
                ),
                const SizedBox(width: AppSpacing.sm),
                Text(
                  "Last backup: $lastBackup",
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: cs.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: AppSpacing.md),

          // Backup now button
          SizedBox(
            width: double.infinity,
            height: 48,
            child: FilledButton.icon(
              onPressed: _backingUp ? null : _backupNow,
              icon: _backingUp
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.backup_outlined, size: 20),
              label: Text(
                _backingUp ? "Backing up..." : "Backup Now",
                style: theme.textTheme.titleSmall?.copyWith(
                  color: cs.onPrimary,
                  fontWeight: FontWeight.w700,
                ),
              ),
              style: FilledButton.styleFrom(backgroundColor: AppColors.seed),
            ),
          ),

          const SizedBox(height: AppSpacing.sm),

          // View backup history
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: () => Get.toNamed('/backup-history'),
              icon: const Icon(Icons.history_outlined, size: 18),
              label: const Text("View Backup History"),
            ),
          ),
        ],
      ],
    );
  }
}

// Delegates to _ChoiceChip so all selection chips on this page share one
// visual language (previously had its own bordered-box styling).
class _FreqChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _FreqChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return _ChoiceChip(label: label, selected: selected, onTap: onTap);
  }
}

// =================== Google Drive Backup Section ===================
class _DriveBackupSection extends StatefulWidget {
  const _DriveBackupSection();

  @override
  State<_DriveBackupSection> createState() => _DriveBackupSectionState();
}

class _DriveBackupSectionState extends State<_DriveBackupSection> {
  static Color get _driveGreen => AppColors.seed;
  bool _busy = false;

  /// SHA-1 the *installed* build is signed with. Shown next to any Google
  /// error so it can be compared with the fingerprints registered in
  /// Firebase / the Google Cloud OAuth client.
  String? _signingSha1;

  @override
  void initState() {
    super.initState();
    _loadSignature();
  }

  Future<void> _loadSignature() async {
    final sha1 = await AppSignature.sha1;
    if (!mounted || sha1 == null) return;
    setState(() => _signingSha1 = sha1);
  }

  Future<void> _signIn() async {
    setState(() => _busy = true);
    final ok = await GoogleDriveService.signIn();
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) {
      setState(() {});
      Get.snackbar(
        'Signed in',
        'Connected to ${GoogleDriveService.accountEmail}',
        snackPosition: SnackPosition.BOTTOM,
        backgroundColor: AppColors.snackBar,
        colorText: Colors.white,
      );
    } else if (GoogleDriveService.lastSignInCancelled) {
      // User backed out of the Google account chooser — not a failure, so
      // no red error and no SHA-1 hint, just a gentle notice.
      Get.snackbar(
        'Sign-in cancelled',
        'No problem — you can connect to Google Drive anytime.',
        snackPosition: SnackPosition.BOTTOM,
        backgroundColor: AppColors.snackBar,
        colorText: Colors.white,
        duration: const Duration(seconds: 3),
      );
    } else {
      final detail = GoogleDriveService.lastErrorMessage;
      Get.snackbar(
        'Sign-in failed',
        detail.isEmpty
            ? 'Could not connect to Google Drive. Make sure Drive access is '
                  'configured and try again.'
            : 'Google Drive sign-in failed: $detail',
        snackPosition: SnackPosition.BOTTOM,
        backgroundColor: AppColors.snackBar,
        colorText: Colors.white,
        duration: const Duration(seconds: 8),
      );
    }
  }

  Future<void> _signOut() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Disconnect Google Drive?'),
        content: const Text(
          'The app will stop uploading backups to Google Drive. Backups '
          'already in Drive are kept.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: FilledButton.styleFrom(backgroundColor: AppColors.danger),
            child: const Text('Disconnect'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await GoogleDriveService.signOut();
    if (!mounted) return;
    setState(() {});
  }

  Future<void> _backupToDriveNow() async {
    setState(() => _busy = true);
    final ok = await AutoBackupService.uploadToDriveNow();
    if (!mounted) return;
    setState(() => _busy = false);
    setState(() {});
    Get.snackbar(
      ok ? 'Backup uploaded' : 'Upload failed',
      ok
          ? 'Backup uploaded to Google Drive'
          : 'Could not upload backup to Google Drive',
      snackPosition: SnackPosition.BOTTOM,
      backgroundColor: AppColors.snackBar,
      colorText: Colors.white,
    );
  }

  @override
  Widget build(BuildContext context) {
    // Rebuild whenever the connected Google account changes, so the tile
    // never shows stale (or empty) account details.
    return Obx(() {
      GoogleDriveService.revision.value;
      return _buildBody(context, GoogleDriveService.isSignedIn);
    });
  }

  Widget _buildBody(BuildContext context, bool signedIn) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          "Sign in with Google to store backups in your own Google Drive. "
          "The app stays signed in and keeps the ${GoogleDriveService.maxDriveBackups} "
          "most recent backups in Drive — older ones are removed automatically.",
          style: theme.textTheme.bodySmall?.copyWith(
            color: cs.onSurfaceVariant,
          ),
        ),
        // Surface the real Google error so release-build problems (most
        // often a missing Play App Signing SHA-1) can be read straight off
        // the device instead of from logcat.
        if (GoogleDriveService.lastErrorMessage.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.md),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(AppSpacing.md),
            decoration: BoxDecoration(
              color: AppColors.danger.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
              border: Border.all(
                color: AppColors.danger.withValues(alpha: 0.3),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.error_outline,
                      size: 16,
                      color: AppColors.danger,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      'Last error',
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: AppColors.danger,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                SelectableText(
                  GoogleDriveService.lastErrorMessage,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: AppColors.danger,
                  ),
                ),
                if (_signingSha1 != null) ...[
                  const SizedBox(height: 6),
                  SelectableText(
                    'This build is signed with SHA-1:',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: cs.onSurfaceVariant,
                    ),
                  ),
                  SelectableText(
                    _signingSha1!,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: cs.onSurfaceVariant,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Register exactly this fingerprint on the Android app '
                    'in Firebase, then re-download google-services.json.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: cs.onSurfaceVariant,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
        const SizedBox(height: AppSpacing.md),

        if (!signedIn) ...[
          SizedBox(
            width: double.infinity,
            height: 48,
            child: FilledButton.icon(
              onPressed: _busy ? null : _signIn,
              icon: _busy
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.login, size: 20),
              label: Text(
                _busy ? "Connecting..." : "Sign in with Google",
                style: theme.textTheme.titleSmall?.copyWith(
                  color: cs.onPrimary,
                  fontWeight: FontWeight.w700,
                ),
              ),
              style: FilledButton.styleFrom(backgroundColor: _driveGreen),
            ),
          ),
        ] else ...[
          // Account tile
          Container(
            padding: const EdgeInsets.all(AppSpacing.md),
            decoration: BoxDecoration(
              color: _driveGreen.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
              border: Border.all(color: _driveGreen.withValues(alpha: 0.25)),
            ),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 18,
                  backgroundColor: _driveGreen.withValues(alpha: 0.15),
                  backgroundImage: GoogleDriveService.accountPhoto.isNotEmpty
                      ? NetworkImage(GoogleDriveService.accountPhoto)
                      : null,
                  child: GoogleDriveService.accountPhoto.isEmpty
                      ? Icon(Icons.person, color: _driveGreen, size: 20)
                      : null,
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (GoogleDriveService.accountName.isNotEmpty)
                        Text(
                          GoogleDriveService.accountName,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      Text(
                        GoogleDriveService.accountEmail,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: cs.onSurfaceVariant,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                TextButton(
                  onPressed: _signOut,
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.danger,
                  ),
                  child: const Text('Sign out'),
                ),
              ],
            ),
          ),

          const SizedBox(height: AppSpacing.md),

          // Auto-upload toggle
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: GoogleDriveService.isEnabled,
            onChanged: (v) async {
              await GoogleDriveService.setEnabled(v);
              setState(() {});
            },
            title: const Text("Upload auto-backups to Drive"),
            subtitle: Text(
              GoogleDriveService.isEnabled
                  ? "Each scheduled backup is also uploaded to Drive"
                  : "Backups stay on this device only",
              style: theme.textTheme.bodySmall?.copyWith(
                color: cs.onSurfaceVariant,
              ),
            ),
            secondary: Icon(Icons.cloud_upload_outlined, color: _driveGreen),
          ),

          const SizedBox(height: AppSpacing.sm),

          // Last Drive backup info
          Container(
            padding: const EdgeInsets.all(AppSpacing.md),
            decoration: BoxDecoration(
              color: cs.surfaceContainerHighest.withValues(alpha: 0.5),
              borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.cloud_done_outlined,
                  size: 16,
                  color: cs.onSurfaceVariant,
                ),
                const SizedBox(width: AppSpacing.sm),
                Text(
                  "Last Drive backup: ${GoogleDriveService.lastDriveBackupAgo}",
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: cs.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: AppSpacing.md),

          // Backup to Drive now
          SizedBox(
            width: double.infinity,
            height: 48,
            child: FilledButton.icon(
              onPressed: _busy ? null : _backupToDriveNow,
              icon: _busy
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.cloud_upload_outlined, size: 20),
              label: Text(
                _busy ? "Uploading..." : "Back up to Drive now",
                style: theme.textTheme.titleSmall?.copyWith(
                  color: cs.onPrimary,
                  fontWeight: FontWeight.w700,
                ),
              ),
              style: FilledButton.styleFrom(backgroundColor: _driveGreen),
            ),
          ),

          const SizedBox(height: AppSpacing.sm),

          // Restore from Drive
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: () => Get.toNamed('/drive-backup'),
              icon: const Icon(Icons.cloud_download_outlined, size: 18),
              label: const Text("Restore from Drive"),
            ),
          ),
        ],
      ],
    );
  }
}

/// Simple upgrade sheet used from Settings license section.
/// Reuses the same upgrade sheet from PremiumGate.
class _LicenseUpgradeSheet extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final _keyController = TextEditingController();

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
          Text(
            'Upgrade to Premium',
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w700,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            'Choose a plan and contact us on WhatsApp',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: cs.onSurfaceVariant,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: AppSpacing.xl),

          // Plan options
          Row(
            children: [
              Expanded(
                child: _SettingPlanCard(
                  title: 'Monthly',
                  price: 'Rs 500',
                  period: '/month',
                  onTap: () => _openWhatsApp(context, 'Monthly'),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: _SettingPlanCard(
                  title: 'Yearly',
                  price: 'Rs 4,000',
                  period: '/year',
                  badge: '33% off',
                  onTap: () => _openWhatsApp(context, 'Yearly'),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          _SettingPlanCard(
            title: 'Lifetime',
            price: 'Rs 10,000',
            period: ' one-time',
            badge: 'Best value',
            highlighted: true,
            onTap: () => _openWhatsApp(context, 'Lifetime'),
          ),
          const SizedBox(height: AppSpacing.xl),

          // Contact row — Call + WhatsApp
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              InkWell(
                onTap: () => Launcher.makeCall('923153507075'),
                borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.sm,
                    vertical: AppSpacing.xs,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.call, size: 14, color: cs.onSurfaceVariant),
                      const SizedBox(width: 4),
                      Text(
                        '0315-3507075',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: cs.onSurfaceVariant,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              InkWell(
                onTap: () => _openWhatsApp(context, 'General Inquiry'),
                borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.sm,
                    vertical: AppSpacing.xs,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.chat, size: 14, color: Colors.green[700]),
                      const SizedBox(width: 4),
                      Text(
                        'WhatsApp',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: Colors.green[700],
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),

          // License key entry
          const Divider(),
          const SizedBox(height: AppSpacing.sm),
          Text(
            'Already have a key?',
            style: theme.textTheme.bodyMedium?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          TextField(
            controller: _keyController,
            textCapitalization: TextCapitalization.characters,
            decoration: InputDecoration(
              hintText: 'XXXX-XXXX-XXXX-XXXX',
              prefixIcon: const Icon(Icons.vpn_key_outlined, size: 20),
              filled: true,
              isDense: true,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          SizedBox(
            width: double.infinity,
            height: 44,
            child: FilledButton(
              onPressed: () async {
                final key = _keyController.text.trim();
                if (key.isEmpty) return;
                final result = await LicenseService.validateLicense(key);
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
              },
              child: const Text('Activate License'),
            ),
          ),
        ],
      ),
    );
  }

  void _openWhatsApp(BuildContext context, String plan) async {
    final success = await Launcher.openWhatsApp(
      '923153507075',
      'Hi, I want to purchase Codynest POS license.\nPlan: $plan\nApp: Codynest POS',
    );
    if (!success && context.mounted) {
      Get.snackbar(
        'Contact Us',
        'WhatsApp/Call: 0315-3507075',
        snackPosition: SnackPosition.BOTTOM,
      );
    }
  }
}

/// Plan card for the settings upgrade sheet.
class _SettingPlanCard extends StatelessWidget {
  const _SettingPlanCard({
    required this.title,
    required this.price,
    required this.period,
    required this.onTap,
    this.badge,
    this.highlighted = false,
  });

  final String title;
  final String price;
  final String period;
  final VoidCallback onTap;
  final String? badge;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(AppSpacing.md),
        decoration: BoxDecoration(
          color: AppColors.card,
          borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
          border: Border.all(
            color: highlighted ? cs.primary : AppColors.border,
            width: highlighted ? 1.5 : 1,
          ),
        ),
        child: Column(
          children: [
            if (badge != null) ...[
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.sm,
                  vertical: 2,
                ),
                decoration: BoxDecoration(
                  color: cs.primary,
                  borderRadius: BorderRadius.circular(AppSpacing.radiusXs),
                ),
                child: Text(
                  badge!,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
            ],
            Text(
              title,
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 2),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  price,
                  style: AppText.money(
                    theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(bottom: 2),
                  child: Text(
                    period,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: cs.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
