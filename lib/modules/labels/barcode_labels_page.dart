import 'package:ad_shop_pos/app/theme/app_theme.dart';
import 'package:ad_shop_pos/app/utils/formatters.dart';
import 'package:ad_shop_pos/app/utils/share_helper.dart';
import 'package:ad_shop_pos/app/widgets/app_picker_field.dart';
import 'package:ad_shop_pos/app/widgets/premium_gate.dart';
import 'package:ad_shop_pos/data/models/product_model.dart';
import 'package:ad_shop_pos/data/services/barcode_label_pdf_service.dart';
import 'package:ad_shop_pos/data/services/barcode_labels.dart';
import 'package:ad_shop_pos/data/services/settings_service.dart';
import 'package:ad_shop_pos/modules/products/products_controller.dart';
import 'dart:typed_data';

import 'package:ad_shop_pos/data/services/license_service.dart';
import 'package:flutter/material.dart';
import 'package:pdf/pdf.dart';
import 'package:get/get.dart';
import 'package:hive/hive.dart';
import 'package:printing/printing.dart';

/// Print barcode stickers on A4 label sheets. Products without a barcode
/// get an in-store one when the labels are made, so they scan at checkout.
///
/// Open with `arguments: [productId, …]` to start with those products.
class BarcodeLabelsPage extends StatefulWidget {
  const BarcodeLabelsPage({super.key});

  @override
  State<BarcodeLabelsPage> createState() => _BarcodeLabelsPageState();
}

class _BarcodeLabelsPageState extends State<BarcodeLabelsPage> {
  final _lines = <LabelLine>[];
  late LabelSheet _sheet;
  late bool _showName, _showPrice, _showShop, _showDiscount;
  late bool _showPercentOff, _showSku;
  int _skip = 0;
  bool _busy = false;

  Box get _prefs => Hive.box('settings');
  ProductsController get _products => Get.find<ProductsController>();

  @override
  void initState() {
    super.initState();
    _sheet = LabelSheet.byName(_prefs.get('labels_sheet'));
    _showName = _prefs.get('labels_showName', defaultValue: true);
    _showPrice = _prefs.get('labels_showPrice', defaultValue: true);
    _showShop = _prefs.get('labels_showShop', defaultValue: false);
    _showDiscount = _prefs.get('labels_showDiscount', defaultValue: true);
    _showPercentOff = _prefs.get('labels_showPercentOff', defaultValue: true);
    _showSku = _prefs.get('labels_showSku', defaultValue: false);
    final args = Get.arguments;
    if (args is List) {
      for (final id in args) {
        final p = _products.products.firstWhereOrNull((p) => p.id == id);
        if (p != null) _lines.add(LabelLine(p, BarcodeLabels.defaultCopies(p)));
      }
    }
  }

  int get _labelCount => _lines.fold(0, (a, l) => a + l.copies);

  /// Products with no barcode that aren't on the list yet.
  List<ProductModel> get _notListedWithoutCode => [
    for (final p in _products.products)
      if (!p.hasBarcode && !_lines.any((l) => l.product.id == p.id)) p,
  ];

  int get _discounted => _lines.where((l) => l.product.discount > 0).length;

  int get _newCodes => _lines.where((l) => !l.product.hasBarcode).length;

  void _add(Iterable<ProductModel> products) {
    setState(() {
      for (final p in products) {
        if (_lines.any((l) => l.product.id == p.id)) continue;
        _lines.add(LabelLine(p, BarcodeLabels.defaultCopies(p)));
      }
    });
  }

