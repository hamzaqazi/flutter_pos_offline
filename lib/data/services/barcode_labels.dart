import 'package:ad_shop_pos/data/models/product_model.dart';

/// The kind of barcode a code is printed as.
enum LabelBarcodeType { ean13, ean8, upcA, code128 }

/// A sticker sheet the labels are laid out on. Sizes are in millimetres and
/// match the common A4 label sheets sold in stationery shops.
enum LabelSheet {
  a4x24('24 per sheet', '3 × 8 · 70 × 37 mm', 3, 8, 70, 37, 0, 0.5, 0, 0),
  a4x40(
    '40 per sheet',
    '4 × 10 · 52.5 × 29.7 mm',
    4,
    10,
    52.5,
    29.7,
    0,
    0,
    0,
    0,
  ),
  a4x65(
    '65 per sheet',
    '5 × 13 · 38.1 × 21.2 mm',
    5,
    13,
    38.1,
    21.2,
    4.7,
    10.7,
    2.5,
    0,
  );

  const LabelSheet(
    this.label,
    this.detail,
    this.columns,
    this.rows,
    this.width,
    this.height,
    this.marginLeft,
    this.marginTop,
    this.gapX,
    this.gapY,
  );

  final String label;
  final String detail;
  final int columns;
  final int rows;
  final double width;
  final double height;
  final double marginLeft;
  final double marginTop;
  final double gapX;
  final double gapY;

  int get perSheet => columns * rows;

  /// Small labels have room for the barcode and price only.
  bool get roomy => height >= 25;

  static LabelSheet byName(String? name) => LabelSheet.values.firstWhere(
    (s) => s.name == name,
    orElse: () => LabelSheet.a4x40,
  );
}

/// One product and how many of its labels to print.
class LabelLine {
  LabelLine(this.product, this.copies);
  final ProductModel product;
  int copies;
}

/// Codes for products that have no barcode of their own, and the layout of
/// label sheets. Nothing here touches storage.
class BarcodeLabels {
  /// Codes this app makes start with this, from the GS1 range kept for use
  /// inside a shop, so they never clash with a real product's barcode.
  static const inStorePrefix = '20';

  /// The check digit for the first 12 digits of an EAN-13 (or 11 of a UPC-A
  /// padded with a leading 0, or 7 of an EAN-8).
  static int checkDigit(String digits) {
    var sum = 0;
    // Weights alternate 3, 1 from the rightmost digit.
    for (var i = 0; i < digits.length; i++) {
      final d = digits.codeUnitAt(digits.length - 1 - i) - 48;
      sum += i.isEven ? d * 3 : d;
    }
    return (10 - sum % 10) % 10;
  }

  static bool _digits(String s) => RegExp(r'^\d+$').hasMatch(s);

  static bool _checks(String code) =>
      _digits(code) &&
      checkDigit(code.substring(0, code.length - 1)) ==
          code.codeUnitAt(code.length - 1) - 48;

  static bool isValidEan13(String code) => code.length == 13 && _checks(code);

  /// How [code] is printed: as the retail barcode it is when it is one, and
  /// as Code 128 otherwise (SKUs and codes typed by hand).
  static LabelBarcodeType typeFor(String code) {
    if (code.length == 13 && _checks(code)) return LabelBarcodeType.ean13;
    if (code.length == 8 && _checks(code)) return LabelBarcodeType.ean8;
    if (code.length == 12 && _checks(code)) return LabelBarcodeType.upcA;
    return LabelBarcodeType.code128;
  }

  /// Whether [code] can be printed as a barcode at all. Code 128 covers
  /// plain ASCII; anything else is shown as text only.
  static bool printable(String code) =>
      code.isNotEmpty && code.codeUnits.every((c) => c >= 32 && c < 127);

  /// The next in-store code after every one already in [existing]: 20,
  /// then a 10-digit running number, then the check digit.
  static String nextInStoreCode(Iterable<String> existing) {
    var highest = 0;
    for (final c in existing) {
      if (c.startsWith(inStorePrefix) && isValidEan13(c)) {
        final n = int.parse(c.substring(2, 12));
        if (n > highest) highest = n;
      }
    }
    final body = '$inStorePrefix${(highest + 1).toString().padLeft(10, '0')}';
    return '$body${checkDigit(body)}';
  }

  /// [count] new codes, each after the last.
  static List<String> newCodes(Iterable<String> existing, int count) {
    final all = existing.toList();
    final out = <String>[];
    for (var i = 0; i < count; i++) {
      final c = nextInStoreCode(all);
      all.add(c);
      out.add(c);
    }
    return out;
  }

  /// The labels in print order, one entry per sticker. The first [skip]
  /// stickers of the first sheet are left empty (null), so a sheet that was
  /// partly used can go back in the printer.
  static List<ProductModel?> slots(List<LabelLine> lines, {int skip = 0}) => [
    for (var i = 0; i < skip; i++) null,
    for (final l in lines)
      for (var i = 0; i < l.copies; i++) l.product,
  ];

  /// How many sheets the labels take.
  static int sheetsFor(int labels, LabelSheet sheet, {int skip = 0}) {
    final total = labels + skip;
    return total == 0 ? 0 : (total + sheet.perSheet - 1) ~/ sheet.perSheet;
  }

  /// "20% OFF" for a discount of 20%, "12.5% OFF" for 12.5%, and nothing
  /// when there is no discount.
  static String percentOffTag(double percent) {
    if (percent <= 0) return '';
    final rounded = (percent * 10).round() / 10;
    final text = rounded == rounded.roundToDouble()
        ? rounded.toStringAsFixed(0)
        : rounded.toStringAsFixed(1);
    return '$text% OFF';
  }

  /// The copies to start with for [p]: one per unit in stock, at least one,
  /// and no more than a few sheets' worth.
  static int defaultCopies(ProductModel p) => p.stock.clamp(1, 200);
}
