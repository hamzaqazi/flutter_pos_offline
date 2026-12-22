import 'package:ad_shop_pos/app/theme/app_theme.dart';
import 'package:ad_shop_pos/data/models/customer_model.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

import 'customers_controller.dart';

/// Add or edit a customer in a bottom sheet. Saves through
/// [CustomersController] and returns the saved customer (or null if
/// cancelled).
///
/// [quick] is the checkout variant: name + phone only, and if the phone
/// already belongs to a saved customer it offers to use that customer
/// instead of creating a duplicate.
Future<CustomerModel?> showCustomerFormSheet(
  BuildContext context, {
  CustomerModel? existing,
  bool quick = false,
}) {
  return showModalBottomSheet<CustomerModel>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
    ),
    builder: (_) => _CustomerFormSheet(existing: existing, quick: quick),
  );
}

class _CustomerFormSheet extends StatefulWidget {
  const _CustomerFormSheet({this.existing, required this.quick});

  final CustomerModel? existing;
  final bool quick;

  @override
  State<_CustomerFormSheet> createState() => _CustomerFormSheetState();
}

class _CustomerFormSheetState extends State<_CustomerFormSheet> {
  late final _name = TextEditingController(text: widget.existing?.name ?? '');
  late final _phone = TextEditingController(text: widget.existing?.phone ?? '');
  late final _email = TextEditingController(text: widget.existing?.email ?? '');
  late final _address = TextEditingController(
    text: widget.existing?.address ?? '',
  );

  final _controller = Get.find<CustomersController>();
  String? _nameError;
  String? _emailError;
  CustomerModel? _phoneMatch;

  bool get _isEdit => widget.existing != null;

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _email.dispose();
    _address.dispose();
    super.dispose();
  }

  static String _digits(String v) => v.replaceAll(RegExp(r'\D'), '');

  /// Another saved customer with the same phone number, if any.
  CustomerModel? _findPhoneMatch(String phone) {
    final d = _digits(phone);
    if (d.length < 7) return null;
    for (final c in _controller.customers) {
      if (c.id == widget.existing?.id) continue;
      if (_digits(c.phone) == d) return c;
    }
    return null;
  }

  void _save() {
    final name = _name.text.trim();
    final email = _email.text.trim();
    setState(() {
      _nameError = name.isEmpty ? "Enter the customer's name." : null;
      _emailError = email.isNotEmpty && !email.contains('@')
          ? 'Enter a valid email or leave it empty.'
          : null;
    });
    if (_nameError != null || _emailError != null) return;

    final CustomerModel saved;
    if (_isEdit) {
      saved = widget.existing!.copyWith(
        name: name,
        phone: _phone.text.trim(),
        email: email,
        address: _address.text.trim(),
      );
      _controller.updateCustomer(saved);
    } else {
      saved = CustomerModel(
        id: UniqueKey().toString(),
        name: name,
        phone: _phone.text.trim(),
        email: email,
        address: _address.text.trim(),
      );
      _controller.addCustomer(saved);
    }
    Navigator.of(context).pop(saved);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final match = _phoneMatch;

    final title = _isEdit ? 'Edit customer' : 'New customer';
    final String? subtitle = widget.quick
        ? "They'll be saved to Customers and added to this sale."
        : null;
    final saveLabel = _isEdit
        ? 'Save changes'
        : (widget.quick ? 'Add to sale' : 'Add customer');

    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg,
          0,
          AppSpacing.lg,
          AppSpacing.lg,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 36,
                height: 4,
                margin: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
                decoration: BoxDecoration(
                  color: cs.outlineVariant,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              title,
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w700,
                letterSpacing: -0.3,
              ),
            ),
            if (subtitle != null) ...[
              const SizedBox(height: AppSpacing.xs),
              Text(
                subtitle,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
            ],
            const SizedBox(height: AppSpacing.lg),
            TextField(
              controller: _name,
              autofocus: !_isEdit,
              textCapitalization: TextCapitalization.words,
              textInputAction: TextInputAction.next,
              onChanged: (_) {
                if (_nameError != null) setState(() => _nameError = null);
              },
              decoration: InputDecoration(
                labelText: 'Name',
                errorText: _nameError,
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            TextField(
              controller: _phone,
              keyboardType: TextInputType.phone,
              textInputAction: widget.quick
                  ? TextInputAction.done
                  : TextInputAction.next,
              onSubmitted: widget.quick ? (_) => _save() : null,
              onChanged: (v) =>
                  setState(() => _phoneMatch = _findPhoneMatch(v)),
              decoration: const InputDecoration(
                labelText: 'Phone (optional)',
                hintText: '03xx-xxxxxxx',
              ),
            ),
            if (match != null)
              Padding(
                padding: const EdgeInsets.only(top: AppSpacing.sm),
                child: Container(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.md,
                    AppSpacing.xs,
                    AppSpacing.xs,
                    AppSpacing.xs,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.muted,
                    borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Already saved as ${match.name}.',
                          style: theme.textTheme.bodySmall,
                        ),
                      ),
                      if (widget.quick)
                        TextButton(
                          onPressed: () => Navigator.of(context).pop(match),
                          child: Text('Use ${match.name.split(' ').first}'),
                        ),
                    ],
                  ),
                ),
              ),
            if (!widget.quick) ...[
              const SizedBox(height: AppSpacing.md),
              TextField(
                controller: _email,
                keyboardType: TextInputType.emailAddress,
                autocorrect: false,
                textInputAction: TextInputAction.next,
                onChanged: (_) {
                  if (_emailError != null) setState(() => _emailError = null);
                },
                decoration: InputDecoration(
                  labelText: 'Email (optional)',
                  errorText: _emailError,
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              TextField(
                controller: _address,
                textCapitalization: TextCapitalization.sentences,
                minLines: 1,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'Address (optional)',
                ),
              ),
            ] else ...[
              const SizedBox(height: AppSpacing.sm),
              Text(
                'You can add email and address later in Customers.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
            ],
            const SizedBox(height: AppSpacing.xl),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Cancel'),
                  ),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  flex: 2,
                  child: FilledButton(onPressed: _save, child: Text(saveLabel)),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
