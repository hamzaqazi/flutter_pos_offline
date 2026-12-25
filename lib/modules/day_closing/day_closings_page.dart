import 'package:ad_shop_pos/app/theme/app_theme.dart';
import 'package:ad_shop_pos/app/utils/formatters.dart';
import 'package:ad_shop_pos/data/services/shifts.dart';
import 'package:ad_shop_pos/modules/day_closing/day_closing_page.dart';
import 'package:ad_shop_pos/modules/day_closing/day_closings_controller.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// Every day that was closed, newest first, with how the drawer came out.
/// Tapping one returns its day to the Close the day page.
class DayClosingsPage extends StatelessWidget {
  const DayClosingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ctl = Get.find<DayClosingsController>();

    return Scaffold(
      appBar: AppBar(title: const Text('Past closings')),
      body: Obx(() {
        final list = ctl.closings.toList();
        if (list.isEmpty) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.xxl),
              child: Text(
                'No days closed yet.\nClose the day from More → Business.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          );
        }

        // Short and over across the list, so a pattern stands out.
        final short = list
            .where((c) => c.difference <= -1)
            .fold<double>(0, (a, c) => a + c.difference);
        final over = list
            .where((c) => c.difference >= 1)
            .fold<double>(0, (a, c) => a + c.difference);
        final shortDays = list.where((c) => c.difference <= -1).length;

        return ListView(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            AppSpacing.md,
            AppSpacing.lg,
            AppSpacing.xxl,
          ),
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.lg),
                child: Row(
                  children: [
                    _Stat(
                      label: list.length == 1 ? 'Day closed' : 'Days closed',
                      value: '${list.length}',
                    ),
                    _Stat(
                      label: shortDays == 1 ? 'Day short' : 'Days short',
                      value: '$shortDays',
                      color: shortDays > 0 ? AppColors.danger : null,
                    ),
                    _Stat(
                      label: 'Short / over',
                      value:
                          '${Formatters.currency(-short)} / ${Formatters.currency(over)}',
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            Card(
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  for (var i = 0; i < list.length; i++) ...[
                    if (i > 0)
                      const Divider(height: 0.5, thickness: 0.5, indent: 16),
                    InkWell(
                      onTap: () => Get.back(result: list[i].day),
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
                                  Text(
                                    dayLabel(list[i].day),
                                    style: theme.textTheme.bodyLarge,
                                  ),
                                  Text(
                                    'Counted ${Formatters.currency(list[i].counted)} · '
                                    '${list[i].closedBy}, ${Shifts.time(list[i].closedAt)}',
                                    style: theme.textTheme.bodySmall,
                                  ),
                                ],
                              ),
                            ),
                            DrawerDifference(difference: list[i].difference),
                            const SizedBox(width: AppSpacing.xs),
                            Icon(
                              Icons.chevron_right_rounded,
                              size: 20,
                              color: AppColors.textTertiary,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        );
      }),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value, this.color});
  final String label;
  final String value;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.titleMedium?.copyWith(
              color: color,
              fontFeatures: AppText.tabular,
            ),
          ),
          Text(label, style: theme.textTheme.bodySmall),
        ],
      ),
    );
  }
}