  Future<void> _pickProducts() async {
    final picked = await showModalBottomSheet<List<ProductModel>>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _ProductPicker(
        products: _products.products.toList(),
        already: {for (final l in _lines) l.product.id},
      ),
    );
    if (picked != null) _add(picked);
  }

  /// Gives products without a barcode their new code, then makes the PDF.
  Future<Uint8List?> _build() async {
    if (_lines.isEmpty) return null;
    final added = _newCodes;
    final now = _products.assignBarcodes([
      for (final l in _lines) l.product.id,
    ]);
    final copies = {for (final l in _lines) l.product.id: l.copies};
    setState(() {
      _lines
        ..clear()
        ..addAll([for (final p in now) LabelLine(p, copies[p.id] ?? 1)]);
    });
    if (added > 0) {
      Get.snackbar(
        added == 1
            ? '1 product got a barcode'
            : '$added products got a barcode',
        'Saved on the product, so the labels scan at checkout.',
        snackPosition: SnackPosition.BOTTOM,
        duration: const Duration(seconds: 3),
      );
    }
    return BarcodeLabelPdfService.generate(
      lines: _lines,
      sheet: _sheet,
      skip: _skip,
      options: LabelOptions(
        showName: _showName,
        showPrice: _showPrice,
        showShop: _showShop,
        showDiscount: _showDiscount,
        showPercentOff: _showPercentOff,
        showSku: _showSku,
        shopName: SettingsService.getSettings().shopName,
      ),
    );
  }

  Future<void> _print({bool share = false}) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final bytes = await _build();
      if (bytes == null) return;
      if (share) {
        await Printing.sharePdf(
          bytes: bytes,
          filename: 'barcode_labels.pdf',
          bounds: shareOrigin(),
        );
      } else {
        // Labels must print at actual size to line up with the stickers.
        await Printing.layoutPdf(
          name: 'Barcode labels',
          format: PdfPageFormat.a4,
          onLayout: (_) async => bytes,
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final labels = _labelCount;
    final sheets = BarcodeLabels.sheetsFor(labels, _sheet, skip: _skip);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Barcode labels'),
        actions: [
          if (_lines.isNotEmpty && LicenseService.isPremium)
            IconButton(
              tooltip: 'Share PDF',
              onPressed: _busy ? null : () => _print(share: true),
              icon: const Icon(Icons.ios_share_rounded),
            ),
        ],
      ),
      body: PremiumGate(
        feature: 'Barcode labels',
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.lg,
                  AppSpacing.sm,
                  AppSpacing.lg,
                  AppSpacing.xl,
                ),
                children: [
                  _Header(
                    'Products',
                    trailing: labels == 0
                        ? null
                        : '$labels label${labels == 1 ? '' : 's'}',
                  ),
                  Card(
                    clipBehavior: Clip.antiAlias,
                    child: Column(
                      children: [
                        for (var i = 0; i < _lines.length; i++) ...[
                          if (i > 0)
                            const Divider(
                              height: 0.5,
                              thickness: 0.5,
                              indent: 16,
                            ),
                          _LineRow(
                            line: _lines[i],
                            onChanged: (n) => setState(() {
                              if (n <= 0) {
                                _lines.removeAt(i);
                              } else {
                                _lines[i].copies = n;
                              }
                            }),
                          ),
                        ],
                        if (_lines.isNotEmpty)
                          const Divider(height: 0.5, thickness: 0.5),
                        ListTile(
                          leading: Icon(Icons.add_rounded, color: cs.secondary),
                          title: const Text('Add products'),
                          onTap: _pickProducts,
                        ),
                      ],
                    ),
                  ),
                  if (_notListedWithoutCode.isNotEmpty)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton(
                        onPressed: () => _add(_notListedWithoutCode),
                        child: Text(
                          _notListedWithoutCode.length == 1
                              ? 'Add 1 more without a barcode'
                              : 'Add all ${_notListedWithoutCode.length} without a barcode',
                        ),
                      ),
                    ),
                  if (_newCodes > 0)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(4, 4, 4, 0),
                      child: Text(
                        _newCodes == 1
                            ? '1 product has no barcode. It gets one of its own '
                                  'when you print, saved on the product.'
                            : '$_newCodes products have no barcode. Each gets '
                                  'one of its own when you print, saved on the '
                                  'product.',
                        style: theme.textTheme.bodySmall,
                      ),
                    ),

                  const _Header('Sticker sheet'),
                  AppPickerField<LabelSheet>(
                    label: 'A4 label sheet',
                    value: _sheet,
                    options: [
                      for (final s in LabelSheet.values)
                        AppPickerOption(s, s.label, subtitle: s.detail),
                    ],
                    onChanged: (s) => setState(() {
                      _sheet = s;
                      _skip = _skip.clamp(0, s.perSheet - 1);
                      _prefs.put('labels_sheet', s.name);
                    }),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(
                        AppSpacing.lg,
                        AppSpacing.sm,
                        AppSpacing.sm,
                        AppSpacing.sm,
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Start at label ${_skip + 1}',
                                  style: theme.textTheme.bodyLarge,
                                ),
                                Text(
                                  'Skip stickers already used on the sheet',
                                  style: theme.textTheme.bodySmall,
                                ),
                              ],
                            ),
                          ),
                          _Stepper(
                            value: _skip + 1,
                            min: 1,
                            max: _sheet.perSheet,
                            onChanged: (v) => setState(() => _skip = v - 1),
                          ),
                        ],
                      ),
                    ),
                  ),

                  const _Header('On each label'),
                  Card(
                    clipBehavior: Clip.antiAlias,
                    child: Column(
                      children: [
                        _Toggle('Product name', _showName, (v) {
                          setState(() => _showName = v);
                          _prefs.put('labels_showName', v);
                        }),
                        const Divider(height: 0.5, thickness: 0.5, indent: 16),
                        _Toggle('Price', _showPrice, (v) {
                          setState(() => _showPrice = v);
                          _prefs.put('labels_showPrice', v);
                        }),
                        const Divider(height: 0.5, thickness: 0.5, indent: 16),
                        _Toggle(
                          'Discount (was / now)',
                          _showDiscount && _showPrice,
                          _showPrice
                              ? (v) {
                                  setState(() => _showDiscount = v);
                                  _prefs.put('labels_showDiscount', v);
                                }
                              : null,
                          subtitle: !_showPrice
                              ? 'Turn on Price to show discounts'
                              : _discounted == 0
                              ? 'Old price crossed out on discounted products'
                              : _discounted == 1
                              ? '1 product here is on discount'
                              : '$_discounted products here are on discount',
                        ),
                        const Divider(height: 0.5, thickness: 0.5, indent: 16),
                        _Toggle(
                          'Percent off tag',
                          _showPercentOff,
                          (v) {
                            setState(() => _showPercentOff = v);
                            _prefs.put('labels_showPercentOff', v);
                          },
                          subtitle: 'A "20% OFF" tag on discounted products',
                        ),
                        const Divider(height: 0.5, thickness: 0.5, indent: 16),
                        _Toggle('SKU', _showSku, (v) {
                          setState(() => _showSku = v);
                          _prefs.put('labels_showSku', v);
                        }),
                        const Divider(height: 0.5, thickness: 0.5, indent: 16),
                        _Toggle(
                          'Shop name',
                          _showShop,
                          (v) {
                            setState(() => _showShop = v);
                            _prefs.put('labels_showShop', v);
                          },
                          subtitle: _sheet.roomy
                              ? null
                              : 'No room on this sheet size',
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(4, AppSpacing.md, 4, 0),
                    child: Text(
                      'Print at 100% (actual size), not "fit to page", so the '
                      'labels line up with the stickers. Try one sheet on plain '
                      'paper first.',
                      style: theme.textTheme.bodySmall,
                    ),
                  ),
                ],
              ),
            ),
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.lg,
                  AppSpacing.sm,
                  AppSpacing.lg,
                  AppSpacing.md,
                ),
                child: SizedBox(
                  width: double.infinity,
                  height: 50,
                  child: FilledButton(
                    onPressed: labels == 0 || _busy ? null : () => _print(),
                    child: Text(
                      labels == 0
                          ? 'Print labels'
                          : 'Print $labels label${labels == 1 ? '' : 's'} · '
                                '$sheets sheet${sheets == 1 ? '' : 's'}',
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header(this.text, {this.trailing});
  final String text;
  final String? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style = theme.textTheme.labelLarge?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, AppSpacing.lg, 4, AppSpacing.sm),
      child: Row(
        children: [
          Expanded(child: Text(text, style: style)),
          if (trailing != null) Text(trailing!, style: style),
        ],
      ),
    );
  }
}

