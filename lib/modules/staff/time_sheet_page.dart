import 'package:ad_shop_pos/app/theme/app_theme.dart';
import 'package:ad_shop_pos/app/widgets/access_guard.dart';
import 'package:ad_shop_pos/data/models/shift_model.dart';
import 'package:ad_shop_pos/data/services/access.dart';
import 'package:ad_shop_pos/data/services/shifts.dart';
import 'package:ad_shop_pos/modules/staff/shift_sheet.dart';
import 'package:ad_shop_pos/modules/staff/shifts_controller.dart';
import 'package:ad_shop_pos/app/utils/formatters.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

const _weekdays = [
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday',
];
const _months = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

/// Everyone's clock-in and clock-out times, a week at a time.
class TimeSheetPage extends StatefulWidget {
  const TimeSheetPage({super.key});

  @override
  State<TimeSheetPage> createState() => _TimeSheetPageState();
}

class _TimeSheetPageState extends State<TimeSheetPage> {
  late DateTime _week = Shifts.weekStart(DateTime.now());

  bool get _isThisWeek => _week == Shifts.weekStart(DateTime.now());

  String _weekLabel() {
    if (_isThisWeek) return 'This week';
    final end = _week.add(const Duration(days: 6));
    final a = '${_week.day} ${_months[_week.month - 1]}';
    final b = '${end.day} ${_months[end.month - 1]}';
    return '$a – $b';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ctl = Get.find<ShiftsController>();

    return Scaffold(
      appBar: AppBar(title: const Text('Time sheet')),
      body: Obx(() {
        final now = DateTime.now();
        final week = Shifts.between(
          ctl.shifts,
          _week,
          _week.add(const Duration(days: 7)),
        );
        final onShift = ctl.onShift;
        final totals = Shifts.totals(week, now: now);

        // Shifts grouped by the day they started, newest day first.
        final days = <DateTime, List<ShiftModel>>{};
        for (final s in week) {
          days.putIfAbsent(DateUtils.dateOnly(s.clockIn), () => []).add(s);
        }

        return ListView(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            AppSpacing.sm,
            AppSpacing.lg,
            AppSpacing.xxl,
          ),
          children: [
            // Week switcher
            Row(
              children: [
                IconButton(
                  tooltip: 'Previous week',
                  onPressed: () => setState(
                    () => _week = _week.subtract(const Duration(days: 7)),
                  ),
                  icon: const Icon(Icons.chevron_left_rounded),
                ),
                Expanded(
                  child: Text(
                    _weekLabel(),
                    textAlign: TextAlign.center,
                    style: theme.textTheme.titleMedium,
                  ),
                ),
                IconButton(
                  tooltip: 'Next week',
                  onPressed: _isThisWeek
                      ? null
                      : () => setState(
                          () => _week = _week.add(const Duration(days: 7)),
                        ),
                  icon: const Icon(Icons.chevron_right_rounded),
                ),
              ],
            ),

            if (onShift.isNotEmpty && _isThisWeek) ...[
              const _Header('On shift now'),
              _Group(
                children: [
                  for (final s in onShift)
                    _ShiftRow(shift: s, now: now, showDay: true),
                ],
              ),
            ],

            if (totals.isNotEmpty) ...[
              const _Header('Hours'),
              _Group(
                children: [
                  for (final t in totals)
                    _TotalRow(
                      name: t.name,
                      detail: t.shifts == 1 ? '1 shift' : '${t.shifts} shifts',
                      value: Shifts.hours(t.worked),
                    ),
                ],
              ),
            ],

            for (final e in days.entries) ...[
              _Header(
                _dayLabel(e.key, now),
                trailing: Shifts.hours(
                  e.value.fold(Duration.zero, (a, s) => a + s.length(now)),
                ),
              ),
              _Group(
                children: [
                  for (final s in e.value) _ShiftRow(shift: s, now: now),
                ],
              ),
            ],

            if (week.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: AppSpacing.xxl),
                child: Text(
                  'No shifts this week.\nStaff clock in from the top of Home.',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
          ],
        );
      }),
    );
  }

  String _dayLabel(DateTime day, DateTime now) {
    final today = DateUtils.dateOnly(now);
    if (day == today) return 'Today';
    if (day == today.subtract(const Duration(days: 1))) return 'Yesterday';
    return '${_weekdays[day.weekday - 1]}, ${day.day} ${_months[day.month - 1]}';
  }
}

