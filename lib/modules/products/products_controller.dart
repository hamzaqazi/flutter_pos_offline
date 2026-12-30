import 'package:ad_shop_pos/app/utils/formatters.dart';
import 'package:ad_shop_pos/data/services/change_notes.dart';
import 'package:ad_shop_pos/modules/audit/audit_log_controller.dart';
import 'package:ad_shop_pos/data/models/audit_entry_model.dart';
import 'package:get/get.dart';

import '../../data/models/product_model.dart';
import '../../data/models/product_option.dart';
import '../../data/services/category_service.dart';
import '../../data/services/hive_service.dart';
import '../../data/services/product_image_service.dart';
import '../../data/services/settings_service.dart';
import '../../data/services/license_service.dart';
import 'package:ad_shop_pos/data/services/auto_backup_service.dart';
import 'package:ad_shop_pos/data/services/barcode_labels.dart';

enum ProductViewMode { grid, list }

class ProductsController extends GetxController {
  final products = <ProductModel>[].obs;

  final searchQuery = ''.obs;
  final selectedCategory = 'All'.obs;
  final viewMode = ProductViewMode.grid.obs;

  @override
  void onInit() {
    loadProducts();
    super.onInit();
  }

  void loadProducts() {
    final data = HiveService.productBox.values.toList();

    products.assignAll(
      data.map(
        (e) => ProductModel(
          id: e['id'],
          name: e['name'],
          brand: e['brand'] ?? '',
          category: e['category'],
          price: e['price'],
          purchasePrice: (e['purchasePrice'] ?? 0).toDouble(),
          discount: (e['discount'] ?? 0).toDouble(),
          stock: e['stock'],
          image: e['image'],
          sku: e['sku'] ?? '',
          barcode: e['barcode'] ?? '',
          trackStock: e['trackStock'] != false,
          optionGroups: ProductOptionGroup.listFrom(e['optionGroups']),
        ),
      ),
    );
  }

  Future<void> refreshProducts() async {
    loadProducts();
    try {
      Get.find<CategoryController>().loadCategories();
    } catch (_) {}
  }

  void addProduct(ProductModel product) {
    AutoBackupService.markDataChanged(edit: ChangeNotes.editProductAdded);
    // Check product limit for free tier
    if (!LicenseService.isPremium &&
        products.length >= LicenseService.maxProducts) {
      Get.snackbar(
        'Product Limit Reached',
        'Free plan allows up to ${LicenseService.freeMaxProducts} products. Upgrade to Premium for unlimited.',
        snackPosition: SnackPosition.BOTTOM,
        duration: const Duration(seconds: 4),
      );
      return;
    }
    HiveService.productBox.put(product.id, _toMap(product));
    products.add(product);
  }

  /// Full update: edit name, brand, category, price, purchasePrice, discount, stock, sku, barcode.
  /// Persist an edited product and refresh everything that reads it.
  ///
  /// The save writes to Hive first, then re-reads the box. Replacing only the
  /// single in-memory entry left the products grid (and anything derived from
  /// the list, like the dashboard's product count) showing stale values until
  /// the next full load — editing a product appeared to do nothing.
  void updateProduct(ProductModel product) {
    AutoBackupService.markDataChanged(edit: ChangeNotes.editProductEdited);
    final old = products.firstWhereOrNull((p) => p.id == product.id);
    if (old == null) return;
    if (old.price != product.price || old.discount != product.discount) {
      String price(ProductModel p) =>
          Formatters.currency(p.price) +
          (p.discount > 0 ? ' −${p.discount.toStringAsFixed(0)}%' : '');
      AuditLogController.record(
        AuditAction.priceChanged,
        '${product.name} · ${price(old)} → ${price(product)}',
        refId: product.id,
      );
    }
    HiveService.productBox.put(product.id, _toMap(product));
    loadProducts();
  }

  /// A new in-store barcode that no product uses yet.
  String newBarcode() =>
      BarcodeLabels.nextInStoreCode(products.map((p) => p.barcode));

  /// Gives each of [ids] that has no barcode a new in-store one, and returns
  /// the products as they are now, in the same order.
  List<ProductModel> assignBarcodes(List<String> ids) {
    final missing = [
      for (final id in ids)
        if (products.firstWhereOrNull((p) => p.id == id)?.hasBarcode == false)
          id,
    ];
    if (missing.isNotEmpty) {
      AutoBackupService.markDataChanged();
      final codes = BarcodeLabels.newCodes(
        products.map((p) => p.barcode),
        missing.length,
      );
      for (var i = 0; i < missing.length; i++) {
        final p = products.firstWhere((x) => x.id == missing[i]);
        HiveService.productBox.put(p.id, _toMap(p.copyWith(barcode: codes[i])));
      }
      loadProducts();
    }
    return [
      for (final id in ids) ?products.firstWhereOrNull((p) => p.id == id),
    ];
  }

  /// Convenience: update stock only (for quick restock).
  void updateStock(String id, int newStock) {
    AutoBackupService.markDataChanged();
    final index = products.indexWhere((p) => p.id == id);

    if (index != -1) {
      final product = products[index];
      final updated = product.copyWith(stock: newStock);
      products[index] = updated;
      HiveService.productBox.put(id, _toMap(updated));
    }
  }

