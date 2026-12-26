import 'dart:async';

import 'package:ad_shop_pos/app/theme/app_theme.dart';
import 'package:ad_shop_pos/app/utils/formatters.dart';
import 'package:ad_shop_pos/modules/cart/cart_controller.dart';
import 'package:ad_shop_pos/modules/scanner/barcode_scanner_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

/// Decides which camera reads count. The camera reports the same barcode
/// many times a second, so a code is taken once and then ignored while it
/// stays in view; scanning it again after a moment adds another one.
class ScanGate {
  ScanGate({
    this.sameCode = const Duration(milliseconds: 1500),
    this.anyCode = const Duration(milliseconds: 600),
  });

  /// How long the same code is ignored after it was taken.
  final Duration sameCode;

  /// How long any code is ignored after one was taken.
  final Duration anyCode;

  String? _last;
  DateTime? _at;

  /// Whether to take [code] read at [now].
  bool accept(String code, DateTime now) {
    final at = _at;
    if (at != null) {
      final since = now.difference(at);
      if (since < anyCode) return false;
      if (code == _last && since < sameCode) return false;
    }
    _last = code;
    _at = now;
    return true;
  }

  /// Ignore [code] while it is still in view, after a read was refused.
  void hold(String code, DateTime now) {
    if (code == _last) _at = now;
  }
}

/// The scanner in keep-scanning mode: each barcode read goes straight into
/// the cart, and the page stays open with a running total until Done.
/// Pops with the number of items added.
class ScanToCartPage extends StatefulWidget {
  const ScanToCartPage({super.key});

  @override
  State<ScanToCartPage> createState() => _ScanToCartPageState();
}

class _ScanToCartPageState extends State<ScanToCartPage> {
  final _camera = MobileScannerController(
    autoStart: true,
    facing: CameraFacing.back,
    formats: [BarcodeFormat.all],
  );
  final _gate = ScanGate();
  CartController get _cart => Get.find<CartController>();

  bool _flashOn = false;
  int _added = 0;
  ScanResult? _last;
  int _lastId = 0;
  Timer? _hide;

  @override
  void dispose() {
    _hide?.cancel();
    _camera.dispose();
    super.dispose();
  }

  void _onDetect(BarcodeCapture capture) {
    final code = capture.barcodes.firstOrNull?.rawValue?.trim();
    if (code == null || code.isEmpty) return;
    final now = DateTime.now();
    if (!_gate.accept(code, now)) {
      _gate.hold(code, now);
      return;
    }
    take(code);
  }

  /// Adds [code] to the cart and shows what happened.
  @visibleForTesting
  void take(String code) {
    final r = BarcodeScannerHelper.addCodeToCart(code);
    if (r.ok) {
      HapticFeedback.mediumImpact();
      SystemSound.play(SystemSoundType.click);
      _added++;
    } else {
      HapticFeedback.heavyImpact();
    }
    _hide?.cancel();
    setState(() {
      _last = r;
      _lastId++;
    });
    _hide = Timer(Duration(seconds: r.ok ? 2 : 4), () {
      if (mounted) setState(() => _last = null);
    });
  }

