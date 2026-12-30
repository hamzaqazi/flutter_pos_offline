abstract class Routes {
  static const dashboard = '/';
  static const products = '/products';
  static const productForm = '/products/form';
  static const cart = '/cart';
  static const sales = '/sales';
  static const reports = '/reports';
  static const settings = '/settings';
  static const expenses = '/expenses';
  static const returns = '/returns';
  static const customers = '/customers';
  static const suppliers = '/suppliers';
  static const shopType = '/shop-type';
  static const tables = '/tables';
  static const orderSettings = '/order-settings';
  static const staff = '/staff';
  static const timeSheet = '/staff/time-sheet';
  static const dayClosing = '/day-closing';
  static const dayClosings = '/day-closing/history';
  static const activityLog = '/activity-log';
  static const barcodeLabels = '/barcode-labels';

  static const activation = '/activation';
  static const onboarding = '/onboarding';
  static const pinSetup = '/pin-setup';
  static const pinLock = '/pin-lock';
  static const lowStock = '/low-stock';
  static const inventory = '/inventory';
  static const invoice = '/invoice';
  static const scanner = '/scanner';
  static const backupHistory = '/backup-history';
  static const driveBackup = '/drive-backup';
  static const license = '/license';

  // User manual — the hub, plus a single guide (deep-link with
  // `parameters: {'id': '<guide id>'}`).
  static const manual = '/manual';
  static const manualArticle = '/manual/article';
}
