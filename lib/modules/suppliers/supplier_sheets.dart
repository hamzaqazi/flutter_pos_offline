import 'package:ad_shop_pos/app/theme/app_theme.dart';
import 'package:ad_shop_pos/app/utils/formatters.dart';
import 'package:ad_shop_pos/data/models/payment_model.dart';
import 'package:ad_shop_pos/data/models/supplier_model.dart';
import 'package:ad_shop_pos/data/services/settings_service.dart';
import 'package:ad_shop_pos/data/services/supplier_ledger.dart';
import 'package:ad_shop_pos/modules/suppliers/suppliers_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';

/// An amount for a text field: no thousands separators, no needless ".00".
String plainAmount(double v) {
  final whole = (v - v.roundToDouble()).abs() < 0.005;
  return whole ? v.toStringAsFixed(0) : v.toStringAsFixed(2);
}

/// The ways of paying the shop has turned on, cash first.
List<PaymentMethod> offeredMethods() {
  final settings = SettingsService.getSettings();
  return [
    PaymentMethod.cash,
    for (final n in settings.paymentMethods) ?PaymentMethod.byName(n),
  ];
}

/// How a supplier was paid: the method, a reference for anything but cash,
/// and for cash whether it came out of the drawer.
class PaidByFields extends StatelessWidget {
  const PaidByFields({
    super.key,
    required this.method,
    required this.onMethod,
    required this.fromDrawer,
    required this.onFromDrawer,
    required this.reference,
  });

  final PaymentMethod method;
  final ValueChanged<PaymentMethod> onMethod;
  final bool fromDrawer;
  final ValueChanged<bool> onFromDrawer;
  final TextEditingController reference;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final offered = offeredMethods();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (offered.length > 1) ...[
          Text('Paid by', style: theme.textTheme.labelLarge),
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: [
              for (final m in offered)
                ChoiceChip(
                  label: Text(m.short),
                  selected: method == m,
                  showCheckmark: false,
                  selectedColor: cs.secondary,
                  labelStyle: TextStyle(
                    color: method == m ? cs.onSecondary : cs.onSurface,
                    fontWeight: FontWeight.w500,
                  ),
                  side: BorderSide(
                    color: method == m ? cs.secondary : cs.outlineVariant,
                  ),
                  onSelected: (_) => onMethod(m),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
        ],
        if (method.isCash)
          SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            value: fromDrawer,
            onChanged: onFromDrawer,
            title: Text(
              'Paid from the drawer',
              style: theme.textTheme.bodyLarge,
            ),
            subtitle: Text(
              fromDrawer
                  ? 'Close the day expects this cash to be gone.'
                  : 'Paid from your own pocket or the bank.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: cs.onSurfaceVariant,
              ),
            ),
          )
        else
          TextField(
            controller: reference,
            decoration: InputDecoration(
              labelText: method == PaymentMethod.card
                  ? 'Card slip or last 4 digits (optional)'
                  : 'Transaction ID (optional)',
            ),
          ),
      ],
    );
  }
}

