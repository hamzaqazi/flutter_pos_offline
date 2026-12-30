import 'package:ad_shop_pos/app/theme/app_theme.dart';
import 'package:ad_shop_pos/app/shell/shell_controller.dart';
import 'package:ad_shop_pos/app/widgets/fly_to_cart.dart';
import 'package:ad_shop_pos/data/services/settings_service.dart';
import 'package:ad_shop_pos/modules/cart/cart_page.dart';
import 'package:ad_shop_pos/modules/dashboard/dashboard_page.dart';
import 'package:ad_shop_pos/modules/products/products_controller.dart';
import 'package:ad_shop_pos/modules/products/products_page.dart';
import 'package:ad_shop_pos/modules/sales/sales_history_page.dart';
import 'package:ad_shop_pos/modules/settings/settings_page.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:ad_shop_pos/modules/cart/cart_controller.dart';

/// Main navigation shell — hosts all 5 tab pages in an [IndexedStack].
///
/// Tab switching is instant (no rebuild/splash) because all pages stay alive.
/// The bottom nav is a standard docked tab bar that reserves its own space;
/// tab pages add a small [AppSpacing.navClearance] of breathing room below
/// their scrollable content.
class AppShell extends StatelessWidget {
  const AppShell({super.key});

  static const _destinations = [
    _NavDestination(
      icon: Icons.home_outlined,
      activeIcon: Icons.home_rounded,
      label: 'Home',
    ),
    _NavDestination(
      icon: Icons.inventory_2_outlined,
      activeIcon: Icons.inventory_2_rounded,
      label: 'Products',
    ),
    _NavDestination(
      icon: Icons.shopping_cart_outlined,
      activeIcon: Icons.shopping_cart_rounded,
      label: 'Cart',
    ),
    _NavDestination(
      icon: Icons.receipt_long_outlined,
      activeIcon: Icons.receipt_long_rounded,
      label: 'Sales',
    ),
    _NavDestination(
      icon: Icons.more_horiz_rounded,
      activeIcon: Icons.more_horiz_rounded,
      label: 'More',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final shellCtrl = Get.find<ShellController>();

    return Obx(() {
      final index = shellCtrl.currentIndex;

      return Scaffold(
        body: IndexedStack(
          index: index,
          children: const [
            DashboardPage(),
            ProductsPage(),
            CartPage(),
            SalesHistoryPage(),
            SettingsPage(),
          ],
        ),
        bottomNavigationBar: RepaintBoundary(
          child: _TabBar(
            selectedIndex: index,
            destinations: _destinations,
            onSelect: shellCtrl.switchTab,
          ),
        ),
      );
    });
  }
}

/// Standard docked tab bar with a hairline top separator. Active tab is
/// tinted green; Products shows the low-stock count and Cart the item count.
class _TabBar extends StatelessWidget {
  const _TabBar({
    required this.selectedIndex,
    required this.destinations,
    required this.onSelect,
  });

  final int selectedIndex;
  final List<_NavDestination> destinations;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return FlyToCartTarget(
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: cs.outlineVariant, width: 0.5)),
        ),
        child: NavigationBar(
          selectedIndex: selectedIndex,
          onDestinationSelected: onSelect,
          destinations: [
            for (var i = 0; i < destinations.length; i++)
              NavigationDestination(
                icon: _wrapBadge(i, Icon(destinations[i].icon)),
                selectedIcon: _wrapBadge(i, Icon(destinations[i].activeIcon)),
                label: destinations[i].label,
              ),
          ],
        ),
      ),
    );
  }

  Widget _wrapBadge(int i, Widget icon) {
    if (i == 1) return _LowStockBadge(child: icon);
    if (i == 2) return CartLandingBounce(child: _CartCountBadge(child: icon));
    return icon;
  }
}

/// Cart item count, overlaid on the Cart tab icon.
class _CartCountBadge extends StatelessWidget {
  const _CartCountBadge({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    try {
      final cart = Get.find<CartController>();
      return Obx(() {
        final count = cart.totalItems;
        return Badge(
          isLabelVisible: count > 0,
          backgroundColor: Theme.of(context).colorScheme.primary,
          label: Text('$count'),
          child: child,
        );
      });
    } catch (_) {
      return child;
    }
  }
}

/// Low-stock count badge, overlaid on the Products nav icon.
class _LowStockBadge extends StatelessWidget {
  const _LowStockBadge({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    try {
      final ctrl = Get.find<ProductsController>();
      final settings = SettingsService.getSettings();
      return Obx(() {
        final count = ctrl.products
            .where((p) => p.isLowStock(settings.lowStockThreshold))
            .length;
        if (count == 0) return child;
        return Badge(label: Text('$count'), isLabelVisible: true, child: child);
      });
    } catch (_) {
      return child;
    }
  }
}

/// Navigation destination data.
class _NavDestination {
  final IconData icon;
  final IconData activeIcon;
  final String label;

  const _NavDestination({
    required this.icon,
    required this.activeIcon,
    required this.label,
  });
}
