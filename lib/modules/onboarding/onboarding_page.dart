import 'package:ad_shop_pos/app/routes/app_routes.dart';
import 'package:ad_shop_pos/app/theme/app_theme.dart';
import 'package:ad_shop_pos/app/utils/formatters.dart';
import 'package:ad_shop_pos/data/services/hive_service.dart';
import 'package:ad_shop_pos/data/services/license_service.dart';
import 'package:ad_shop_pos/data/services/settings_service.dart';
import 'package:ad_shop_pos/data/services/shop_profile.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:hive/hive.dart';

/// First-run introduction. Each slide shows a small animated preview of
/// the real app (a sale being rung up, stock running low, the week's
/// takings, an offline sale backing up) above a short title and line of
/// text. The preview replays each time its slide comes into view, and
/// stays still when the phone's "reduce motion" setting is on.
class OnboardingPage extends StatefulWidget {
  const OnboardingPage({super.key});

  static const _completeKey = 'onboarding_complete';

  static bool get isComplete =>
      Hive.box('settings').get(_completeKey, defaultValue: false) as bool;

  /// Where to land once onboarding is done, based on the current license /
  /// trial state rather than assuming a fresh install. Onboarding can
  /// reappear after a backup restore, so an activated shop (or one on a free
  /// trial) must go back into the app — only a genuinely un-activated device
  /// is sent to activation.
  static String startRoute() {
    if (LicenseService.isTrialActive && !LicenseService.isActivated) {
      return LicenseService.isPinEnabled ? Routes.pinLock : Routes.dashboard;
    }
    if (!LicenseService.isActivated) {
      return Routes.activation;
    }
    return LicenseService.isPinEnabled ? Routes.pinLock : Routes.dashboard;
  }

  @override
  State<OnboardingPage> createState() => _OnboardingPageState();
}

class _OnboardingPageState extends State<OnboardingPage> {
  final _pageController = PageController();
  int _page = 0;

  static final _slides = [
    _Slide(
      title: 'Ring up a sale in seconds',
      description:
          'Tap or scan products, take payment, and print or share the '
          'receipt. No training needed.',
      preview: (t) => _SalePreview(t: t),
    ),
    _Slide(
      title: 'Never run out of stock',
      description:
          'Stock goes down with every sale, and you see what is running '
          'low before a customer asks for it.',
      preview: (t) => _StockPreview(t: t),
    ),
    _Slide(
      title: 'Know exactly how you are doing',
      description:
          'Sales, profit and expenses for any day or month, worked out for '
          'you. No notebook, no spreadsheet.',
      preview: (t) => _ReportPreview(t: t),
    ),
    _Slide(
      title: 'Works without internet',
      description:
          'Keep selling when the connection drops. Your data stays on this '
          'phone and backs up to your Google Drive when you are back online.',
      preview: (t) => _OfflinePreview(t: t),
    ),
  ];

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  Future<void> _finish() async {
    await Hive.box('settings').put(OnboardingPage._completeKey, true);
    if (!mounted) return;
    // A new shop is asked what kind it is; one restored from a backup (or
    // that has products already) goes straight back in.
    final fresh =
        !ShopType.chosen(SettingsService.getSettings()) &&
        HiveService.productBox.isEmpty;
    Get.offAllNamed(
      fresh ? Routes.shopType : OnboardingPage.startRoute(),
      arguments: fresh ? const {'firstRun': true} : null,
    );
  }

  void _next() {
    HapticFeedback.selectionClick();
    if (_page == _slides.length - 1) {
      _finish();
      return;
    }
    _pageController.nextPage(
      duration: const Duration(milliseconds: 380),
      curve: Curves.easeOutCubic,
    );
  }

