import 'package:ad_shop_pos/app/theme/app_theme.dart';
import 'package:flutter/material.dart';

/// Info/warning/danger banner with icon, title, subtitle, and optional action.
/// Used for trial banners, license info, deactivation reasons, etc.
class AppBanner extends StatelessWidget {
  const AppBanner({
    super.key,
    required this.title,
    this.subtitle,
    this.icon,
    required this.type,
    this.actionLabel,
    this.onAction,
    this.margin,
  });

  final String title;
  final String? subtitle;
  final IconData? icon;
  final AppBannerType type;
  final String? actionLabel;
  final VoidCallback? onAction;
  final EdgeInsetsGeometry? margin;

  /// Convenience constructors
  factory AppBanner.trial({
    required String title,
    String? subtitle,
    String? actionLabel,
    VoidCallback? onAction,
  }) => AppBanner(
    title: title,
    subtitle: subtitle,
    type: AppBannerType.trial,
    icon: Icons.celebration_outlined,
    actionLabel: actionLabel,
    onAction: onAction,
  );

  factory AppBanner.warning({
    required String title,
    String? subtitle,
    IconData? icon,
    String? actionLabel,
    VoidCallback? onAction,
  }) => AppBanner(
    title: title,
    subtitle: subtitle,
    type: AppBannerType.warning,
    icon: icon ?? Icons.warning_amber_rounded,
    actionLabel: actionLabel,
    onAction: onAction,
  );

  factory AppBanner.danger({
    required String title,
    String? subtitle,
    IconData? icon,
    String? actionLabel,
    VoidCallback? onAction,
  }) => AppBanner(
    title: title,
    subtitle: subtitle,
    type: AppBannerType.danger,
    icon: icon ?? Icons.error_outline_rounded,
    actionLabel: actionLabel,
    onAction: onAction,
  );

  factory AppBanner.success({
    required String title,
    String? subtitle,
    IconData? icon,
  }) => AppBanner(
    title: title,
    subtitle: subtitle,
    type: AppBannerType.success,
    icon: icon ?? Icons.check_circle_outline_rounded,
  );

  factory AppBanner.info({
    required String title,
    String? subtitle,
    IconData? icon,
    String? actionLabel,
    VoidCallback? onAction,
  }) => AppBanner(
    title: title,
    subtitle: subtitle,
    type: AppBannerType.info,
    icon: icon ?? Icons.info_outline_rounded,
    actionLabel: actionLabel,
    onAction: onAction,
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = _typeColor;

    // Neutral grey panel: only the small icon carries the status colour.
    // No tinted fill, no coloured border, no coloured bold title.
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.md,
      ),
      margin: margin ?? const EdgeInsets.only(bottom: AppSpacing.md),
      decoration: BoxDecoration(
        color: AppColors.muted,
        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (icon != null) ...[
            Padding(
              padding: const EdgeInsets.only(top: 1),
              child: Icon(icon, color: color, size: 18),
            ),
            const SizedBox(width: AppSpacing.sm),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    subtitle!,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: AppColors.textSecondary,
                      height: 1.4,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (actionLabel != null && onAction != null) ...[
            const SizedBox(width: AppSpacing.sm),
            TextButton(
              onPressed: onAction,
              style: TextButton.styleFrom(
                minimumSize: const Size(0, 32),
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
                visualDensity: VisualDensity.compact,
              ),
              child: Text(actionLabel!),
            ),
          ],
        ],
      ),
    );
  }

  Color get _typeColor {
    switch (type) {
      case AppBannerType.success:
        return AppColors.success;
      case AppBannerType.warning:
        return AppColors.warning;
      case AppBannerType.danger:
        return AppColors.danger;
      case AppBannerType.info:
        return AppColors.info;
      case AppBannerType.trial:
        return AppColors.seed;
    }
  }
}

enum AppBannerType { success, warning, danger, info, trial }
