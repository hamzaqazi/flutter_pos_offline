import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// "Fly to cart" feedback: a thumbnail of the tapped product travels along a
/// curve from where it was tapped into the Cart tab, then the cart badge
/// bounces.
///
/// The tab bar is wrapped in [FlyToCartTarget]; [FlyToCart.run] aims at
/// the Cart slot inside it. When there is no tab bar on screen, or the user
/// has reduced motion turned on, [run] returns false so the caller can fall
/// back to a plain confirmation.
class FlyToCart {
  FlyToCart._();

  /// Context of the tab bar currently on screen, registered by
  /// [FlyToCartTarget]. Deliberately not a GlobalKey: during a route
  /// transition two AppShells can be alive at once, and a shared GlobalKey
  /// would then be "used twice". The most recently mounted bar wins.
  static BuildContext? _target;

  /// Index and count of tabs, so the Cart slot can be located.
  static const int cartTabIndex = 2;
  static const int tabCount = 5;

  /// Bumped every time an item lands — the cart badge listens to it.
  static final RxInt landed = 0.obs;

  static const Duration _duration = Duration(milliseconds: 620);

  /// Starts the animation from [from] (global rect of the source thumbnail).
  /// Returns false if it could not run.
  static bool run(
    BuildContext context, {
    required Rect from,
    required Widget thumbnail,
  }) {
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) return false;

    final barBox =
        (_target != null && _target!.mounted
                ? _target!.findRenderObject()
                : null)
            as RenderBox?;
    if (barBox == null || !barBox.attached || !barBox.hasSize) return false;

    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (overlay == null) return false;

    // Cart slot: centre of the 3rd of 5 equal columns, at icon height.
    final barOrigin = barBox.localToGlobal(Offset.zero);
    final slotWidth = barBox.size.width / tabCount;
    final target = Offset(
      barOrigin.dx + slotWidth * (cartTabIndex + 0.5),
      barOrigin.dy + 22,
    );

    late OverlayEntry entry;
    entry = OverlayEntry(
      builder: (_) => _Flight(
        from: from,
        to: target,
        duration: _duration,
        onDone: () {
          entry.remove();
          landed.value++;
        },
        child: thumbnail,
      ),
    );
    overlay.insert(entry);
    return true;
  }
}

class _Flight extends StatefulWidget {
  const _Flight({
    required this.from,
    required this.to,
    required this.duration,
    required this.onDone,
    required this.child,
  });

  final Rect from;
  final Offset to;
  final Duration duration;
  final VoidCallback onDone;
  final Widget child;

  @override
  State<_Flight> createState() => _FlightState();
}

class _FlightState extends State<_Flight> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: widget.duration,
  );
  late final Animation<double> _t = CurvedAnimation(
    parent: _c,
    curve: Curves.easeInOutCubic,
  );

  @override
  void initState() {
    super.initState();
    _c.forward().whenComplete(widget.onDone);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  /// Quadratic Bézier from the source centre to the cart, bowing upward
  /// first so the path reads as a toss rather than a slide.
  Offset _point(double t) {
    final p0 = widget.from.center;
    final p2 = widget.to;
    final p1 = Offset(
      p0.dx + (p2.dx - p0.dx) * 0.35,
      (p0.dy < p2.dy ? p0.dy : p2.dy) - 90,
    );
    final u = 1 - t;
    return p0 * (u * u) + p1 * (2 * u * t) + p2 * (t * t);
  }

  @override
  Widget build(BuildContext context) {
    final startSize = widget.from.shortestSide.clamp(40.0, 96.0);
    const endSize = 22.0;

    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _t,
        builder: (context, child) {
          final t = _t.value;
          final size = startSize + (endSize - startSize) * t;
          final c = _point(t);
          return Stack(
            children: [
              Positioned(
                left: c.dx - size / 2,
                top: c.dy - size / 2,
                width: size,
                height: size,
                child: Opacity(
                  opacity: t < 0.85 ? 1 : (1 - (t - 0.85) / 0.15) * 0.8 + 0.2,
                  child: child,
                ),
              ),
            ],
          );
        },
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.18),
                blurRadius: 10,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: widget.child,
          ),
        ),
      ),
    );
  }
}

/// Wraps the cart tab icon and gives it a short bounce each time an item
/// lands.
class CartLandingBounce extends StatelessWidget {
  const CartLandingBounce({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      final n = FlyToCart.landed.value;
      if (n == 0) return child;
      return TweenAnimationBuilder<double>(
        key: ValueKey(n),
        tween: Tween(begin: 1.3, end: 1.0),
        duration: const Duration(milliseconds: 420),
        curve: Curves.elasticOut,
        builder: (_, scale, c) => Transform.scale(scale: scale, child: c),
        child: child,
      );
    });
  }
}

/// Marks the widget the fly-to-cart animation aims at (the tab bar).
class FlyToCartTarget extends StatefulWidget {
  const FlyToCartTarget({super.key, required this.child});
  final Widget child;

  @override
  State<FlyToCartTarget> createState() => _FlyToCartTargetState();
}

class _FlyToCartTargetState extends State<FlyToCartTarget> {
  @override
  void initState() {
    super.initState();
    FlyToCart._target = context;
  }

  @override
  void dispose() {
    if (identical(FlyToCart._target, context)) FlyToCart._target = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
