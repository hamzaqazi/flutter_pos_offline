import 'package:ad_shop_pos/modules/suppliers/suppliers_controller.dart';
import 'package:ad_shop_pos/app/routes/app_routes.dart';
import 'package:ad_shop_pos/app/theme/app_theme.dart';
import 'package:ad_shop_pos/app/utils/formatters.dart';
import 'package:ad_shop_pos/app/utils/share_helper.dart';
import 'package:ad_shop_pos/data/models/day_close_model.dart';
import 'package:ad_shop_pos/data/models/payment_model.dart';
import 'package:ad_shop_pos/data/models/shift_model.dart';
import 'package:ad_shop_pos/data/services/day_close_pdf_service.dart';
import 'package:ad_shop_pos/data/services/day_closing.dart';
import 'package:ad_shop_pos/data/services/shifts.dart';
import 'package:ad_shop_pos/modules/customers/customers_controller.dart';
import 'package:ad_shop_pos/modules/day_closing/day_closings_controller.dart';
import 'package:ad_shop_pos/modules/expenses/expenses_controller.dart';
import 'package:ad_shop_pos/modules/returns/returns_controller.dart';
import 'package:ad_shop_pos/modules/sales/sales_controller.dart';
import 'package:ad_shop_pos/modules/staff/shift_sheet.dart';
import 'package:ad_shop_pos/modules/staff/shifts_controller.dart';
import 'package:ad_shop_pos/modules/staff/staff_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:printing/printing.dart';

const _weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

/// "Today", "Yesterday" or "Mon, 23 Dec 2026".
String dayLabel(DateTime day, {DateTime? now}) {
  final today = DateUtils.dateOnly(now ?? DateTime.now());
  final d = DateUtils.dateOnly(day);
  if (d == today) return 'Today';
  if (d == today.subtract(const Duration(days: 1))) return 'Yesterday';
  return '${_weekdays[d.weekday - 1]}, ${Formatters.dateShort(d)}';
}

/// The name to show for a person id: 'Owner', a staff member's name, the
/// name they clocked in under if they were removed since, or 'Removed staff'.
String personName(String id) {
  if (id == 'owner') return 'Owner';
  final s = Get.isRegistered<StaffController>()
      ? Get.find<StaffController>().findById(id)
      : null;
  if (s != null) return s.name;
  if (Get.isRegistered<ShiftsController>()) {
    for (final sh in Get.find<ShiftsController>().shifts.reversed) {
      if (sh.personId == id && sh.name.isNotEmpty) return sh.name;
    }
  }
  return 'Removed staff';
}

/// [day]'s figures from the saved sales, refunds, khata payments and expenses.
DayFigures figuresFor(DateTime day) => DayClosing.figures(
  day,
  sales: Get.find<SalesController>().sales,
  returns: Get.isRegistered<ReturnsController>()
      ? Get.find<ReturnsController>().returns
      : const [],
  payments: Get.find<CustomersController>().payments,
  expenses: Get.isRegistered<ExpensesController>()
      ? Get.find<ExpensesController>().expenses
      : const [],
  supplierPayments: Get.isRegistered<SuppliersController>()
      ? Get.find<SuppliersController>().payments
      : const [],
  nameOf: personName,
);

/// Count the drawer once for the whole day and close it.
///
/// Opens on today, or on the day passed as the route's argument.
class DayClosingPage extends StatefulWidget {
  const DayClosingPage({super.key});

  @override
  State<DayClosingPage> createState() => _DayClosingPageState();
}

class _DayClosingPageState extends State<DayClosingPage> {
  late DateTime _day = DateUtils.dateOnly(
    Get.arguments is DateTime ? Get.arguments as DateTime : DateTime.now(),
  );

  final _counted = TextEditingController();
  final _float = TextEditingController();
  final _note = TextEditingController();

  /// Opening cash typed by hand; null keeps the worked-out amount.
  double? _openingTyped;
  bool _fromDrawer = true;

