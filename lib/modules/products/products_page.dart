import 'package:ad_shop_pos/app/widgets/access_guard.dart';
import 'package:ad_shop_pos/data/services/access.dart';
import 'package:ad_shop_pos/app/shell/app_shell_app_bar.dart';
import 'package:ad_shop_pos/app/theme/app_theme.dart';
import 'package:ad_shop_pos/app/widgets/app_empty_state.dart';
import 'package:ad_shop_pos/data/services/category_service.dart';
import 'package:ad_shop_pos/modules/manual/manual_nav.dart';
import 'package:ad_shop_pos/modules/scanner/barcode_scanner_page.dart';
import 'package:ad_shop_pos/widgets/product_card.dart';
import 'package:flutter/material.dart';
import 'package:ad_shop_pos/data/services/license_service.dart';
import 'package:get/get.dart';

import 'products_controller.dart';
import 'product_form_page.dart';

class ProductsPage extends GetView<ProductsController> {
  const ProductsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    return Scaffold(
      appBar: AppShellAppBar(
        title: Obx(() {
          // Rebuild the product cap counter when the plan changes.
          LicenseService.revision.value;
          if (LicenseService.isPremium) return const Text("Products");
          final count = controller.products.length;
          return Text("Products ($count/${LicenseService.freeMaxProducts})");
        }),
        // No app-bar help icon here — this bar already carries the scanner
        // and cart actions plus the free-plan product counter. The manual is
        // one tap away from the empty state below and from the More tab.
        // Settings live in the More tab; no gear here.
        showSettingsAction: false,
        primaryAction: IconButton(
          onPressed: () => Get.to(
            () => const AccessGuard(
              perm: Perm.editProducts,
              child: ProductFormPage(),
            ),
          ),
          icon: const Icon(Icons.add_rounded, size: 28),
          color: AppColors.seed,
          tooltip: 'Add product',
        ),
      ),
      body: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth;
          final gutter = width >= 600 ? AppSpacing.xxl : AppSpacing.lg;
          final columns = width >= 1200
              ? 5
              : width >= 900
              ? 4
              : width >= 600
              ? 3
              : 2;

          return Column(
            children: [
              // ---------- Search + view toggle ----------
              Padding(
                padding: EdgeInsets.fromLTRB(
                  gutter,
                  AppSpacing.xs,
                  gutter,
                  AppSpacing.md,
                ),
                child: Row(
                  children: [
                    const Expanded(child: _ProductSearchField()),
                    const SizedBox(width: AppSpacing.sm),
                    Obx(
                      () => _ViewToggle(
                        mode: controller.viewMode.value,
                        onChanged: (m) => controller.viewMode.value = m,
                      ),
                    ),
                  ],
                ),
              ),

              // ---------- Category filter ----------
              SizedBox(
                height: 40,
                child: Obx(() {
                  final cats = [
                    'All',
                    ...Get.find<CategoryController>().categoryNames,
                  ];
                  return ListView.separated(
                    scrollDirection: Axis.horizontal,
                    padding: EdgeInsets.symmetric(horizontal: gutter),
                    itemCount: cats.length,
                    separatorBuilder: (_, __) =>
                        const SizedBox(width: AppSpacing.sm),
                    itemBuilder: (_, i) => _categoryChip(cats[i], cs),
                  );
                }),
              ),

              // ---------- Result count ----------
              Obx(() {
                final n = controller.filteredProducts.length;
                return Padding(
                  padding: EdgeInsets.fromLTRB(
                    gutter,
                    AppSpacing.md,
                    gutter,
                    0,
                  ),
                  child: Row(
                    children: [
                      Text(
                        '$n product${n == 1 ? '' : 's'}',
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                );
              }),

              // ---------- Products ----------
              Expanded(
                child: RefreshIndicator(
                  onRefresh: controller.refreshProducts,
                  color: cs.primary,
                  child: Obx(() {
                    final items = controller.filteredProducts;
                    if (items.isEmpty) {
                      return LayoutBuilder(
                        builder: (context, c) {
                          return SingleChildScrollView(
                            physics: const AlwaysScrollableScrollPhysics(),
                            child: ConstrainedBox(
                              constraints: BoxConstraints(
                                minHeight: c.maxHeight,
                              ),
                              child: Center(
                                child: _EmptyState(
                                  hasProducts: controller.products.isNotEmpty,
                                ),
                              ),
                            ),
                          );
                        },
                      );
                    }
                    final padding = EdgeInsets.fromLTRB(
                      gutter,
                      AppSpacing.md,
                      gutter,
                      // Clear the docked tab bar.
                      AppSpacing.navClearance,
                    );

                    if (controller.viewMode.value == ProductViewMode.list) {
                      if (width >= 900) {
                        return GridView.builder(
                          physics: const AlwaysScrollableScrollPhysics(),
                          padding: padding,
                          itemCount: items.length,
                          gridDelegate:
                              const SliverGridDelegateWithMaxCrossAxisExtent(
                                maxCrossAxisExtent: 560,
                                mainAxisExtent: 90,
                                crossAxisSpacing: AppSpacing.md,
                                mainAxisSpacing: AppSpacing.sm,
                              ),
                          itemBuilder: (_, index) =>
                              ProductCard(product: items[index], compact: true),
                        );
                      }
                      return ListView.separated(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: padding,
                        itemCount: items.length,
                        separatorBuilder: (_, __) =>
                            const SizedBox(height: AppSpacing.sm),
                        itemBuilder: (_, index) =>
                            ProductCard(product: items[index], compact: true),
                      );
                    }

                    return GridView.builder(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: padding,
                      itemCount: items.length,
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: columns,
                        // 4:3 image (inset 6px) + fixed-height details block
                        // (with two lines for the name).
                        mainAxisExtent:
                            ((width -
                                            gutter * 2 -
                                            AppSpacing.md * (columns - 1)) /
                                        columns -
                                    12) *
                                3 /
                                4 +
                            6 +
                            124,
                        crossAxisSpacing: AppSpacing.md,
                        mainAxisSpacing: AppSpacing.md,
                      ),
                      itemBuilder: (_, index) =>
                          ProductCard(product: items[index]),
                    );
                  }),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _categoryChip(String category, ColorScheme cs) {
    return Obx(() {
      final selected = controller.selectedCategory.value == category;
      return ChoiceChip(
        label: Text(category),
        selected: selected,
        onSelected: (_) => controller.selectedCategory.value = category,
        labelStyle: TextStyle(
          color: selected ? cs.onSecondary : cs.onSurface,
          fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
        ),
        side: BorderSide(color: selected ? cs.secondary : cs.outlineVariant),
        selectedColor: cs.secondary,
        backgroundColor: cs.surface,
      );
    });
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.hasProducts});
  final bool hasProducts;

  @override
  Widget build(BuildContext context) {
    return AppEmptyState(
      icon: hasProducts ? Icons.search_off : Icons.inventory_2_outlined,
      title: hasProducts ? 'No matching products' : 'No products yet',
      subtitle: hasProducts
          ? 'Try a different search or category'
          : 'Tap "Add product" to get started',
      // Point first-time users at the manual rather than leaving them at a
      // dead end.
      actionLabel: hasProducts ? null : 'How to add a product',
      onAction: hasProducts ? null : () => ManualNav.openGuide('add-product'),
    );
  }
}

/// Compact grid/list toggle that sits beside the search field.
class _ViewToggle extends StatelessWidget {
  const _ViewToggle({required this.mode, required this.onChanged});

  final ProductViewMode mode;
  final ValueChanged<ProductViewMode> onChanged;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    Widget seg(ProductViewMode m, IconData icon, String tip) {
      final selected = mode == m;
      return Tooltip(
        message: tip,
        child: InkWell(
          onTap: () => onChanged(m),
          borderRadius: BorderRadius.circular(10),
          child: AnimatedContainer(
            duration: AppDuration.fast,
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: selected ? cs.surface : Colors.transparent,
              borderRadius: BorderRadius.circular(10),
              boxShadow: selected ? AppElevation.shadow(1) : null,
            ),
            child: Icon(
              icon,
              size: 20,
              color: selected ? cs.onSurface : cs.onSurfaceVariant,
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: cs.surfaceContainer,
        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
        border: Border.all(color: cs.outlineVariant),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          seg(ProductViewMode.grid, Icons.grid_view_rounded, 'Grid view'),
          seg(ProductViewMode.list, Icons.view_agenda_outlined, 'List view'),
        ],
      ),
    );
  }
}

/// The product search box. Empty, it offers the scanner (scanned items go
/// into the cart); with text in it, a button to clear it.
class _ProductSearchField extends StatefulWidget {
  const _ProductSearchField();

  @override
  State<_ProductSearchField> createState() => _ProductSearchFieldState();
}

class _ProductSearchFieldState extends State<_ProductSearchField> {
  final _text = TextEditingController();
  late final Worker _sync;
  ProductsController get _ctl => Get.find<ProductsController>();

  @override
  void initState() {
    super.initState();
    _text.text = _ctl.searchQuery.value;
    // Keep the box in step when the search is set from elsewhere.
    _sync = ever<String>(_ctl.searchQuery, (q) {
      if (_text.text != q) _text.text = q;
    });
  }

  @override
  void dispose() {
    _sync.dispose();
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: _text,
      textAlignVertical: TextAlignVertical.center,
      decoration: InputDecoration(
        hintText: "Search name, brand, SKU, barcode",
        prefixIcon: const Icon(Icons.search_rounded),
        suffixIcon: Obx(() {
          if (_ctl.searchQuery.value.isNotEmpty) {
            return IconButton(
              tooltip: 'Clear search',
              icon: const Icon(Icons.close_rounded, size: 20),
              onPressed: () => _ctl.searchQuery.value = '',
            );
          }
          return IconButton(
            tooltip: 'Scan items into the cart',
            icon: const Icon(Icons.qr_code_scanner_rounded, size: 22),
            onPressed: BarcodeScannerHelper.scanToCart,
          );
        }),
      ),
      onChanged: (value) => _ctl.searchQuery.value = value,
    );
  }
}
