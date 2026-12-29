import 'package:ad_shop_pos/app/theme/app_theme.dart';
import 'package:ad_shop_pos/app/utils/formatters.dart';
import 'package:ad_shop_pos/data/models/audit_entry_model.dart';
import 'package:ad_shop_pos/data/services/shifts.dart';
import 'package:ad_shop_pos/modules/audit/audit_log_controller.dart';
import 'package:ad_shop_pos/modules/day_closing/day_closing_page.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// Which entries the filter chips show.
enum AuditFilter {
  all('All'),
  voids('Voids & edits'),
  refunds('Refunds'),
  discounts('Discounts'),
  setup('Settings & backups'),
  suppliers('Stock & suppliers'),
  other('Other');

  const AuditFilter(this.label);
  final String label;

  bool matches(AuditAction a) => switch (this) {
    AuditFilter.all => true,
    AuditFilter.voids =>
      a == AuditAction.saleVoided || a == AuditAction.saleEdited,
    AuditFilter.refunds =>
      a == AuditAction.refund || a == AuditAction.returnDeleted,
    AuditFilter.discounts => a == AuditAction.discount,
    AuditFilter.setup => const {
      AuditAction.backupRestored,
      AuditAction.backupSaved,
      AuditAction.backupUploaded,
      AuditAction.pinOn,
      AuditAction.pinOff,
      AuditAction.pinChanged,
      AuditAction.settingsChanged,
      AuditAction.staffAdded,
      AuditAction.staffChanged,
      AuditAction.staffRemoved,
    }.contains(a),
    AuditFilter.suppliers => const {
      AuditAction.purchaseRecorded,
      AuditAction.purchaseVoided,
      AuditAction.supplierPaid,
      AuditAction.supplierPaymentDeleted,
      AuditAction.supplierDeleted,
    }.contains(a),
    AuditFilter.other =>
      !AuditFilter.voids.matches(a) &&
          !AuditFilter.suppliers.matches(a) &&
          !AuditFilter.refunds.matches(a) &&
          !AuditFilter.discounts.matches(a) &&
          !AuditFilter.setup.matches(a),
  };
}

/// The activity log, newest first and grouped by day. Read only: there is
/// nothing here to edit or delete.
class AuditLogPage extends StatefulWidget {
  const AuditLogPage({super.key});

  @override
  State<AuditLogPage> createState() => _AuditLogPageState();
}

class _AuditLogPageState extends State<AuditLogPage> {
  AuditFilter _filter = AuditFilter.all;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ctl = Get.find<AuditLogController>();
    final cs = theme.colorScheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Activity log')),
      body: Obx(() {
        final all = ctl.entries.toList();
        final list = all.where((e) => _filter.matches(e.action)).toList();

        // Group by calendar day, keeping the newest-first order.
        final days = <DateTime, List<AuditEntryModel>>{};
        for (final e in list) {
          final d = DateTime(e.at.year, e.at.month, e.at.day);
          days.putIfAbsent(d, () => []).add(e);
        }

        return ListView(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            AppSpacing.md,
            AppSpacing.lg,
            AppSpacing.xxl,
          ),
          children: [
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final f in AuditFilter.values) ...[
                    ChoiceChip(
                      label: Text(f.label),
                      selected: _filter == f,
                      showCheckmark: false,
                      selectedColor: cs.secondary,
                      labelStyle: TextStyle(
                        color: _filter == f ? cs.onSecondary : cs.onSurface,
                        fontWeight: FontWeight.w500,
                      ),
                      side: BorderSide(
                        color: _filter == f ? cs.secondary : cs.outlineVariant,
                      ),
                      onSelected: (_) => setState(() => _filter = f),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                  ],
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            if (list.isEmpty)
              Padding(
                padding: const EdgeInsets.all(AppSpacing.xxl),
                child: Text(
                  all.isEmpty
                      ? 'Nothing recorded yet.\nVoids, refunds, discounts, '
                            'deletions and day closes will show up here.'
                      : 'Nothing of this kind recorded.',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            for (final day in days.entries) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.xs,
                  AppSpacing.md,
                  AppSpacing.xs,
                  AppSpacing.sm,
                ),
                child: Text(
                  dayLabel(day.key),
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
              Card(
                clipBehavior: Clip.antiAlias,
                child: Column(
                  children: [
                    for (var i = 0; i < day.value.length; i++) ...[
                      if (i > 0)
                        const Divider(height: 0.5, thickness: 0.5, indent: 52),
                      _EntryRow(entry: day.value[i]),
                    ],
                  ],
                ),
              ),
            ],
          ],
        );
      }),
    );
  }
}

class _EntryRow extends StatelessWidget {
  const _EntryRow({required this.entry});
  final AuditEntryModel entry;

  static IconData iconFor(AuditAction a) => switch (a) {
    AuditAction.saleVoided => Icons.block_rounded,
    AuditAction.saleEdited => Icons.edit_outlined,
    AuditAction.refund => Icons.undo_rounded,
    AuditAction.returnDeleted => Icons.delete_outline_rounded,
    AuditAction.paymentDeleted => Icons.delete_outline_rounded,
    AuditAction.discount => Icons.percent_rounded,
    AuditAction.dayClosed => Icons.point_of_sale_outlined,
    AuditAction.shiftEdited => Icons.schedule_rounded,
    AuditAction.shiftDeleted => Icons.delete_outline_rounded,
    AuditAction.customerDeleted => Icons.person_remove_outlined,
    AuditAction.backupRestored => Icons.restore_rounded,
    AuditAction.backupSaved => Icons.save_outlined,
    AuditAction.backupUploaded => Icons.cloud_done_outlined,
    AuditAction.pinOn => Icons.lock_outline_rounded,
    AuditAction.pinOff => Icons.lock_open_rounded,
    AuditAction.pinChanged => Icons.password_rounded,
    AuditAction.settingsChanged => Icons.tune_rounded,
    AuditAction.staffAdded => Icons.person_add_alt_outlined,
    AuditAction.staffChanged => Icons.manage_accounts_outlined,
    AuditAction.staffRemoved => Icons.person_remove_outlined,
    AuditAction.productDeleted => Icons.delete_outline_rounded,
    AuditAction.priceChanged => Icons.sell_outlined,
    AuditAction.purchaseRecorded => Icons.local_shipping_outlined,
    AuditAction.purchaseVoided => Icons.block_rounded,
    AuditAction.supplierPaid => Icons.payments_outlined,
    AuditAction.supplierPaymentDeleted => Icons.delete_outline_rounded,
    AuditAction.supplierDeleted => Icons.person_remove_outlined,
  };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final who = [
      entry.personName,
      if (entry.approvedBy.isNotEmpty && entry.approvedBy != entry.personName)
        'approved by ${entry.approvedBy}',
      Shifts.time(entry.at),
    ].join(' · ');

    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.lg,
        vertical: AppSpacing.md,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Icon(
              iconFor(entry.action),
              size: 20,
              color: AppColors.textTertiary,
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(entry.action.label, style: theme.textTheme.bodyLarge),
                if (entry.summary.isNotEmpty)
                  Text(entry.summary, style: theme.textTheme.bodyMedium),
                Text(who, style: theme.textTheme.bodySmall),
              ],
            ),
          ),
          if (entry.amount > 0) ...[
            const SizedBox(width: AppSpacing.sm),
            Text(
              Formatters.currency(entry.amount),
              style: theme.textTheme.bodyMedium?.copyWith(
                fontFeatures: AppText.tabular,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
