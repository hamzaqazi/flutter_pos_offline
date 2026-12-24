import 'package:ad_shop_pos/app/widgets/app_picker_field.dart';
import 'package:ad_shop_pos/app/theme/app_theme.dart';
import 'package:ad_shop_pos/app/widgets/app_widgets.dart';
import 'package:ad_shop_pos/data/models/staff_model.dart';
import 'package:ad_shop_pos/modules/staff/staff_controller.dart';
import 'package:ad_shop_pos/app/widgets/access_guard.dart';
import 'package:ad_shop_pos/data/services/access.dart';
import 'package:ad_shop_pos/data/services/license_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:ad_shop_pos/app/widgets/premium_gate.dart';
import 'package:get/get.dart';

class StaffPage extends GetView<StaffController> {
  const StaffPage({super.key});

  static final _roles = StaffRole.values.reversed.map((r) => r.label).toList();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: DefaultTextStyle.merge(
          style: const TextStyle(
            fontWeight: FontWeight.w700,
            fontSize: 18,
            letterSpacing: -0.2,
          ),
          child: const Text("Staff"),
        ),
        actions: [
          IconButton(
            onPressed: () => _showAddEditDialog(controller),
            icon: const Icon(Icons.add_rounded, size: 28),
            color: AppColors.seed,
            tooltip: 'Add staff',
          ),
          const SizedBox(width: AppSpacing.xs),
        ],
      ),
      body: Column(
        children: [
          // Active cashier banner
          Obx(() {
            final cashier = controller.activeCashier;
            if (Access.staffMode) {
              final who = Access.currentStaff;
              return _SignedInCard(
                name: who?.name ?? 'Owner',
                role: who?.role ?? 'Full access',
              );
            }
            if (cashier == null) {
              return Container(
                margin: const EdgeInsets.all(AppSpacing.lg),
                padding: const EdgeInsets.all(AppSpacing.lg),
                decoration: BoxDecoration(
                  color: AppColors.card,
                  borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.warning_amber_rounded,
                      color: AppColors.warning,
                      size: 24,
                    ),
                    const SizedBox(width: AppSpacing.md),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            "No active cashier",
                            style: theme.textTheme.titleSmall,
                          ),
                          Text(
                            "Set an active cashier to track who processes sales",
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: cs.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            }
            return Container(
              margin: const EdgeInsets.all(AppSpacing.lg),
              padding: const EdgeInsets.all(AppSpacing.lg),
              decoration: BoxDecoration(
                color: AppColors.card,
                borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
              ),
              child: Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: AppColors.muted,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(Icons.person, color: AppColors.textSecondary),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text("On the till", style: theme.textTheme.bodySmall),
                        Text(cashier.name, style: theme.textTheme.titleMedium),
                        Text(cashier.role, style: theme.textTheme.bodySmall),
                      ],
                    ),
                  ),
                  TextButton(
                    onPressed: () => controller.clearActiveCashier(),
                    child: const Text("Clock out"),
                  ),
                ],
              ),
            );
          }),

          // Staff list
          Expanded(
            child: Obx(() {
              if (controller.staff.isEmpty) {
                return _EmptyStaff();
              }

              final staff = controller.staff;
              return ListView(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.lg,
                  0,
                  AppSpacing.lg,
                  48, // clears the home indicator
                ),
                children: [
                  Card(
                    margin: EdgeInsets.zero,
                    clipBehavior: Clip.antiAlias,
                    child: Column(
                      children: [
                        for (var i = 0; i < staff.length; i++) ...[
                          if (i > 0) const Divider(height: 1, indent: 72),
                          _StaffTile(
                            member: staff[i],
                            isActive:
                                controller.activeCashierId.value == staff[i].id,
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              );
            }),
          ),
        ],
      ),
    );
  }
}

