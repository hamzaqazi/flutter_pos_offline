import 'package:ad_shop_pos/app/theme/app_theme.dart';
import 'package:ad_shop_pos/app/utils/formatters.dart';
import 'package:ad_shop_pos/app/widgets/access_guard.dart';
import 'package:ad_shop_pos/data/models/shift_model.dart';
import 'package:ad_shop_pos/data/services/access.dart';
import 'package:ad_shop_pos/data/services/shifts.dart';
import 'package:ad_shop_pos/modules/customers/customers_controller.dart';
import 'package:ad_shop_pos/modules/sales/sales_controller.dart';
import 'package:ad_shop_pos/modules/staff/shifts_controller.dart';
import 'package:ad_shop_pos/modules/returns/returns_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';

/// The person signed in now, as a shift's person id.
String currentPersonId() => Access.currentStaff?.id ?? Access.ownerId;

/// Their name, for the time sheet.
String currentPersonName() => Access.currentStaff?.name ?? 'Owner';

/// "9:05 AM" today, "Yesterday 9:05 AM", or "24 Dec, 9:05 AM".
String shiftTimeLabel(DateTime t, {DateTime? now}) {
  final today = DateUtils.dateOnly(now ?? DateTime.now());
  final day = DateUtils.dateOnly(t);
  if (day == today) return Shifts.time(t);
  if (day == today.subtract(const Duration(days: 1))) {
    return 'Yesterday ${Shifts.time(t)}';
  }
  return '${Formatters.dateShort(t).substring(0, 6)}, ${Shifts.time(t)}';
}

/// What [shift]'s person took so far, from the saved sales, khata payments
/// and refunds.
ShiftSummary summaryFor(ShiftModel shift, {DateTime? now}) => Shifts.summary(
  shift,
  sales: Get.find<SalesController>().sales,
  payments: Get.find<CustomersController>().payments,
  returns: Get.isRegistered<ReturnsController>()
      ? Get.find<ReturnsController>().returns
      : const [],
  now: now,
);

/// Clock in or out, and see this shift's takings, for whoever is signed in.
Future<void> showShiftSheet(BuildContext context) {
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => const _ShiftSheet(),
  );
}

class _ShiftSheet extends StatefulWidget {
  const _ShiftSheet();

  @override
  State<_ShiftSheet> createState() => _ShiftSheetState();
}

class _ShiftSheetState extends State<_ShiftSheet> {
  /// Cash in the drawer: at clock-in (starting cash) or at clock-out (count).
  final _cash = TextEditingController();

  @override
  void dispose() {
    _cash.dispose();
    super.dispose();
  }

