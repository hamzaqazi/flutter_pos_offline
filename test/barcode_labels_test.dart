import 'package:ad_shop_pos/data/models/product_model.dart';
import 'package:ad_shop_pos/data/services/barcode_label_pdf_service.dart';
import 'package:ad_shop_pos/data/services/barcode_labels.dart';
import 'package:flutter_test/flutter_test.dart';

ProductModel product(
  String id, {
  String barcode = '',
  String sku = '',
  int stock = 0,
  String? name,
  double discount = 0,
}) => ProductModel(
  id: id,
  name: name ?? 'Product $id',
  category: 'General',
  price: 1500,
  purchasePrice: 900,
  stock: stock,
  barcode: barcode,
  sku: sku,
  discount: discount,
);

void main() {
  group('check digits', () {
    test('match real retail barcodes', () {
      expect(BarcodeLabels.checkDigit('400638133393'), 1); // EAN-13
      expect(BarcodeLabels.checkDigit('9638507'), 4); // EAN-8
      expect(BarcodeLabels.checkDigit('03600029145'), 2); // UPC-A
      expect(BarcodeLabels.isValidEan13('4006381333931'), isTrue);
      expect(BarcodeLabels.isValidEan13('4006381333932'), isFalse);
    });

    test('pick how a code is printed', () {
      expect(BarcodeLabels.typeFor('4006381333931'), LabelBarcodeType.ean13);
      expect(BarcodeLabels.typeFor('96385074'), LabelBarcodeType.ean8);
      expect(BarcodeLabels.typeFor('036000291452'), LabelBarcodeType.upcA);
      // A wrong check digit or an SKU prints as Code 128 instead.
      expect(BarcodeLabels.typeFor('4006381333932'), LabelBarcodeType.code128);
      expect(BarcodeLabels.typeFor('W0001'), LabelBarcodeType.code128);
      expect(BarcodeLabels.printable('W0001'), isTrue);
      expect(BarcodeLabels.printable('شال'), isFalse);
      expect(BarcodeLabels.printable(''), isFalse);
    });
  });

  group('in-store codes', () {
    test('start at 20, run on from the highest, and are valid EAN-13', () {
      final first = BarcodeLabels.nextInStoreCode(const []);
      expect(first, '2000000000015');
      expect(BarcodeLabels.isValidEan13(first), isTrue);

      final next = BarcodeLabels.nextInStoreCode([
        '4006381333931', // a real product's code is ignored
        '2000000000411',
        first,
        '',
      ]);
      expect(next.substring(0, 12), '200000000042');
      expect(BarcodeLabels.isValidEan13(next), isTrue);
    });

    test('several at once are all different', () {
      final codes = BarcodeLabels.newCodes(['2000000000015'], 5);
      expect(codes.toSet(), hasLength(5));
      expect(codes.first.substring(0, 12), '200000000002');
      expect(codes.every(BarcodeLabels.isValidEan13), isTrue);
    });
  });

  group('sheets', () {
    test('skip used stickers and count sheets', () {
      final a = product('a'), b = product('b');
      final slots = BarcodeLabels.slots([
        LabelLine(a, 2),
        LabelLine(b, 1),
      ], skip: 2);
      expect(slots, [null, null, a, a, b]);

      expect(BarcodeLabels.sheetsFor(0, LabelSheet.a4x40), 0);
      expect(BarcodeLabels.sheetsFor(40, LabelSheet.a4x40), 1);
      expect(BarcodeLabels.sheetsFor(40, LabelSheet.a4x40, skip: 1), 2);
      expect(BarcodeLabels.sheetsFor(65, LabelSheet.a4x65), 1);
    });

    test('fit on A4', () {
      for (final s in LabelSheet.values) {
        final w =
            s.marginLeft * 2 + s.columns * s.width + (s.columns - 1) * s.gapX;
        final h = s.marginTop + s.rows * s.height + (s.rows - 1) * s.gapY;
        expect(w, lessThanOrEqualTo(210.01), reason: s.name);
        expect(h, lessThanOrEqualTo(297.01), reason: s.name);
      }
      expect(LabelSheet.byName('nope'), LabelSheet.a4x40);
    });

    test('start with one label per unit in stock', () {
      expect(BarcodeLabels.defaultCopies(product('a', stock: 20)), 20);
      expect(BarcodeLabels.defaultCopies(product('a', stock: 0)), 1);
      expect(BarcodeLabels.defaultCopies(product('a', stock: -3)), 1);
      expect(BarcodeLabels.defaultCopies(product('a', stock: 5000)), 200);
    });
  });

  test('percent off tag', () {
    expect(BarcodeLabels.percentOffTag(0), '');
    expect(BarcodeLabels.percentOffTag(20), '20% OFF');
    expect(BarcodeLabels.percentOffTag(12.5), '12.5% OFF');
    expect(BarcodeLabels.percentOffTag(33.333), '33.3% OFF');
    expect(BarcodeLabels.percentOffTag(9.96), '10% OFF');
  });

  test('the PDF builds for every kind of code and sheet', () async {
    final lines = [
      LabelLine(product('a', barcode: '4006381333931'), 3),
      LabelLine(product('b', barcode: '96385074'), 1),
      LabelLine(product('c', sku: 'W0001'), 1),
      LabelLine(product('d', barcode: 'شال-1', name: 'لان سوٹ'), 1),
      LabelLine(product('e'), 1), // no code at all
      LabelLine(
        product('f', barcode: '2000000000015', sku: 'W0012', discount: 20),
        2,
      ),
    ];
    for (final sheet in LabelSheet.values) {
      final bytes = await BarcodeLabelPdfService.generate(
        lines: lines,
        sheet: sheet,
        skip: sheet.perSheet - 2, // spills onto a second sheet
        options: const LabelOptions(
          showShop: true,
          shopName: 'My Shop',
          showSku: true,
        ),
      );
      expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
    }
  });
}