  /// Counting a day that was already closed, to correct it.
  bool _recounting = false;

  DayClosingsController get _closings => Get.find<DayClosingsController>();

  @override
  void initState() {
    super.initState();
    _resetForm();
  }

  @override
  void dispose() {
    _counted.dispose();
    _float.dispose();
    _note.dispose();
    super.dispose();
  }

  bool get _isToday => _day == DateUtils.dateOnly(DateTime.now());

  void _goTo(DateTime day) {
    setState(() {
      _day = DateUtils.dateOnly(day);
      _recounting = false;
      _resetForm();
    });
  }

  /// Fills the form from [_day]'s close, or empties it for a fresh count.
  void _resetForm() {
    final close = _closings.closeOf(_day);
    _openingTyped = close?.openingCash;
    _fromDrawer = close?.expensesFromDrawer ?? true;
    _counted.text = close == null ? '' : _plain(close.counted);
    _float.text = close == null ? '' : _plain(close.floatLeft);
    _note.text = close?.note ?? '';
  }

  static String _plain(double v) =>
      v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(2);

  static double? _parse(TextEditingController c) {
    final t = c.text.trim();
    return t.isEmpty ? null : double.tryParse(t);
  }

  /// Where the opening cash came from, for the row under it.
  ({double amount, String source}) _opening() {
    if (_openingTyped != null) {
      final saved = _closings.closeOf(_day)?.openingCash;
      return (
        amount: _openingTyped!,
        source: saved == _openingTyped
            ? 'As saved at the earlier close'
            : 'Entered by hand',
      );
    }
    final prev = DayClosing.previousBefore(_day, _closings.closings);
    if (prev != null) {
      return (
        amount: prev.floatLeft,
        source:
            'Left in the drawer at the ${Formatters.dateShort(prev.day)} close',
      );
    }
    final amount = DayClosing.openingFor(
      _day,
      closings: const [],
      shifts: Get.find<ShiftsController>().shifts,
    );
    return (
      amount: amount,
      source: amount > 0
          ? 'Starting cash at the first clock-in'
          : 'Tap to enter the cash the day began with',
    );
  }

