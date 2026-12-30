import 'package:ad_shop_pos/data/models/product_option.dart';
import 'package:ad_shop_pos/modules/products/option_picker_sheet.dart';
import 'package:ad_shop_pos/app/widgets/access_guard.dart';
import 'package:ad_shop_pos/data/services/access.dart';
import 'package:ad_shop_pos/data/services/product_image_service.dart';
import 'package:ad_shop_pos/app/theme/app_theme.dart';
import 'package:ad_shop_pos/app/utils/formatters.dart';
import 'package:ad_shop_pos/app/widgets/fly_to_cart.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';

import '../data/models/product_model.dart';
import '../modules/cart/cart_controller.dart';
import '../modules/products/product_form_page.dart';

class ProductCard extends StatelessWidget {
  final ProductModel product;
  final bool compact;
  final CartController cartController = Get.find<CartController>();

  ProductCard({super.key, required this.product, this.compact = false});

  IconData _iconForCategory(String category) {
    // Map common category names to icons, with a default
    switch (category.toLowerCase()) {
      case 'watches':
        return Icons.watch_outlined;
      case 'caps':
        return Icons.sports_baseball_outlined;
      case 'perfumes':
        return Icons.spa_outlined;
      case 'glasses':
        return Icons.remove_red_eye_outlined;
      case 'shoes':
        return Icons.directions_walk_outlined;
      case 'clothing':
        return Icons.checkroom_outlined;
      case 'electronics':
        return Icons.devices_outlined;
      case 'jewelry':
        return Icons.diamond_outlined;
      case 'bags':
        return Icons.shopping_bag_outlined;
      case 'food':
        return Icons.restaurant_outlined;
      case 'books':
        return Icons.menu_book_outlined;
      case 'toys':
        return Icons.toys_outlined;
      case 'sports':
        return Icons.sports_soccer_outlined;
      default:
        return Icons.category_outlined;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (compact) return _buildCompactCard(context);

    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final accent = AppColors.forCategory(product.category);
    final outOfStock = product.isOutOfStock;
    final lowStock =
        product.trackStock && product.stock > 0 && product.stock <= 5;
    final hasDiscount = product.discount > 0;

    return RepaintBoundary(
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          // Tap out-of-stock → edit (restock), tap in-stock → add to cart
          onTap: () => _handleCardTap(context),
          onLongPress: () => _openProductForm(),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // ---------- Image (4:3) ----------
              AspectRatio(
                aspectRatio: 4 / 3,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(6, 6, 6, 0),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        _ProductThumb(
                          product: product,
                          accent: accent,
                          icon: _iconForCategory(product.category),
                          iconSize: 40,
                          cacheWidth: 480,
                        ),
                        if (hasDiscount)
                          Positioned(
                            top: AppSpacing.sm,
                            left: AppSpacing.sm,
                            child: _badge(
                              "-${product.discount.toStringAsFixed(0)}%",
                              AppColors.danger,
                            ),
                          ),
                        Positioned(
                          top: 2,
                          right: 2,
                          child: _EditButton(onTap: _openProductForm),
                        ),
                        if (outOfStock)
                          IgnorePointer(
                            child: Container(
                              color: cs.surface.withValues(alpha: 0.6),
                              alignment: Alignment.center,
                              child: _badge("Out of stock", AppColors.danger),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),

              // ---------- Details ----------
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.md,
                  AppSpacing.sm,
                  AppSpacing.sm,
                  AppSpacing.sm,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      product.hasBrand
                          ? '${product.category} · ${product.brand}'
                          : product.category,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelSmall?.copyWith(fontSize: 11),
                    ),
                    const SizedBox(height: 1),
                    // Room for two lines on every card, so long names fit
                    // and the prices line up across the grid.
                    SizedBox(
                      height: 36,
                      child: Text(
                        product.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w500,
                          height: 1.25,
                        ),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.centerLeft,
                                child: Text(
                                  Formatters.currency(product.discountedPrice),
                                  style: theme.textTheme.titleMedium?.copyWith(
                                    fontFeatures: AppText.tabular,
                                  ),
                                ),
                              ),
                              if (product.trackStock) ...[
                                const SizedBox(height: 2),
                                _StockChip(
                                  stock: product.stock,
                                  low: lowStock,
                                  out: outOfStock,
                                ),
                              ],
                            ],
                          ),
                        ),
                        if (!outOfStock) _AddButton(),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCompactCard(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final accent = AppColors.forCategory(product.category);
    final outOfStock = product.isOutOfStock;
    final lowStock =
        product.trackStock && product.stock > 0 && product.stock <= 5;
    final hasDiscount = product.discount > 0;

    return RepaintBoundary(
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => _handleCardTap(context),
          onLongPress: () => _openProductForm(),
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.sm),
            child: Row(
              children: [
                SizedBox(
                  width: 72,
                  height: 72,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        _ProductThumb(
                          product: product,
                          accent: accent,
                          icon: _iconForCategory(product.category),
                          iconSize: 28,
                          cacheWidth: 200,
                        ),
                        if (outOfStock)
                          Container(color: cs.surface.withValues(alpha: 0.6)),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        product.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyLarge?.copyWith(
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      const SizedBox(height: 1),
                      Text(
                        [
                          product.category,
                          if (product.hasBrand) product.brand,
                          if (product.hasSku) 'SKU ${product.sku}',
                        ].join(' · '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall,
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      Row(
                        children: [
                          Text(
                            Formatters.currency(product.discountedPrice),
                            style: theme.textTheme.bodyLarge?.copyWith(
                              fontWeight: FontWeight.w600,
                              fontFeatures: AppText.tabular,
                            ),
                          ),
                          if (hasDiscount) ...[
                            const SizedBox(width: 6),
                            Text(
                              Formatters.currency(product.price),
                              style: theme.textTheme.bodySmall?.copyWith(
                                decoration: TextDecoration.lineThrough,
                                fontFeatures: AppText.tabular,
                              ),
                            ),
                          ],
                          const Spacer(),
                          if (product.trackStock)
                            _StockChip(
                              stock: product.stock,
                              low: lowStock,
                              out: outOfStock,
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: AppSpacing.xs),
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _EditButton(onTap: _openProductForm, onSurface: true),
                    if (!outOfStock) _AddButton(),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _badge(String label, Color color, {double fontSize = 11}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(AppSpacing.radiusXs),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: Colors.white,
          fontSize: fontSize,
          fontWeight: FontWeight.w700,
          fontFeatures: AppText.tabular,
        ),
      ),
    );
  }

  Future<void> _handleCardTap(BuildContext context) async {
    if (product.isOutOfStock) {
      _openProductForm();
      return;
    }

    // Sizes and add-ons are asked first; dismissing adds nothing.
    var choice = OptionChoice.none;
    if (product.hasOptions) {
      final picked = await showOptionPicker(context, product);
      if (picked == null || !context.mounted) return;
      choice = picked;
    }

    if (!cartController.addToCart(product, choice: choice)) return;
    HapticFeedback.lightImpact();

    // Fly a copy of the thumbnail from the card into the Cart tab.
    final box = context.findRenderObject() as RenderBox?;
    var flew = false;
    if (box != null && box.hasSize) {
      final origin = box.localToGlobal(Offset.zero);
      final Rect from;
      if (compact) {
        // List row: 72px thumbnail, 8px from the left/top edge.
        from = Rect.fromLTWH(origin.dx + 8, origin.dy + 8, 72, 72);
      } else {
        // Grid card: square image area at the top, 6px inset.
        final side = box.size.width - 12;
        from = Rect.fromLTWH(origin.dx + 6, origin.dy + 6, side, side);
      }
      flew = FlyToCart.run(
        context,
        from: from,
        thumbnail: _ProductThumb(
          product: product,
          accent: AppColors.forCategory(product.category),
          icon: _iconForCategory(product.category),
          iconSize: 28,
          cacheWidth: 200,
        ),
      );
    }
    if (flew) return;

    // Fallback (reduced motion / no tab bar on screen): plain confirmation.
    final cs = Theme.of(context).colorScheme;
    Get.snackbar(
      "Added to cart",
      product.name,
      snackPosition: SnackPosition.BOTTOM,
      margin: const EdgeInsets.all(AppSpacing.md),
      duration: const Duration(milliseconds: 1200),
      backgroundColor: AppColors.snackBar,
      colorText: Colors.white,
      icon: Icon(Icons.check_circle, color: cs.onInverseSurface),
    );
  }

  /// Open the full-screen product form to edit this product.
  void _openProductForm() => Get.to(
    () => AccessGuard(
      perm: Perm.editProducts,
      child: ProductFormPage(product: product),
    ),
  );
}

/// Product image, or a tinted category icon when there is no photo.
class _ProductThumb extends StatelessWidget {
  const _ProductThumb({
    required this.product,
    required this.accent,
    required this.icon,
    required this.iconSize,
    required this.cacheWidth,
  });

  final ProductModel product;
  final Color accent;
  final IconData icon;
  final double iconSize;
  final int cacheWidth;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final fallback = Center(
      child: Icon(icon, size: iconSize, color: AppColors.textTertiary),
    );
    final file = ProductImageService.fileFor(product.image);
    return ColoredBox(
      color: cs.surfaceContainer,
      child: file != null
          ? Image.file(
              file,
              fit: BoxFit.cover,
              // Decode small — keeps grid scrolling smooth.
              cacheWidth: cacheWidth,
              errorBuilder: (_, __, ___) => fallback,
            )
          : fallback,
    );
  }
}

/// Visual "+" affordance. The whole card is the tap target that adds to the
/// cart; this just makes the action obvious.
class _AddButton extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      width: 32,
      height: 32,
      decoration: BoxDecoration(color: cs.primary, shape: BoxShape.circle),
      child: Icon(Icons.add_rounded, size: 20, color: cs.onPrimary),
    );
  }
}

/// Edit shortcut — 44px tap target around a small glyph.
class _EditButton extends StatelessWidget {
  const _EditButton({required this.onTap, this.onSurface = false});
  final VoidCallback onTap;
  final bool onSurface;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      label: 'Edit product',
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: SizedBox(
          width: 44,
          height: 44,
          child: Center(
            child: Container(
              width: 30,
              height: 30,
              decoration: BoxDecoration(
                color: onSurface
                    ? Colors.transparent
                    : cs.surface.withValues(alpha: 0.92),
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.edit_outlined,
                size: 16,
                color: cs.onSurfaceVariant,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _StockChip extends StatelessWidget {
  const _StockChip({required this.stock, required this.low, required this.out});

  final int stock;
  final bool low;
  final bool out;

  @override
  Widget build(BuildContext context) {
    // Colour only when stock needs attention.
    final Color color = out
        ? AppColors.danger
        : low
        ? AppColors.warning
        : AppColors.textSecondary;
    final label = out ? 'Out of stock' : '$stock in stock';
    return Text(
      label,
      style: TextStyle(
        color: color,
        fontSize: 12.5,
        fontWeight: out || low ? FontWeight.w600 : FontWeight.w400,
        fontFeatures: AppText.tabular,
      ),
    );
  }
}