class _LineRow extends StatelessWidget {
  const _LineRow({required this.line, required this.onChanged});
  final LabelLine line;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = line.product;
    final code = p.hasBarcode ? p.barcode : 'Gets a barcode';
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.sm,
        AppSpacing.sm,
        AppSpacing.sm,
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  p.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyLarge,
                ),
                Text(
                  '${Formatters.currency(p.discountedPrice)} · $code',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontFeatures: AppText.tabular,
                  ),
                ),
              ],
            ),
          ),
          _Stepper(
            value: line.copies,
            min: 0,
            max: 999,
            onChanged: onChanged,
            removeAtMin: true,
          ),
        ],
      ),
    );
  }
}

class _Stepper extends StatelessWidget {
  const _Stepper({
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
    this.removeAtMin = false,
  });
  final int value;
  final int min;
  final int max;
  final ValueChanged<int> onChanged;

  /// Show a remove icon in place of minus when the next step removes.
  final bool removeAtMin;

  Future<void> _type(BuildContext context) async {
    final ctl = TextEditingController(text: '$value');
    final v = await showDialog<int>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('How many?'),
        content: TextField(
          controller: ctl,
          autofocus: true,
          keyboardType: TextInputType.number,
          onSubmitted: (t) => Navigator.pop(ctx, int.tryParse(t)),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, int.tryParse(ctl.text)),
            child: const Text('OK'),
          ),
        ],
      ),
    );
    if (v != null) onChanged(v.clamp(min, max));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final removes = removeAtMin && value - 1 <= min;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          visualDensity: VisualDensity.compact,
          tooltip: removes ? 'Remove' : 'Fewer',
          onPressed: value > min ? () => onChanged(value - 1) : null,
          icon: Icon(
            removes ? Icons.delete_outline_rounded : Icons.remove_rounded,
            size: 20,
            color: AppColors.textTertiary,
          ),
        ),
        InkWell(
          onTap: () => _type(context),
          borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 36),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Text(
                '$value',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyLarge?.copyWith(
                  fontFeatures: AppText.tabular,
                ),
              ),
            ),
          ),
        ),
        IconButton(
          visualDensity: VisualDensity.compact,
          tooltip: 'More',
          onPressed: value < max ? () => onChanged(value + 1) : null,
          icon: Icon(
            Icons.add_rounded,
            size: 20,
            color: AppColors.textTertiary,
          ),
        ),
      ],
    );
  }
}