  Future<void> _enterCode() async {
    final ctl = TextEditingController();
    final code = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Enter code'),
        content: TextField(
          controller: ctl,
          autofocus: true,
          textCapitalization: TextCapitalization.characters,
          decoration: const InputDecoration(
            hintText: 'Barcode or SKU',
            prefixIcon: Icon(Icons.qr_code_rounded),
          ),
          onSubmitted: (v) => Navigator.of(ctx).pop(v.trim()),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(ctl.text.trim()),
            child: const Text('Add'),
          ),
        ],
      ),
    );
    if (code != null && code.isNotEmpty && mounted) take(code);
  }

  void _done() => Navigator.of(context).pop(_added);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final bottom = MediaQuery.of(context).padding.bottom;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _done();
      },
      child: Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          foregroundColor: Colors.white,
          elevation: 0,
          leading: IconButton(
            tooltip: 'Close',
            onPressed: _done,
            icon: const Icon(Icons.close_rounded),
          ),
          title: Text(
            'Scan items',
            style: theme.textTheme.titleMedium?.copyWith(color: Colors.white),
          ),
          actions: [
            IconButton(
              tooltip: _flashOn ? 'Flash off' : 'Flash on',
              onPressed: () {
                setState(() => _flashOn = !_flashOn);
                _camera.toggleTorch();
              },
              icon: Icon(
                _flashOn ? Icons.flash_on_rounded : Icons.flash_off_rounded,
                color: _flashOn ? AppColors.warning : Colors.white70,
              ),
            ),
          ],
        ),
        body: Column(
          children: [
            Expanded(
              child: Stack(
                children: [
                  MobileScanner(controller: _camera, onDetect: _onDetect),
                  CustomPaint(
                    painter: ScanOverlayPainter(),
                    size: Size.infinite,
                  ),
                  Positioned(
                    left: AppSpacing.lg,
                    right: AppSpacing.lg,
                    bottom: AppSpacing.lg,
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 180),
                      child: _last == null
                          ? _Hint(
                              key: const ValueKey('hint'),
                              text: _added == 0
                                  ? 'Point the camera at a barcode'
                                  : 'Scan the next item',
                            )
                          : _ResultBanner(
                              key: ValueKey(_lastId),
                              result: _last!,
                            ),
                    ),
                  ),
                ],
              ),
            ),
            // Running total and Done.
            Container(
              color: theme.colorScheme.surface,
              padding: EdgeInsets.fromLTRB(
                AppSpacing.lg,
                AppSpacing.md,
                AppSpacing.lg,
                bottom + AppSpacing.md,
              ),
              child: Obx(() {
                final items = _cart.totalItems;
                final total = _cart.totalAmount;
                return Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            items == 0
                                ? 'Cart is empty'
                                : '$items item${items == 1 ? '' : 's'} · '
                                      '${Formatters.currency(total)}',
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontFeatures: AppText.tabular,
                            ),
                          ),
                          GestureDetector(
                            onTap: _enterCode,
                            child: Padding(
                              padding: const EdgeInsets.only(top: 2),
                              child: Text(
                                'Type a code instead',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: theme.colorScheme.secondary,
                                  decoration: TextDecoration.underline,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: AppSpacing.md),
                    SizedBox(
                      height: 48,
                      child: FilledButton(
                        onPressed: _done,
                        child: Text(
                          _added > 0 ? 'Done' : 'Close',
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ),
                    ),
                  ],
                );
              }),
            ),
          ],
        ),
      ),
    );
  }
}

class _Hint extends StatelessWidget {
  const _Hint({super.key, required this.text});
  final String text;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.lg,
          vertical: AppSpacing.sm,
        ),
        decoration: BoxDecoration(
          color: Colors.black54,
          borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
        ),
        child: Text(
          text,
          style: Theme.of(
            context,
          ).textTheme.bodyMedium?.copyWith(color: Colors.white),
        ),
      ),
    );
  }
}

class _ResultBanner extends StatelessWidget {
  const _ResultBanner({super.key, required this.result});
  final ScanResult result;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ok = result.ok;
    final p = result.product;
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.lg,
        vertical: AppSpacing.md,
      ),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
      ),
      child: Row(
        children: [
          Icon(
            ok ? Icons.check_circle_rounded : Icons.error_outline_rounded,
            color: ok ? AppColors.seed : AppColors.danger,
            size: 22,
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  ok ? result.message : result.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyLarge,
                ),
                if (!ok)
                  Text(
                    result.message,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall,
                  ),
              ],
            ),
          ),
          if (ok && p != null) ...[
            const SizedBox(width: AppSpacing.sm),
            Text(
              Formatters.currency(p.discountedPrice),
              style: theme.textTheme.bodyLarge?.copyWith(
                fontFeatures: AppText.tabular,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
