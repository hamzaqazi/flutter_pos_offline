import 'package:ad_shop_pos/app/shell/shell_controller.dart';
import 'package:ad_shop_pos/app/theme/app_theme.dart';
import 'package:ad_shop_pos/app/utils/formatters.dart';
import 'package:ad_shop_pos/data/models/held_cart_model.dart';
import 'package:ad_shop_pos/data/models/order_type.dart';
import 'package:ad_shop_pos/modules/cart/cart_controller.dart';
import 'package:ad_shop_pos/modules/settings/settings_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';

/// "Table 1" … "Table N".
List<String> tableNames(int count) => [
  for (var i = 1; i <= count; i++) 'Table $i',
];

/// The shop's tables: free ones start an order, ones with an open tab show
/// what's on it and open it to add more or charge.
class TablesPage extends StatelessWidget {
  const TablesPage({super.key});

  static void _open(String table) {
    HapticFeedback.selectionClick();
    final cart = Get.find<CartController>();
    final tab = cart.tabOn(table);
    if (tab != null) {
      cart.resumeCart(tab.id, announce: false);
    } else {
      // Anything already in the cart is kept on hold, then the new order
      // starts on this table.
      if (cart.cartItems.isNotEmpty) cart.holdCart(announce: false);
      cart.orderType.value = OrderType.dineIn.name;
      cart.table.value = table;
    }
    // Back to the shell, then on to the order to add to, or to the
    // products to start one.
    ShellController.to.navigateToTab(tab != null ? 2 : 1);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final cart = Get.find<CartController>();
    final settings = Get.find<SettingsController>();

    return Scaffold(
      appBar: AppBar(title: const Text('Tables')),
      body: Obx(() {
        final count = settings.settings.value.tableCount;
        cart.heldCarts.length;
        if (count == 0) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.xl),
              child: Text(
                'No tables yet. Add them in More → Orders & tables.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: cs.onSurfaceVariant,
                ),
              ),
            ),
          );
        }
        final open = cart.heldCarts.where((c) => c.table.isNotEmpty).length;
        return ListView(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            AppSpacing.sm,
            AppSpacing.lg,
            AppSpacing.xxl,
          ),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.xs,
                0,
                AppSpacing.xs,
                AppSpacing.md,
              ),
              child: Text(
                open == 0
                    ? 'All $count tables are free. Tap one to start an order.'
                    : '$open of $count tables have an open tab.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: cs.onSurfaceVariant,
                ),
              ),
            ),
            GridView.extent(
              maxCrossAxisExtent: 170,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: AppSpacing.md,
              crossAxisSpacing: AppSpacing.md,
              childAspectRatio: 0.95,
              children: [
                for (final t in tableNames(count))
                  _TableTile(
                    name: t,
                    tab: cart.tabOn(t),
                    current: cart.table.value == t,
                    onTap: () => _open(t),
                  ),
              ],
            ),
          ],
        );
      }),
    );
  }
}

class _TableTile extends StatelessWidget {
  const _TableTile({
    required this.name,
    required this.tab,
    required this.current,
    required this.onTap,
  });

  final String name;
  final HeldCartModel? tab;
  final bool current;
  final VoidCallback onTap;

