import 'package:ad_shop_pos/app/theme/app_theme.dart';
import 'package:ad_shop_pos/app/utils/formatters.dart';
import 'package:ad_shop_pos/data/models/payment_model.dart';
import 'package:ad_shop_pos/data/models/product_model.dart';
import 'package:ad_shop_pos/data/services/settings_service.dart';
import 'package:ad_shop_pos/data/services/supplier_ledger.dart';
import 'package:ad_shop_pos/modules/products/products_controller.dart';
import 'package:ad_shop_pos/modules/scanner/barcode_scanner_page.dart';
import 'package:ad_shop_pos/modules/suppliers/supplier_sheets.dart';
import 'package:ad_shop_pos/modules/suppliers/suppliers_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';

/// How much of a purchase was paid when it came in.
enum _Paid { full, part, credit }

/// Record stock bought from a supplier: what came in, what each cost, and
/// how much was paid now. Saving adds the stock, updates each product's
/// cost price and puts anything unpaid on what the shop owes the supplier.
class PurchaseFormPage extends StatefulWidget {
  const PurchaseFormPage({super.key, this.supplierId});

  /// The supplier to buy from, when opened from their page.
  final String? supplierId;

  @override
  State<PurchaseFormPage> createState() => _PurchaseFormPageState();
}

class _LineState {
  _LineState(this.product)
    : qty = TextEditingController(text: '1'),
      cost = TextEditingController(
        text: product.purchasePrice > 0
            ? plainAmount(product.purchasePrice)
            : '',
      );

  final ProductModel product;
  final TextEditingController qty;
  final TextEditingController cost;

  int get quantity => int.tryParse(qty.text.trim()) ?? 0;
  double? get unitCost => double.tryParse(cost.text.trim());
  double get total => quantity * (unitCost ?? 0);
  bool get valid => quantity > 0 && (unitCost ?? 0) > 0;

  void dispose() {
    qty.dispose();
    cost.dispose();
  }
}

class _PurchaseFormPageState extends State<PurchaseFormPage> {
  final _suppliers = Get.find<SuppliersController>();
  final _products = Get.find<ProductsController>();
  late String? _supplierId = widget.supplierId;
  final _lines = <_LineState>[];
  var _paid = _Paid.full;
  final _partCtl = TextEditingController();
  var _method = PaymentMethod.cash;
  var _fromDrawer = true;
  final _refCtl = TextEditingController();
  final _billCtl = TextEditingController();
  final _noteCtl = TextEditingController();
  var _saving = false;

  @override
  void dispose() {
    for (final l in _lines) {
      l.dispose();
    }
    _partCtl.dispose();
    _refCtl.dispose();
    _billCtl.dispose();
    _noteCtl.dispose();
    super.dispose();
  }

  double get _total => _lines.fold(0, (a, l) => a + l.total);

  double get _paidNow => switch (_paid) {
    _Paid.full => _total,
    _Paid.credit => 0,
    _Paid.part => double.tryParse(_partCtl.text.trim()) ?? 0,
  };

  bool get _partTooMuch =>
      _paid == _Paid.part && _paidNow > _total + SupplierLedger.epsilon;

  bool get _canSave =>
      !_saving &&
      _supplierId != null &&
      _lines.isNotEmpty &&
      _lines.every((l) => l.valid) &&
      !_partTooMuch &&
      (_paid != _Paid.part || _paidNow > 0);

  void _add(ProductModel p) {
    final existing = _lines.firstWhereOrNull((l) => l.product.id == p.id);
    setState(() {
      if (existing != null) {
        existing.qty.text = '${existing.quantity + 1}';
      } else {
        _lines.add(_LineState(p));
      }
    });
    HapticFeedback.selectionClick();
  }

  Future<void> _scan() async {
    final code = await BarcodeScannerHelper.scanAndLookupRaw();
    if (code == null || code.isEmpty) return;
    final p = _products.findByBarcodeOrSku(code);
    if (p == null) {
      Get.snackbar(
        'Not found',
        'No product has the code $code. Add it in Products first.',
        snackPosition: SnackPosition.BOTTOM,
      );
      return;
    }
    _add(p);
  }

