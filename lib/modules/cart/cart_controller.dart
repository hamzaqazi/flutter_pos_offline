import 'package:ad_shop_pos/data/models/cart_item_model.dart';
import 'package:ad_shop_pos/data/models/held_cart_model.dart';
import 'package:ad_shop_pos/data/models/product_model.dart';
import 'package:ad_shop_pos/data/services/settings_service.dart';
import 'package:ad_shop_pos/modules/products/products_controller.dart';
import 'package:ad_shop_pos/data/models/product_option.dart';
import 'package:get/get.dart';
import 'package:hive/hive.dart';

class CartController extends GetxController {
  final cartItems = <CartItemModel>[].obs;
  final heldCarts = <HeldCartModel>[].obs;

  @override
  void onInit() {
    loadHeldCarts();
    super.onInit();
  }

  /// What a product that doesn't track stock counts as having.
  static const _unlimited = 1 << 30;

  /// Live available stock for [product] — reads the latest value from
  /// ProductsController (the cart may hold a stale snapshot taken when
  /// the item was first added).
  int _availableStock(ProductModel product) {
    if (Get.isRegistered<ProductsController>()) {
      final live = Get.find<ProductsController>().products.firstWhereOrNull(
        (p) => p.id == product.id,
      );
      if (live != null) return live.trackStock ? live.stock : _unlimited;
    }
    return product.trackStock ? product.stock : _unlimited;
  }

  void _showStockLimitSnackbar(ProductModel product, int stock, int inCart) {
    Get.snackbar(
      "Not enough stock",
      stock <= 0
          ? "\"${product.name}\" is out of stock"
          : "Only $stock in stock — you already have $inCart in the cart",
      snackPosition: SnackPosition.BOTTOM,
      duration: const Duration(seconds: 2),
    );
  }

  /// How many of the product [productId] are in the cart, across every
  /// size and add-on line.
  int quantityOf(String productId) => cartItems
      .where((i) => i.product.id == productId)
      .fold(0, (sum, i) => sum + i.quantity);

  /// How many units of [product] are in stock right now.
  int stockOf(ProductModel product) => _availableStock(product);

  /// Add one unit of [product] to the cart, respecting available stock.
  /// [choice] is the size and add-ons picked (none for most products): the
  /// same picks add to one line, different picks make their own line.
  /// Returns true if added, false if the stock limit was reached.
  bool addToCart(
    ProductModel product, {
    OptionChoice choice = OptionChoice.none,
  }) {
    final existingIndex = cartItems.indexWhere(
      (item) => item.product.id == product.id && choice.sameAs(item.choices),
    );
    final inCart = quantityOf(product.id);
    final stock = _availableStock(product);

    if (inCart + 1 > stock) {
      _showStockLimitSnackbar(product, stock, inCart);
      return false;
    }

    if (existingIndex != -1) {
      cartItems[existingIndex].quantity++;
      cartItems.refresh();
    } else {
      cartItems.add(
        CartItemModel(
          product: product.withChoice(choice),
          quantity: 1,
          choices: choice.names,
        ),
      );
    }
    return true;
  }

  void increaseQuantity(int index) {
    final item = cartItems[index];
    final stock = _availableStock(item.product);
    final inCart = quantityOf(item.product.id);

    if (inCart + 1 > stock) {
      _showStockLimitSnackbar(item.product, stock, inCart);
      return;
    }

    item.quantity++;
    cartItems.refresh();
  }

  void decreaseQuantity(int index) {
    if (cartItems[index].quantity > 1) {
      cartItems[index].quantity--;
    } else {
      cartItems.removeAt(index);
    }

    cartItems.refresh();
  }

  /// Subtotal using discounted prices (before tax).
  double get subtotalAmount {
    return cartItems.fold(0, (sum, item) => sum + item.total);
  }

  /// Tax amount based on settings.
  double get taxAmount {
    final settings = SettingsService.getSettings();
    if (settings.taxRate <= 0) return 0;
    if (settings.taxInclusive) {
      return subtotalAmount - (subtotalAmount / (1 + settings.taxRate / 100));
    } else {
      return subtotalAmount * settings.taxRate / 100;
    }
  }

  /// Total including tax.
  double get totalAmount {
    final settings = SettingsService.getSettings();
    if (settings.taxInclusive) {
      return subtotalAmount;
    } else {
      return subtotalAmount + taxAmount;
    }
  }

  /// Total discount savings across all cart items.
  double get totalSavings {
    return cartItems.fold(0, (sum, item) => sum + item.savings);
  }

  /// Total profit across all cart items (before tax).
  double get totalProfit {
    return cartItems.fold(0, (sum, item) => sum + item.profit);
  }

  int get totalItems {
    return cartItems.fold(0, (sum, item) => sum + item.quantity);
  }

  void clearCart() {
    cartItems.clear();
  }

  // ========== Hold / Suspend Cart ==========

  /// Hold (suspend) the current cart for later retrieval.
  void holdCart({String label = '', bool announce = true}) {
    if (cartItems.isEmpty) return;

    final heldCart = HeldCartModel(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      items: List.from(cartItems),
      heldAt: DateTime.now(),
      // Unnamed holds stay unnamed; the list shows item count and time.
      label: label,
    );

    final box = Hive.box('held_carts');
    box.put(heldCart.id, heldCart.toMap());
    heldCarts.add(heldCart);
    cartItems.clear();

    if (announce) {
      Get.snackbar(
        "Sale on hold",
        label.isNotEmpty
            ? "$label · ${heldCart.totalItems} items. Ready for the next customer."
            : "${heldCart.totalItems} items. Ready for the next customer.",
        snackPosition: SnackPosition.BOTTOM,
      );
    }
  }

  /// Resume a held cart (adds items back to active cart).
  void resumeCart(String heldCartId) {
    final index = heldCarts.indexWhere((c) => c.id == heldCartId);
    if (index == -1) return;

    // If current cart has items, hold them first (and say so below).
    final parkedCurrent = cartItems.isNotEmpty;
    if (parkedCurrent) {
      holdCart(announce: false);
    }

    final heldCart = heldCarts[index];
    cartItems.assignAll(heldCart.items);
    deleteHeldCart(heldCartId);

    final name = heldCart.label.isNotEmpty ? heldCart.label : "Sale";
    Get.snackbar(
      "$name resumed",
      parkedCurrent
          ? "${heldCart.totalItems} items back in the cart. Your previous sale is on hold."
          : "${heldCart.totalItems} items back in the cart.",
      snackPosition: SnackPosition.BOTTOM,
    );
  }

  /// Delete a held cart without resuming it.
  void deleteHeldCart(String heldCartId) {
    heldCarts.removeWhere((c) => c.id == heldCartId);
    Hive.box('held_carts').delete(heldCartId);
  }

  /// Load held carts from Hive.
  void loadHeldCarts() {
    final box = Hive.box('held_carts');
    final loaded = box.values.map((e) {
      return HeldCartModel.fromMap(Map<String, dynamic>.from(e));
    }).toList();
    heldCarts.assignAll(loaded);
  }

  /// Number of held carts.
  int get heldCartCount => heldCarts.length;
}
