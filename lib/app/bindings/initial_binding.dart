import 'package:ad_shop_pos/modules/suppliers/suppliers_controller.dart';
import 'package:ad_shop_pos/app/shell/shell_controller.dart';
import 'package:ad_shop_pos/app/theme/theme_controller.dart';
import 'package:ad_shop_pos/data/services/category_service.dart';
import 'package:ad_shop_pos/modules/cart/cart_controller.dart';
import 'package:ad_shop_pos/modules/customers/customers_controller.dart';
import 'package:ad_shop_pos/modules/dashboard/dashboard_controlller.dart';
import 'package:ad_shop_pos/modules/expenses/expenses_controller.dart';
import 'package:ad_shop_pos/modules/manual/manual_controller.dart';
import 'package:ad_shop_pos/modules/products/products_controller.dart';
import 'package:ad_shop_pos/modules/audit/audit_log_controller.dart';
import 'package:ad_shop_pos/modules/day_closing/day_closings_controller.dart';
import 'package:ad_shop_pos/modules/reports/reports_controller.dart';
import 'package:ad_shop_pos/modules/returns/returns_controller.dart';
import 'package:ad_shop_pos/modules/sales/sales_controller.dart';
import 'package:ad_shop_pos/modules/settings/settings_controller.dart';
import 'package:ad_shop_pos/modules/staff/shifts_controller.dart';
import 'package:ad_shop_pos/modules/staff/staff_controller.dart';
import 'package:get/get.dart';

class InitialBinding extends Bindings {
  @override
  void dependencies() {
    Get.put(ShellController(), permanent: true);
    Get.put(ThemeController(), permanent: true);
    Get.put(CategoryController(), permanent: true);
    Get.put(SettingsController(), permanent: true);
    Get.put(ExpensesController(), permanent: true);
    Get.put(ReturnsController(), permanent: true);
    Get.put(CustomersController(), permanent: true);
    Get.put(SuppliersController(), permanent: true);
    Get.put(StaffController(), permanent: true);
    Get.put(ShiftsController(), permanent: true);
    Get.put(DayClosingsController(), permanent: true);
    Get.put(AuditLogController(), permanent: true);
    Get.lazyPut(() => DashboardController(), fenix: true);
    Get.lazyPut(() => ProductsController(), fenix: true);
    Get.put(
      CartController(),
      permanent: true,
    ); // Shared across tabs (Products + Cart)
    // Manual hub state (search text, category filter, recently viewed).
    // Permanent so search results survive navigating in and out of guides.
    Get.put(ManualController(), permanent: true);
    Get.lazyPut(() => SalesController(), fenix: true);
    Get.lazyPut(() => ReportsController(), fenix: true);
  }
}