  void _back() {
    if (_page == 0) return;
    _pageController.previousPage(
      duration: const Duration(milliseconds: 380),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    final isLast = _page == _slides.length - 1;
    final cs = Theme.of(context).colorScheme;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: Scaffold(
        body: SafeArea(
          child: Column(
            children: [
              // ── Skip ──
              SizedBox(
                height: 52,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.xl,
                    0,
                    AppSpacing.sm,
                    0,
                  ),
                  child: Row(
                    children: [
                      const Spacer(),
                      AnimatedOpacity(
                        duration: AppDuration.normal,
                        opacity: isLast ? 0 : 1,
                        child: TextButton(
                          onPressed: isLast ? null : _finish,
                          style: TextButton.styleFrom(
                            foregroundColor: AppColors.textSecondary,
                          ),
                          child: const Text('Skip'),
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              // ── Slides ──
              Expanded(
                child: PageView.builder(
                  controller: _pageController,
                  itemCount: _slides.length,
                  onPageChanged: (value) => setState(() => _page = value),
                  itemBuilder: (context, index) =>
                      _SlideView(slide: _slides[index], active: index == _page),
                ),
              ),

              // ── Progress + buttons ──
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.xl,
                  AppSpacing.sm,
                  AppSpacing.xl,
                  AppSpacing.lg,
                ),
                child: Column(
                  children: [
                    Semantics(
                      label: 'Page ${_page + 1} of ${_slides.length}',
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: List.generate(
                          _slides.length,
                          (i) => AnimatedContainer(
                            duration: AppDuration.slow,
                            curve: Curves.easeOutCubic,
                            margin: const EdgeInsets.symmetric(horizontal: 3),
                            width: i == _page ? 22 : 7,
                            height: 7,
                            decoration: BoxDecoration(
                              color: i == _page
                                  ? cs.primary
                                  : cs.outlineVariant,
                              borderRadius: BorderRadius.circular(4),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xl),
                    Row(
                      children: [
                        AnimatedSize(
                          duration: AppDuration.slow,
                          curve: Curves.easeOutCubic,
                          child: _page == 0
                              ? const SizedBox.shrink()
                              : Padding(
                                  padding: const EdgeInsets.only(
                                    right: AppSpacing.md,
                                  ),
                                  child: SizedBox(
                                    width: 110,
                                    child: OutlinedButton(
                                      onPressed: _back,
                                      child: const Text('Back'),
                                    ),
                                  ),
                                ),
                        ),
                        Expanded(
                          child: FilledButton(
                            onPressed: _next,
                            child: AnimatedSwitcher(
                              duration: AppDuration.normal,
                              child: Text(
                                isLast ? 'Get started' : 'Continue',
                                key: ValueKey(isLast),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════
// Slide
// ═══════════════════════════════════════════════════════════════════

class _Slide {
  const _Slide({
    required this.title,
    required this.description,
    required this.preview,
  });

  final String title;
  final String description;

  /// Builds the animated preview for progress [t] (0 → 1).
  final Widget Function(double t) preview;
}

class _SlideView extends StatefulWidget {
  const _SlideView({required this.slide, required this.active});

  final _Slide slide;
  final bool active;

  @override
  State<_SlideView> createState() => _SlideViewState();
}

class _SlideViewState extends State<_SlideView>
    with SingleTickerProviderStateMixin {
  late final _anim = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2600),
  );

  bool get _reduceMotion => MediaQuery.of(context).disableAnimations;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (widget.active && !_anim.isAnimating && _anim.value == 0) _play();
  }

  @override
  void didUpdateWidget(covariant _SlideView old) {
    super.didUpdateWidget(old);
    if (widget.active && !old.active) _play();
  }

  void _play() {
    if (_reduceMotion) {
      _anim.value = 1;
    } else {
      // A short pause so the page swipe settles before the preview moves.
      Future.delayed(const Duration(milliseconds: 150), () {
        if (mounted && widget.active) _anim.forward(from: 0);
      });
    }
  }

  @override
  void dispose() {
    _anim.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return LayoutBuilder(
      builder: (context, box) {
        final compact = box.maxHeight < 560;
        return Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // ── Animated preview ──
                  // Sits a little below centre so it reads as one group
                  // with the text; grows up to 10% on large screens.
                  Expanded(
                    child: ExcludeSemantics(
                      child: Align(
                        alignment: const Alignment(0, 0.55),
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(
                            maxWidth: 352,
                            maxHeight: 363,
                          ),
                          child: FittedBox(
                            child: SizedBox(
                              width: 320,
                              height: 330,
                              child: AnimatedBuilder(
                                animation: _anim,
                                builder: (_, _) =>
                                    widget.slide.preview(_anim.value),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  SizedBox(height: compact ? AppSpacing.lg : AppSpacing.xxl),

                  // ── Text ──
                  AnimatedBuilder(
                    animation: _anim,
                    builder: (_, child) {
                      final v = _iv(_anim.value, 0, 0.25);
                      return Opacity(
                        opacity: _reduceMotion ? 1 : 0.35 + 0.65 * v,
                        child: child,
                      );
                    },
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.slide.title,
                          style: theme.textTheme.headlineSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.6,
                            height: 1.15,
                          ),
                        ),
                        const SizedBox(height: AppSpacing.md),
                        Text(
                          widget.slide.description,
                          style: theme.textTheme.bodyLarge?.copyWith(
                            color: AppColors.textSecondary,
                            height: 1.45,
                          ),
                        ),
                      ],
                    ),
                  ),
                  SizedBox(height: compact ? AppSpacing.md : AppSpacing.xl),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

// ═══════════════════════════════════════════════════════════════════
// Animation helpers
// ═══════════════════════════════════════════════════════════════════

/// Progress of [t] through the window [a]–[b], eased, clamped to 0–1.
double _iv(double t, double a, double b, [Curve curve = Curves.easeOutCubic]) {
  if (t <= a) return 0;
  if (t >= b) return 1;
  return curve.transform((t - a) / (b - a));
}

/// Fades and lifts [child] in as [v] goes 0 → 1.
Widget _rise(double v, Widget child, {double dy = 10}) {
  return Opacity(
    opacity: v,
    child: Transform.translate(offset: Offset(0, (1 - v) * dy), child: child),
  );
}

/// Pops [child] in with a slight overshoot as [v] goes 0 → 1.
Widget _pop(double v, Widget child) {
  final s = Curves.easeOutBack.transform(v.clamp(0.0, 1.0));
  return Opacity(
    opacity: v.clamp(0.0, 1.0),
    child: Transform.scale(scale: 0.6 + 0.4 * s, child: child),
  );
}

String _money(num v) => Formatters.currency(v.round());

/// White rounded card used by every preview.
class _Card extends StatelessWidget {
  const _Card({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.06),
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 3,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      child: child,
    );
  }
}

TextStyle _label(BuildContext c) => Theme.of(c).textTheme.bodySmall!.copyWith(
  color: AppColors.textSecondary,
  fontWeight: FontWeight.w500,
);

TextStyle _body(BuildContext c) =>
    Theme.of(c).textTheme.bodyMedium!.copyWith(fontWeight: FontWeight.w500);

const _tabular = [FontFeature.tabularFigures()];

// ═══════════════════════════════════════════════════════════════════
// 1 · A sale being rung up
// ═══════════════════════════════════════════════════════════════════

class _SalePreview extends StatelessWidget {
  const _SalePreview({required this.t});

  final double t;

  static const _items = [
    ('Basmati Rice 5kg', 1, 1450),
    ('Cooking Oil 1L', 1, 620),
    ('Tea 190g', 2, 190),
  ];

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    const total = 2450;
    final count = _iv(t, 0.42, 0.72);
    final paid = _iv(t, 0.78, 0.92);

    return Center(
      child: _Card(
        child: SizedBox(
          width: 268,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Text('New sale', style: _body(context)),
                  const Spacer(),
                  Text('INV-0042', style: _label(context)),
                ],
              ),
              const SizedBox(height: 14),
              for (var i = 0; i < _items.length; i++)
                _rise(
                  _iv(t, 0.05 + i * 0.12, 0.3 + i * 0.12),
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Row(
                      children: [
                        Container(
                          width: 30,
                          height: 30,
                          decoration: BoxDecoration(
                            color: AppColors.muted,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Icon(
                            Icons.inventory_2_outlined,
                            size: 16,
                            color: AppColors.textTertiary,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            _items[i].$1,
                            style: _body(context),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        Text('×${_items[i].$2}  ', style: _label(context)),
                        Text(
                          _money(_items[i].$2 * _items[i].$3),
                          style: _body(
                            context,
                          ).copyWith(fontFeatures: _tabular),
                        ),
                      ],
                    ),
                  ),
                ),
              Divider(height: 14, color: AppColors.border),
              Row(
                children: [
                  Text('Total', style: _body(context)),
                  const Spacer(),
                  Text(
                    _money(total * count),
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                      fontFeatures: _tabular,
                      letterSpacing: -0.4,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              // Charge button that turns into "Paid".
              Container(
                height: 44,
                decoration: BoxDecoration(
                  color: Color.lerp(cs.primary, AppColors.successLight, paid),
                  borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                ),
                alignment: Alignment.center,
                child: paid < 0.5
                    ? Opacity(
                        opacity: 1 - paid * 2,
                        child: Text(
                          'Charge ${_money(total)}',
                          style: TextStyle(
                            color: cs.onPrimary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      )
                    : _pop(
                        (paid - 0.5) * 2,
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.check_circle_rounded,
                              size: 20,
                              color: AppColors.success,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              'Paid · Receipt sent',
                              style: TextStyle(
                                color: AppColors.success,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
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

// ═══════════════════════════════════════════════════════════════════
// 2 · Stock levels, one running low
// ═══════════════════════════════════════════════════════════════════

class _StockPreview extends StatelessWidget {
  const _StockPreview({required this.t});

  final double t;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final fill = _iv(t, 0.05, 0.45);
    final drop = _iv(t, 0.5, 0.8, Curves.easeInOutCubic);
    final alert = _iv(t, 0.8, 0.95);

    // Cooking oil sells down from 24 to 3 and turns amber.
    final oil = (24 - 21 * drop).round();
    final rows = [
      ('Basmati Rice 5kg', 42, false),
      ('Cooking Oil 1L', oil, oil <= 5),
      ('Tea 190g', 35, false),
      ('Sugar 1kg', 28, false),
    ];

    return Stack(
      clipBehavior: Clip.none,
      alignment: Alignment.center,
      children: [
        _Card(
          child: SizedBox(
            width: 268,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Text('Products', style: _body(context)),
                    const Spacer(),
                    Text('In stock', style: _label(context)),
                  ],
                ),
                const SizedBox(height: 14),
                for (final r in rows)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(child: Text(r.$1, style: _body(context))),
                            Text(
                              '${r.$2}',
                              style: _body(context).copyWith(
                                color: r.$3 ? AppColors.warning : null,
                                fontFeatures: _tabular,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(3),
                          child: Stack(
                            children: [
                              Container(height: 5, color: AppColors.muted),
                              FractionallySizedBox(
                                widthFactor: (r.$2 / 60 * fill).clamp(0.0, 1.0),
                                child: Container(
                                  height: 5,
                                  color: r.$3 ? AppColors.warning : cs.primary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
        // "Low stock" alert that pops in over the card's top edge.
        Positioned(
          top: 0,
          right: 0,
          child: _pop(
            alert,
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: AppColors.card,
                borderRadius: BorderRadius.circular(20),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.12),
                    blurRadius: 16,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.warning_amber_rounded,
                    size: 16,
                    color: AppColors.warning,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    'Cooking Oil · 3 left',
                    style: _body(context).copyWith(fontSize: 13),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

// ═══════════════════════════════════════════════════════════════════
// 3 · The week's takings
// ═══════════════════════════════════════════════════════════════════

class _ReportPreview extends StatelessWidget {
  const _ReportPreview({required this.t});

  final double t;

  static const _week = [0.45, 0.6, 0.5, 0.72, 0.64, 0.86, 1.0];
  static const _days = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final count = _iv(t, 0.1, 0.7);
    final badge = _iv(t, 0.7, 0.85);

    return Center(
      child: _Card(
        child: SizedBox(
          width: 268,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('This week', style: _label(context)),
              const SizedBox(height: 4),
              Text(
                _money(48200 * count),
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.6,
                  fontFeatures: _tabular,
                ),
              ),
              const SizedBox(height: 6),
              _rise(
                badge,
                Row(
                  children: [
                    Icon(
                      Icons.trending_up_rounded,
                      size: 16,
                      color: AppColors.success,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      '12% more than last week',
                      style: _label(context).copyWith(color: AppColors.success),
                    ),
                  ],
                ),
                dy: 6,
              ),
              const SizedBox(height: 18),
              SizedBox(
                height: 120,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    for (var i = 0; i < _week.length; i++) ...[
                      if (i > 0) const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            Container(
                              height:
                                  90 *
                                  _week[i] *
                                  _iv(t, 0.08 + i * 0.06, 0.45 + i * 0.06),
                              decoration: BoxDecoration(
                                color: i == _week.length - 1
                                    ? cs.primary
                                    : cs.primary.withValues(alpha: 0.18),
                                borderRadius: BorderRadius.circular(5),
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(_days[i], style: _label(context)),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 14),
              Divider(height: 1, color: AppColors.border),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: _Figure(
                      label: 'Profit',
                      value: _money(12650 * count),
                    ),
                  ),
                  Expanded(
                    child: _Figure(
                      label: 'Expenses',
                      value: _money(3100 * count),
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

class _Figure extends StatelessWidget {
  const _Figure({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: _label(context)),
        const SizedBox(height: 2),
        Text(
          value,
          style: _body(
            context,
          ).copyWith(fontWeight: FontWeight.w600, fontFeatures: _tabular),
        ),
      ],
    );
  }
}

// ═══════════════════════════════════════════════════════════════════
// 4 · Offline sale, then backup when back online
// ═══════════════════════════════════════════════════════════════════

class _OfflinePreview extends StatelessWidget {
  const _OfflinePreview({required this.t});

  final double t;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final saved = _iv(t, 0.1, 0.3);
    final online = t >= 0.45;
    final sync = _iv(t, 0.5, 0.82, Curves.easeInOutCubic);
    final done = _iv(t, 0.82, 0.95);

    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        // Connection pill.
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 300),
          child: _StatusPill(
            key: ValueKey(online),
            icon: online ? Icons.wifi_rounded : Icons.wifi_off_rounded,
            text: online ? 'Back online' : 'No internet',
            color: online ? AppColors.success : AppColors.textSecondary,
          ),
        ),
        const SizedBox(height: 16),
        _Card(
          child: SizedBox(
            width: 268,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _rise(
                  saved,
                  Row(
                    children: [
                      Icon(
                        Icons.check_circle_rounded,
                        size: 22,
                        color: AppColors.success,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Sale saved', style: _body(context)),
                            Text(
                              'INV-0043 · ${_money(1180)}',
                              style: _label(context),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                Divider(height: 1, color: AppColors.border),
                const SizedBox(height: 14),
                Row(
                  children: [
                    SizedBox(
                      width: 22,
                      height: 22,
                      child: done > 0
                          ? _pop(
                              done,
                              Icon(
                                Icons.cloud_done_rounded,
                                size: 22,
                                color: cs.primary,
                              ),
                            )
                          : CircularProgressIndicator(
                              value: online ? sync : 0,
                              strokeWidth: 2.4,
                              backgroundColor: AppColors.muted,
                              color: cs.primary,
                            ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            done > 0
                                ? 'Backed up to Google Drive'
                                : online
                                ? 'Backing up…'
                                : 'Will back up when online',
                            style: _body(context),
                          ),
                          Text(
                            done > 0
                                ? 'Products, sales and customers'
                                : 'Your data is safe on this phone',
                            style: _label(context),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({
    super.key,
    required this.icon,
    required this.text,
    required this.color,
  });

  final IconData icon;
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.06),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(width: 6),
          Text(
            text,
            style: _body(context).copyWith(color: color, fontSize: 13),
          ),
        ],
      ),
    );
  }
}
