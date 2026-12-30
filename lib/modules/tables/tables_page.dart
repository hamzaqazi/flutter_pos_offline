import 'package:ad_shop_pos/app/shell/shell_controller.dart';
import 'package:ad_shop_pos/app/theme/app_theme.dart';
import 'package:ad_shop_pos/app/utils/formatters.dart';
import 'package:ad_shop_pos/data/models/held_cart_model.dart';
import 'package:ad_shop_pos/data/models/order_type.dart';
import 'package:ad_shop_pos/data/services/order_totals.dart';
import 'package:ad_shop_pos/modules/cart/cart_controller.dart';
import 'package:ad_shop_pos/modules/settings/settings_controller.dart';
import 'package:ad_shop_pos/modules/staff/staff_controller.dart';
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
    // A new table is asked who's serving it, when the shop lists waiters.
    if (tab == null && waiterNames().isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        final context = Get.context;
        if (context == null) return;
        final name = await showWaiterPicker(
          context,
          title: 'Who\'s serving $table?',
        );
        if (name != null) cart.waiter.value = name;
      });
    }
  }

  /// Long-press on an open table: open it, move it, or merge it into
  /// another table's tab.
  static Future<void> _tabActions(BuildContext context, String table) async {
    HapticFeedback.mediumImpact();
    final cart = Get.find<CartController>();
    final tab = cart.tabOn(table);
    if (tab == null) return;
    final others = cart.heldCarts
        .where((c) => c.table.isNotEmpty && c.id != tab.id)
        .length;
    final action = await showModalBottomSheet<String>(
      context: context,
      useSafeArea: true,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              title: Text(table, style: Theme.of(ctx).textTheme.titleLarge),
              subtitle: Text(
                [
                  '${tab.totalItems} items',
                  if (tab.waiter.isNotEmpty) 'Served by ${tab.waiter}',
                ].join(' · '),
              ),
            ),
            ListTile(
              leading: const Icon(Icons.open_in_new),
              title: const Text('Open'),
              onTap: () => Navigator.of(ctx).pop('open'),
            ),
            ListTile(
              leading: const Icon(Icons.swap_horiz),
              title: const Text('Move to another table'),
              subtitle: const Text('The guests changed seats'),
              onTap: () => Navigator.of(ctx).pop('move'),
            ),
            if (others > 0)
              ListTile(
                leading: const Icon(Icons.merge_type),
                title: const Text('Merge into another table'),
                subtitle: const Text('One bill for both tables'),
                onTap: () => Navigator.of(ctx).pop('merge'),
              ),
            const SizedBox(height: AppSpacing.md),
          ],
        ),
      ),
    );
    if (action == null || !context.mounted) return;
    if (action == 'open') {
      _open(table);
      return;
    }
    final count = Get.find<SettingsController>().settings.value.tableCount;
    final moving = action == 'move';
    final target = await _pickTable(
      context,
      title: moving ? 'Move $table to…' : 'Merge $table into…',
      choices: [
        for (final t in tableNames(count))
          if (t != table &&
              (moving
                  ? cart.tabOn(t) == null && cart.table.value != t
                  : cart.tabOn(t) != null))
            t,
      ],
    );
    if (target == null) return;
    final done = moving
        ? cart.moveTab(tab.id, target)
        : cart.mergeTabs(tab.id, target);
    if (!done) return;
    HapticFeedback.mediumImpact();
    Get.snackbar(
      moving ? 'Moved to $target' : 'Merged into $target',
      moving
          ? '$table is free now.'
          : 'One bill on $target. $table is free now.',
      snackPosition: SnackPosition.BOTTOM,
    );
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
                    : '$open of $count tables ${open == 1 ? 'has' : 'have'} an open tab. '
                          'Long-press one to move or merge it.',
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
                    onLongPress: cart.tabOn(t) == null
                        ? null
                        : () => _tabActions(context, t),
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
    this.onLongPress,
  });

  final String name;
  final HeldCartModel? tab;
  final bool current;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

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
        onLongPress: onLongPress,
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
                  // What the table will pay, tax and service charge in.
                  Formatters.currency(
                    OrderTotals.calculate(
                      items: t.items,
                      settings: Get.find<SettingsController>().settings.value,
                      orderType: t.orderType,
                    ).total,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: cs.onSecondary,
                    fontFeatures: AppText.tabular,
                  ),
                ),
                Text(
                  // The waiter, when known, matters more here than the
                  // item count.
                  '${t.waiter.isNotEmpty ? t.waiter : '${t.totalItems} items'}'
                  ' · ${_since(t.heldAt)}',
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
                        onSelected: (_) async {
                          if (taken) {
                            // Joining a table that already has a tab: one
                            // bill, after asking.
                            final ok = await _confirmMerge(ctx, t);
                            if (!ok) return;
                            cart.mergeCartInto(t);
                            if (ctx.mounted) Navigator.of(ctx).pop();
                            return;
                          }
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
      final waiter = cart.waiter.value;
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
          if (table.isNotEmpty)
            ActionChip(
              avatar: Icon(
                Icons.person_outline,
                size: 18,
                color: cs.onSurfaceVariant,
              ),
              label: Text(waiter.isEmpty ? 'Waiter' : waiter),
              onPressed: () async {
                final name = await showWaiterPicker(
                  context,
                  title: 'Who\'s serving $table?',
                  current: waiter,
                );
                if (name != null) cart.waiter.value = name;
              },
            ),
        ],
      );
    });
  }
}

