import 'package:ad_shop_pos/modules/tables/tables_page.dart';
import 'package:ad_shop_pos/modules/tables/order_settings_page.dart';
import 'package:ad_shop_pos/modules/shop_type/shop_type_page.dart';
import 'package:ad_shop_pos/modules/suppliers/suppliers_page.dart';
import 'package:ad_shop_pos/modules/day_closing/day_closing_page.dart';
import 'package:ad_shop_pos/modules/day_closing/day_closings_page.dart';
import 'package:ad_shop_pos/app/shell/app_shell.dart';
import 'package:ad_shop_pos/app/theme/app_theme.dart';
import 'package:ad_shop_pos/modules/activation/activation_screen.dart';
import 'package:ad_shop_pos/modules/activation/pin_lock_screen.dart';
import 'package:ad_shop_pos/modules/activation/pin_setup_screen.dart';
import 'package:ad_shop_pos/modules/customers/customers_page.dart';
import 'package:ad_shop_pos/modules/expenses/expenses_page.dart';
import 'package:ad_shop_pos/modules/invoice/invoice_page.dart';
import 'package:ad_shop_pos/modules/manual/manual_article_page.dart';
import 'package:ad_shop_pos/modules/manual/manual_home_page.dart';
import 'package:ad_shop_pos/modules/onboarding/onboarding_page.dart';
import 'package:ad_shop_pos/modules/products/low_stock_page.dart';
import 'package:ad_shop_pos/modules/products/product_form_page.dart';
import 'package:ad_shop_pos/modules/reports/reports_page.dart';
import 'package:ad_shop_pos/modules/returns/returns_page.dart';
import 'package:ad_shop_pos/modules/scanner/barcode_scanner_page.dart';
import 'package:ad_shop_pos/modules/settings/backup_history_page.dart';
import 'package:ad_shop_pos/modules/settings/drive_backup_page.dart';
import 'package:ad_shop_pos/modules/settings/license_page.dart';
import 'package:ad_shop_pos/modules/staff/staff_page.dart';
import 'package:ad_shop_pos/modules/staff/time_sheet_page.dart';
import 'package:ad_shop_pos/app/widgets/access_guard.dart';
import 'package:ad_shop_pos/data/services/access.dart';
import 'package:ad_shop_pos/modules/audit/audit_log_page.dart';
import 'package:ad_shop_pos/modules/labels/barcode_labels_page.dart';
import 'package:get/get.dart';

import 'app_routes.dart';