  /// Add [qty] to the stock of [id], working from the product's *current*
  /// level rather than a caller's possibly-stale snapshot.
  ///
  /// Restocking uses this: the restock dialog holds a copy of the product from
  /// when it was opened, so writing back `snapshot + add` would discard any
  /// other change made in the meantime.
  void incrementStock(String id, int qty) {
    final index = products.indexWhere((p) => p.id == id);
    if (index == -1 || !products[index].trackStock) return;

    updateStock(id, products[index].stock + qty);
  }

  /// Reduce the stock of [id] by [qty], working from the product's *current*
  /// level rather than a caller's possibly-stale snapshot.
  ///
  /// Completing a sale uses this: the cart holds a copy of the product from
  /// the moment it was added, so subtracting from that copy would throw away
  /// any restock made while the item sat in the cart. Never goes below zero.
  void decrementStock(String id, int qty) {
    final index = products.indexWhere((p) => p.id == id);
    if (index == -1 || !products[index].trackStock) return;

    final next = products[index].stock - qty;
    updateStock(id, next < 0 ? 0 : next);
  }

  /// Stock coming in with a supplier purchase, or going back out when one is
  /// voided: adds [qty] (a negative [qty] takes stock out, never below zero)
  /// and sets the cost price to [cost] when given. Works from the product's
  /// current record; the selling price is left alone.
  void applyPurchase(String id, int qty, {double? cost}) {
    final index = products.indexWhere((p) => p.id == id);
    if (index == -1) return;
    AutoBackupService.markDataChanged();
    final p = products[index];
    // Untracked products keep their count; only the cost changes.
    final next = p.trackStock ? p.stock + qty : p.stock;
    final updated = p.copyWith(
      stock: next < 0 ? 0 : next,
      purchasePrice: cost ?? p.purchasePrice,
    );
    products[index] = updated;
    HiveService.productBox.put(id, _toMap(updated));
  }

  void deleteProduct(String id) {
    AutoBackupService.markDataChanged();
    // Clean up the stored product photo (if any) before removing the record.
    final index = products.indexWhere((e) => e.id == id);
    if (index != -1) {
      ProductImageService.deleteImage(products[index].image);
      final p = products[index];
      AuditLogController.record(
        AuditAction.productDeleted,
        '${p.name} · ${p.stock} in stock · ${Formatters.currency(p.price)}',
        refId: id,
      );
    }
    products.removeWhere((e) => e.id == id);
    HiveService.productBox.delete(id);
  }

  /// Generate an auto SKU from category prefix + sequential number.
  String generateSku(String category) {
    final catController = Get.find<CategoryController>();
    final prefix = catController.skuPrefix(category);
    // Find the highest existing number for this prefix
    int maxNum = 0;
    for (final p in products) {
      if (p.sku.startsWith(prefix)) {
        final numPart = p.sku.substring(prefix.length);
        final num = int.tryParse(numPart) ?? 0;
        if (num > maxNum) maxNum = num;
      }
    }
    final nextNum = maxNum + 1;
    return '$prefix${nextNum.toString().padLeft(4, '0')}';
  }

  /// Find a product by SKU (exact match, case-insensitive).
  ProductModel? findBySku(String sku) {
    if (sku.isEmpty) return null;
    try {
      return products.firstWhere(
        (p) => p.sku.toLowerCase() == sku.toLowerCase(),
      );
    } catch (_) {
      return null;
    }
  }

  /// Find a product by barcode (exact match).
  /// This is the primary lookup for camera scanner results.
  ProductModel? findByBarcode(String code) {
    if (code.isEmpty) return null;
    try {
      return products.firstWhere((p) => p.barcode == code);
    } catch (_) {
      return null;
    }
  }

  /// Find a product by barcode first, then fallback to SKU.
  /// Used by the barcode scanner for maximum flexibility.
  ProductModel? findByBarcodeOrSku(String code) {
    return findByBarcode(code) ?? findBySku(code);
  }

  Map<String, dynamic> _toMap(ProductModel p) => {
    'id': p.id,
    'name': p.name,
    'brand': p.brand,
    'category': p.category,
    'price': p.price,
    'purchasePrice': p.purchasePrice,
    'discount': p.discount,
    'stock': p.stock,
    'image': p.image,
    'sku': p.sku,
    'barcode': p.barcode,
    'trackStock': p.trackStock,
    if (p.optionGroups.isNotEmpty)
      'optionGroups': [for (final g in p.optionGroups) g.toMap()],
  };

  List<ProductModel> get filteredProducts {
    return products.where((product) {
      final query = searchQuery.value.toLowerCase();
      final matchesSearch =
          product.name.toLowerCase().contains(query) ||
          product.brand.toLowerCase().contains(query) ||
          product.sku.toLowerCase().contains(query) ||
          product.barcode.toLowerCase().contains(query);

      final matchesCategory =
          selectedCategory.value == 'All' ||
          product.category == selectedCategory.value;

      return matchesSearch && matchesCategory;
    }).toList();
  }

  /// Products that are at or below the low stock threshold.
  List<ProductModel> get lowStockProducts {
    final threshold = SettingsService.getSettings().lowStockThreshold;
    return products.where((p) => p.isLowStock(threshold)).toList();
  }

  /// Products that are completely out of stock.
  List<ProductModel> get outOfStockProducts {
    return products.where((p) => p.isOutOfStock).toList();
  }
}
