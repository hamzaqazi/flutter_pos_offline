import 'package:ad_shop_pos/app/widgets/app_picker_field.dart';
import 'package:ad_shop_pos/app/theme/app_theme.dart';
import 'package:ad_shop_pos/app/widgets/app_widgets.dart';
import 'package:ad_shop_pos/app/utils/formatters.dart';
import 'package:ad_shop_pos/data/models/expense_model.dart';
import 'package:ad_shop_pos/data/services/license_service.dart';
import 'package:flutter/material.dart';
import 'package:ad_shop_pos/app/widgets/premium_gate.dart';
import 'package:get/get.dart';

import 'expenses_controller.dart';

class ExpensesPage extends GetView<ExpensesController> {
  const ExpensesPage({super.key});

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
          child: Text("Expenses"),
        ),
        actions: [
          // Obx: the + has to appear the moment a license is activated,
          // without waiting for the page to be rebuilt.
          Obx(() {
            LicenseService.revision.value;
            if (!LicenseService.isPremium) return const SizedBox.shrink();
            return IconButton(
              onPressed: () => _showAddExpenseDialog(context),
              icon: const Icon(Icons.add_rounded, size: 28),
              color: AppColors.seed,
              tooltip: 'Add expense',
            );
          }),
          const SizedBox(width: AppSpacing.xs),
        ],
      ),
      body: PremiumGate(
        feature: 'Expense Tracking',
        child: Obx(() {
          if (controller.expenses.isEmpty) {
            return _EmptyExpenses();
          }

          final sorted = controller.expenses.toList()
            ..sort((a, b) => b.date.compareTo(a.date));

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Total banner
              Card(
                margin: const EdgeInsets.all(AppSpacing.lg),
                child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.lg),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        "Total expenses",
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        Formatters.currency(controller.totalExpenses),
                        style: Theme.of(context).textTheme.headlineSmall
                            ?.copyWith(
                              fontWeight: FontWeight.w700,
                              fontFeatures: AppText.tabular,
                            ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        "${sorted.length} ${sorted.length == 1 ? 'entry' : 'entries'}",
                        style: Theme.of(context).textTheme.bodySmall,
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
                    48, // clears the home indicator
                  ),
                  itemCount: sorted.length,
                  separatorBuilder: (_, __) =>
                      const SizedBox(height: AppSpacing.sm),
                  itemBuilder: (_, index) {
                    final expense = sorted[index];
                    return _ExpenseTile(
                      expense: expense,
                      onDelete: () {
                        Get.dialog(
                          AlertDialog(
                            title: const Text("Delete Expense"),
                            content: Text(
                              "Delete \"${expense.description}\" for ${Formatters.currency(expense.amount)}?",
                            ),
                            actions: [
                              TextButton(
                                onPressed: Get.back,
                                child: const Text("Cancel"),
                              ),
                              FilledButton(
                                onPressed: () {
                                  controller.deleteExpense(expense.id);
                                  Get.back();
                                },
                                style: FilledButton.styleFrom(
                                  backgroundColor: AppColors.danger,
                                ),
                                child: const Text("Delete"),
                              ),
                            ],
                          ),
                        );
                      },
                    );
                  },
                ),
              ),
            ],
          );
        }),
      ),
    );
  }

  void _showAddExpenseDialog(BuildContext context) {
    final amountController = TextEditingController();
    final descController = TextEditingController();
    String selectedCategory = ExpenseModel.categories.first;

    Get.dialog(
      Dialog(
        insetPadding: const EdgeInsets.all(AppSpacing.lg),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: StatefulBuilder(
            builder: (context, setState) {
              final theme = Theme.of(context);
              return SingleChildScrollView(
                padding: const EdgeInsets.all(AppSpacing.xl),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text("Add Expense", style: theme.textTheme.titleLarge),
                    const SizedBox(height: AppSpacing.xl),
                    TextField(
                      controller: amountController,
                      keyboardType: TextInputType.number,
                      autofocus: true,
                      decoration: const InputDecoration(
                        labelText: "Amount",
                        prefixIcon: Icon(Icons.payments_outlined),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    AppPickerField<String>(
                      label: "Category",
                      value: selectedCategory,
                      options: ExpenseModel.categories
                          .map((c) => AppPickerOption(c, c))
                          .toList(),
                      onChanged: (value) =>
                          setState(() => selectedCategory = value),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    TextField(
                      controller: descController,
                      textCapitalization: TextCapitalization.sentences,
                      maxLines: 2,
                      decoration: const InputDecoration(
                        labelText: "Description",
                        prefixIcon: Icon(Icons.description_outlined),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xl),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: Get.back,
                            child: const Text("Cancel"),
                          ),
                        ),
                        const SizedBox(width: AppSpacing.md),
                        Expanded(
                          child: FilledButton(
                            onPressed: () {
                              if (amountController.text.isEmpty ||
                                  double.tryParse(amountController.text) ==
                                      null ||
                                  double.parse(amountController.text) <= 0) {
                                Get.snackbar(
                                  "Invalid amount",
                                  "Please enter a valid amount",
                                  snackPosition: SnackPosition.BOTTOM,
                                );
                                return;
                              }
                              controller.addExpense(
                                ExpenseModel(
                                  id: UniqueKey().toString(),
                                  amount: double.parse(amountController.text),
                                  category: selectedCategory,
                                  description:
                                      descController.text.trim().isEmpty
                                      ? selectedCategory
                                      : descController.text.trim(),
                                  date: DateTime.now(),
                                ),
                              );
                              Get.back();
                            },
                            child: const Text("Save"),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _ExpenseTile extends StatelessWidget {
  final ExpenseModel expense;
  final VoidCallback onDelete;

  const _ExpenseTile({required this.expense, required this.onDelete});

  IconData _iconForCategory(String category) {
    switch (category) {
      case 'Rent':
        return Icons.home_outlined;
      case 'Salary':
        return Icons.people_outlined;
      case 'Utilities':
        return Icons.electrical_services_outlined;
      case 'Maintenance':
        return Icons.build_outlined;
      case 'Supplies':
        return Icons.inventory_2_outlined;
      case 'Transport':
        return Icons.local_shipping_outlined;
      case 'Marketing':
        return Icons.campaign_outlined;
      default:
        return Icons.receipt_long_outlined;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    return RepaintBoundary(
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: AppColors.muted,
                  borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                ),
                child: Icon(
                  _iconForCategory(expense.category),
                  color: AppColors.textSecondary,
                  size: 20,
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      expense.description,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      "${expense.category} · ${Formatters.dateTime(expense.date)}",
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Text(
                Formatters.currency(expense.amount),
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                  fontFeatures: AppText.tabular,
                ),
              ),
              const SizedBox(width: AppSpacing.xs),
              InkWell(
                onTap: onDelete,
                borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.sm),
                  child: Icon(
                    Icons.delete_outline,
                    size: 20,
                    color: cs.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EmptyExpenses extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return const AppEmptyState(
      icon: Icons.receipt_long_outlined,
      title: 'No expenses yet',
      subtitle: 'Track your business expenses here',
    );
  }
}