class _Header extends StatelessWidget {
  const _Header(this.title, {this.trailing});
  final String title;
  final String? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.xs,
        AppSpacing.xl,
        AppSpacing.xs,
        AppSpacing.sm,
      ),
      child: Row(
        children: [
          Expanded(child: Text(title, style: theme.textTheme.titleSmall)),
          if (trailing != null)
            Text(
              trailing!,
              style: theme.textTheme.bodySmall?.copyWith(
                fontFeatures: AppText.tabular,
              ),
            ),
        ],
      ),
    );
  }
}

class _Group extends StatelessWidget {
  const _Group({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0) const Divider(height: 0.5, thickness: 0.5, indent: 16),
            children[i],
          ],
        ],
      ),
    );
  }
}

class _TotalRow extends StatelessWidget {
  const _TotalRow({
    required this.name,
    required this.detail,
    required this.value,
  });
  final String name;
  final String detail;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.lg,
        vertical: AppSpacing.md,
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(name, style: theme.textTheme.bodyLarge),
                Text(detail, style: theme.textTheme.bodySmall),
              ],
            ),
          ),
          Text(
            value,
            style: theme.textTheme.titleMedium?.copyWith(
              fontFeatures: AppText.tabular,
            ),
          ),
        ],
      ),
    );
  }
}

class _ShiftRow extends StatelessWidget {
  const _ShiftRow({
    required this.shift,
    required this.now,
    this.showDay = false,
  });
  final ShiftModel shift;
  final DateTime now;

  /// Say which day it started (for the "On shift now" group).
  final bool showDay;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final start = showDay
        ? shiftTimeLabel(shift.clockIn, now: now)
        : Shifts.time(shift.clockIn);
    final end = shift.clockOut == null ? 'now' : Shifts.time(shift.clockOut!);
    final forgot = shift.isOpen && shift.length(now) > Shifts.forgotAfter;
    // Drawer result when it was counted at clock-out.
    final diff = shift.countedCash == null
        ? null
        : shift.countedCash! -
              summaryFor(shift, now: now).expectedInDrawer(shift.openingCash);
    final short = diff != null && diff <= -1;

    return InkWell(
      onTap: () => _showEditShift(context, shift),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.lg,
          vertical: AppSpacing.md,
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(shift.name, style: theme.textTheme.bodyLarge),
                  Text(
                    [
                      '$start – $end',
                      if (shift.edited) 'edited',
                      if (forgot) 'forgot to clock out?',
                    ].join(' · '),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: forgot ? AppColors.warning : null,
                    ),
                  ),
                  if (diff != null)
                    Text(
                      'Drawer: ${Shifts.drawerLabel(diff, Formatters.currency)}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: short
                            ? AppColors.danger
                            : diff.abs() < 1
                            ? null
                            : AppColors.warning,
                      ),
                    ),
                ],
              ),
            ),
            Text(
              Shifts.hours(shift.length(now)),
              style: theme.textTheme.bodyLarge?.copyWith(
                fontWeight: FontWeight.w600,
                color: shift.isOpen ? cs.primary : null,
                fontFeatures: AppText.tabular,
              ),
            ),
            const SizedBox(width: AppSpacing.xs),
            Icon(
              Icons.chevron_right_rounded,
              size: 20,
              color: AppColors.textTertiary,
            ),
          ],
        ),
      ),
    );
  }
}

/// Correct a shift's times, clock someone out, or delete the shift.
void _showEditShift(BuildContext context, ShiftModel shift) {
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _EditShiftSheet(shift: shift),
  );
}

class _EditShiftSheet extends StatefulWidget {
  const _EditShiftSheet({required this.shift});
  final ShiftModel shift;

  @override
  State<_EditShiftSheet> createState() => _EditShiftSheetState();
}

class _EditShiftSheetState extends State<_EditShiftSheet> {
  late DateTime _in = widget.shift.clockIn;
  late DateTime? _out = widget.shift.clockOut;

  /// The clock-out time for [t] on the clock-in day, or the day after when
  /// it is earlier than clock-in (a shift past midnight).
  DateTime _outFor(TimeOfDay t) {
    var out = DateTime(_in.year, _in.month, _in.day, t.hour, t.minute);
    if (!out.isAfter(_in)) out = out.add(const Duration(days: 1));
    return out;
  }