class _Toggle extends StatelessWidget {
  const _Toggle(this.title, this.value, this.onChanged, {this.subtitle});
  final String title;
  final bool value;
  final ValueChanged<bool>? onChanged;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SwitchListTile.adaptive(
      value: value,
      onChanged: onChanged,
      title: Text(title, style: theme.textTheme.bodyLarge),
      subtitle: subtitle == null
          ? null
          : Text(subtitle!, style: theme.textTheme.bodySmall),
    );
  }
}

/// Search the products and tick the ones to add.
class _ProductPicker extends StatefulWidget {
  const _ProductPicker({required this.products, required this.already});
  final List<ProductModel> products;
  final Set<String> already;

  @override
  State<_ProductPicker> createState() => _ProductPickerState();
}

class _ProductPickerState extends State<_ProductPicker> {
  final _picked = <String>{};
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final q = _query.trim().toLowerCase();
    final list =
        widget.products
            .where(
              (p) =>
                  q.isEmpty ||
                  p.name.toLowerCase().contains(q) ||
                  p.sku.toLowerCase().contains(q) ||
                  p.barcode.contains(q),
            )
            .toList()
          ..sort(
            (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
          );

    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.lg,
              AppSpacing.lg,
              AppSpacing.sm,
              AppSpacing.sm,
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'Add products',
                    style: theme.textTheme.titleLarge,
                  ),
                ),
                TextButton(
                  onPressed: _picked.isEmpty
                      ? null
                      : () => Navigator.pop(context, [
                          for (final p in widget.products)
                            if (_picked.contains(p.id)) p,
                        ]),
                  child: Text(
                    _picked.isEmpty ? 'Add' : 'Add ${_picked.length}',
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
            child: TextField(
              autofocus: false,
              onChanged: (v) => setState(() => _query = v),
              decoration: const InputDecoration(
                hintText: 'Search name, SKU or barcode',
                prefixIcon: Icon(Icons.search_rounded),
                isDense: true,
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          Expanded(
            child: ListView.separated(
              itemCount: list.length,
              separatorBuilder: (_, _) =>
                  const Divider(height: 0.5, thickness: 0.5, indent: 16),
              itemBuilder: (_, i) {
                final p = list[i];
                final added = widget.already.contains(p.id);
                return CheckboxListTile.adaptive(
                  value: added || _picked.contains(p.id),
                  onChanged: added
                      ? null
                      : (v) => setState(
                          () => v == true
                              ? _picked.add(p.id)
                              : _picked.remove(p.id),
                        ),
                  title: Text(
                    p.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: Text(
                    [
                      Formatters.currency(p.discountedPrice),
                      p.hasBarcode ? p.barcode : 'No barcode',
                      if (added) 'Added',
                    ].join(' · '),
                    style: theme.textTheme.bodySmall,
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
