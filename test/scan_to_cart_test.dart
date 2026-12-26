import 'package:ad_shop_pos/data/models/product_model.dart';
import 'package:ad_shop_pos/modules/scanner/barcode_scanner_page.dart';
import 'package:ad_shop_pos/modules/scanner/scan_to_cart_page.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final t0 = DateTime(2026, 12, 26, 12);
  DateTime at(int ms) => t0.add(Duration(milliseconds: ms));

  group('ScanGate', () {
    test('takes a code once while it stays in view', () {
      final g = ScanGate();
      expect(g.accept('A', at(0)), isTrue);
      // The camera keeps reporting it.
      for (var ms = 50; ms <= 1400; ms += 50) {
        expect(g.accept('A', at(ms)), isFalse, reason: '$ms ms');
      }
    });

    test('ignores a code held in front of the camera for a long time', () {
      final g = ScanGate();
      expect(g.accept('A', at(0)), isTrue);
      // Still in view: each refused read pushes the window on.
      for (var ms = 100; ms <= 5000; ms += 100) {
        final now = at(ms);
        if (!g.accept('A', now)) g.hold('A', now);
        expect(g.accept('A', now), isFalse, reason: '$ms ms');
      }
      // Taken away, then scanned again: a second one.
      expect(g.accept('A', at(7000)), isTrue);
    });

    test('takes the same code again after a pause', () {
      final g = ScanGate();
      expect(g.accept('A', at(0)), isTrue);
      expect(g.accept('A', at(1600)), isTrue);
    });

    test('takes a different code after a short gap, not instantly', () {
      final g = ScanGate();
      expect(g.accept('A', at(0)), isTrue);
      expect(g.accept('B', at(300)), isFalse);
      expect(g.accept('B', at(700)), isTrue);
      expect(g.accept('A', at(1400)), isTrue);
    });
  });

  group('ScanResult', () {
    final shawl = ProductModel(
      id: 's',
      name: 'Pashmina Shawl',
      category: 'General',
      price: 4500,
      purchasePrice: 2800,
      stock: 3,
    );

    test('says what happened', () {
      expect(
        ScanResult(ScanOutcome.added, 'X', product: shawl, inCart: 1).message,
        'Pashmina Shawl',
      );
      expect(
        ScanResult(ScanOutcome.added, 'X', product: shawl, inCart: 3).message,
        'Pashmina Shawl × 3',
      );
      expect(
        const ScanResult(ScanOutcome.notFound, '12345').message,
        'No product with barcode or SKU "12345"',
      );
      expect(
        ScanResult(ScanOutcome.outOfStock, 'X', product: shawl).title,
        'Out of stock',
      );
      expect(
        ScanResult(
          ScanOutcome.noMoreStock,
          'X',
          product: shawl,
          inCart: 3,
          stock: 3,
        ).message,
        'Only 3 Pashmina Shawl in stock, all in the cart',
      );
      expect(ScanResult(ScanOutcome.added, 'X', product: shawl).ok, isTrue);
      expect(const ScanResult(ScanOutcome.notFound, 'X').ok, isFalse);
    });
  });
}