  /// The amount typed, or null when left empty (it is optional).
  double? get _typed {
    final t = _cash.text.trim();
    return t.isEmpty ? null : double.tryParse(t);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final shiftsCtl = Get.find<ShiftsController>();
    final personId = currentPersonId();
    final name = currentPersonName();

    return Obx(() {
      final open = shiftsCtl.openShiftOf(personId);
      final others = shiftsCtl.onShift
          .where((s) => s.personId != personId)
          .toList();
      final now = DateTime.now();
      final sum = open == null ? null : summaryFor(open, now: now);
      final expected = sum?.expectedInDrawer(open!.openingCash);
      final typed = _typed;

      return Padding(
        padding: EdgeInsets.fromLTRB(
          AppSpacing.xl,
          AppSpacing.md,
          AppSpacing.xl,
          AppSpacing.xl +
              MediaQuery.of(context).viewPadding.bottom +
              MediaQuery.of(context).viewInsets.bottom,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: cs.outlineVariant,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.lg),
              Text(name, style: theme.textTheme.titleLarge),
              Text(
                open == null
                    ? '${Access.role.label} · Not clocked in'
                    : '${Access.role.label} · On shift since '
                          '${shiftTimeLabel(open.clockIn, now: now)}',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: cs.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: AppSpacing.lg),
              if (open != null && sum != null) ...[
                ShiftFigures(
                  rows: [
                    ('Time on shift', Shifts.hours(open.length(now))),
                    (
                      'Sales',
                      '${sum.sales} · ${Formatters.currency(sum.sold)}',
                    ),
                    if (sum.onCredit > 0)
                      ('On credit', Formatters.currency(sum.onCredit)),
                    if (sum.paymentsReceived > 0)
                      (
                        'Khata payments in',
                        Formatters.currency(sum.paymentsReceived),
                      ),
                    if (sum.otherWays > 0)
                      ('Paid other ways', Formatters.currency(sum.otherWays)),
                    if (sum.cashRefunds > 0)
                      (
                        'Cash refunds',
                        '−${Formatters.currency(sum.cashRefunds)}',
                      ),
                    if (open.openingCash != null)
                      ('Starting cash', Formatters.currency(open.openingCash!)),
                    ('Expected in drawer', Formatters.currency(expected!)),
                  ],
                ),
                if (open.length(now) > Shifts.forgotAfter)
                  Padding(
                    padding: const EdgeInsets.only(top: AppSpacing.md),
                    child: Text(
                      'On shift for over ${Shifts.forgotAfter.inHours} hours. '
                      'If you forgot to clock out, clock out now and a '
                      'manager can correct the time in Time sheet.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: AppColors.warning,
                      ),
                    ),
                  ),
                const SizedBox(height: AppSpacing.lg),
              ],
              // Drawer cash: starting cash at clock-in, the count at
              // clock-out. Optional both times.
              TextField(
                controller: _cash,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                ],
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  labelText: open == null
                      ? 'Cash in drawer now (optional)'
                      : 'Counted cash in drawer (optional)',
                  prefixText: 'Rs ',
                ),
              ),
              if (open != null && typed != null && expected != null)
                Padding(
                  padding: const EdgeInsets.only(top: AppSpacing.sm),
                  child: _DrawerDifference(difference: typed - expected),
                ),
              if (open != null && others.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: AppSpacing.sm),
                  child: Text(
                    'Also on shift: ${others.map((s) => '${s.name} (${Shifts.time(s.clockIn)})').join(', ')}. '
                    'The expected amount counts only your own sales, so a '
                    'shared drawer will differ.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: cs.onSurfaceVariant,
                    ),
                  ),
                ),
              if (open == null && others.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: AppSpacing.sm),
                  child: Text(
                    'Also on shift: ${others.map((s) => '${s.name} (${Shifts.time(s.clockIn)})').join(', ')}',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: cs.onSurfaceVariant,
                    ),
                  ),
                ),
              const SizedBox(height: AppSpacing.lg),
              SizedBox(
                height: 50,
                child: FilledButton(
                  onPressed: () {
                    Navigator.of(context).pop();
                    if (open == null) {
                      shiftsCtl.clockIn(personId, name, openingCash: typed);
                      Get.snackbar(
                        'Clocked in',
                        '$name · ${Shifts.time(DateTime.now())}',
                        snackPosition: SnackPosition.BOTTOM,
                        duration: const Duration(seconds: 2),
                      );
                    } else {
                      final done = shiftsCtl.clockOut(
                        personId,
                        countedCash: typed,
                      );
                      final drawer = typed == null || expected == null
                          ? ''
                          : ' · Drawer: ${Shifts.drawerLabel(typed - expected, Formatters.currency)}';
                      Get.snackbar(
                        'Clocked out',
                        '$name · ${Shifts.hours(done?.length() ?? Duration.zero)} on shift$drawer',
                        snackPosition: SnackPosition.BOTTOM,
                        duration: const Duration(seconds: 3),
                      );
                    }
                  },
                  child: Text(open == null ? 'Clock in' : 'Clock out'),
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              TextButton(
                onPressed: () {
                  Navigator.of(context).pop();
                  switchUser();
                },
                child: const Text('Switch user'),
              ),
            ],
          ),
        ),
      );
    });
  }
}

/// "Matches" in green, "Rs 200 short" in red, "Rs 50 over" in amber.
class _DrawerDifference extends StatelessWidget {
  const _DrawerDifference({required this.difference});
  final double difference;

  @override
  Widget build(BuildContext context) {
    final color = difference.abs() < 1
        ? AppColors.success
        : difference < 0
        ? AppColors.danger
        : AppColors.warning;
    return Text(
      Shifts.drawerLabel(difference, Formatters.currency),
      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
        color: color,
        fontWeight: FontWeight.w600,
      ),
    );
  }
}

/// Label-and-figure rows in a grouped card with hairlines.
class ShiftFigures extends StatelessWidget {
  const ShiftFigures({super.key, required this.rows});
  final List<(String, String)> rows;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      decoration: BoxDecoration(
        color: AppColors.muted,
        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
      ),
      child: Column(
        children: [
          for (var i = 0; i < rows.length; i++) ...[
            if (i > 0)
              Divider(
                height: 0.5,
                thickness: 0.5,
                indent: AppSpacing.lg,
                color: AppColors.border,
              ),
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.lg,
                vertical: AppSpacing.md,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(rows[i].$1, style: theme.textTheme.bodyMedium),
                  ),
                  Text(
                    rows[i].$2,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                      fontFeatures: AppText.tabular,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
