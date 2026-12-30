import 'package:ad_shop_pos/app/utils/formatters.dart';
import 'package:ad_shop_pos/data/services/settings_service.dart';
import 'package:ad_shop_pos/modules/cart/cart_controller.dart';
import 'package:ad_shop_pos/modules/printer/thermal_printer_service.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';

/// Kitchen slips and table tabs for cafés and restaurants.
class Kitchen {
  Kitchen._();

  static CartController get _cart => Get.find<CartController>();

  /// Slips print by themselves (on send and on charge) only once a printer
  /// is paired; until then the shop isn't nagged on every order.
  static bool get autoPrint =>
      SettingsService.getSettings().kitchenSlips &&
      SettingsService.getReceiptSettings().hasPrinter;

  /// Prints a slip for what in the cart the kitchen doesn't have yet, and
  /// marks it sent. [token] goes on the slip when the order has one. True
  /// when printed (or nothing was waiting).
  static Future<bool> printUnsent({int token = 0}) async {
    final cart = _cart;
    final lines = [
      for (final i in cart.cartItems)
        if (i.unsent > 0) (i.unsent, i.product.name),
    ];
    if (lines.isEmpty) return true;
    final addition = cart.cartItems.any((i) => i.sent > 0);
    final ok = await ThermalPrinterService.printKitchenSlip(
      lines: lines,
      header: cart.orderLabel,
      token: token,
      addition: addition,
    );
    if (ok) cart.markAllSent();
    return ok;
  }

  /// Puts the order on its table as an open tab, printing a kitchen slip
  /// for anything new first when the shop uses them. Either way what was
  /// sent is marked "in kitchen", so more added later shows as new.
  static Future<void> sendToTable() async {
    final cart = _cart;
    final table = cart.table.value;
    if (table.isEmpty || cart.cartItems.isEmpty) return;
    var printed = true;
    if (autoPrint && cart.unsentCount > 0) {
      // Marked as with the kitchen only once the slip prints, so a failed
      // slip can be printed again from the tab.
      printed = await printUnsent();
    } else {
      // No slip to print: the order is told to the kitchen by voice, and
      // the tab still shows what has gone through.
      cart.markAllSent();
    }
    HapticFeedback.mediumImpact();
    final total = cart.totalAmount;
    cart.holdCart(label: table, announce: false);
    Get.snackbar(
      'Sent to $table',
      printed
          ? 'Open tab · ${Formatters.currency(total)}. Tap the table to add more or charge.'
          : 'Open tab saved. The kitchen slip didn\'t print: open the table '
                'and print it again.',
      snackPosition: SnackPosition.BOTTOM,
    );
  }
}
