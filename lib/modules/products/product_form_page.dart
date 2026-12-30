import 'package:ad_shop_pos/data/models/product_option.dart';
import 'package:ad_shop_pos/modules/products/product_options_page.dart';
import 'package:ad_shop_pos/data/services/shop_profile.dart';
import 'package:ad_shop_pos/data/services/product_suggestions.dart';
import 'package:ad_shop_pos/data/services/settings_service.dart';
import 'package:ad_shop_pos/modules/suppliers/suppliers_controller.dart';
import 'package:ad_shop_pos/modules/suppliers/purchase_detail_sheet.dart';
import 'package:ad_shop_pos/app/widgets/app_picker_field.dart';
import 'package:ad_shop_pos/app/theme/app_theme.dart';
import 'package:ad_shop_pos/app/widgets/app_widgets.dart';
import 'package:ad_shop_pos/data/models/product_model.dart';
import 'package:ad_shop_pos/data/services/category_service.dart';
import 'package:ad_shop_pos/modules/scanner/barcode_scanner_page.dart';
import 'package:ad_shop_pos/app/routes/app_routes.dart';
import 'package:ad_shop_pos/widgets/product_image_picker.dart';

import 'package:flutter/material.dart';
import 'package:get/get.dart';

import 'products_controller.dart';

/// Full-screen form for adding a new product or editing an existing one.
///
/// A dedicated page (not an inline dialog) so the eight text controllers
/// have a real [State] lifecycle: created in [initState] and released in
/// [dispose] at the exact moment Flutter guarantees they are no longer in
/// use. An inline `Get.dialog` + `StatefulBuilder` has no such lifecycle,
/// which is why disposing them on route-pop threw
/// "used after being disposed".
class ProductFormPage extends StatefulWidget {
  const ProductFormPage({super.key, this.product});

  /// The product to edit. `null` adds a new product.
  final ProductModel? product;

  @override
  State<ProductFormPage> createState() => _ProductFormPageState();
}

class _ProductFormPageState extends State<ProductFormPage> {
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _brandController = TextEditingController();
  final TextEditingController _skuController = TextEditingController();
  final TextEditingController _barcodeController = TextEditingController();
  final TextEditingController _priceController = TextEditingController();
  final TextEditingController _purchasePriceController =
      TextEditingController();
  final TextEditingController _discountController = TextEditingController();
  final TextEditingController _stockController = TextEditingController();

  /// Where a picked suggestion sends the cursor: the price is next.
  final FocusNode _priceFocus = FocusNode();

  late String _selectedCategory;
  String? _imagePath;

  /// Off for made-to-order items (a latte, a haircut): no stock to enter,
  /// and they can always be sold.
  late bool _trackStock;

  /// Sizes and add-ons asked when it's sold.
  List<ProductOptionGroup> _optionGroups = const [];

  bool get _isEditing => widget.product != null;

  ProductsController get _controller => Get.find<ProductsController>();

