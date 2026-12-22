import 'package:ad_shop_pos/app/routes/app_routes.dart';
import 'package:ad_shop_pos/app/shell/shell_controller.dart';
import 'package:ad_shop_pos/app/theme/app_theme.dart';
import 'package:ad_shop_pos/app/theme/theme_controller.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// Shared app bar for every AppShell tab page — same title style and the
/// same trailing actions everywhere.
///
/// All secondary icons (page [actions], help, theme, settings) sit behind a
/// single "•••" button that slides them out to the left when tapped; only
/// [primaryAction] (e.g. Products' +) stays visible.
class AppShellAppBar extends StatelessWidget implements PreferredSizeWidget {
  const AppShellAppBar({
    super.key,
    required this.title,
    this.actions = const [],
    this.showSettingsAction = true,
    this.helpTopicId,
    this.primaryAction,
    this.attention,
  });

  /// Usually a `Text(...)`, but any widget works — e.g. Products passes a
  /// `Builder` so the title can reflect the free-tier product count.
  final Widget title;
  final List<Widget> actions;

  /// Hide the settings shortcut on the Settings page itself.
  final bool showSettingsAction;

  /// Id of the manual guide for this screen. When set, a help button appears
  /// in the app bar that deep-links straight to that guide — so "how do I do
  /// this?" is answered from the screen the user is already on. Leave null on
  /// screens with no matching guide.
  final String? helpTopicId;

  /// Main "add" action for the screen, shown last (top-right corner),
  /// in place of a floating action button.
  final Widget? primaryAction;

  /// When this returns true, the collapsed "•••" button shows a red dot —
  /// for something inside that needs attention (e.g. un-backed-up data on
  /// Home). Read Rx values inside it; it's evaluated in an Obx.
  final bool Function()? attention;

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);

  @override
  Widget build(BuildContext context) {
    final themeController = Get.find<ThemeController>();

    final theme = Theme.of(context);

    return AppBar(
      title: DefaultTextStyle.merge(
        style: theme.appBarTheme.titleTextStyle?.copyWith(
          fontSize: 20,
          fontWeight: FontWeight.w700,
        ),
        child: title,
      ),
      backgroundColor: theme.scaffoldBackgroundColor,
      actions: [
        _ActionTray(
          attention: attention,
          children: [
            ...actions,
            if (helpTopicId != null)
              IconButton(
                onPressed: () => Get.toNamed(
                  Routes.manualArticle,
                  parameters: {'id': helpTopicId!},
                ),
                icon: const Icon(Icons.help_outline_rounded),
                tooltip: 'Help for this screen',
              ),
            Obx(
              () => IconButton(
                onPressed: themeController.toggle,
                icon: Icon(
                  themeController.isDark.value
                      ? Icons.light_mode_outlined
                      : Icons.dark_mode_outlined,
                ),
                tooltip: 'Toggle theme',
              ),
            ),
            if (showSettingsAction)
              IconButton(
                onPressed: () => ShellController.to.goSettings(),
                icon: const Icon(Icons.settings_outlined),
                tooltip: 'Settings',
              ),
          ],
        ),
        ?primaryAction,
        const SizedBox(width: AppSpacing.xs),
      ],
    );
  }
}

/// "•••" button that expands into a row of icons, growing leftwards from
/// the button. Collapses again when an icon is tapped, when the button is
/// tapped again (it turns into ×), or on a tap anywhere else.
class _ActionTray extends StatefulWidget {
  const _ActionTray({required this.children, this.attention});

  final List<Widget> children;
  final bool Function()? attention;

  @override
  State<_ActionTray> createState() => _ActionTrayState();
}

class _ActionTrayState extends State<_ActionTray>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 280),
    reverseDuration: const Duration(milliseconds: 200),
  );
  late final Animation<double> _size = CurvedAnimation(
    parent: _c,
    curve: Curves.easeOutCubic,
    reverseCurve: Curves.easeInCubic,
  );

  bool get _open =>
      _c.status == AnimationStatus.forward ||
      _c.status == AnimationStatus.completed;

  void _toggle() {
    // Start the animation, then rebuild (setState must not return the
    // TickerFuture that forward()/reverse() give back).
    if (_open) {
      _c.reverse();
    } else {
      _c.forward();
    }
    setState(() {});
  }

  void _close() {
    if (!_open) return;
    _c.reverse();
    setState(() {});
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  Widget _button(ThemeData theme, {required bool dot}) {
    return IconButton(
      onPressed: _toggle,
      tooltip: _open ? 'Close' : 'More options',
      color: theme.colorScheme.onSurfaceVariant,
      icon: AnimatedBuilder(
        animation: _c,
        builder: (context, _) {
          final t = _size.value;
          return Badge(
            isLabelVisible: dot && t < 0.5,
            smallSize: 8,
            backgroundColor: AppColors.danger,
            child: Transform.rotate(
              angle: t * 1.5708, // quarter turn as it morphs
              child: Icon(
                t < 0.5 ? Icons.more_horiz_rounded : Icons.close_rounded,
              ),
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final n = widget.children.length;
    if (n == 0) return const SizedBox.shrink();

    // Each icon fades/slides in slightly after the one to its right, so the
    // row "unrolls" out of the button.
    final items = <Widget>[
      for (var i = 0; i < n; i++)
        _Staggered(
          animation: _c,
          // Rightmost (closest to the button) first.
          start: (n - 1 - i) / (n + 2),
          child: widget.children[i],
        ),
    ];

    return TapRegion(
      onTapOutside: (_) => _close(),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizeTransition(
            sizeFactor: _size,
            axis: Axis.horizontal,
            alignment: Alignment.centerRight, // grow leftwards from the button
            child: Listener(
              // Close after the icon's own tap has been handled.
              onPointerUp: (_) =>
                  Future.delayed(const Duration(milliseconds: 120), () {
                    if (mounted) _close();
                  }),
              child: Container(
                margin: const EdgeInsets.only(right: AppSpacing.xs),
                decoration: BoxDecoration(
                  color: AppColors.card,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Row(mainAxisSize: MainAxisSize.min, children: items),
              ),
            ),
          ),
          // Obx only when there's something reactive to watch — an Obx
          // that reads no Rx value throws.
          if (widget.attention == null)
            _button(theme, dot: false)
          else
            Obx(() => _button(theme, dot: widget.attention!())),
        ],
      ),
    );
  }
}

class _Staggered extends StatelessWidget {
  const _Staggered({
    required this.animation,
    required this.start,
    required this.child,
  });

  final Animation<double> animation;
  final double start;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final curved = CurvedAnimation(
      parent: animation,
      curve: Interval(start.clamp(0.0, 0.9), 1, curve: Curves.easeOutCubic),
    );
    return FadeTransition(
      opacity: curved,
      child: SlideTransition(
        position: Tween(
          begin: const Offset(0.4, 0),
          end: Offset.zero,
        ).animate(curved),
        child: ScaleTransition(
          scale: Tween(begin: 0.8, end: 1.0).animate(curved),
          child: child,
        ),
      ),
    );
  }
}
