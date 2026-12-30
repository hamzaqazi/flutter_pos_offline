import 'package:ad_shop_pos/data/services/order_totals.dart';
import 'package:ad_shop_pos/data/models/cart_item_model.dart';
import 'package:ad_shop_pos/data/models/held_cart_model.dart';
import 'package:ad_shop_pos/data/models/product_model.dart';
import 'package:ad_shop_pos/data/services/settings_service.dart';
import 'package:ad_shop_pos/modules/products/products_controller.dart';
import 'package:ad_shop_pos/data/models/product_option.dart';
import 'package:ad_shop_pos/data/models/order_type.dart';
import 'package:ad_shop_pos/data/services/shop_profile.dart';
import 'package:get/get.dart';
import 'package:hive/hive.dart';

class CartController extends GetxController {
  final cartItems = <CartItemModel>[].obs;
  final heldCarts = <HeldCartModel>[].obs;

  /// Dine-in, takeaway or delivery (OrderType name) for this order, and
  /// its table ("Table 4"). Empty when the shop doesn't use them.
  final orderType = ''.obs;
  final table = ''.obs;

  /// Who is serving this order's table; empty when not set.
  final waiter = ''.obs;

  /// The order type a new order starts with, by kind of shop.
  String get _defaultOrderType {
    final s = SettingsService.getSettings();
    if (!s.orderTypes) return '';
    final byType = ShopType.of(s).defaultOrderType;
    if (byType.isNotEmpty) return byType;
    return s.tableCount > 0 ? OrderType.dineIn.name : OrderType.takeaway.name;
  }

  /// After the order settings change: an order type that is now off goes,
  /// and an empty one picks up the default.
  void applyOrderDefaults() {
    final s = SettingsService.getSettings();
    if (!s.orderTypes) {
      orderType.value = '';
      table.value = '';
      waiter.value = '';
    } else if (orderType.value.isEmpty) {
      orderType.value = _defaultOrderType;
    }
    if (s.tableCount == 0) table.value = '';
  }

  /// "Dine-in · Table 4" for the receipt and the cart.
  String get orderLabel =>
      OrderType.describe(orderType.value, table.value, waiter.value);

  /// Units the kitchen has no slip for yet.
  int get unsentCount => cartItems.fold(0, (sum, i) => sum + i.unsent);

  /// The open tab on [tableName], if any.
  HeldCartModel? tabOn(String tableName) =>
      heldCarts.firstWhereOrNull((c) => c.table == tableName);

  /// Marks everything in the cart as on a kitchen slip.
  void markAllSent() {
    for (final i in cartItems) {
      i.sent = i.quantity;
    }
    cartItems.refresh();
  }

  @override
  void onInit() {
    orderType.value = _defaultOrderType;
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
      final item = cartItems[index];
      item.quantity--;
      if (item.sent > item.quantity) item.sent = item.quantity;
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

  /// Service charge on this order, by its order type (see
  /// OrderTotals.serviceRateFor).
  double get serviceCharge {
    final rate = OrderTotals.serviceRateFor(
      SettingsService.getSettings(),
      orderType.value,
    );
    return rate <= 0 ? 0 : subtotalAmount * rate / 100;
  }

  /// Total including tax and service charge.
  double get totalAmount {
    final settings = SettingsService.getSettings();
    final goods = settings.taxInclusive
        ? subtotalAmount
        : subtotalAmount + taxAmount;
    return goods + serviceCharge;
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
    orderType.value = _defaultOrderType;
    table.value = '';
    waiter.value = '';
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
      // A table's tab is named after the table.
      label: label.isNotEmpty ? label : table.value,
      orderType: orderType.value,
      table: table.value,
      waiter: waiter.value,
    );

    final box = Hive.box('held_carts');
    box.put(heldCart.id, heldCart.toMap());
    heldCarts.add(heldCart);
    clearCart();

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
  void resumeCart(String heldCartId, {bool announce = true}) {
    final index = heldCarts.indexWhere((c) => c.id == heldCartId);
    if (index == -1) return;

    // If current cart has items, hold them first (and say so below).
    final parkedCurrent = cartItems.isNotEmpty;
    if (parkedCurrent) {
      holdCart(announce: false);
    }

    final heldCart = heldCarts[index];
    cartItems.assignAll(heldCart.items);
    orderType.value = heldCart.orderType.isNotEmpty
        ? heldCart.orderType
        : _defaultOrderType;
    table.value = heldCart.table;
    waiter.value = heldCart.waiter;
    deleteHeldCart(heldCartId);
    if (!announce) return;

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

  // ========== Tables: move and merge ==========

  void _saveHeld(HeldCartModel tab) {
    final i = heldCarts.indexWhere((c) => c.id == tab.id);
    if (i == -1) return;
    heldCarts[i] = tab;
    Hive.box('held_carts').put(tab.id, tab.toMap());
  }

  /// Moves the open tab [tabId] to the free table [table]. False when that
  /// table is taken (by a tab or the order in the cart) or the tab is gone.
  bool moveTab(String tabId, String table) {
    final tab = heldCarts.firstWhereOrNull((c) => c.id == tabId);
    if (tab == null || table.isEmpty || tab.table == table) return false;
    if (tabOn(table) != null || this.table.value == table) return false;
    _saveHeld(
      tab.copyWith(
        table: table,
        // A label that was only the old table's name follows the move.
        label: tab.label == tab.table ? table : null,
      ),
    );
    return true;
  }

  /// Puts the open tab [fromId] onto the tab on [table]: one bill, the
  /// other table freed. The waiter of [table]'s tab stays, or comes from
  /// [fromId] when it had none. False when either tab is missing.
  bool mergeTabs(String fromId, String table) {
    final from = heldCarts.firstWhereOrNull((c) => c.id == fromId);
    final into = tabOn(table);
    if (from == null || into == null || from.id == into.id) return false;
    _saveHeld(
      into.copyWith(
        items: HeldCartModel.combine(into.items, from.items),
        waiter: into.waiter.isEmpty ? from.waiter : null,
      ),
    );
    deleteHeldCart(from.id);
    return true;
  }

  /// Joins the order in the cart with the tab on [table]: the cart then
  /// holds both, on [table], and that tab is taken off hold. False when
  /// [table] has no tab.
  bool mergeCartInto(String table) {
    final tab = tabOn(table);
    if (tab == null) return false;
    cartItems.assignAll(HeldCartModel.combine(tab.items, cartItems));
    orderType.value = OrderType.dineIn.name;
    this.table.value = table;
    if (tab.waiter.isNotEmpty) waiter.value = tab.waiter;
    deleteHeldCart(tab.id);
    return true;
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