  Future<void> _pickSupplier() async {
    final picked = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (ctx) => _SupplierPicker(selected: _supplierId),
    );
    if (picked != null) setState(() => _supplierId = picked);
  }

  Future<void> _pickProduct() async {
    final p = await showModalBottomSheet<ProductModel>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (ctx) => const _ProductPicker(),
    );
    if (p != null) _add(p);
  }

  void _save() {
    if (!_canSave) return;
    setState(() => _saving = true);
    final supplier = _suppliers.findById(_supplierId!);
    final purchase = _suppliers.recordPurchase(
      supplierId: _supplierId!,
      lines: [
        for (final l in _lines)
          (product: l.product, quantity: l.quantity, unitCost: l.unitCost!),
      ],
      paidNow: _paidNow,
      method: _method,
      reference: _refCtl.text,
      fromDrawer: _fromDrawer,
      billNumber: _billCtl.text,
      note: _noteCtl.text,
    );
    HapticFeedback.lightImpact();
    Get.back();
    final owed = purchase.total - _paidNow.clamp(0, purchase.total);
    Get.snackbar(
      'Stock added',
      '${purchase.units} ${purchase.units == 1 ? 'unit' : 'units'} from '
          '${supplier?.name ?? 'the supplier'}'
          '${owed > SupplierLedger.epsilon ? ' · ${Formatters.currency(owed)} owed' : ''}',
      snackPosition: SnackPosition.BOTTOM,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final symbol = SettingsService.getSettings().currencySymbol;
    final supplier = _supplierId == null
        ? null
        : _suppliers.findById(_supplierId!);
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: cs.onSurfaceVariant,
    );

    return Scaffold(
      appBar: AppBar(title: const Text('Stock in')),
      body: Column(
        children: [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.lg,
                AppSpacing.sm,
                AppSpacing.lg,
                AppSpacing.xxl,
              ),
              children: [
                // ── Supplier ──
                const _Label('Supplier'),
                Card(
                  margin: EdgeInsets.zero,
                  clipBehavior: Clip.antiAlias,
                  child: ListTile(
                    leading: const Icon(Icons.local_shipping_outlined),
                    title: Text(supplier?.name ?? 'Choose supplier'),
                    subtitle: supplier == null
                        ? null
                        : Text(
                            [
                              if (supplier.company.isNotEmpty) supplier.company,
                              'You owe ${Formatters.currency(_suppliers.balanceOf(supplier.id))}',
                            ].join(' · '),
                          ),
                    trailing: const Icon(Icons.unfold_more_rounded),
                    onTap: _pickSupplier,
                  ),
                ),

                // ── Items ──
                const _Label('What came in'),
                Card(
                  margin: EdgeInsets.zero,
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    children: [
                      for (var i = 0; i < _lines.length; i++) ...[
                        if (i > 0) const Divider(height: 1),
                        _lineTile(_lines[i], symbol, theme, cs),
                      ],
                      if (_lines.isNotEmpty) const Divider(height: 1),
                      Row(
                        children: [
                          Expanded(
                            child: TextButton.icon(
                              onPressed: _pickProduct,
                              icon: const Icon(Icons.add_rounded),
                              label: const Text('Add product'),
                            ),
                          ),
                          Container(
                            width: 1,
                            height: 28,
                            color: cs.outlineVariant,
                          ),
                          Expanded(
                            child: TextButton.icon(
                              onPressed: _scan,
                              icon: const Icon(Icons.qr_code_scanner_rounded),
                              label: const Text('Scan'),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                if (_lines.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.lg,
                      AppSpacing.sm,
                      AppSpacing.lg,
                      0,
                    ),
                    child: Text(
                      'Each product\'s cost price becomes the average of the '
                      'stock you have and what you pay now, so profit stays '
                      'right.',
                      style: muted,
                    ),
                  ),

                // ── Payment ──
                if (_lines.isNotEmpty) ...[
                  const _Label('Payment'),
                  Card(
                    margin: EdgeInsets.zero,
                    child: Padding(
                      padding: const EdgeInsets.all(AppSpacing.lg),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            spacing: AppSpacing.sm,
                            runSpacing: AppSpacing.sm,
                            children: [
                              for (final (v, label) in const [
                                (_Paid.full, 'Paid in full'),
                                (_Paid.part, 'Part paid'),
                                (_Paid.credit, 'On credit'),
                              ])
                                ChoiceChip(
                                  label: Text(label),
                                  selected: _paid == v,
                                  showCheckmark: false,
                                  selectedColor: cs.secondary,
                                  labelStyle: TextStyle(
                                    color: _paid == v
                                        ? cs.onSecondary
                                        : cs.onSurface,
                                    fontWeight: FontWeight.w500,
                                  ),
                                  side: BorderSide(
                                    color: _paid == v
                                        ? cs.secondary
                                        : cs.outlineVariant,
                                  ),
                                  onSelected: (_) => setState(() => _paid = v),
                                ),
                            ],
                          ),
                          if (_paid == _Paid.part) ...[
                            const SizedBox(height: AppSpacing.md),
                            TextField(
                              controller: _partCtl,
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                    decimal: true,
                                  ),
                              inputFormatters: [
                                FilteringTextInputFormatter.allow(
                                  RegExp(r'[0-9.]'),
                                ),
                              ],
                              decoration: InputDecoration(
                                labelText: 'Paid now',
                                prefixText: '$symbol ',
                                errorText: _partTooMuch
                                    ? 'More than the total'
                                    : null,
                              ),
                              onChanged: (_) => setState(() {}),
                            ),
                          ],
                          if (_paid != _Paid.credit) ...[
                            const SizedBox(height: AppSpacing.md),
                            PaidByFields(
                              method: _method,
                              onMethod: (m) => setState(() => _method = m),
                              fromDrawer: _fromDrawer,
                              onFromDrawer: (v) =>
                                  setState(() => _fromDrawer = v),
                              reference: _refCtl,
                            ),
                          ],
                          if (_paid == _Paid.credit)
                            Padding(
                              padding: const EdgeInsets.only(
                                top: AppSpacing.md,
                              ),
                              child: Text(
                                'The whole amount goes on what you owe '
                                '${supplier?.name ?? 'the supplier'}.',
                                style: muted,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),

                  // ── Bill ──
                  const _Label('Bill'),
                  Card(
                    margin: EdgeInsets.zero,
                    child: Padding(
                      padding: const EdgeInsets.all(AppSpacing.lg),
                      child: Column(
                        children: [
                          TextField(
                            controller: _billCtl,
                            decoration: const InputDecoration(
                              labelText: 'Supplier\'s bill number (optional)',
                            ),
                          ),
                          const SizedBox(height: AppSpacing.md),
                          TextField(
                            controller: _noteCtl,
                            textCapitalization: TextCapitalization.sentences,
                            decoration: const InputDecoration(
                              labelText: 'Note (optional)',
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),

          // ── Total and save ──
          SafeArea(
            top: false,
            child: Container(
              decoration: BoxDecoration(
                color: theme.scaffoldBackgroundColor,
                border: Border(top: BorderSide(color: cs.outlineVariant)),
              ),
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.lg,
                AppSpacing.md,
                AppSpacing.lg,
                AppSpacing.md,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          _lines.isEmpty
                              ? 'Total'
                              : 'Total · ${_lines.length} '
                                    '${_lines.length == 1 ? 'product' : 'products'}',
                          style: theme.textTheme.bodyLarge,
                        ),
                      ),
                      Text(
                        Formatters.currency(_total),
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w700,
                          fontFeatures: AppText.tabular,
                        ),
                      ),
                    ],
                  ),
                  if (_lines.isNotEmpty &&
                      _total - _paidNow > SupplierLedger.epsilon &&
                      !_partTooMuch)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text('Owed to supplier', style: muted),
                          ),
                          Text(
                            Formatters.currency(_total - _paidNow),
                            style: muted?.copyWith(
                              color: AppColors.warning,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  const SizedBox(height: AppSpacing.md),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: _canSave ? _save : null,
                      child: Text(
                        _supplierId == null
                            ? 'Choose a supplier'
                            : _lines.isEmpty
                            ? 'Add what came in'
                            : 'Save stock in',
                      ),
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

  Widget _lineTile(
    _LineState l,
    String symbol,
    ThemeData theme,
    ColorScheme cs,
  ) {
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: cs.onSurfaceVariant,
    );
    final p = l.product;
    final newCost = l.valid
        ? SupplierLedger.averageCost(
            stockBefore: p.stock,
            costBefore: p.purchasePrice,
            quantity: l.quantity,
            unitCost: l.unitCost!,
          )
        : null;
    final costChanges =
        newCost != null && (newCost - p.purchasePrice).abs() >= 0.005;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.md,
        AppSpacing.xs,
        AppSpacing.md,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(p.name, style: theme.textTheme.bodyLarge),
                    Text(
                      '${p.stock} in stock · cost '
                      '${p.purchasePrice > 0 ? Formatters.currency(p.purchasePrice) : 'not set'}',
                      style: muted,
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Remove',
                icon: Icon(Icons.close_rounded, color: cs.onSurfaceVariant),
                onPressed: () => setState(() {
                  _lines.remove(l);
                  l.dispose();
                }),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Padding(
            padding: const EdgeInsets.only(right: AppSpacing.md),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 96,
                  child: TextField(
                    controller: l.qty,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: const InputDecoration(labelText: 'Qty'),
                    onChanged: (_) => setState(() {}),
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: TextField(
                    controller: l.cost,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                    ],
                    decoration: InputDecoration(
                      labelText: 'Cost each',
                      prefixText: '$symbol ',
                      errorText: l.cost.text.isNotEmpty && !l.valid
                          ? 'Enter a cost'
                          : null,
                    ),
                    onChanged: (_) => setState(() {}),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          Padding(
            padding: const EdgeInsets.only(right: AppSpacing.md),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    costChanges
                        ? 'Cost price becomes ${Formatters.currency(newCost)}'
                        : ' ',
                    style: muted,
                  ),
                ),
                Text(
                  Formatters.currency(l.total),
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                    fontFeatures: AppText.tabular,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Label extends StatelessWidget {
  const _Label(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.xl,
        AppSpacing.lg,
        AppSpacing.sm,
      ),
      child: Text(
        text,
        style: theme.textTheme.bodySmall?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

/// Pick a supplier, or add one.
class _SupplierPicker extends StatelessWidget {
  const _SupplierPicker({this.selected});
  final String? selected;

  @override
  Widget build(BuildContext context) {
    final controller = Get.find<SuppliersController>();
    final theme = Theme.of(context);
    return Obx(() {
      final list = controller.suppliers.toList()
        ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
      final owed = controller.balances;
      return DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.6,
        maxChildSize: 0.95,
        builder: (ctx, scroll) => ListView(
          controller: scroll,
          padding: const EdgeInsets.only(bottom: AppSpacing.xxl),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.xl,
                0,
                AppSpacing.xl,
                AppSpacing.md,
              ),
              child: Text('Supplier', style: theme.textTheme.titleLarge),
            ),
            for (final s in list)
              ListTile(
                title: Text(s.name),
                subtitle: (owed[s.id] ?? 0) > 0
                    ? Text('You owe ${Formatters.currency(owed[s.id]!)}')
                    : (s.company.isEmpty ? null : Text(s.company)),
                trailing: s.id == selected
                    ? Icon(Icons.check_rounded, color: AppColors.seed)
                    : null,
                onTap: () => Navigator.of(ctx).pop(s.id),
              ),
            ListTile(
              leading: const Icon(Icons.add_rounded),
              title: const Text('Add supplier'),
              onTap: () async {
                final s = await showSupplierFormSheet(ctx);
                if (s != null && ctx.mounted) Navigator.of(ctx).pop(s.id);
              },
            ),
          ],
        ),
      );
    });
  }
}

/// Search and pick a product.
class _ProductPicker extends StatefulWidget {
  const _ProductPicker();

  @override
  State<_ProductPicker> createState() => _ProductPickerState();
}

class _ProductPickerState extends State<_ProductPicker> {
  var _q = '';

  @override
  Widget build(BuildContext context) {
    final products = Get.find<ProductsController>().products;
    final theme = Theme.of(context);
    final q = _q.trim().toLowerCase();
    final list =
        products
            .where(
              (p) =>
                  q.isEmpty ||
                  p.name.toLowerCase().contains(q) ||
                  p.brand.toLowerCase().contains(q) ||
                  p.sku.toLowerCase().contains(q) ||
                  p.barcode.toLowerCase().contains(q),
            )
            .toList()
          // Lowest stock first: what most likely needs buying.
          ..sort((a, b) => a.stock.compareTo(b.stock));
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.85,
      maxChildSize: 0.95,
      builder: (ctx, scroll) => Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.lg,
              0,
              AppSpacing.lg,
              AppSpacing.sm,
            ),
            child: TextField(
              autofocus: true,
              textAlignVertical: TextAlignVertical.center,
              decoration: const InputDecoration(
                hintText: 'Search products',
                prefixIcon: Icon(Icons.search_rounded),
              ),
              onChanged: (v) => setState(() => _q = v),
            ),
          ),
          Expanded(
            child: list.isEmpty
                ? Center(
                    child: Text(
                      'No matching products',
                      style: theme.textTheme.bodyMedium,
                    ),
                  )
                : ListView.separated(
                    controller: scroll,
                    itemCount: list.length,
                    separatorBuilder: (_, _) =>
                        const Divider(height: 1, indent: AppSpacing.lg),
                    itemBuilder: (_, i) {
                      final p = list[i];
                      return ListTile(
                        title: Text(p.name),
                        subtitle: Text(
                          '${p.stock} in stock · cost '
                          '${p.purchasePrice > 0 ? Formatters.currency(p.purchasePrice) : 'not set'}',
                        ),
                        trailing: p.stock <= 0
                            ? Text(
                                'Out',
                                style: TextStyle(color: AppColors.danger),
                              )
                            : null,
                        onTap: () => Navigator.of(ctx).pop(p),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