/// The waiters to choose from: the shop's list (More → Orders & tables),
/// then any staff member not already on it.
List<String> waiterNames() {
  final listed = Get.find<SettingsController>().settings.value.waiters;
  final staff = Get.isRegistered<StaffController>()
      ? Get.find<StaffController>().staff.map((m) => m.name.trim())
      : const <String>[];
  final seen = <String>{};
  return [
    for (final n in [...listed, ...staff])
      if (n.isNotEmpty && seen.add(n.toLowerCase())) n,
  ];
}

/// Asks who is serving a table. Returns the name picked, '' for nobody, or
/// null when dismissed. A name typed in is added to the shop's waiter list.
Future<String?> showWaiterPicker(
  BuildContext context, {
  required String title,
  String current = '',
}) {
  return showModalBottomSheet<String>(
    context: context,
    useSafeArea: true,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (ctx) => _WaiterPicker(title: title, current: current),
  );
}

class _WaiterPicker extends StatefulWidget {
  const _WaiterPicker({required this.title, required this.current});
  final String title;
  final String current;

  @override
  State<_WaiterPicker> createState() => _WaiterPickerState();
}

class _WaiterPickerState extends State<_WaiterPicker> {
  final _name = TextEditingController();

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _addTyped() {
    final name = _name.text.trim();
    if (name.isEmpty) return;
    final settings = Get.find<SettingsController>();
    final s = settings.settings.value;
    final known = waiterNames().any(
      (n) => n.toLowerCase() == name.toLowerCase(),
    );
    if (!known) {
      settings.updateSettings(s.copyWith(waiters: [...s.waiters, name]));
    }
    Navigator.of(context).pop(name);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final names = waiterNames();
    return Padding(
      padding: EdgeInsets.fromLTRB(
        AppSpacing.xl,
        0,
        AppSpacing.xl,
        AppSpacing.xl + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(widget.title, style: theme.textTheme.titleLarge),
          const SizedBox(height: AppSpacing.lg),
          if (names.isNotEmpty) ...[
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              children: [
                for (final n in names)
                  ChoiceChip(
                    label: Text(n),
                    selected: n == widget.current,
                    onSelected: (_) {
                      HapticFeedback.selectionClick();
                      Navigator.of(context).pop(n);
                    },
                    showCheckmark: false,
                    selectedColor: cs.secondary,
                    labelStyle: TextStyle(
                      color: n == widget.current
                          ? cs.onSecondary
                          : cs.onSurface,
                    ),
                    side: BorderSide(
                      color: n == widget.current
                          ? cs.secondary
                          : cs.outlineVariant,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: AppSpacing.lg),
          ],
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _name,
                  textCapitalization: TextCapitalization.words,
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => _addTyped(),
                  decoration: InputDecoration(
                    hintText: names.isEmpty ? 'Waiter\'s name' : 'Someone else',
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              FilledButton.tonal(
                onPressed: _addTyped,
                child: const Text('Add'),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          TextButton(
            onPressed: () => Navigator.of(context).pop(''),
            child: Text(widget.current.isEmpty ? 'Skip' : 'No waiter'),
          ),
        ],
      ),
    );
  }
}

/// A sheet of table names to pick one from; null when dismissed.
Future<String?> _pickTable(
  BuildContext context, {
  required String title,
  required List<String> choices,
}) {
  return showModalBottomSheet<String>(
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
            Text(title, style: theme.textTheme.titleLarge),
            const SizedBox(height: AppSpacing.lg),
            if (choices.isEmpty)
              Text(
                'No table to pick.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: cs.onSurfaceVariant,
                ),
              )
            else
              Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.sm,
                children: [
                  for (final t in choices)
                    ActionChip(
                      label: Text(t),
                      onPressed: () => Navigator.of(ctx).pop(t),
                    ),
                ],
              ),
          ],
        ),
      );
    },
  );
}

/// "Add this order to Table 7's bill?" before joining two orders.
Future<bool> _confirmMerge(BuildContext context, String table) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text('Add to $table\'s bill?'),
      content: Text(
        '$table already has an open tab. This order and that tab become '
        'one bill on $table.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(ctx).pop(true),
          child: const Text('Merge'),
        ),
      ],
    ),
  );
  return ok ?? false;
}
