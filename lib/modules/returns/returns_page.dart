import 'package:ad_shop_pos/app/widgets/access_guard.dart';
import 'package:ad_shop_pos/data/services/access.dart';
import 'package:ad_shop_pos/app/theme/app_theme.dart';
import 'package:ad_shop_pos/app/widgets/app_widgets.dart';
import 'package:ad_shop_pos/app/utils/formatters.dart';
import 'package:ad_shop_pos/data/models/return_model.dart';
import 'package:ad_shop_pos/modules/returns/returns_controller.dart';
import 'package:ad_shop_pos/modules/sales/sales_controller.dart';
import 'package:flutter/material.dart';
import 'package:ad_shop_pos/app/widgets/premium_gate.dart';
import 'package:get/get.dart';

class ReturnsPage extends GetView<ReturnsController> {
  const ReturnsPage({super.key});

  @override
  Widget build(BuildContext context) {

    return Scaffold(
      appBar: AppBar(
        title: DefaultTextStyle.merge(
          style: const TextStyle(
            fontWeight: FontWeight.w700,
            fontSize: 18,
            letterSpacing: -0.2,
          ),
          child: Text("Returns & Refunds"),
        ),
      ),
      body: PremiumGate(
        feature: 'Returns & Refunds',
        child: Obx(() {
          if (controller.returns.isEmpty) {
            return _EmptyReturns();
          }

          final returnsList = controller.returns.reversed.toList();
          final totalRefund = returnsList.fold<double>(
            0,
            (sum, r) => sum + r.refundAmount,
          );

          return Column(
            children: [
              // ---------- Summary banner ----------
              Card(
                margin: const EdgeInsets.all(AppSpacing.lg),
                child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.lg),
                  child: Row(
                    children: [
                      Expanded(
                        child: _BannerStat(
                          label: "Total refunded",
                          value: Formatters.currency(totalRefund),
                        ),
                      ),
                      Expanded(
                        child: _BannerStat(
                          label: "Returns",
                          value: returnsList.length.toString(),
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              Expanded(
                child: ListView.separated(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.lg,
                    0,
                    AppSpacing.lg,
                    AppSpacing.lg,
                  ),
                  itemCount: returnsList.length,
                  separatorBuilder: (_, __) =>
                      const SizedBox(height: AppSpacing.md),
                  itemBuilder: (_, index) {
                    final ret = returnsList[index];
                    return _ReturnCard(returnRecord: ret);
                  },
                ),
              ),
            ],
          );
        }),
      ),
    );
  }
}

class _ReturnCard extends StatelessWidget {
  final ReturnModel returnRecord;
  const _ReturnCard({required this.returnRecord});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final controller = Get.find<ReturnsController>();

    return RepaintBoundary(
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header row
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          "Refunded ${Formatters.currency(returnRecord.refundAmount)}",
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                            fontFeatures: AppText.tabular,
                          ),
                        ),
                        Text(
                          Formatters.dateTime(returnRecord.date),
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () => _confirmDelete(context, controller),
                    icon: Icon(
                      Icons.delete_outline,
                      size: 20,
                      color: cs.onSurfaceVariant,
                    ),
                    tooltip: "Delete return record",
                  ),
                ],
              ),

              // Reason
              if (returnRecord.reason.isNotEmpty) ...[
                const SizedBox(height: AppSpacing.sm),
                Text(
                  "Reason: ${returnRecord.reason}",
                  style: theme.textTheme.bodySmall,
                ),
              ],

              const SizedBox(height: AppSpacing.md),
              const Divider(height: 1),
              const SizedBox(height: AppSpacing.sm),

              // Items
              ...returnRecord.items.map(
                (item) => Padding(
                  padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          item.name,
                          style: theme.textTheme.bodyMedium,
                        ),
                      ),
                      Text(
                        "×${item.returnQty}",
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontFeatures: AppText.tabular,
                        ),
                      ),
                      const SizedBox(width: AppSpacing.md),
                      Text(
                        Formatters.currency(item.totalRefund),
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w500,
                          fontFeatures: AppText.tabular,
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              // Invoice reference
              const SizedBox(height: AppSpacing.sm),
              Builder(
                builder: (_) {
                  String saleRef;
                  try {
                    final salesCtrl = Get.find<SalesController>();
                    final sale = salesCtrl.sales.firstWhereOrNull(
                      (s) => s.id == returnRecord.saleId,
                    );
                    if (sale != null && sale.hasInvoiceNumber) {
                      saleRef = sale.invoiceNumber;
                    } else {
                      final shortId = returnRecord.saleId.length > 8
                          ? returnRecord.saleId.substring(
                              returnRecord.saleId.length - 8,
                            )
                          : returnRecord.saleId;
                      saleRef = "Sale #$shortId";
                    }
                  } catch (_) {
                    final shortId = returnRecord.saleId.length > 8
                        ? returnRecord.saleId.substring(
                            returnRecord.saleId.length - 8,
                          )
                        : returnRecord.saleId;
                    saleRef = "Sale #$shortId";
                  }
                  return Row(
                    children: [
                      Text(
                        "From $saleRef",
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _confirmDelete(BuildContext context, ReturnsController controller) {
    Get.dialog(
      AlertDialog(
        title: const Text("Delete Return"),
        content: const Text(
          "This will remove the return record but will NOT undo the restock. Are you sure?",
        ),
        actions: [
          TextButton(onPressed: Get.back, child: const Text("Cancel")),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.danger,
              minimumSize: Size.zero,
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.lg,
                vertical: AppSpacing.sm,
              ),
            ),
            onPressed: () async {
              if (!await ensureAccess(Get.context!, Perm.deleteRecords)) {
                return;
              }
              controller.deleteReturn(returnRecord.id);
              Get.back();
            },
            child: const Text("Delete"),
          ),
        ],
      ),
    );
  }
}

class _BannerStat extends StatelessWidget {
  const _BannerStat({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: theme.textTheme.bodySmall),
        const SizedBox(height: 2),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            value,
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w600,
              fontFeatures: AppText.tabular,
            ),
          ),
        ),
      ],
    );
  }
}

class _EmptyReturns extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return const AppEmptyState(
      icon: Icons.assignment_return_outlined,
      title: 'No returns yet',
      subtitle: 'Processed returns will appear here',
    );
  }
}