  Future<void> _editOpening(double current) async {
    final c = TextEditingController(text: current > 0 ? _plain(current) : '');
    final v = await showDialog<double>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Opening cash'),
        content: TextField(
          controller: c,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: [
            FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
          ],
          decoration: const InputDecoration(
            labelText: 'Cash in the drawer when the day began',
            prefixText: 'Rs ',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(d).pop(),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () =>
                Navigator.of(d).pop(double.tryParse(c.text.trim()) ?? 0),
            child: const Text('Done'),
          ),
        ],
      ),
    );
    c.dispose();
    if (v != null) setState(() => _openingTyped = v);
  }

  void _close(DayFigures f, double opening, double expected) {
    final counted = _parse(_counted);
    if (counted == null) return;
    final float = _parse(_float) ?? 0;
    final close = DayCloseModel(
      id: DayCloseModel.idFor(_day),
      openingCash: opening,
      expensesFromDrawer: _fromDrawer,
      sales: f.sales,
      sold: f.sold,
      onCredit: f.onCredit,
      paymentsReceived: f.paymentsReceived,
      cashRefunds: f.cashRefunds,
      expenses: f.expenses,
      paidToSuppliers: f.paidToSuppliers,
      otherMethods: {
        for (final e in f.otherMethods.entries) e.key.name: e.value,
      },
      nonCashSales: f.nonCashSales,
      nonCashPayments: f.nonCashPayments,
      expected: expected,
      counted: counted,
      floatLeft: float,
      note: _note.text.trim(),
      closedById: currentPersonId(),
      closedBy: currentPersonName(),
      closedAt: DateTime.now(),
    );
    _closings.save(close);
    FocusScope.of(context).unfocus();
    setState(() => _recounting = false);
    Get.snackbar(
      'Day closed',
      '${dayLabel(_day)} · Drawer: '
          '${Shifts.drawerLabel(close.difference, Formatters.currency)}',
      snackPosition: SnackPosition.BOTTOM,
      duration: const Duration(seconds: 3),
    );
  }

  Future<void> _share(BuildContext context, DayCloseModel close) async {
    final bytes = await DayClosePdfService.generate(
      close,
      people: figuresFor(close.day).people,
      shifts: DayClosing.shiftsOn(
        close.day,
        Get.find<ShiftsController>().shifts,
      ),
    );
    await Printing.sharePdf(
      bytes: bytes,
      filename: 'day_close_${close.id}.pdf',
      bounds: shareOrigin(),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      // Rebuild when anything that feeds the figures changes.
      final close = _closings.closeOf(_day);
      final shifts = DayClosing.shiftsOn(
        _day,
        Get.find<ShiftsController>().shifts,
      );
      final f = figuresFor(_day);
      final counting = close == null || _recounting;

      return Scaffold(
        appBar: AppBar(
          title: const Text('Close the day'),
          actions: [
            if (close != null && !_recounting)
              IconButton(
                tooltip: 'Share PDF',
                onPressed: () => _share(context, close),
                icon: const Icon(Icons.ios_share_rounded),
              ),
            IconButton(
              tooltip: 'Past closings',
              onPressed: () async {
                final picked = await Get.toNamed(Routes.dayClosings);
                if (picked is DateTime) _goTo(picked);
              },
              icon: const Icon(Icons.history_rounded),
            ),
          ],
        ),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            AppSpacing.sm,
            AppSpacing.lg,
            AppSpacing.xxl,
          ),
          children: [
            _daySwitcher(context),
            if (counting)
              ..._countingView(context, f, shifts, close)
            else
              ..._closedView(context, close, f),
            ..._shiftsAndPeople(context, shifts, f),
          ],
        ),
      );
    });
  }

  Widget _daySwitcher(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        IconButton(
          tooltip: 'Day before',
          onPressed: () => _goTo(_day.subtract(const Duration(days: 1))),
          icon: const Icon(Icons.chevron_left_rounded),
        ),
        Expanded(
          child: Text(
            dayLabel(_day),
            textAlign: TextAlign.center,
            style: theme.textTheme.titleMedium,
          ),
        ),
        IconButton(
          tooltip: 'Next day',
          onPressed: _isToday
              ? null
              : () => _goTo(DateTime(_day.year, _day.month, _day.day + 1)),
          icon: const Icon(Icons.chevron_right_rounded),
        ),
      ],
    );
  }

  List<Widget> _countingView(
    BuildContext context,
    DayFigures f,
    List<ShiftModel> shifts,
    DayCloseModel? close,
  ) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final opening = _opening();
    final expected = f.expected(
      opening.amount,
      expensesFromDrawer: _fromDrawer,
    );
    final counted = _parse(_counted);
    final float = _parse(_float) ?? 0;
    final floatTooBig = counted != null && float > counted + 0.001;
    final stillOn = shifts.where((s) => s.isOpen).toList();

    return [
      if (stillOn.isNotEmpty && _isToday)
        _Note(
          '${stillOn.map((s) => s.name).join(', ')} '
          '${stillOn.length == 1 ? 'is' : 'are'} still on shift. Sales made '
          'after you close are not in this count, so close once the till '
          'is done for the day.',
          color: AppColors.warning,
        ),
      if (close != null)
        _Note(
          'Counting again replaces the close saved by ${close.closedBy} at '
          '${Shifts.time(close.closedAt)}.',
        ),

      const _Header('Takings'),
      _Group(
        children: [
          _Row('Sales', '${f.sales} · ${Formatters.currency(f.sold)}'),
          if (f.onCredit > 0)
            _Row('On credit', '−${Formatters.currency(f.onCredit)}'),
          if (f.nonCashSales > 0)
            _Row('Paid other ways', '−${Formatters.currency(f.nonCashSales)}'),
          _Row('Cash from sales', Formatters.currency(f.cashFromSales)),
          if (f.cashPaymentsReceived > 0)
            _Row(
              f.nonCashPayments > 0
                  ? 'Khata payments in cash'
                  : 'Khata payments in',
              Formatters.currency(f.cashPaymentsReceived),
            ),
          if (f.cashRefunds > 0)
            _Row('Cash refunds', '−${Formatters.currency(f.cashRefunds)}'),
          _Row('Money in', Formatters.currency(f.moneyIn), bold: true),
        ],
      ),
      ..._otherMethods({
        for (final e in f.otherMethods.entries) e.key.name: e.value,
      }),

      const _Header('Drawer'),
      _Group(
        children: [
          _Row(
            'Opening cash',
            Formatters.currency(opening.amount),
            detail: opening.source,
            tappable: true,
            onTap: () => _editOpening(opening.amount),
          ),
          if (f.expenses > 0)
            SwitchListTile.adaptive(
              value: _fromDrawer,
              onChanged: (v) => setState(() => _fromDrawer = v),
              title: Text(
                'Expenses paid from the drawer',
                style: theme.textTheme.bodyLarge,
              ),
              subtitle: Text(
                '${_fromDrawer ? '−' : ''}${Formatters.currency(f.expenses)}',
                style: theme.textTheme.bodySmall,
              ),
            ),
          if (f.paidToSuppliers > 0)
            _Row(
              'Paid to suppliers',
              '−${Formatters.currency(f.paidToSuppliers)}',
            ),
          _Row('Expected in drawer', Formatters.currency(expected), bold: true),
        ],
      ),

      const _Header('Count'),
      TextField(
        controller: _counted,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
        onChanged: (_) => setState(() {}),
        decoration: const InputDecoration(
          labelText: 'Counted cash in drawer',
          prefixText: 'Rs ',
        ),
      ),
      if (counted != null)
        Padding(
          padding: const EdgeInsets.only(top: AppSpacing.sm, left: 4),
          child: DrawerDifference(difference: counted - expected),
        ),
      const SizedBox(height: AppSpacing.md),
      TextField(
        controller: _float,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
        onChanged: (_) => setState(() {}),
        decoration: InputDecoration(
          labelText: 'Leave in drawer for tomorrow',
          prefixText: 'Rs ',
          helperText: counted == null || floatTooBig
              ? null
              : 'Take out ${Formatters.currency(counted - float)}',
          errorText: floatTooBig ? 'More than was counted' : null,
        ),
      ),
      const SizedBox(height: AppSpacing.md),
      TextField(
        controller: _note,
        textCapitalization: TextCapitalization.sentences,
        maxLines: 2,
        minLines: 1,
        decoration: const InputDecoration(labelText: 'Note (optional)'),
      ),
      const SizedBox(height: AppSpacing.lg),
      SizedBox(
        height: 50,
        child: FilledButton(
          onPressed: counted == null || floatTooBig
              ? null
              : () => _close(f, opening.amount, expected),
          child: Text(close == null ? 'Close the day' : 'Save new count'),
        ),
      ),
      if (_recounting)
        TextButton(
          onPressed: () => setState(() {
            _recounting = false;
            _resetForm();
          }),
          child: const Text('Cancel'),
        ),
      if (counted == null)
        Padding(
          padding: const EdgeInsets.only(top: AppSpacing.sm),
          child: Text(
            'Count the cash in the drawer, then close the day.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(
              color: cs.onSurfaceVariant,
            ),
          ),
        ),
    ];
  }

  List<Widget> _closedView(
    BuildContext context,
    DayCloseModel close,
    DayFigures now,
  ) {
    final theme = Theme.of(context);
    // Sales or refunds entered for the day after it was closed.
    final expectedNow = now.expected(
      close.openingCash,
      expensesFromDrawer: close.expensesFromDrawer,
    );
    final changed = (expectedNow - close.expected).abs() >= 1;

    return [
      const SizedBox(height: AppSpacing.sm),
      Card(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Row(
            children: [
              Icon(
                Icons.lock_outline_rounded,
                size: 20,
                color: AppColors.textSecondary,
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Closed', style: theme.textTheme.titleMedium),
                    Text(
                      'By ${close.closedBy} at ${Shifts.time(close.closedAt)}'
                      '${DateUtils.isSameDay(close.closedAt, close.day) ? '' : ', ${dayLabel(close.closedAt)}'}',
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              DrawerDifference(difference: close.difference),
            ],
          ),
        ),
      ),
      if (changed)
        _Note(
          'Sales or refunds were added for this day after it was closed. '
          'The drawer should now hold ${Formatters.currency(expectedNow)}. '
          'Count again to update the close.',
          color: AppColors.warning,
        ),

      const _Header('Takings'),
      _Group(
        children: [
          _Row('Sales', '${close.sales} · ${Formatters.currency(close.sold)}'),
          if (close.onCredit > 0)
            _Row('On credit', '−${Formatters.currency(close.onCredit)}'),
          if (close.nonCashSales > 0)
            _Row(
              'Paid other ways',
              '−${Formatters.currency(close.nonCashSales)}',
            ),
          if (close.paymentsReceived - close.nonCashPayments > 0.005)
            _Row(
              close.nonCashPayments > 0
                  ? 'Khata payments in cash'
                  : 'Khata payments in',
              Formatters.currency(
                close.paymentsReceived - close.nonCashPayments,
              ),
            ),
          if (close.cashRefunds > 0)
            _Row('Cash refunds', '−${Formatters.currency(close.cashRefunds)}'),
          if (close.expenses > 0)
            _Row(
              close.expensesFromDrawer
                  ? 'Expenses from the drawer'
                  : 'Expenses (not from the drawer)',
              '${close.expensesFromDrawer ? '−' : ''}'
              '${Formatters.currency(close.expenses)}',
            ),
          if (close.paidToSuppliers > 0)
            _Row(
              'Paid to suppliers',
              '−${Formatters.currency(close.paidToSuppliers)}',
            ),
        ],
      ),
      ..._otherMethods(close.otherMethods),

      const _Header('Drawer'),
      _Group(
        children: [
          _Row('Opening cash', Formatters.currency(close.openingCash)),
          _Row('Expected', Formatters.currency(close.expected)),
          _Row('Counted', Formatters.currency(close.counted), bold: true),
          _Row(
            'Difference',
            Shifts.drawerLabel(close.difference, Formatters.currency),
            color: _differenceColor(close.difference),
          ),
          _Row('Left in drawer', Formatters.currency(close.floatLeft)),
          _Row('Taken out', Formatters.currency(close.takenOut)),
        ],
      ),
      if (close.note.isNotEmpty) ...[
        const _Header('Note'),
        _Group(
          children: [
            Padding(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: Text(close.note, style: theme.textTheme.bodyMedium),
            ),
          ],
        ),
      ],
      const SizedBox(height: AppSpacing.lg),
      SizedBox(
        height: 50,
        child: OutlinedButton(
          onPressed: () => setState(() {
            _recounting = true;
            _resetForm();
            // Start from the current figures, not the old count.
            _counted.clear();
          }),
          child: const Text('Count again'),
        ),
      ),
    ];
  }

  List<Widget> _shiftsAndPeople(
    BuildContext context,
    List<ShiftModel> shifts,
    DayFigures f,
  ) {
    final now = DateTime.now();
    final showPeople =
        f.people.length > 1 ||
        (f.people.length == 1 && f.people.first.personId != 'owner');
    return [
      if (showPeople) ...[
        const _Header('By person'),
        _Group(
          children: [
            for (final p in f.people)
              _Row(
                p.name,
                Formatters.currency(p.moneyIn),
                detail: [
                  p.sales == 1 ? '1 sale' : '${p.sales} sales',
                  if (p.paymentsReceived > 0)
                    'khata in ${Formatters.currency(p.paymentsReceived)}',
                  if (p.nonCash > 0)
                    'other ways ${Formatters.currency(p.nonCash)}',
                  if (p.cashRefunds > 0)
                    'refunds ${Formatters.currency(p.cashRefunds)}',
                ].join(' · '),
              ),
          ],
        ),
      ],
      if (shifts.isNotEmpty) ...[
        const _Header('Shifts'),
        _Group(
          children: [
            for (final s in shifts)
              Builder(
                builder: (context) {
                  final end = s.clockOut == null
                      ? 'on shift'
                      : shiftTimeLabel(s.clockOut!, now: now);
                  final diff = s.countedCash == null
                      ? null
                      : s.countedCash! -
                            summaryFor(
                              s,
                              now: now,
                            ).expectedInDrawer(s.openingCash);
                  return _Row(
                    s.name,
                    Shifts.hours(s.length(now)),
                    detail: [
                      '${shiftTimeLabel(s.clockIn, now: now)} – $end',
                      if (diff != null)
                        'Drawer: ${Shifts.drawerLabel(diff, Formatters.currency)}',
                    ].join(' · '),
                    detailColor: diff != null && diff <= -1
                        ? AppColors.danger
                        : null,
                  );
                },
              ),
          ],
        ),
      ],
    ];
  }
}

