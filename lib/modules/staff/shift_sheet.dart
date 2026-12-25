import 'package:ad_shop_pos/app/theme/app_theme.dart';
import 'package:ad_shop_pos/app/utils/formatters.dart';
import 'package:ad_shop_pos/app/widgets/access_guard.dart';
import 'package:ad_shop_pos/data/models/shift_model.dart';
import 'package:ad_shop_pos/data/services/access.dart';
import 'package:ad_shop_pos/data/services/shifts.dart';
import 'package:ad_shop_pos/modules/customers/customers_controller.dart';
import 'package:ad_shop_pos/modules/sales/sales_controller.dart';
import 'package:ad_shop_pos/modules/staff/shifts_controller.dart';
import 'package:flutter/material.dart';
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

/// Clock in or out, and see this shift's takings, for whoever is signed in.
Future<void> showShiftSheet(BuildContext context) {
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => const _ShiftSheet(),
  );
}

class _ShiftSheet extends StatelessWidget {
  const _ShiftSheet();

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

      return Padding(
        padding: EdgeInsets.fromLTRB(
          AppSpacing.xl,
          AppSpacing.md,
          AppSpacing.xl,
          AppSpacing.xl + MediaQuery.of(context).viewPadding.bottom,
        ),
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
            if (open != null) ...[
              _Takings(shift: open, now: now),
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
            if (others.isNotEmpty) ...[
              Text(
                'Also on shift: ${others.map((s) => '${s.name} (${Shifts.time(s.clockIn)})').join(', ')}',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: cs.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: AppSpacing.lg),
            ],
            SizedBox(
              height: 50,
              child: FilledButton(
                onPressed: () {
                  Navigator.of(context).pop();
                  if (open == null) {
                    shiftsCtl.clockIn(personId, name);
                    Get.snackbar(
                      'Clocked in',
                      '$name · ${Shifts.time(DateTime.now())}',
                      snackPosition: SnackPosition.BOTTOM,
                      duration: const Duration(seconds: 2),
                    );
                  } else {
                    final done = shiftsCtl.clockOut(personId);
                    Get.snackbar(
                      'Clocked out',
                      '$name · ${Shifts.hours(done?.length() ?? Duration.zero)} on shift',
                      snackPosition: SnackPosition.BOTTOM,
                      duration: const Duration(seconds: 2),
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
      );
    });
  }
}

/// What the person took on the shift so far, as a grouped list.
class _Takings extends StatelessWidget {
  const _Takings({required this.shift, required this.now});
  final ShiftModel shift;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final sum = Shifts.summary(
      shift,
      sales: Get.find<SalesController>().sales,
      payments: Get.find<CustomersController>().payments,
      now: now,
    );
    final rows = <(String, String)>[
      ('Time on shift', Shifts.hours(shift.length(now))),
      ('Sales', '${sum.sales} · ${Formatters.currency(sum.sold)}'),
      if (sum.onCredit > 0) ('On credit', Formatters.currency(sum.onCredit)),
      if (sum.paymentsReceived > 0)
        ('Khata payments in', Formatters.currency(sum.paymentsReceived)),
      ('Money taken', Formatters.currency(sum.moneyIn)),
    ];
    return ShiftFigures(rows: rows);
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