void _showAddEditDialog(StaffController controller, [StaffModel? existing]) {
  final isEdit = existing != null;
  final nameController = TextEditingController(text: existing?.name ?? '');
  final phoneController = TextEditingController(text: existing?.phone ?? '');
  String selectedRole = StaffRole.of(existing?.role ?? 'Cashier').label;
  final pinController = TextEditingController();
  var removePin = false;

  Get.dialog(
    Dialog(
      insetPadding: const EdgeInsets.all(AppSpacing.lg),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 400),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpacing.xl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                isEdit ? "Edit Staff" : "Add Staff",
                style: Get.textTheme.titleLarge,
              ),
              const SizedBox(height: AppSpacing.xl),
              TextField(
                controller: nameController,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(
                  labelText: "Full name *",
                  prefixIcon: Icon(Icons.person_outline),
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              StatefulBuilder(
                builder: (context, setState) => Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    AppPickerField<String>(
                      label: "Role",
                      value: selectedRole,
                      options: StaffPage._roles
                          .map(
                            (r) => AppPickerOption(
                              r,
                              r,
                              subtitle: StaffRole.of(r).summary,
                            ),
                          )
                          .toList(),
                      onChanged: (v) => setState(() => selectedRole = v),
                    ),
                    Padding(
                      padding: const EdgeInsets.only(
                        top: AppSpacing.xs,
                        left: AppSpacing.sm,
                      ),
                      child: Text(
                        StaffRole.of(selectedRole).summary,
                        style: Get.textTheme.bodySmall?.copyWith(
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              TextField(
                controller: phoneController,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(
                  labelText: "Phone number",
                  prefixIcon: Icon(Icons.phone_outlined),
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              // Their own PIN: signs them in, and their role decides what
              // they can do. Needs the app's PIN lock (the owner's PIN).
              if (LicenseService.isPinEnabled)
                StatefulBuilder(
                  builder: (context, setState) => Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      TextField(
                        controller: pinController,
                        enabled: !removePin,
                        keyboardType: TextInputType.number,
                        obscureText: true,
                        maxLength: 4,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                        ],
                        decoration: InputDecoration(
                          labelText: existing?.hasPin == true
                              ? "New PIN (leave empty to keep)"
                              : "PIN (4 digits)",
                          prefixIcon: const Icon(Icons.pin_outlined),
                          counterText: '',
                          helperText: "They sign in with this PIN",
                        ),
                      ),
                      if (existing?.hasPin == true)
                        CheckboxListTile(
                          contentPadding: EdgeInsets.zero,
                          dense: true,
                          controlAffinity: ListTileControlAffinity.leading,
                          value: removePin,
                          title: const Text("Remove their PIN"),
                          onChanged: (v) =>
                              setState(() => removePin = v ?? false),
                        ),
                    ],
                  ),
                )
              else
                Text(
                  "To give staff their own PIN, turn on PIN lock in "
                  "Settings → Security first.",
                  style: Get.textTheme.bodySmall?.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
              const SizedBox(height: AppSpacing.xl),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.of(Get.overlayContext!).pop(),
                      child: const Text("Cancel"),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: FilledButton(
                      onPressed: () {
                        if (nameController.text.trim().isEmpty) {
                          Get.snackbar(
                            "Missing info",
                            "Staff name is required",
                            snackPosition: SnackPosition.BOTTOM,
                          );
                          return;
                        }
                        final pin = pinController.text.trim();
                        if (pin.isNotEmpty && !removePin) {
                          if (pin.length != 4) {
                            Get.snackbar(
                              "PIN too short",
                              "Use 4 digits",
                              snackPosition: SnackPosition.BOTTOM,
                            );
                            return;
                          }
                          if (Access.pinTaken(
                            pin,
                            exceptStaffId: existing?.id,
                          )) {
                            Get.snackbar(
                              "PIN already used",
                              "Each person needs their own PIN. "
                                  "Pick another.",
                              snackPosition: SnackPosition.BOTTOM,
                            );
                            return;
                          }
                        }
                        final pinHash = removePin
                            ? ''
                            : pin.isNotEmpty
                            ? LicenseService.encodePinHash(pin)
                            : (existing?.pinHash ?? '');
                        if (isEdit) {
                          controller.updateStaff(
                            existing.copyWith(
                              name: nameController.text.trim(),
                              role: selectedRole,
                              phone: phoneController.text.trim(),
                              pinHash: pinHash,
                            ),
                          );
                        } else {
                          controller.addStaff(
                            StaffModel(
                              id: UniqueKey().toString(),
                              name: nameController.text.trim(),
                              role: selectedRole,
                              phone: phoneController.text.trim(),
                              pinHash: pinHash,
                            ),
                          );
                        }
                        Navigator.of(Get.overlayContext!).pop();
                      },
                      child: const Text("Save"),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _StaffTile extends StatelessWidget {
  final StaffModel member;
  final bool isActive;
  const _StaffTile({required this.member, required this.isActive});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final controller = Get.find<StaffController>();

    return RepaintBoundary(
      child: Material(
        type: MaterialType.transparency,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            AppSpacing.md,
            AppSpacing.xs,
            AppSpacing.md,
          ),
          child: Row(
            children: [
              // Avatar
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: AppColors.muted,
                  shape: BoxShape.circle,
                ),
                child: Center(
                  child: Text(
                    member.name.isNotEmpty ? member.name[0].toUpperCase() : '?',
                    style: TextStyle(
                      color: cs.onSurfaceVariant,
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              // Info
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      member.name,
                      style: theme.textTheme.bodyLarge?.copyWith(
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    Text(
                      [
                        member.role,
                        if (LicenseService.isPinEnabled)
                          member.hasPin ? 'Has PIN' : 'No PIN',
                        if (member.hasPhone) member.phone,
                      ].join(' · '),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              // Actions
              if (Access.staffMode)
                const SizedBox.shrink()
              else if (isActive)
                Text(
                  "On till",
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: cs.primary,
                    fontWeight: FontWeight.w600,
                  ),
                )
              else
                IconButton.filledTonal(
                  onPressed: () => controller.setActiveCashier(member.id),
                  icon: const Icon(Icons.login_outlined, size: 18),
                  color: AppColors.seed,
                  tooltip: "Set as active cashier",
                  padding: const EdgeInsets.all(AppSpacing.sm),
                  constraints: const BoxConstraints(
                    minWidth: 36,
                    minHeight: 36,
                  ),
                ),
              PopupMenuButton<String>(
                onSelected: (value) {
                  if (value == 'edit') {
                    _showAddEditDialog(controller, member);
                  } else if (value == 'delete') {
                    Get.dialog(
                      AlertDialog(
                        title: const Text("Delete Staff"),
                        content: Text(
                          "Delete ${member.name}? Their sales records will remain.",
                        ),
                        actions: [
                          TextButton(
                            onPressed: Get.back,
                            child: const Text("Cancel"),
                          ),
                          FilledButton(
                            style: FilledButton.styleFrom(
                              backgroundColor: AppColors.danger,
                            ),
                            onPressed: () {
                              controller.deleteStaff(member.id);
                              Get.back();
                            },
                            child: const Text("Delete"),
                          ),
                        ],
                      ),
                    );
                  }
                },
                itemBuilder: (_) => [
                  const PopupMenuItem(value: 'edit', child: Text("Edit")),
                  PopupMenuItem(
                    value: 'delete',
                    child: Text(
                      "Delete",
                      style: TextStyle(color: AppColors.danger),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EmptyStaff extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return const AppEmptyState(
      icon: Icons.badge_outlined,
      title: 'No staff members yet',
      subtitle: 'Add cashiers to track their performance',
    );
  }
}

/// Who is signed in, while staff sign in with their own PINs.
class _SignedInCard extends StatelessWidget {
  const _SignedInCard({required this.name, required this.role});
  final String name;
  final String role;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      margin: const EdgeInsets.all(AppSpacing.lg),
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
      ),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: AppColors.muted,
              shape: BoxShape.circle,
            ),
            child: Icon(Icons.person, color: AppColors.textSecondary),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text("Signed in", style: theme.textTheme.bodySmall),
                Text(name, style: theme.textTheme.titleMedium),
                Text(role, style: theme.textTheme.bodySmall),
              ],
            ),
          ),
          TextButton(onPressed: switchUser, child: const Text("Switch user")),
        ],
      ),
    );
  }
}