/// Money taken by card, wallet or bank, method by method, to check against
/// those statements. None of it is in the drawer.
List<Widget> _otherMethods(Map<String, double> byMethod) {
  if (byMethod.isEmpty) return const [];
  return [
    const _Header('Paid other ways'),
    _Group(
      children: [
        for (final e in byMethod.entries)
          _Row(
            PaymentMethod.byName(e.key)?.label ?? e.key,
            Formatters.currency(e.value),
          ),
      ],
    ),
    const _Note(
      'Not in the drawer. Check these against your card, wallet and bank '
      'statements.',
    ),
  ];
}

Color? _differenceColor(double d) => d.abs() < 1
    ? AppColors.success
    : d < 0
    ? AppColors.danger
    : AppColors.warning;

/// "Matches" in green, "Rs 200 short" in red, "Rs 50 over" in amber.
class DrawerDifference extends StatelessWidget {
  const DrawerDifference({super.key, required this.difference});
  final double difference;

  @override
  Widget build(BuildContext context) {
    return Text(
      Shifts.drawerLabel(difference, Formatters.currency),
      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
        color: _differenceColor(difference),
        fontWeight: FontWeight.w600,
      ),
    );
  }
}

class _Note extends StatelessWidget {
  const _Note(this.text, {this.color});
  final String text;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, AppSpacing.md, 4, 0),
      child: Text(
        text,
        style: theme.textTheme.bodySmall?.copyWith(
          color: color ?? theme.colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header(this.title);
  final String title;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.xs,
        AppSpacing.xl,
        AppSpacing.xs,
        AppSpacing.sm,
      ),
      child: Text(title, style: Theme.of(context).textTheme.titleSmall),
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

class _Row extends StatelessWidget {
  const _Row(
    this.label,
    this.value, {
    this.detail,
    this.detailColor,
    this.bold = false,
    this.color,
    this.tappable = false,
    this.onTap,
  });
  final String label;
  final String value;
  final String? detail;
  final Color? detailColor;
  final bool bold;
  final Color? color;
  final bool tappable;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final row = Padding(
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
                Text(label, style: theme.textTheme.bodyLarge),
                if (detail != null && detail!.isNotEmpty)
                  Text(
                    detail!,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: detailColor,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          Text(
            value,
            style: theme.textTheme.bodyLarge?.copyWith(
              fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
              color: color ?? (tappable ? theme.colorScheme.primary : null),
              fontFeatures: AppText.tabular,
            ),
          ),
          if (tappable) ...[
            const SizedBox(width: AppSpacing.xs),
            Icon(
              Icons.chevron_right_rounded,
              size: 20,
              color: AppColors.textTertiary,
            ),
          ],
        ],
      ),
    );
    return onTap == null ? row : InkWell(onTap: onTap, child: row);
  }
}