  static String _since(DateTime t) {
    final m = DateTime.now().difference(t).inMinutes;
    if (m < 1) return 'now';
    if (m < 60) return '${m}m';
    return '${m ~/ 60}h ${m % 60}m';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final t = tab;
    final busy = t != null;
    return Material(
      color: busy ? cs.secondary : cs.surfaceContainerLowest,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
        side: BorderSide(
          color: current
              ? cs.primary
              : busy
              ? cs.secondary
              : cs.outlineVariant,
          width: current ? 2 : 1,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                name,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                  color: busy ? cs.onSecondary : cs.onSurface,
                ),
              ),
              const Spacer(),
              if (t != null) ...[
                Text(
                  Formatters.currency(t.totalAmount),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: cs.onSecondary,
                    fontFeatures: AppText.tabular,
                  ),
                ),
                Text(
                  '${t.totalItems} items · ${_since(t.heldAt)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: cs.onSecondary.withValues(alpha: 0.75),
                  ),
                ),
              ] else
                Text(
                  current ? 'This order' : 'Free',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: cs.onSurfaceVariant,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Picks the table for the order in the cart. Tables with someone else's
/// tab can't be picked.
Future<void> showTablePicker(BuildContext context) {
  final cart = Get.find<CartController>();
  final count = Get.find<SettingsController>().settings.value.tableCount;
  return showModalBottomSheet(
    context: context,
    useSafeArea: true,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (ctx) {
      final theme = Theme.of(ctx);
      final cs = theme.colorScheme;
      return Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.xl,
          0,
          AppSpacing.xl,
          AppSpacing.xl,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Which table?', style: theme.textTheme.titleLarge),
            const SizedBox(height: AppSpacing.lg),
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              children: [
                for (final t in tableNames(count))
                  Builder(
                    builder: (_) {
                      final taken = cart.tabOn(t) != null;
                      final picked = cart.table.value == t;
                      return ChoiceChip(
                        label: Text(taken ? '$t · open' : t),
                        selected: picked,
                        onSelected: taken
                            ? null
                            : (_) {
                                cart.table.value = t;
                                cart.orderType.value = OrderType.dineIn.name;
                                Navigator.of(ctx).pop();
                              },
                        showCheckmark: false,
                        selectedColor: cs.secondary,
                        labelStyle: TextStyle(
                          color: picked ? cs.onSecondary : cs.onSurface,
                        ),
                        side: BorderSide(
                          color: picked ? cs.secondary : cs.outlineVariant,
                        ),
                      );
                    },
                  ),
              ],
            ),
            if (cart.table.value.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.lg),
              TextButton(
                onPressed: () {
                  cart.table.value = '';
                  Navigator.of(ctx).pop();
                },
                child: const Text('No table'),
              ),
            ],
          ],
        ),
      );
    },
  );
}

/// Dine-in / Takeaway / Delivery and the table, at the top of the cart.
class CartOrderRow extends StatelessWidget {
  const CartOrderRow({super.key});

  @override
  Widget build(BuildContext context) {
    final cart = Get.find<CartController>();
    final settings = Get.find<SettingsController>();
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    return Obx(() {
      final s = settings.settings.value;
      final type = cart.orderType.value;
      final table = cart.table.value;
      if (!s.orderTypes && s.tableCount == 0) return const SizedBox.shrink();

      Widget chip(String label, bool on, VoidCallback onTap) => ChoiceChip(
        label: Text(label),
        selected: on,
        onSelected: (_) => onTap(),
        showCheckmark: false,
        selectedColor: cs.secondary,
        labelStyle: TextStyle(color: on ? cs.onSecondary : cs.onSurface),
        side: BorderSide(color: on ? cs.secondary : cs.outlineVariant),
      );

      // Wraps rather than scrolls, so the table chip is never off-screen.
      return Wrap(
        spacing: AppSpacing.sm,
        runSpacing: AppSpacing.sm,
        children: [
          if (s.orderTypes)
            for (final t in OrderType.values)
              chip(t.label, type == t.name, () {
                HapticFeedback.selectionClick();
                cart.orderType.value = t.name;
                if (t != OrderType.dineIn) cart.table.value = '';
              }),
          if (s.tableCount > 0 &&
              (!s.orderTypes || type == OrderType.dineIn.name))
            ActionChip(
              avatar: Icon(
                Icons.table_restaurant_outlined,
                size: 18,
                color: cs.onSurfaceVariant,
              ),
              label: Text(table.isEmpty ? 'Pick table' : table),
              onPressed: () => showTablePicker(context),
            ),
        ],
      );
    });
  }
}