/// Add or edit a supplier. Returns the saved supplier, or null if cancelled.
Future<SupplierModel?> showSupplierFormSheet(
  BuildContext context, {
  SupplierModel? existing,
}) {
  final controller = Get.find<SuppliersController>();
  final name = TextEditingController(text: existing?.name ?? '');
  final phone = TextEditingController(text: existing?.phone ?? '');
  final company = TextEditingController(text: existing?.company ?? '');
  final note = TextEditingController(text: existing?.note ?? '');
  String? nameError;

  return showModalBottomSheet<SupplierModel>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) {
        final theme = Theme.of(ctx);
        void save() {
          final n = name.text.trim();
          if (n.isEmpty) {
            setState(() => nameError = 'Enter a name');
            return;
          }
          final taken = controller.suppliers.any(
            (s) =>
                s.id != existing?.id &&
                s.name.trim().toLowerCase() == n.toLowerCase(),
          );
          if (taken) {
            setState(() => nameError = 'A supplier with this name exists');
            return;
          }
          final SupplierModel saved;
          if (existing == null) {
            saved = SupplierModel(
              id: DateTime.now().microsecondsSinceEpoch.toString(),
              name: n,
              phone: phone.text.trim(),
              company: company.text.trim(),
              note: note.text.trim(),
            );
            controller.addSupplier(saved);
          } else {
            saved = existing.copyWith(
              name: n,
              phone: phone.text.trim(),
              company: company.text.trim(),
              note: note.text.trim(),
            );
            controller.updateSupplier(saved);
          }
          Navigator.of(ctx).pop(saved);
        }

        return Padding(
          padding: EdgeInsets.fromLTRB(
            AppSpacing.xl,
            0,
            AppSpacing.xl,
            MediaQuery.of(ctx).viewInsets.bottom + AppSpacing.xl,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  existing == null ? 'Add supplier' : 'Edit supplier',
                  style: theme.textTheme.titleLarge,
                ),
                const SizedBox(height: AppSpacing.lg),
                TextField(
                  controller: name,
                  autofocus: existing == null,
                  textCapitalization: TextCapitalization.words,
                  decoration: InputDecoration(
                    labelText: 'Name',
                    errorText: nameError,
                  ),
                  onChanged: (_) {
                    if (nameError != null) setState(() => nameError = null);
                  },
                ),
                const SizedBox(height: AppSpacing.md),
                TextField(
                  controller: phone,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(
                    labelText: 'Phone (optional)',
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                TextField(
                  controller: company,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(
                    labelText: 'Company or distributor (optional)',
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                TextField(
                  controller: note,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(
                    labelText: 'Note (optional)',
                    hintText: 'e.g. delivers on Mondays',
                  ),
                ),
                const SizedBox(height: AppSpacing.xl),
                FilledButton(
                  onPressed: save,
                  child: Text(existing == null ? 'Add supplier' : 'Save'),
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
}

/// Record money paid to [supplier] towards what the shop owes them.
Future<void> showPaySupplierSheet(
  BuildContext context,
  SupplierModel supplier,
) {
  final controller = Get.find<SuppliersController>();
  final owed = controller.balanceOf(supplier.id);
  final amountCtl = TextEditingController(text: plainAmount(owed));
  final noteCtl = TextEditingController();
  final refCtl = TextEditingController();
  final symbol = SettingsService.getSettings().currencySymbol;
  var method = PaymentMethod.cash;
  var fromDrawer = true;

  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) {
        final theme = Theme.of(ctx);
        final cs = theme.colorScheme;
        final amount = double.tryParse(amountCtl.text.trim());
        final tooMuch =
            amount != null && amount > owed + SupplierLedger.epsilon;
        final valid = amount != null && amount > 0 && !tooMuch;
        final left = valid ? owed - amount : owed;
        return Padding(
          padding: EdgeInsets.fromLTRB(
            AppSpacing.xl,
            0,
            AppSpacing.xl,
            MediaQuery.of(ctx).viewInsets.bottom + AppSpacing.xl,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Pay supplier', style: theme.textTheme.titleLarge),
                const SizedBox(height: 2),
                Text(
                  'You owe ${supplier.name} ${Formatters.currency(owed)}',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: cs.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: AppSpacing.lg),
                TextField(
                  controller: amountCtl,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                  ],
                  decoration: InputDecoration(
                    labelText: 'Amount paid',
                    prefixText: '$symbol ',
                    errorText: tooMuch
                        ? 'More than you owe (${Formatters.currency(owed)})'
                        : null,
                  ),
                  onChanged: (_) => setState(() {}),
                ),
                const SizedBox(height: AppSpacing.sm),
                Wrap(
                  spacing: AppSpacing.sm,
                  children: [
                    ActionChip(
                      label: const Text('Full amount'),
                      onPressed: () =>
                          setState(() => amountCtl.text = plainAmount(owed)),
                    ),
                    ActionChip(
                      label: const Text('Half'),
                      onPressed: () => setState(
                        () => amountCtl.text = plainAmount(owed / 2),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.lg),
                PaidByFields(
                  method: method,
                  onMethod: (m) => setState(() => method = m),
                  fromDrawer: fromDrawer,
                  onFromDrawer: (v) => setState(() => fromDrawer = v),
                  reference: refCtl,
                ),
                const SizedBox(height: AppSpacing.md),
                TextField(
                  controller: noteCtl,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(
                    labelText: 'Note (optional)',
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                Text(
                  valid
                      ? (left < SupplierLedger.epsilon
                            ? 'This clears what you owe them.'
                            : 'You will still owe ${Formatters.currency(left)}.')
                      : ' ',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: cs.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: valid
                        ? () {
                            final paid = controller.paySupplier(
                              supplier.id,
                              amount,
                              method: method,
                              reference: refCtl.text,
                              note: noteCtl.text,
                              fromDrawer: fromDrawer,
                            );
                            Navigator.of(ctx).pop();
                            if (paid > 0) {
                              HapticFeedback.lightImpact();
                              Get.snackbar(
                                'Payment recorded',
                                '${Formatters.currency(paid)} to ${supplier.name}'
                                    '${method.isCash ? '' : ' by ${method.label}'}',
                                snackPosition: SnackPosition.BOTTOM,
                              );
                            }
                          }
                        : null,
                    child: const Text('Record payment'),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
}
