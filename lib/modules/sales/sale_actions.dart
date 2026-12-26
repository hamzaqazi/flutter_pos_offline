import 'package:ad_shop_pos/app/theme/app_theme.dart';
import 'package:ad_shop_pos/app/utils/formatters.dart';
import 'package:ad_shop_pos/app/widgets/access_guard.dart';
import 'package:ad_shop_pos/app/widgets/app_picker_field.dart';
import 'package:ad_shop_pos/data/models/sale_model.dart';
import 'package:ad_shop_pos/data/services/access.dart';
import 'package:ad_shop_pos/modules/customers/customers_controller.dart';
import 'package:ad_shop_pos/modules/day_closing/day_closings_controller.dart';
import 'package:ad_shop_pos/modules/sales/sales_controller.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

Widget _handle(BuildContext context) => Center(
  child: Container(
    width: 36,
    height: 4,
    decoration: BoxDecoration(
      color: Theme.of(context).colorScheme.outlineVariant,
      borderRadius: BorderRadius.circular(2),
    ),
  ),
);

EdgeInsets _sheetPadding(BuildContext context) => EdgeInsets.fromLTRB(
  AppSpacing.xl,
  AppSpacing.md,
  AppSpacing.xl,
  AppSpacing.xl +
      MediaQuery.of(context).viewInsets.bottom +
      MediaQuery.of(context).viewPadding.bottom,
);

/// Asks why, says what will happen, and voids [sale]. A cashier needs a
/// manager's approval.
Future<void> showVoidSaleSheet(BuildContext context, SaleModel sale) async {
  final why = Get.find<SalesController>().whyCantVoid(sale);
  if (why != null) {
    Get.dialog(
      AlertDialog(
        title: const Text('Can\'t void this sale'),
        content: Text(why),
        actions: [TextButton(onPressed: Get.back, child: const Text('OK'))],
      ),
    );
    return;
  }
  await showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _VoidSheet(sale: sale),
  );
}

class _VoidSheet extends StatefulWidget {
  const _VoidSheet({required this.sale});
  final SaleModel sale;

  @override
  State<_VoidSheet> createState() => _VoidSheetState();
}

class _VoidSheetState extends State<_VoidSheet> {
  static const _reasons = [
    'Rung up twice',
    'Wrong items',
    'Wrong price',
    'Customer cancelled',
  ];
  final _reason = TextEditingController();

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  Future<void> _void() async {
    if (!await ensureAccess(context, Perm.voidSale)) return;
    final ok = Get.find<SalesController>().voidSale(widget.sale, _reason.text);
    if (!mounted) return;
    Navigator.of(context).pop();
    Get.snackbar(
      ok ? 'Sale voided' : 'Could not void',
      ok
          ? '${widget.sale.invoiceNumber} · items are back in stock'
          : 'This sale changed. Try again.',
      snackPosition: SnackPosition.BOTTOM,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final s = widget.sale;
    final units = s.items.fold<int>(0, (a, i) => a + i.quantity);
    final customer = s.hasCustomer
        ? Get.find<CustomersController>().findById(s.customerId)?.name
        : null;
    final dayClosed = Get.find<DayClosingsController>().dayIsClosed(s.date);

    final effects = [
      if (units > 0)
        units == 1
            ? '1 item goes back into stock.'
            : '$units items go back into stock.',
      'It no longer counts in sales, reports, Home or the day\'s drawer.',
      if (s.credit > 0)
        '${Formatters.currency(s.credit)} comes off ${customer ?? 'the customer'}\'s khata.',
      if (s.pointsEarned > 0)
        '${s.pointsEarned} points earned on it are taken back.',
      if (s.pointsRedeemed > 0)
        '${s.pointsRedeemed} points used on it go back to ${customer ?? 'the customer'}.',
      'It stays in the history marked Voided, with your reason.',
    ];

    return Padding(
      padding: _sheetPadding(context),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _handle(context),
            const SizedBox(height: AppSpacing.lg),
            Text(
              'Void ${s.invoiceNumber.isEmpty ? 'this sale' : s.invoiceNumber}?',
              style: theme.textTheme.titleLarge,
            ),
            Text(
              '${Formatters.currency(s.total)} · ${Formatters.dateTime(s.date)}'
              '${customer == null ? '' : ' · $customer'}',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: cs.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            for (final e in effects)
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.xs),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('•  ', style: theme.textTheme.bodyMedium),
                    Expanded(child: Text(e, style: theme.textTheme.bodyMedium)),
                  ],
                ),
              ),
            if (dayClosed)
              Padding(
                padding: const EdgeInsets.only(top: AppSpacing.xs),
                child: Text(
                  'That day is already closed. Its close will show that the '
                  'figures changed; count again there if the cash went back.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: AppColors.warning,
                  ),
                ),
              ),
            const SizedBox(height: AppSpacing.lg),
            TextField(
              controller: _reason,
              textCapitalization: TextCapitalization.sentences,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(labelText: 'Reason'),
            ),
            const SizedBox(height: AppSpacing.sm),
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.xs,
              children: [
                for (final r in _reasons)
                  ActionChip(
                    label: Text(r),
                    onPressed: () => setState(() => _reason.text = r),
                  ),
              ],
            ),
            const SizedBox(height: AppSpacing.xl),
            SizedBox(
              height: 50,
              child: FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.danger,
                ),
                onPressed: _reason.text.trim().isEmpty ? null : _void,
                child: const Text('Void sale'),
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Keep sale'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Changes [sale]'s customer or note. Money, items and stock stay as they
/// are. A cashier needs a manager's approval.
Future<void> showEditSaleSheet(BuildContext context, SaleModel sale) {
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _EditSheet(sale: sale),
  );
}

