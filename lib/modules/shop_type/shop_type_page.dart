import 'package:ad_shop_pos/app/theme/app_theme.dart';
import 'package:ad_shop_pos/data/services/category_service.dart';
import 'package:ad_shop_pos/modules/cart/cart_controller.dart';
import 'package:ad_shop_pos/data/services/shop_profile.dart';
import 'package:ad_shop_pos/modules/onboarding/onboarding_page.dart';
import 'package:ad_shop_pos/modules/products/products_controller.dart';
import 'package:ad_shop_pos/modules/settings/settings_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';

/// "What kind of shop is it?" Asked once on a new install, after the
/// introduction, and open from More → Shop type to change.
class ShopTypePage extends StatefulWidget {
  const ShopTypePage({super.key, this.firstRun = false});

  /// Part of first-run setup: no back button, and it goes on into the app.
  final bool firstRun;

  @override
  State<ShopTypePage> createState() => _ShopTypePageState();
}

class _ShopTypePageState extends State<ShopTypePage> {
  late final SettingsController _settings = Get.find<SettingsController>();
  ShopType? _picked;
  bool _addExamples = false;

  @override
  void initState() {
    super.initState();
    final s = _settings.settings.value;
    _picked = ShopType.chosen(s) ? ShopType.of(s) : null;
  }

  ShopType? get _current {
    final s = _settings.settings.value;
    return ShopType.chosen(s) ? ShopType.of(s) : null;
  }

  ShopTypeChange _plan(ShopType next) => ShopTypeChange.plan(
    current: _settings.settings.value,
    next: next,
    categories: Get.find<CategoryController>().categoryNames,
    products: Get.find<ProductsController>().products,
    addExampleCategories: _addExamples,
  );

  void _apply(ShopType next) {
    final change = _plan(next);
    final cats = Get.find<CategoryController>();
    if (change.replaceCategories) {
      cats.replaceAll(next.categories);
    } else {
      for (final c in change.addCategories) {
        cats.addCategory(c, cats.nextColor);
      }
    }
    _settings.updateSettings(change.settings);
    if (Get.isRegistered<CartController>()) {
      Get.find<CartController>().applyOrderDefaults();
    }
  }

  void _save() {
    final next = _picked;
    if (next == null) return;
    HapticFeedback.selectionClick();
    _apply(next);
    if (widget.firstRun) {
      Get.offAllNamed(OnboardingPage.startRoute());
    } else {
      Get.back();
      Get.snackbar(
        'Set up for ${next.label.toLowerCase()}',
        'Home, new products and receipts now suit your shop.',
        snackPosition: SnackPosition.BOTTOM,
      );
    }
  }

  void _skip() {
    _apply(ShopType.other);
    Get.offAllNamed(OnboardingPage.startRoute());
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: cs.onSurfaceVariant,
    );
    final picked = _picked;
    final changed = picked != null && picked != _current;
    final plan = picked == null ? null : _plan(picked);
    final showExamplesSwitch =
        !widget.firstRun &&
        changed &&
        picked.categories.isNotEmpty &&
        !(plan?.replaceCategories ?? false);

    return PopScope(
      canPop: !widget.firstRun,
      child: Scaffold(
        appBar: AppBar(
          automaticallyImplyLeading: !widget.firstRun,
          title: Text(widget.firstRun ? '' : 'Shop type'),
          actions: [
            if (widget.firstRun)
              TextButton(
                onPressed: _skip,
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.textSecondary,
                ),
                child: const Text('Skip'),
              ),
          ],
        ),
        body: SafeArea(
          child: Column(
            children: [
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.lg,
                    0,
                    AppSpacing.lg,
                    AppSpacing.xl,
                  ),
                  children: [
                    if (widget.firstRun) ...[
                      Text(
                        'What kind of shop is it?',
                        style: theme.textTheme.headlineSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      Text(
                        'We\'ll set up Home, categories and receipts to suit '
                        'it. You can change this any time in More.',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.xl),
                    ] else ...[
                      Padding(
                        padding: const EdgeInsets.fromLTRB(
                          AppSpacing.xs,
                          AppSpacing.sm,
                          AppSpacing.xs,
                          AppSpacing.lg,
                        ),
                        child: Text(
                          'Sets Home\'s shortcuts, whether new products count '
                          'stock, and the receipt\'s closing line. Your '
                          'products, sales and settings stay as they are.',
                          style: muted,
                        ),
                      ),
                    ],
                    Card(
                      clipBehavior: Clip.antiAlias,
                      child: Column(
                        children: [
                          for (final t in ShopType.values) ...[
                            if (t.index > 0)
                              const Divider(
                                height: 0.5,
                                thickness: 0.5,
                                indent: 56,
                              ),
                            _TypeRow(
                              type: t,
                              selected: t == picked,
                              onTap: () => setState(() => _picked = t),
                            ),
                          ],
                        ],
                      ),
                    ),
                    if (picked != null) ...[
                      Padding(
                        padding: const EdgeInsets.fromLTRB(
                          AppSpacing.xs,
                          AppSpacing.md,
                          AppSpacing.xs,
                          0,
                        ),
                        child: Text(_summary(picked, plan!), style: muted),
                      ),
                    ],
                    if (showExamplesSwitch) ...[
                      const SizedBox(height: AppSpacing.lg),
                      Card(
                        clipBehavior: Clip.antiAlias,
                        child: SwitchListTile.adaptive(
                          value: _addExamples,
                          onChanged: (v) => setState(() => _addExamples = v),
                          title: const Text('Add example categories'),
                          subtitle: Text(
                            picked.categories.join(', '),
                            style: muted,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.lg,
                  AppSpacing.sm,
                  AppSpacing.lg,
                  AppSpacing.md,
                ),
                child: SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: widget.firstRun
                        ? (picked == null ? null : _save)
                        : (changed ? _save : null),
                    child: Text(widget.firstRun ? 'Continue' : 'Save'),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// One line on what choosing [t] does.
  String _summary(ShopType t, ShopTypeChange plan) {
    final parts = <String>[
      t.tracksStock
          ? 'New products count stock'
          : 'New products don\'t count stock (switch it on for packaged '
                'items)',
      if (plan.replaceCategories)
        'categories: ${t.categories.join(', ')}'
      else if (plan.addCategories.isNotEmpty)
        'adds ${plan.addCategories.join(', ')}',
      if (plan.settings.receiptFooter != _settings.settings.value.receiptFooter)
        'receipts end "${plan.settings.receiptFooter}"',
    ];
    return '${parts.join('; ')}.';
  }
}

class _TypeRow extends StatelessWidget {
  const _TypeRow({
    required this.type,
    required this.selected,
    required this.onTap,
  });

  final ShopType type;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    return Semantics(
      selected: selected,
      button: true,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.lg,
            vertical: AppSpacing.md,
          ),
          child: Row(
            children: [
              Icon(type.icon, size: 24, color: cs.onSurfaceVariant),
              const SizedBox(width: AppSpacing.lg),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(type.label, style: theme.textTheme.bodyLarge),
                    const SizedBox(height: 1),
                    Text(
                      type.example,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              AnimatedOpacity(
                duration: AppDuration.fast,
                opacity: selected ? 1 : 0,
                child: Icon(Icons.check_rounded, color: cs.secondary),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
