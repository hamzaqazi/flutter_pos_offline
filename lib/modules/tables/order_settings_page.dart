import 'package:ad_shop_pos/app/theme/app_theme.dart';
import 'package:ad_shop_pos/data/models/shop_settings_model.dart';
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
    ];
    return parts.isEmpty
        ? 'Tokens, tables and kitchen slips for cafés and food'
        : parts.join(' · ');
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