  Future<void> _pickIn() async {
    final t = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_in),
      helpText: 'Clocked in at',
    );
    if (t == null) return;
    setState(() {
      final length = _out?.difference(_in);
      _in = DateTime(_in.year, _in.month, _in.day, t.hour, t.minute);
      // Keep clock-out on the right side of the new clock-in.
      if (_out != null && !_out!.isAfter(_in)) {
        _out = _outFor(TimeOfDay.fromDateTime(_out!));
      } else if (_out != null &&
          length != null &&
          _out!.difference(_in) > const Duration(hours: 24)) {
        _out = _in.add(length);
      }
    });
  }

  Future<void> _pickOut() async {
    final t = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_out ?? DateTime.now()),
      helpText: 'Clocked out at',
    );
    if (t == null) return;
    setState(() => _out = _outFor(t));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final ctl = Get.find<ShiftsController>();
    final now = DateTime.now();
    final changed =
        _in != widget.shift.clockIn || _out != widget.shift.clockOut;
    final future = _in.isAfter(now) || (_out != null && _out!.isAfter(now));
    final draft = widget.shift.copyWith(
      clockIn: _in,
      clockOut: _out,
      clearClockOut: _out == null,
    );
    final sum = summaryFor(draft, now: now);
    final expected = sum.expectedInDrawer(draft.openingCash);

    Widget timeRow(String label, String value, VoidCallback onTap) => InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.lg,
          vertical: AppSpacing.md,
        ),
        child: Row(
          children: [
            Expanded(child: Text(label, style: theme.textTheme.bodyLarge)),
            Text(
              value,
              style: theme.textTheme.bodyLarge?.copyWith(
                color: cs.primary,
                fontFeatures: AppText.tabular,
              ),
            ),
          ],
        ),
      ),
    );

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
          Text(widget.shift.name, style: theme.textTheme.titleLarge),
          Text(
            Formatters.dateShort(_in),
            style: theme.textTheme.bodyMedium?.copyWith(
              color: cs.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          Container(
            decoration: BoxDecoration(
              color: AppColors.muted,
              borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                timeRow('Clocked in', shiftTimeLabel(_in, now: now), _pickIn),
                Divider(
                  height: 0.5,
                  thickness: 0.5,
                  indent: AppSpacing.lg,
                  color: AppColors.border,
                ),
                timeRow(
                  'Clocked out',
                  _out == null
                      ? 'Still on shift'
                      : shiftTimeLabel(_out!, now: now),
                  _pickOut,
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          ShiftFigures(
            rows: [
              ('Time on shift', Shifts.hours(draft.length(now))),
              ('Sales', '${sum.sales} · ${Formatters.currency(sum.sold)}'),
              ('Money taken', Formatters.currency(sum.moneyIn)),
              if (draft.openingCash != null)
                ('Starting cash', Formatters.currency(draft.openingCash!)),
              ('Expected in drawer', Formatters.currency(expected)),
              if (draft.countedCash != null) ...[
                ('Counted', Formatters.currency(draft.countedCash!)),
                (
                  'Drawer',
                  Shifts.drawerLabel(
                    draft.countedCash! - expected,
                    Formatters.currency,
                  ),
                ),
              ],
            ],
          ),
          if (future)
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.sm),
              child: Text(
                'Times can\'t be in the future.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: AppColors.danger,
                ),
              ),
            ),
          const SizedBox(height: AppSpacing.lg),
          if (widget.shift.isOpen && _out == null)
            SizedBox(
              height: 50,
              child: FilledButton(
                onPressed: () {
                  ctl.updateShift(draft.copyWith(clockOut: DateTime.now()));
                  Navigator.of(context).pop();
                },
                child: const Text('Clock out now'),
              ),
            )
          else
            SizedBox(
              height: 50,
              child: FilledButton(
                onPressed: changed && !future
                    ? () {
                        ctl.updateShift(draft);
                        Navigator.of(context).pop();
                      }
                    : null,
                child: const Text('Save'),
              ),
            ),
          const SizedBox(height: AppSpacing.sm),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: AppColors.danger),
            onPressed: () async {
              if (!await ensureAccess(context, Perm.deleteRecords)) return;
              if (!context.mounted) return;
              final ok = await showDialog<bool>(
                context: context,
                builder: (d) => AlertDialog(
                  title: const Text('Delete this shift?'),
                  content: Text(
                    '${widget.shift.name}\'s shift on '
                    '${Formatters.dateShort(widget.shift.clockIn)} will be '
                    'removed from the time sheet. Sales stay as they are.',
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.of(d).pop(false),
                      child: const Text('Cancel'),
                    ),
                    TextButton(
                      style: TextButton.styleFrom(
                        foregroundColor: AppColors.danger,
                      ),
                      onPressed: () => Navigator.of(d).pop(true),
                      child: const Text('Delete'),
                    ),
                  ],
                ),
              );
              if (ok == true) {
                ctl.deleteShift(widget.shift.id);
                if (context.mounted) Navigator.of(context).pop();
              }
            },
            child: const Text('Delete shift'),
          ),
        ],
      ),
    );
  }
}