class AppPages {
  static final pages = [
    // Main shell — contains all 5 tab pages (Dashboard, Products, POS, Sales, Settings)
    GetPage(name: Routes.dashboard, page: () => const AppShell()),
    // Non-tab pages (pushed on top of the shell) — fadeIn transition for smooth navigation
    GetPage(
      name: Routes.reports,
      page: () =>
          const AccessGuard(perm: Perm.viewReports, child: ReportsPage()),
      transition: Transition.fadeIn,
      transitionDuration: AppDuration.page,
    ),
    GetPage(
      name: Routes.expenses,
      page: () => const AccessGuard(perm: Perm.expenses, child: ExpensesPage()),
      transition: Transition.fadeIn,
      transitionDuration: AppDuration.page,
    ),
    GetPage(
      name: Routes.returns,
      page: () => const ReturnsPage(),
      transition: Transition.fadeIn,
      transitionDuration: AppDuration.page,
    ),
    GetPage(
      name: Routes.customers,
      page: () => const CustomersPage(),
      transition: Transition.fadeIn,
      transitionDuration: AppDuration.page,
    ),
    GetPage(
      name: Routes.tables,
      page: () => const TablesPage(),
      transition: Transition.fadeIn,
    ),
    GetPage(
      name: Routes.orderSettings,
      page: () => const AccessGuard(
        perm: Perm.ownerSettings,
        child: OrderSettingsPage(),
      ),
      transition: Transition.fadeIn,
    ),
    GetPage(
      name: Routes.shopType,
      page: () => ShopTypePage(
        firstRun: (Get.arguments is Map && Get.arguments['firstRun'] == true),
      ),
      transition: Transition.fadeIn,
    ),
    GetPage(
      name: Routes.suppliers,
      page: () =>
          const AccessGuard(perm: Perm.purchases, child: SuppliersPage()),
      transition: Transition.fadeIn,
      transitionDuration: AppDuration.page,
    ),
    GetPage(
      name: Routes.staff,
      page: () =>
          const AccessGuard(perm: Perm.ownerSettings, child: StaffPage()),
      transition: Transition.fadeIn,
      transitionDuration: AppDuration.page,
    ),
    GetPage(
      name: Routes.timeSheet,
      page: () =>
          const AccessGuard(perm: Perm.timesheet, child: TimeSheetPage()),
      transition: Transition.fadeIn,
      transitionDuration: AppDuration.page,
    ),
    GetPage(
      name: Routes.dayClosing,
      page: () =>
          const AccessGuard(perm: Perm.closeDay, child: DayClosingPage()),
      transition: Transition.fadeIn,
      transitionDuration: AppDuration.page,
    ),
    GetPage(
      name: Routes.dayClosings,
      page: () =>
          const AccessGuard(perm: Perm.closeDay, child: DayClosingsPage()),
      transition: Transition.fadeIn,
      transitionDuration: AppDuration.page,
    ),
    GetPage(
      name: Routes.activityLog,
      page: () =>
          const AccessGuard(perm: Perm.activityLog, child: AuditLogPage()),
      transition: Transition.fadeIn,
      transitionDuration: AppDuration.page,
    ),
    GetPage(
      name: Routes.barcodeLabels,
      page: () => const AccessGuard(
        perm: Perm.editProducts,
        child: BarcodeLabelsPage(),
      ),
      transition: Transition.fadeIn,
      transitionDuration: AppDuration.page,
    ),
    GetPage(
      name: Routes.scanner,
      page: () => const BarcodeScannerPage(),
      transition: Transition.fadeIn,
      transitionDuration: AppDuration.page,
    ),
    GetPage(
      name: Routes.lowStock,
      page: () => const LowStockPage(),
      transition: Transition.fadeIn,
      transitionDuration: AppDuration.page,
    ),
    GetPage(
      name: Routes.productForm,
      // The product argument (add vs edit) is passed through Get.to, not
      // the route's arguments, so the page builder needs no parameters.
      page: () =>
          const AccessGuard(perm: Perm.editProducts, child: ProductFormPage()),
      transition: Transition.fadeIn,
      transitionDuration: AppDuration.page,
    ),
    GetPage(
      name: Routes.activation,
      page: () => const ActivationScreen(),
      transition: Transition.fadeIn,
      transitionDuration: AppDuration.page,
    ),
    GetPage(
      name: Routes.onboarding,
      page: () => const OnboardingPage(),
      transition: Transition.fadeIn,
      transitionDuration: AppDuration.page,
    ),
    GetPage(
      name: Routes.pinSetup,
      page: () =>
          const AccessGuard(perm: Perm.ownerSettings, child: PinSetupScreen()),
      transition: Transition.fadeIn,
      transitionDuration: AppDuration.page,
    ),
    GetPage(
      name: Routes.pinLock,
      page: () => const PinLockScreen(),
      transition: Transition.fadeIn,
      transitionDuration: AppDuration.page,
    ),
    GetPage(
      name: Routes.backupHistory,
      page: () => const AccessGuard(
        perm: Perm.ownerSettings,
        child: BackupHistoryPage(),
      ),
      transition: Transition.fadeIn,
      transitionDuration: AppDuration.page,
    ),
    GetPage(
      name: Routes.driveBackup,
      page: () =>
          const AccessGuard(perm: Perm.ownerSettings, child: DriveBackupPage()),
      transition: Transition.fadeIn,
      transitionDuration: AppDuration.page,
    ),
    GetPage(
      name: Routes.license,
      page: () =>
          const AccessGuard(perm: Perm.ownerSettings, child: LicensePage()),
      transition: Transition.fadeIn,
      transitionDuration: AppDuration.page,
    ),
    // User manual — the hub listing every guide…
    GetPage(
      name: Routes.manual,
      page: () => const ManualHomePage(),
      transition: Transition.fadeIn,
      transitionDuration: AppDuration.page,
    ),
    // …and a single guide, opened with `parameters: {'id': '<guide id>'}`.
    GetPage(
      name: Routes.manualArticle,
      page: () => const ManualArticlePage(),
      transition: Transition.fadeIn,
      transitionDuration: AppDuration.page,
    ),
  ];
}
