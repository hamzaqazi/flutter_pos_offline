import 'package:ad_shop_pos/app/routes/app_routes.dart';
import 'package:ad_shop_pos/app/theme/app_theme.dart';
import 'package:ad_shop_pos/data/services/license_service.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:hive/hive.dart';

class OnboardingPage extends StatefulWidget {
  const OnboardingPage({super.key});

  static const _completeKey = 'onboarding_complete';

  static bool get isComplete =>
      Hive.box('settings').get(_completeKey, defaultValue: false) as bool;

  @override
  State<OnboardingPage> createState() => _OnboardingPageState();
}

class _OnboardingPageState extends State<OnboardingPage> {
  final _pageController = PageController();
  int _page = 0;

  static const _slides = [
    _OnboardingSlide(
      title: 'Sell faster',
      description:
          'Ring up products, take payment and print or share a receipt in a few taps.',
      icon: Icons.point_of_sale_outlined,
      highlights: ['Quick checkout', 'Clear receipts'],
    ),
    _OnboardingSlide(
      title: 'Keep stock in check',
      description:
          'Products and stock stay organised, and items running low are easy to spot.',
      icon: Icons.inventory_2_outlined,
      highlights: ['Stock at a glance', 'Low-stock alerts'],
    ),
    _OnboardingSlide(
      title: 'Know your numbers',
      description:
          'See sales, profit and expenses for any day or month, without a spreadsheet.',
      icon: Icons.bar_chart_rounded,
      highlights: ['Daily totals', 'Simple reports'],
    ),
    _OnboardingSlide(
      title: 'Works offline',
      description:
          'Keep selling without internet. Your data stays on this device, with backup when you are online.',
      icon: Icons.cloud_off_outlined,
      highlights: ['No internet needed', 'Backup when online'],
    ),
  ];

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  Future<void> _finish() async {
    await Hive.box('settings').put(OnboardingPage._completeKey, true);
    if (mounted) Get.offAllNamed(_startRoute());
  }

  /// Where to land once onboarding is done, based on the current license /
  /// trial state rather than assuming a fresh install. Onboarding can
  /// reappear after a backup restore, so an activated shop (or one on a free
  /// trial) must go back into the app — only a genuinely un-activated device
  /// is sent to activation.
  String _startRoute() {
    if (LicenseService.isTrialActive && !LicenseService.isActivated) {
      return LicenseService.isPinEnabled ? Routes.pinLock : Routes.dashboard;
    }
    if (!LicenseService.isActivated) {
      return Routes.activation;
    }
    return LicenseService.isPinEnabled ? Routes.pinLock : Routes.dashboard;
  }

  void _next() {
    if (_page == _slides.length - 1) {
      _finish();
      return;
    }
    _pageController.nextPage(
      duration: AppDuration.normal,
      curve: Curves.easeOutCubic,
    );
  }

  void _back() {
    if (_page > 0) {
      _pageController.previousPage(
        duration: AppDuration.normal,
        curve: Curves.easeOutCubic,
      );
    }
  }

  Future<void> _skip() => _finish();

  @override
  Widget build(BuildContext context) {
    final isLast = _page == _slides.length - 1;
    final cs = Theme.of(context).colorScheme;

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.xl,
                AppSpacing.sm,
                AppSpacing.md,
                0,
              ),
              child: Row(
                children: [
                  const _BrandMark(),
                  const Spacer(),
                  if (!isLast)
                    TextButton(onPressed: _skip, child: const Text('Skip')),
                ],
              ),
            ),
            Expanded(
              child: PageView.builder(
                controller: _pageController,
                itemCount: _slides.length,
                onPageChanged: (value) => setState(() => _page = value),
                itemBuilder: (context, index) =>
                    _SlideView(slide: _slides[index]),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.xl,
                0,
                AppSpacing.xl,
                AppSpacing.xl,
              ),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: List.generate(
                      _slides.length,
                      (index) => AnimatedContainer(
                        duration: AppDuration.fast,
                        margin: const EdgeInsets.symmetric(horizontal: 3),
                        width: 7,
                        height: 7,
                        decoration: BoxDecoration(
                          color: index == _page
                              ? cs.onSurface
                              : cs.outlineVariant,
                          shape: BoxShape.circle,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xl),
                  Row(
                    children: [
                      if (_page > 0) ...[
                        Expanded(
                          child: OutlinedButton(
                            onPressed: _back,
                            child: const Text('Back'),
                          ),
                        ),
                        const SizedBox(width: AppSpacing.md),
                      ],
                      Expanded(
                        flex: _page > 0 ? 2 : 1,
                        child: FilledButton(
                          onPressed: _next,
                          child: Text(isLast ? 'Get started' : 'Continue'),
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
    );
  }
}

class _BrandMark extends StatelessWidget {
  const _BrandMark();

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Row(
      children: [
        Image.asset(
          'lib/assets/images/cn_pos_logo_rm.png',
          width: 32,
          height: 32,
          color: cs.primary,
        ),
        const SizedBox(width: AppSpacing.sm),
        Text(
          'Codynest POS',
          style: Theme.of(
            context,
          ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
        ),
      ],
    );
  }
}

class _SlideView extends StatelessWidget {
  const _SlideView({required this.slide});

  final _OnboardingSlide slide;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    return LayoutBuilder(
      builder: (context, constraints) {
        return SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 440),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 64,
                      height: 64,
                      decoration: BoxDecoration(
                        color: AppColors.card,
                        borderRadius: BorderRadius.circular(
                          AppSpacing.radiusLg,
                        ),
                      ),
                      child: Icon(slide.icon, size: 32, color: cs.primary),
                    ),
                    const SizedBox(height: AppSpacing.xl),
                    Text(
                      slide.title,
                      style: theme.textTheme.headlineMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.5,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    Text(
                      slide.description,
                      style: theme.textTheme.bodyLarge?.copyWith(
                        color: cs.onSurfaceVariant,
                        height: 1.45,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xl),
                    for (final text in slide.highlights)
                      Padding(
                        padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                        child: Row(
                          children: [
                            Icon(
                              Icons.check_rounded,
                              size: 20,
                              color: cs.primary,
                            ),
                            const SizedBox(width: AppSpacing.sm),
                            Text(text, style: theme.textTheme.bodyMedium),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _OnboardingSlide {
  const _OnboardingSlide({
    required this.title,
    required this.description,
    required this.icon,
    required this.highlights,
  });

  final String title;
  final String description;
  final IconData icon;
  final List<String> highlights;
}
