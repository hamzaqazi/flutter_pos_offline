import 'package:ad_shop_pos/app/theme/app_theme.dart';
import 'package:ad_shop_pos/data/models/shop_settings_model.dart';
import 'package:ad_shop_pos/data/services/order_totals.dart';
import 'package:ad_shop_pos/data/services/settings_service.dart';
import 'package:ad_shop_pos/modules/cart/cart_controller.dart';
import 'package:ad_shop_pos/modules/settings/settings_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';

/// More → Orders & tables: tokens, dine-in / takeaway, tables and kitchen
/// slips, for cafés and restaurants.
class OrderSettingsPage extends StatelessWidget {
  const OrderSettingsPage({super.key});

  /// Most tables the stepper allows.
  static const maxTables = 60;

  /// One-line summary for the row in More.
  static String summary(ShopSettingsModel s) {
    final parts = [
      if (s.orderTokens) 'Tokens',
      if (s.orderTypes) 'Dine-in / takeaway',
      if (s.tableCount > 0) '${s.tableCount} tables',
      if (s.kitchenSlips) 'Kitchen slips',
      if (s.serviceCharge > 0) serviceLabel(s.serviceCharge),
    ];
    return parts.isEmpty
        ? 'Tokens, tables and kitchen slips for cafés and food'
        : parts.join(' · ');
  }

  static String _pct(double v) =>
      v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(1);

  /// Asks for the service charge percentage; 0 turns it off. Null when
  /// cancelled.
  static Future<double?> _askRate(BuildContext context, double current) {
    final field = TextEditingController(text: current > 0 ? _pct(current) : '');
    return showDialog<double>(
      context: context,
      builder: (ctx) {
        String? error;
        return StatefulBuilder(
          builder: (ctx, setState) {
            void submit() {
              final text = field.text.trim();
              final v = text.isEmpty ? 0.0 : double.tryParse(text);
              if (v == null || v < 0 || v > 30) {
                setState(() => error = 'Enter 0 to 30');
                return;
              }
              Navigator.of(ctx).pop(v);
            }

            return AlertDialog(
              title: const Text('Service charge'),
              content: TextField(
                controller: field,
                autofocus: true,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                onSubmitted: (_) => submit(),
                decoration: InputDecoration(
                  suffixText: '%',
                  hintText: 'e.g. 10',
                  helperText: '0 or empty turns it off',
                  errorText: error,
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(ctx).pop(),
                  child: const Text('Cancel'),
                ),
                FilledButton(onPressed: submit, child: const Text('Save')),
              ],
            );
          },
        );
      },
    );
  }

