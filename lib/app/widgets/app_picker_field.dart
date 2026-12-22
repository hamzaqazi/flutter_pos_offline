import 'package:ad_shop_pos/app/theme/app_theme.dart';
import 'package:flutter/material.dart';

/// One choice in an [AppPickerField].
class AppPickerOption<T> {
  const AppPickerOption(this.value, this.label, {this.subtitle});

  final T value;
  final String label;
  final String? subtitle;
}

/// Extra row at the top of the picker sheet, e.g. "New customer". Its
/// [onTap] runs after the sheet closes; return a value to select it.
class AppPickerAction<T> {
  const AppPickerAction({
    required this.label,
    required this.icon,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final Future<T?> Function() onTap;
}

/// Replacement for [DropdownButtonFormField]: looks like the other text
/// fields (filled, floating label) and opens a bottom sheet list with a
/// checkmark on the current choice, instead of a floating Material menu.
/// Long lists get a search box automatically.
class AppPickerField<T> extends StatelessWidget {
  const AppPickerField({
    super.key,
    required this.label,
    required this.value,
    required this.options,
    required this.onChanged,
    this.sheetTitle,
    this.action,
    this.searchHint,
    this.searchThreshold = 8,
  });

  final String label;
  final T value;
  final List<AppPickerOption<T>> options;
  final ValueChanged<T> onChanged;

  /// Sheet heading; defaults to [label].
  final String? sheetTitle;
  final AppPickerAction<T>? action;
  final String? searchHint;

  /// Show a search box when there are more options than this.
  final int searchThreshold;

  Future<void> _open(BuildContext context) async {
    FocusScope.of(context).unfocus();
    final result = await showModalBottomSheet<_Picked<T>>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (_) => _PickerSheet<T>(
        title: sheetTitle ?? label,
        value: value,
        options: options,
        action: action,
        searchable: options.length > searchThreshold,
        searchHint: searchHint ?? 'Search',
      ),
    );
    if (result == null) return;
    if (result.runAction) {
      final created = await action!.onTap();
      if (created != null) onChanged(created);
      return;
    }
    if (result.value != value) onChanged(result.value as T);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    AppPickerOption<T>? selected;
    for (final o in options) {
      if (o.value == value) selected = o;
    }

    return Semantics(
      button: true,
      label: '$label: ${selected?.label ?? 'none'}',
      child: InkWell(
        onTap: () => _open(context),
        child: InputDecorator(
          isEmpty: selected == null,
          decoration: InputDecoration(
            labelText: label,
            suffixIcon: Icon(
              Icons.unfold_more_rounded,
              size: 20,
              color: AppColors.textSecondary,
            ),
          ),
          child: Text(
            selected?.label ?? '',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodyLarge,
          ),
        ),
      ),
    );
  }
}

/// Sheet result: either a picked value (which may itself be null) or a
/// request to run the extra action.
class _Picked<T> {
  const _Picked(this.value) : runAction = false;
  const _Picked.action() : value = null, runAction = true;

  final T? value;
  final bool runAction;
}

class _PickerSheet<T> extends StatefulWidget {
  const _PickerSheet({
    required this.title,
    required this.value,
    required this.options,
    required this.action,
    required this.searchable,
    required this.searchHint,
  });

  final String title;
  final T value;
  final List<AppPickerOption<T>> options;
  final AppPickerAction<T>? action;
  final bool searchable;
  final String searchHint;

  @override
  State<_PickerSheet<T>> createState() => _PickerSheetState<T>();
}

class _PickerSheetState<T> extends State<_PickerSheet<T>> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final q = _query.trim().toLowerCase();
    final shown = q.isEmpty
        ? widget.options
        : widget.options
              .where(
                (o) =>
                    o.label.toLowerCase().contains(q) ||
                    (o.subtitle?.toLowerCase().contains(q) ?? false),
              )
              .toList();

    final rows = <Widget>[
      if (widget.action != null)
        _Row(
          leading: Icon(widget.action!.icon, size: 22, color: cs.primary),
          label: widget.action!.label,
          labelColor: cs.primary,
          onTap: () => Navigator.of(context).pop(_Picked<T>.action()),
        ),
      for (final o in shown)
        _Row(
          label: o.label,
          subtitle: o.subtitle,
          selected: o.value == widget.value,
          onTap: () => Navigator.of(context).pop(_Picked<T>(o.value)),
        ),
    ];

    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.8,
      ),
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(context).viewInsets.bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 36,
                height: 4,
                margin: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
                decoration: BoxDecoration(
                  color: cs.outlineVariant,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.lg,
                AppSpacing.xs,
                AppSpacing.lg,
                AppSpacing.md,
              ),
              child: Text(
                widget.title,
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.3,
                ),
              ),
            ),
            if (widget.searchable)
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.lg,
                  0,
                  AppSpacing.lg,
                  AppSpacing.md,
                ),
                child: TextField(
                  textAlignVertical: TextAlignVertical.center,
                  onChanged: (v) => setState(() => _query = v),
                  decoration: InputDecoration(
                    hintText: widget.searchHint,
                    prefixIcon: const Icon(Icons.search_rounded, size: 20),
                  ),
                ),
              ),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.lg,
                  0,
                  AppSpacing.lg,
                  AppSpacing.lg,
                ),
                child: shown.isEmpty && widget.action == null
                    ? Padding(
                        padding: const EdgeInsets.all(AppSpacing.xl),
                        child: Text(
                          'No matches',
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: AppColors.textSecondary,
                          ),
                        ),
                      )
                    : Card(
                        margin: EdgeInsets.zero,
                        clipBehavior: Clip.antiAlias,
                        child: Column(
                          children: [
                            for (var i = 0; i < rows.length; i++) ...[
                              rows[i],
                              if (i != rows.length - 1)
                                const Divider(height: 1, indent: AppSpacing.lg),
                            ],
                          ],
                        ),
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({
    required this.label,
    required this.onTap,
    this.subtitle,
    this.leading,
    this.labelColor,
    this.selected = false,
  });

  final String label;
  final String? subtitle;
  final Widget? leading;
  final Color? labelColor;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 52),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.lg,
            vertical: AppSpacing.sm,
          ),
          child: Row(
            children: [
              if (leading != null) ...[
                leading!,
                const SizedBox(width: AppSpacing.md),
              ],
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: theme.textTheme.bodyLarge?.copyWith(
                        color: labelColor,
                        fontWeight: selected || labelColor != null
                            ? FontWeight.w600
                            : FontWeight.w400,
                      ),
                    ),
                    if (subtitle != null && subtitle!.isNotEmpty)
                      Text(
                        subtitle!,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: AppColors.textSecondary,
                        ),
                      ),
                  ],
                ),
              ),
              if (selected)
                Icon(
                  Icons.check_rounded,
                  size: 22,
                  color: theme.colorScheme.primary,
                ),
            ],
          ),
        ),
      ),
    );
  }
}
