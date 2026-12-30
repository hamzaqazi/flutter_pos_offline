import 'package:ad_shop_pos/data/models/product_option.dart';
import 'package:ad_shop_pos/app/shell/shell_controller.dart';
import 'package:ad_shop_pos/app/theme/app_theme.dart';
import 'package:ad_shop_pos/data/models/product_model.dart';
import 'package:ad_shop_pos/modules/cart/cart_controller.dart';
import 'package:ad_shop_pos/modules/products/products_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:ad_shop_pos/modules/scanner/scan_to_cart_page.dart';

/// Full-screen barcode scanner page.
///
/// Opens the device camera and scans barcodes / QR codes.
/// When a code is detected, it returns the scanned value via `Get.back()`.
/// The calling page can then look up the product by barcode/SKU.
class BarcodeScannerPage extends StatefulWidget {
  const BarcodeScannerPage({super.key});

  @override
  State<BarcodeScannerPage> createState() => _BarcodeScannerPageState();
}

class _BarcodeScannerPageState extends State<BarcodeScannerPage> {
  final MobileScannerController _controller = MobileScannerController(
    autoStart: true,
    facing: CameraFacing.back,
    formats: [BarcodeFormat.all],
  );

  bool _hasScanned = false;
  bool _flashOn = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _onDetect(BarcodeCapture capture) {
    if (_hasScanned) return;

    final barcode = capture.barcodes.firstOrNull;
    if (barcode == null || barcode.rawValue == null) return;

    _hasScanned = true;
    _controller.stop();

    // Haptic feedback
    HapticFeedback.mediumImpact();

    // Return the scanned value
    Navigator.of(context).pop(barcode.rawValue);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        foregroundColor: Colors.white,
        title: Text(
          "Scan Barcode / QR Code",
          style: theme.textTheme.titleSmall?.copyWith(
            color: Colors.white,
            fontWeight: FontWeight.bold,
          ),
        ),
        elevation: 0,
        actions: [
          // Flash toggle
          IconButton(
            onPressed: () {
              setState(() => _flashOn = !_flashOn);
              _controller.toggleTorch();
            },
            icon: Icon(
              _flashOn ? Icons.flash_on : Icons.flash_off,
              color: _flashOn ? AppColors.warning : Colors.white70,
            ),
          ),
        ],
      ),
      body: Stack(
        children: [
          // Camera preview
          MobileScanner(controller: _controller, onDetect: _onDetect),

          // Scan overlay
          CustomPaint(painter: ScanOverlayPainter(), size: Size.infinite),

          // Instructions
          Positioned(
            left: 0,
            right: 0,
            bottom: MediaQuery.of(context).size.height * 0.25,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.lg,
                    vertical: AppSpacing.md,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.black54,
                    borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.qr_code_scanner,
                        color: Colors.white70,
                        size: 20,
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Text(
                        "Point camera at a barcode or QR code",
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: Colors.white,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          // Manual entry button
          Positioned(
            left: 0,
            right: 0,
            bottom: MediaQuery.of(context).padding.bottom + AppSpacing.lg,
            child: Center(
              child: TextButton.icon(
                onPressed: () => _showManualEntry(),
                icon: const Icon(
                  Icons.keyboard_outlined,
                  color: Colors.white70,
                  size: 18,
                ),
                label: const Text(
                  "Enter code manually",
                  style: TextStyle(color: Colors.white70),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _showManualEntry() async {
    final controller = TextEditingController();
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text("Enter Code"),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                "Enter the barcode number or SKU from the product",
                style: Theme.of(ctx).textTheme.bodySmall?.copyWith(
                  color: Theme.of(ctx).colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: AppSpacing.lg),
              TextField(
                controller: controller,
                textCapitalization: TextCapitalization.characters,
                autofocus: true,
                decoration: const InputDecoration(
                  hintText: "e.g. 8901234567890 or W0001",
                  prefixIcon: Icon(Icons.qr_code),
                ),
                onSubmitted: (value) {
                  if (value.trim().isNotEmpty) {
                    Navigator.of(ctx).pop(value.trim());
                  }
                },
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(null),
            child: const Text("Cancel"),
          ),
          FilledButton(
            onPressed: () {
              if (controller.text.trim().isNotEmpty) {
                Navigator.of(ctx).pop(controller.text.trim());
              }
            },
            child: const Text("Find"),
          ),
        ],
      ),
    );

    if (result != null && result.isNotEmpty && mounted) {
      _hasScanned = true;
      _controller.stop();
      Navigator.of(context).pop(result); // close scanner with result
    }
  }
}

/// Custom painter that draws a semi-transparent overlay with a
/// rectangular cutout in the center for the scan area.
class ScanOverlayPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    const scanAreaSize = 260.0;
    const cornerLength = 30.0;
    const cornerWidth = 4.0;

    final scanRect = Rect.fromCenter(
      center: Offset(size.width / 2, size.height / 2 - 40),
      width: scanAreaSize,
      height: scanAreaSize,
    );

    // Dark overlay with cutout
    final overlayPaint = Paint()..color = Colors.black54;
    final overlayPath = Path()
      ..addRect(Rect.fromLTWH(0, 0, size.width, size.height))
      ..addRRect(RRect.fromRectAndRadius(scanRect, Radius.zero))
      ..fillType = PathFillType.evenOdd;
    canvas.drawPath(overlayPath, overlayPaint);

    // Corner accents
    final cornerPaint = Paint()
      ..color = AppColors.accent
      ..strokeWidth = cornerWidth
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;

    // Top-left
    canvas.drawLine(
      Offset(scanRect.left, scanRect.top + cornerLength),
      Offset(scanRect.left, scanRect.top),
      cornerPaint,
    );
    canvas.drawLine(
      Offset(scanRect.left, scanRect.top),
      Offset(scanRect.left + cornerLength, scanRect.top),
      cornerPaint,
    );

    // Top-right
    canvas.drawLine(
      Offset(scanRect.right - cornerLength, scanRect.top),
      Offset(scanRect.right, scanRect.top),
      cornerPaint,
    );
    canvas.drawLine(
      Offset(scanRect.right, scanRect.top),
      Offset(scanRect.right, scanRect.top + cornerLength),
      cornerPaint,
    );

    // Bottom-left
    canvas.drawLine(
      Offset(scanRect.left, scanRect.bottom - cornerLength),
      Offset(scanRect.left, scanRect.bottom),
      cornerPaint,
    );
    canvas.drawLine(
      Offset(scanRect.left, scanRect.bottom),
      Offset(scanRect.left + cornerLength, scanRect.bottom),
      cornerPaint,
    );

    // Bottom-right
    canvas.drawLine(
      Offset(scanRect.right - cornerLength, scanRect.bottom),
      Offset(scanRect.right, scanRect.bottom),
      cornerPaint,
    );
    canvas.drawLine(
      Offset(scanRect.right, scanRect.bottom - cornerLength),
      Offset(scanRect.right, scanRect.bottom),
      cornerPaint,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Utility to open the barcode scanner and process the result.
class BarcodeScannerHelper {
  /// Open the barcode scanner and return the raw scanned code.
  /// Does NOT process the code — just returns it.
  /// Useful for filling barcode fields in product add/edit dialogs.
  static Future<String?> scanAndLookupRaw() async {
    final result = await Get.to<String>(
      () => const BarcodeScannerPage(),
      transition: Transition.downToUp,
      duration: const Duration(milliseconds: 300),
    );
    return result;
  }

  /// Open the barcode scanner and handle the result.
  /// [onScanned] receives the scanned code string.
  static Future<void> scanAndLookup({
    required Function(String code) onScanned,
  }) async {
    final result = await Get.to<String>(
      () => const BarcodeScannerPage(),
      transition: Transition.downToUp,
      duration: const Duration(milliseconds: 300),
    );

    if (result != null && result.isNotEmpty) {
      onScanned(result);
    }
  }

  /// Open the scanner in keep-scanning mode: every code read goes into the
  /// cart and the scanner stays open until Done. Lands on the cart when
  /// something was added.
  static Future<void> scanToCart() async {
    final added = await Get.to<int>(
      () => const ScanToCartPage(),
      transition: Transition.downToUp,
      duration: const Duration(milliseconds: 300),
    );
    if ((added ?? 0) > 0) ShellController.to.goCart();
  }

  /// Look up [code] (barcode first, then SKU) and add one to the cart if
  /// there is stock. Shows nothing; the caller tells the user.
  static ScanResult addCodeToCart(String code) {
    final cart = Get.find<CartController>();
    final product = Get.find<ProductsController>().findByBarcodeOrSku(code);
    if (product == null) return ScanResult(ScanOutcome.notFound, code);
    final stock = cart.stockOf(product);
    final inCart = cart.quantityOf(product.id);
    if (stock <= 0) {
      return ScanResult(ScanOutcome.outOfStock, code, product: product);
    }
    if (inCart + 1 > stock) {
      return ScanResult(
        ScanOutcome.noMoreStock,
        code,
        product: product,
        inCart: inCart,
        stock: stock,
      );
    }
    // A scan can't stop to ask: products with sizes go in with the first
    // size and no add-ons. Tap the product instead to pick.
    cart.addToCart(
      product,
      choice: OptionChoice.defaultsFor(product.optionGroups),
    );
    return ScanResult(
      ScanOutcome.added,
      code,
      product: product,
      inCart: inCart + 1,
      stock: stock,
    );
  }

  /// Look up a scanned/entered code and add it to cart, with a snackbar
  /// saying what happened.
  static void addSkuToCart(String code) {
    final r = addCodeToCart(code);
    Get.snackbar(
      r.title,
      r.message,
      snackPosition: SnackPosition.BOTTOM,
      margin: const EdgeInsets.all(AppSpacing.md),
      duration: Duration(
        milliseconds: r.outcome == ScanOutcome.added ? 1200 : 2000,
      ),
    );
  }

  /// Look up a scanned/entered code and navigate to product edit.
  static void findProductByCode(String code) {
    final productsController = Get.find<ProductsController>();

    final product = productsController.findByBarcodeOrSku(code);
    if (product != null) {
      productsController.selectedCategory.value = 'All';
      productsController.searchQuery.value = product.name;
      ShellController.to.goProducts();
      Get.snackbar(
        "Product found",
        "${product.name} — ${product.category}",
        snackPosition: SnackPosition.BOTTOM,
        duration: const Duration(milliseconds: 1500),
      );
    } else {
      Get.snackbar(
        "Not found",
        "No product with barcode or SKU \"$code\"",
        snackPosition: SnackPosition.BOTTOM,
      );
    }
  }
}

/// What happened to a scanned code.
enum ScanOutcome { added, notFound, outOfStock, noMoreStock }

class ScanResult {
  const ScanResult(
    this.outcome,
    this.code, {
    this.product,
    this.inCart = 0,
    this.stock = 0,
  });

  final ScanOutcome outcome;
  final String code;
  final ProductModel? product;

  /// Units of the product in the cart after the scan.
  final int inCart;
  final int stock;

  bool get ok => outcome == ScanOutcome.added;

  String get title => switch (outcome) {
    ScanOutcome.added => 'Added to cart',
    ScanOutcome.notFound => 'Not found',
    ScanOutcome.outOfStock => 'Out of stock',
    ScanOutcome.noMoreStock => 'Not enough stock',
  };

  String get message => switch (outcome) {
    ScanOutcome.added =>
      inCart > 1 ? '${product!.name} × $inCart' : product!.name,
    ScanOutcome.notFound => 'No product with barcode or SKU "$code"',
    ScanOutcome.outOfStock => '${product!.name} is out of stock',
    ScanOutcome.noMoreStock =>
      'Only $stock ${product!.name} in stock, all in the cart',
  };
}