  /// Asks for a waiter's name. Null when cancelled or left empty.
  static Future<String?> _askName(BuildContext context) {
    final field = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (ctx) {
        void submit() {
          final name = field.text.trim();
          Navigator.of(ctx).pop(name.isEmpty ? null : name);
        }

        return AlertDialog(
          title: const Text('Add waiter'),
          content: TextField(
            controller: field,
            autofocus: true,
            textCapitalization: TextCapitalization.words,
            onSubmitted: (_) => submit(),
            decoration: const InputDecoration(hintText: 'Name'),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(onPressed: submit, child: const Text('Add')),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final controller = Get.find<SettingsController>();
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    Widget header(String text) => Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.xs,
        AppSpacing.lg,
        AppSpacing.xs,
        AppSpacing.sm,
      ),
      child: Text(
        text.toUpperCase(),
        style: theme.textTheme.labelSmall?.copyWith(
          color: cs.onSurfaceVariant,
          letterSpacing: 0.6,
          fontWeight: FontWeight.w600,
        ),
      ),
    );

    Widget group(List<Widget> rows) => Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          for (var i = 0; i < rows.length; i++) ...[
            if (i > 0) const Divider(height: 1, indent: AppSpacing.lg),
            rows[i],
          ],
        ],
      ),
    );

    Widget toggle({
      required String title,
      required String subtitle,
      required bool value,
      required ValueChanged<bool> onChanged,
    }) => SwitchListTile.adaptive(
      title: Text(title),
      subtitle: Text(subtitle),
      value: value,
      onChanged: (on) {
        HapticFeedback.selectionClick();
        onChanged(on);
      },
    );

    return Scaffold(
      appBar: AppBar(title: const Text('Orders & tables')),
      body: SafeArea(
        child: Obx(() {
          final s = controller.settings.value;
          void save(ShopSettingsModel next) {
            controller.updateSettings(next);
            // Keep the cart's order type in step with the switch.
            if (Get.isRegistered<CartController>()) {
              Get.find<CartController>().applyOrderDefaults();
            }
          }

          return ListView(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.lg,
              0,
              AppSpacing.lg,
              AppSpacing.xl,
            ),
            children: [
              header('Counter'),
              group([
                toggle(
                  title: 'Order tokens',
                  subtitle:
                      'Each sale gets a number to call out, from 1 '
                      'each day',
                  value: s.orderTokens,
                  onChanged: (on) => save(s.copyWith(orderTokens: on)),
                ),
                toggle(
                  title: 'Dine-in, takeaway, delivery',
                  subtitle:
                      'Pick the order type in the cart; it prints on '
                      'the receipt',
                  value: s.orderTypes,
                  onChanged: (on) => save(s.copyWith(orderTypes: on)),
                ),
              ]),
              header('Tables'),
              group([
                ListTile(
                  title: const Text('Tables'),
                  subtitle: Text(
                    s.tableCount == 0
                        ? 'Off · turn on to keep open tabs per table'
                        : 'Open a tab per table and charge when they leave',
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: 'Fewer tables',
                        icon: const Icon(Icons.remove),
                        onPressed: s.tableCount == 0
                            ? null
                            : () => save(
                                s.copyWith(tableCount: s.tableCount - 1),
                              ),
                      ),
                      SizedBox(
                        width: 28,
                        child: Text(
                          '${s.tableCount}',
                          textAlign: TextAlign.center,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: 'More tables',
                        icon: const Icon(Icons.add),
                        onPressed: s.tableCount >= maxTables
                            ? null
                            : () => save(
                                s.copyWith(
                                  tableCount: s.tableCount + 1,
                                  // Tables are for eating in.
                                  orderTypes: true,
                                ),
                              ),
                      ),
                    ],
                  ),
                ),
              ]),
              header('Service charge'),
              group([
                ListTile(
                  title: const Text('Service charge'),
                  subtitle: Text(
                    s.serviceCharge > 0
                        ? 'Added to the bill as its own line'
                        : 'Off · a percentage added to the bill',
                  ),
                  trailing: Text(
                    s.serviceCharge > 0 ? '${_pct(s.serviceCharge)}%' : 'Off',
                    style: theme.textTheme.titleMedium?.copyWith(
                      color: s.serviceCharge > 0
                          ? cs.onSurface
                          : cs.onSurfaceVariant,
                    ),
                  ),
                  onTap: () async {
                    final rate = await _askRate(context, s.serviceCharge);
                    if (rate != null) save(s.copyWith(serviceCharge: rate));
                  },
                ),
                if (s.serviceCharge > 0 && s.orderTypes)
                  toggle(
                    title: 'Dine-in only',
                    subtitle:
                        'Takeaway and delivery orders pay no service '
                        'charge',
                    value: s.serviceDineInOnly,
                    onChanged: (on) => save(s.copyWith(serviceDineInOnly: on)),
                  ),
              ]),
              header('Waiters'),
              group([
                for (final w in s.waiters)
                  ListTile(
                    leading: const Icon(Icons.person_outline),
                    title: Text(w),
                    trailing: IconButton(
                      tooltip: 'Remove $w',
                      icon: const Icon(Icons.close),
                      onPressed: () => save(
                        s.copyWith(
                          waiters: [
                            for (final x in s.waiters)
                              if (x != w) x,
                          ],
                        ),
                      ),
                    ),
                  ),
                ListTile(
                  leading: const Icon(Icons.add),
                  title: const Text('Add waiter'),
                  subtitle: s.waiters.isEmpty
                      ? const Text(
                          'A new table asks who\'s serving it, and the name '
                          'goes on the tab and receipt',
                        )
                      : null,
                  onTap: () async {
                    final name = await _askName(context);
                    if (name == null) return;
                    final exists = s.waiters.any(
                      (x) => x.toLowerCase() == name.toLowerCase(),
                    );
                    if (!exists) {
                      save(s.copyWith(waiters: [...s.waiters, name]));
                    }
                  },
                ),
              ]),
              header('Kitchen'),
              group([
                toggle(
                  title: 'Kitchen slips',
                  subtitle:
                      'Print what to make when an order is sent or '
                      'charged; only new items print again',
                  value: s.kitchenSlips,
                  onChanged: (on) => save(s.copyWith(kitchenSlips: on)),
                ),
              ]),
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.xs,
                  AppSpacing.sm,
                  AppSpacing.xs,
                  0,
                ),
                child: Text(
                  SettingsService.getReceiptSettings().hasPrinter
                      ? 'Kitchen slips print on the receipt printer.'
                      : 'Kitchen slips print on the receipt printer. Pair one '
                            'in More → Thermal Printer.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: cs.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          );
        }),
      ),
    );
  }
}