  @override
  void initState() {
    super.initState();
    final product = widget.product;
    if (product == null) {
      _selectedCategory =
          Get.find<CategoryController>().categoryNames.firstOrNull ?? "General";
      // New products start with a suggested SKU.
      _skuController.text = _controller.generateSku(_selectedCategory);
      _trackStock = ShopType.of(SettingsService.getSettings()).tracksStock;
    } else {
      _nameController.text = product.name;
      _brandController.text = product.brand;
      _skuController.text = product.sku;
      _barcodeController.text = product.barcode;
      _priceController.text = product.price.toStringAsFixed(0);
      _purchasePriceController.text = product.purchasePrice.toStringAsFixed(0);
      _discountController.text = product.discount.toStringAsFixed(0);
      _stockController.text = product.stock.toString();
      _selectedCategory = product.category;
      _imagePath = product.image;
      _trackStock = product.trackStock;
      _optionGroups = product.optionGroups;
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _brandController.dispose();
    _skuController.dispose();
    _barcodeController.dispose();
    _priceController.dispose();
    _purchasePriceController.dispose();
    _discountController.dispose();
    _stockController.dispose();
    _priceFocus.dispose();
    super.dispose();
  }

  /// Fills the name, category and stock setting from a tapped suggestion,
  /// then moves on to the price. A category the shop doesn't have yet is
  /// made when the product is saved.
  void _applySuggestion(ProductSuggestion s) {
    final cats = Get.find<CategoryController>().categoryNames;
    final category =
        cats.firstWhereOrNull(
          (c) => c.toLowerCase() == s.category.toLowerCase(),
        ) ??
        s.category;
    setState(() {
      _nameController.value = TextEditingValue(
        text: s.name,
        selection: TextSelection.collapsed(offset: s.name.length),
      );
      if (category != _selectedCategory) {
        _selectedCategory = category;
        _regenerateSku(category);
      }
      if (s.tracksStock != null) _trackStock = s.tracksStock!;
    });
    _priceFocus.requestFocus();
  }

  void _regenerateSku(String category) =>
      _skuController.text = _controller.generateSku(category);

  /// "New category" from the category picker: name only; the color is
  /// assigned automatically (editable later in Settings → Categories).
  /// Returns the new category's name, or null if cancelled.
  Future<String?> _quickAddCategory(BuildContext context) {
    final catController = Get.find<CategoryController>();
    final nameController = TextEditingController();
    String? error;

    void submit(BuildContext ctx, StateSetter setSheetState) {
      final name = nameController.text.trim();
      if (name.isEmpty) {
        setSheetState(() => error = 'Enter a name.');
        return;
      }
      if (catController.exists(name)) {
        setSheetState(() => error = '"$name" already exists.');
        return;
      }
      catController.addCategory(name, catController.nextColor);
      Navigator.of(ctx).pop(name);
    }

    return showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          final theme = Theme.of(ctx);
          return Padding(
            padding: EdgeInsets.only(
              left: AppSpacing.lg,
              right: AppSpacing.lg,
              bottom: MediaQuery.of(ctx).viewInsets.bottom + AppSpacing.lg,
            ),
            child: Column(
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
                  'New category',
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.3,
                  ),
                ),
                const SizedBox(height: AppSpacing.lg),
                TextField(
                  controller: nameController,
                  autofocus: true,
                  textCapitalization: TextCapitalization.words,
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => submit(ctx, setSheetState),
                  onChanged: (_) {
                    if (error != null) setSheetState(() => error = null);
                  },
                  decoration: InputDecoration(
                    labelText: 'Name',
                    hintText: 'e.g. Shoes, Electronics',
                    errorText: error,
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                Text(
                  'You can change its color later in More → Categories.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(height: AppSpacing.lg),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => Navigator.of(ctx).pop(),
                        child: const Text('Cancel'),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.md),
                    Expanded(
                      flex: 2,
                      child: FilledButton(
                        onPressed: () => submit(ctx, setSheetState),
                        child: const Text('Add category'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // Live figures for the below-cost warning: an empty or unparseable box
    // counts as 0, matching what Save will store.
    final priceNow = double.tryParse(_priceController.text.trim()) ?? 0;
    final purchaseNow =
        double.tryParse(_purchasePriceController.text.trim()) ?? 0;
    final discountNow = double.tryParse(_discountController.text.trim()) ?? 0;

    return Scaffold(
      appBar: AppBar(
        title: DefaultTextStyle.merge(
          style: const TextStyle(
            fontWeight: FontWeight.w700,
            fontSize: 18,
            letterSpacing: -0.2,
          ),
          child: Text(_isEditing ? "Edit Product" : "Add Product"),
        ),
        actions: [
          if (_isEditing &&
              Get.find<SuppliersController>()
                  .costHistory(widget.product!.id)
                  .isNotEmpty)
            IconButton(
              tooltip: "Cost history",
              icon: const Icon(Icons.timeline_rounded),
              onPressed: () => showCostHistorySheet(
                context,
                Get.find<ProductsController>().products.firstWhereOrNull(
                      (p) => p.id == widget.product!.id,
                    ) ??
                    widget.product!,
              ),
            ),
          if (_isEditing)
            IconButton(
              tooltip: "Print barcode labels",
              icon: const Icon(Icons.qr_code_2_rounded),
              onPressed: () => Get.toNamed(
                Routes.barcodeLabels,
                arguments: [widget.product!.id],
              ),
            ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 600),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ProductImagePicker(
                        imagePath: _imagePath,
                        onChanged: (path) => setState(() => _imagePath = path),
                      ),
                      const SizedBox(height: AppSpacing.md),
                      TextField(
                        controller: _nameController,
                        textCapitalization: TextCapitalization.words,
                        decoration: const InputDecoration(
                          labelText: "Product name",
                        ),
                      ),
                      if (!_isEditing)
                        _NameSuggestions(
                          controller: _nameController,
                          onPick: _applySuggestion,
                        ),
                      const SizedBox(height: AppSpacing.md),
                      TextField(
                        controller: _brandController,
                        textCapitalization: TextCapitalization.words,
                        decoration: const InputDecoration(
                          labelText: "Brand (optional)",
                        ),
                      ),
                      const SizedBox(height: AppSpacing.md),
                      // SKU field (internal code)
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _skuController,
                              textCapitalization: TextCapitalization.characters,
                              decoration: const InputDecoration(
                                labelText: "SKU",
                                hintText: "e.g. W0001",
                                isDense: true,
                              ),
                            ),
                          ),
                          const SizedBox(width: AppSpacing.sm),
                          IconButton.filledTonal(
                            onPressed: () {
                              _regenerateSku(_selectedCategory);
                              setState(() {});
                            },
                            icon: const Icon(Icons.autorenew, size: 20),
                            tooltip: "Auto-generate SKU",
                          ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.md),
                      // Barcode (real-world code from product packaging)
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _barcodeController,
                              keyboardType: TextInputType.number,
                              onChanged: (_) => setState(() {}),
                              decoration: const InputDecoration(
                                labelText: "Barcode",
                                hintText: "e.g. 8901234567890",
                                isDense: true,
                              ),
                            ),
                          ),
                          const SizedBox(width: AppSpacing.sm),
                          if (_barcodeController.text.trim().isEmpty) ...[
                            IconButton.filledTonal(
                              onPressed: () => setState(
                                () => _barcodeController.text = _controller
                                    .newBarcode(),
                              ),
                              icon: const Icon(Icons.autorenew, size: 20),
                              tooltip: "Create a barcode for this product",
                            ),
                            const SizedBox(width: AppSpacing.sm),
                          ],
                          IconButton.filledTonal(
                            onPressed: () async {
                              final result =
                                  await BarcodeScannerHelper.scanAndLookupRaw();
                              // Guard: the page can be dismissed while the
                              // scan is still in flight.
                              if (!mounted) return;
                              if (result != null && result.isNotEmpty) {
                                setState(
                                  () => _barcodeController.text = result,
                                );
                              }
                            },
                            icon: const Icon(Icons.qr_code_scanner, size: 20),
                            tooltip: "Scan barcode with camera",
                          ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.md),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _priceController,
                              focusNode: _priceFocus,
                              keyboardType: TextInputType.number,
                              onChanged: (_) => setState(() {}),
                              decoration: const InputDecoration(
                                labelText: "Sell price",
                              ),
                            ),
                          ),
                          const SizedBox(width: AppSpacing.md),
                          Expanded(
                            child: TextField(
                              controller: _purchasePriceController,
                              keyboardType: TextInputType.number,
                              onChanged: (_) => setState(() {}),
                              decoration: const InputDecoration(
                                labelText: "Purchase price",
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.md),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _discountController,
                              keyboardType: TextInputType.number,
                              onChanged: (_) => setState(() {}),
                              decoration: const InputDecoration(
                                labelText: "Discount %",
                                suffixText: "%",
                              ),
                            ),
                          ),
                          if (_trackStock) ...[
                            const SizedBox(width: AppSpacing.md),
                            Expanded(
                              child: TextField(
                                controller: _stockController,
                                keyboardType: TextInputType.number,
                                decoration: const InputDecoration(
                                  labelText: "Stock",
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      SwitchListTile.adaptive(
                        contentPadding: EdgeInsets.zero,
                        value: _trackStock,
                        onChanged: (v) => setState(() => _trackStock = v),
                        title: const Text("Track stock"),
                        subtitle: Text(
                          _trackStock
                              ? "Sales count it down; you're told when it runs low."
                              : "Made to order, like drinks or services: it "
                                    "never runs out.",
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(
                                color: Theme.of(
                                  context,
                                ).colorScheme.onSurfaceVariant,
                              ),
                        ),
                      ),
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text("Sizes & add-ons"),
                        subtitle: Text(
                          _optionGroups.isEmpty
                              ? "None · e.g. Small / Large, extra shot"
                              : _optionGroups
                                    .map(
                                      (g) =>
                                          "${g.name}: ${g.options.map((o) => o.name).join(', ')}",
                                    )
                                    .join(" · "),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(
                                color: Theme.of(
                                  context,
                                ).colorScheme.onSurfaceVariant,
                              ),
                        ),
                        trailing: const Icon(Icons.chevron_right_rounded),
                        onTap: () async {
                          final groups = await Get.to<List<ProductOptionGroup>>(
                            () => ProductOptionsPage(groups: _optionGroups),
                          );
                          if (groups != null && mounted) {
                            setState(() => _optionGroups = groups);
                          }
                        },
                      ),
                      const SizedBox(height: AppSpacing.md),
                      // A standing discount can quietly put the item under
                      // what it cost — say so while the numbers are typed.
                      BelowCostWarning(
                        price: priceNow,
                        purchasePrice: purchaseNow,
                        discountPercent: discountNow,
                      ),
                      const SizedBox(height: AppSpacing.md),
                      AppPickerField<String>(
                        label: "Category",
                        value: _selectedCategory,
                        options: [
                          for (final name
                              in Get.find<CategoryController>().categoryNames)
                            AppPickerOption(name, name),
                          // A suggestion's category, made on save.
                          if (!Get.find<CategoryController>().exists(
                            _selectedCategory,
                          ))
                            AppPickerOption(
                              _selectedCategory,
                              _selectedCategory,
                            ),
                        ],
                        action: AppPickerAction<String>(
                          label: "New category",
                          icon: Icons.add_rounded,
                          onTap: () => _quickAddCategory(context),
                        ),
                        onChanged: (value) {
                          setState(() {
                            _selectedCategory = value;
                            if (!_isEditing) _regenerateSku(value);
                          });
                        },
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          // ---------- Action bar ----------
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.lg,
                AppSpacing.sm,
                AppSpacing.lg,
                AppSpacing.md,
              ),
              child: Row(
                children: [
                  if (_isEditing) ...[
                    IconButton.filledTonal(
                      onPressed: _delete,
                      icon: const Icon(Icons.delete_outline, size: 20),
                      color: AppColors.danger,
                      tooltip: "Delete product",
                    ),
                    const SizedBox(width: AppSpacing.sm),
                  ],
                  Expanded(
                    child: OutlinedButton(
                      onPressed: Get.back,
                      child: const Text("Cancel"),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: FilledButton(
                      onPressed: _save,
                      child: const Text("Save"),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _save() async {
    final product = widget.product;
    if (_nameController.text.isEmpty ||
        _priceController.text.isEmpty ||
        (_trackStock && _stockController.text.isEmpty)) {
      Get.snackbar(
        "Missing info",
        "Please fill all required fields",
        snackPosition: SnackPosition.BOTTOM,
      );
      return;
    }

    final discountVal = double.tryParse(_discountController.text) ?? 0;
    if (discountVal < 0 || discountVal > 100) {
      Get.snackbar(
        "Invalid discount",
        "Discount must be between 0 and 100",
        snackPosition: SnackPosition.BOTTOM,
      );
      return;
    }

    // Reject unparseable or negative numbers rather than letting `?? 0`
    // silently save a free or negatively-priced product.
    final priceVal = double.tryParse(_priceController.text.trim());
    final purchaseText = _purchasePriceController.text.trim();
    final purchaseVal = purchaseText.isEmpty
        ? 0.0
        : double.tryParse(purchaseText);
    final stockText = _stockController.text.trim();
    final stockVal = !_trackStock && stockText.isEmpty
        ? (product?.stock ?? 0)
        : int.tryParse(stockText);
    if (priceVal == null ||
        purchaseVal == null ||
        stockVal == null ||
        priceVal < 0 ||
        purchaseVal < 0 ||
        stockVal < 0) {
      Get.snackbar(
        "Invalid value",
        "Enter a valid sell price, purchase price and stock — none can be "
            "negative",
        snackPosition: SnackPosition.BOTTOM,
      );
      return;
    }

    final name = _nameController.text;
    // A category picked through a suggestion that the shop didn't have.
    final categories = Get.find<CategoryController>();
    if (!categories.exists(_selectedCategory)) {
      categories.addCategory(_selectedCategory, categories.nextColor);
    }
    final brand = _brandController.text;
    final sku = _skuController.text.trim();
    final barcode = _barcodeController.text.trim();

    if (product == null) {
      _controller.addProduct(
        ProductModel(
          id: UniqueKey().toString(),
          name: name,
          brand: brand,
          category: _selectedCategory,
          price: priceVal,
          purchasePrice: purchaseVal,
          discount: discountVal,
          stock: stockVal,
          image: _imagePath,
          sku: sku,
          barcode: barcode,
          trackStock: _trackStock,
          optionGroups: _optionGroups,
        ),
      );
    } else {
      _controller.updateProduct(
        product
            .copyWith(
              name: name,
              brand: brand,
              category: _selectedCategory,
              price: priceVal,
              purchasePrice: purchaseVal,
              discount: discountVal,
              stock: stockVal,
              sku: sku,
              barcode: barcode,
              trackStock: _trackStock,
              optionGroups: _optionGroups,
            )
            .withImage(_imagePath),
      );
    }
    Get.back();
  }

  Future<void> _delete() async {
    final product = widget.product;
    if (product == null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.warning_amber_rounded, color: AppColors.danger),
            SizedBox(width: AppSpacing.sm),
            Text("Delete Product"),
          ],
        ),
        content: Text(
          "Are you sure you want to delete \"${product.name}\"? "
          "This action cannot be undone.",
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text("Cancel"),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: FilledButton.styleFrom(backgroundColor: AppColors.danger),
            child: const Text("Delete"),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) {
      _controller.deleteProduct(product.id);
      Get.back();
    }
  }
}

/// Tap-to-fill names under "Product name" for a new product: what this kind
/// of shop usually sells and hasn't added yet, narrowing as the name is
/// typed. Hidden when nothing matches, and for "Other shop".
class _NameSuggestions extends StatelessWidget {
  const _NameSuggestions({required this.controller, required this.onPick});

  final TextEditingController controller;
  final ValueChanged<ProductSuggestion> onPick;

  @override
  Widget build(BuildContext context) {
    final type = ShopType.of(SettingsService.getSettings());
    if (productSuggestionsFor(type).isEmpty) return const SizedBox.shrink();
    final products = Get.find<ProductsController>();
    final cs = Theme.of(context).colorScheme;
    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: controller,
      builder: (context, value, _) {
        final matches = matchProductSuggestions(
          type: type,
          query: value.text,
          existingNames: products.products.map((p) => p.name),
        );
        if (matches.isEmpty) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.only(top: AppSpacing.sm),
          child: SizedBox(
            height: 40,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: matches.length,
              separatorBuilder: (_, _) => const SizedBox(width: AppSpacing.sm),
              itemBuilder: (_, i) {
                final s = matches[i];
                return ActionChip(
                  avatar: Icon(
                    Icons.add_rounded,
                    size: 16,
                    color: cs.onSurfaceVariant,
                  ),
                  label: Text(s.name),
                  labelStyle: TextStyle(color: cs.onSurface),
                  side: BorderSide(color: cs.outlineVariant),
                  onPressed: () => onPick(s),
                );
              },
            ),
          ),
        );
      },
    );
  }
}