class _EditSheet extends StatefulWidget {
  const _EditSheet({required this.sale});
  final SaleModel sale;

  @override
  State<_EditSheet> createState() => _EditSheetState();
}

class _EditSheetState extends State<_EditSheet> {
  late String? _customerId = widget.sale.hasCustomer
      ? widget.sale.customerId
      : null;
  late final _note = TextEditingController(text: widget.sale.note);

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  bool get _changed =>
      (_customerId ?? '') != widget.sale.customerId ||
      _note.text.trim() != widget.sale.note;

  Future<void> _save() async {
    if (!await ensureAccess(context, Perm.voidSale)) return;
    final ok = Get.find<SalesController>().editSale(
      widget.sale,
      customerId: _customerId ?? '',
      note: _note.text,
    );
    if (!mounted) return;
    Navigator.of(context).pop();
    Get.snackbar(
      ok ? 'Sale updated' : 'Could not update',
      ok
          ? (widget.sale.invoiceNumber.isEmpty
                ? 'Saved'
                : widget.sale.invoiceNumber)
          : 'This sale can\'t be changed that way.',
      snackPosition: SnackPosition.BOTTOM,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final s = widget.sale;
    final lockedWhy = SalesController.whyCantChangeCustomer(s);
    final customers = Get.find<CustomersController>().customers;

    return Padding(
      padding: _sheetPadding(context),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _handle(context),
            const SizedBox(height: AppSpacing.lg),
            Text(
              'Change ${s.invoiceNumber.isEmpty ? 'sale' : s.invoiceNumber}',
              style: theme.textTheme.titleLarge,
            ),
            Text(
              'The amount, items and stock stay as they are. To change '
              'those, void the sale and sell again.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: cs.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            if (lockedWhy == null)
              AppPickerField<String?>(
                label: 'Customer',
                sheetTitle: 'Choose customer',
                searchHint: 'Search name or phone',
                value: _customerId,
                options: [
                  const AppPickerOption<String?>(null, 'Walk-in customer'),
                  ...customers.map(
                    (c) => AppPickerOption<String?>(
                      c.id,
                      c.name,
                      subtitle: c.phone,
                    ),
                  ),
                ],
                onChanged: (v) => setState(() => _customerId = v),
              )
            else
              Container(
                padding: const EdgeInsets.all(AppSpacing.md),
                decoration: BoxDecoration(
                  color: AppColors.muted,
                  borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                ),
                child: Text(
                  lockedWhy,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: cs.onSurfaceVariant,
                  ),
                ),
              ),
            const SizedBox(height: AppSpacing.md),
            TextField(
              controller: _note,
              textCapitalization: TextCapitalization.sentences,
              minLines: 1,
              maxLines: 3,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(labelText: 'Note'),
            ),
            const SizedBox(height: AppSpacing.xl),
            SizedBox(
              height: 50,
              child: FilledButton(
                onPressed: _changed ? _save : null,
                child: const Text('Save'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
