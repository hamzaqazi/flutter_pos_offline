import 'dart:typed_data';

import 'package:ad_shop_pos/app/utils/formatters.dart';
import 'package:ad_shop_pos/data/models/product_model.dart';
import 'package:ad_shop_pos/data/services/barcode_labels.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

/// What goes on each label besides the barcode.
class LabelOptions {
  const LabelOptions({
    this.showName = true,
    this.showPrice = true,
    this.showShop = false,
    this.showDiscount = true,
    this.showPercentOff = true,
    this.showSku = false,
    this.shopName = '',
  });

  final bool showName;
  final bool showPrice;
  final bool showShop;

  /// On discounted products, the old price crossed out before the new one.
  final bool showDiscount;

  /// A "20% OFF" tag on discounted products.
  final bool showPercentOff;

  /// The product's SKU in small type.
  final bool showSku;
  final String shopName;
}

/// Lays barcode labels out on A4 sticker sheets, ready to print.
class BarcodeLabelPdfService {
  static const _ink = PdfColor.fromInt(0xFF111827);
  static const _grey = PdfColor.fromInt(0xFF6B7280);

  static pw.Barcode _barcodeFor(String code) =>
      switch (BarcodeLabels.typeFor(code)) {
        LabelBarcodeType.ean13 => pw.Barcode.ean13(),
        LabelBarcodeType.ean8 => pw.Barcode.ean8(),
        LabelBarcodeType.upcA => pw.Barcode.upcA(),
        LabelBarcodeType.code128 => pw.Barcode.code128(),
      };

  /// The code a product's label carries: its barcode, else its SKU.
  static String codeOf(ProductModel p) => p.hasBarcode ? p.barcode : p.sku;

  /// How wide the bars are drawn on [sheet], in mm: about 80% of the
  /// label, and no wider than a full-size EAN-13 (37.3 mm).
  static double barcodeWidth(LabelSheet sheet) =>
      (sheet.width * 0.78).clamp(0, 37.3).toDouble();

  static Future<Uint8List> generate({
    required List<LabelLine> lines,
    required LabelSheet sheet,
    LabelOptions options = const LabelOptions(),
    int skip = 0,
  }) async {
    final slots = BarcodeLabels.slots(lines, skip: skip);
    final doc = pw.Document(title: 'Barcode labels');
    const mm = PdfPageFormat.mm;

    for (var start = 0; start < slots.length; start += sheet.perSheet) {
      final page = slots.sublist(
        start,
        (start + sheet.perSheet).clamp(0, slots.length),
      );
      doc.addPage(
        pw.Page(
          pageFormat: PdfPageFormat.a4,
          margin: pw.EdgeInsets.zero,
          build: (_) => pw.Stack(
            children: [
              for (var i = 0; i < page.length; i++)
                if (page[i] != null)
                  pw.Positioned(
                    left:
                        (sheet.marginLeft +
                            (i % sheet.columns) * (sheet.width + sheet.gapX)) *
                        mm,
                    top:
                        (sheet.marginTop +
                            (i ~/ sheet.columns) *
                                (sheet.height + sheet.gapY)) *
                        mm,
                    child: pw.SizedBox(
                      width: sheet.width * mm,
                      height: sheet.height * mm,
                      child: _label(page[i]!, sheet, options),
                    ),
                  ),
            ],
          ),
        ),
      );
    }
    return doc.save();
  }

  static pw.Widget _label(ProductModel p, LabelSheet sheet, LabelOptions o) {
    final roomy = sheet.roomy;
    final code = codeOf(p);
    final small = sheet.height < 25;
    final pad = small ? 1.2 * PdfPageFormat.mm : 2.5 * PdfPageFormat.mm;
    // The SKU is left off when the barcode already spells it out.
    final sku = o.showSku && p.hasSku && p.sku != code ? p.sku : '';
    final off = o.showPercentOff ? BarcodeLabels.percentOffTag(p.discount) : '';

    pw.Widget line(
      String text,
      double size, {
      bool bold = false,
      PdfColor? c,
    }) => pw.Text(
      text,
      maxLines: 1,
      overflow: pw.TextOverflow.clip,
      textAlign: pw.TextAlign.center,
      style: pw.TextStyle(
        fontSize: size,
        color: c ?? _ink,
        fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
      ),
    );

    return pw.Padding(
      padding: pw.EdgeInsets.symmetric(horizontal: pad, vertical: pad * 0.7),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: [
          if (o.showShop && o.shopName.isNotEmpty && roomy)
            line(o.shopName, 5.5, c: _grey),
          if (o.showName) line(p.name, small ? 5.5 : 7.5),
          pw.SizedBox(height: small ? 0.5 : 1.5),
          pw.Expanded(
            child: BarcodeLabels.printable(code)
                // Narrower than the label, so blank space either side lets
                // scanners find where the bars start and end.
                ? pw.Center(
                    child: pw.SizedBox(
                      width: barcodeWidth(sheet) * PdfPageFormat.mm,
                      child: pw.BarcodeWidget(
                        barcode: _barcodeFor(code),
                        data: code,
                        drawText: true,
                        textStyle: pw.TextStyle(fontSize: small ? 5 : 7),
                      ),
                    ),
                  )
                : pw.Center(child: line(code, 6)),
          ),
          if (sku.isNotEmpty || off.isNotEmpty) ...[
            pw.SizedBox(height: small ? 0.3 : 0.8),
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.center,
              children: [
                if (sku.isNotEmpty)
                  pw.Flexible(child: line(sku, small ? 5 : 6.5, c: _grey)),
                if (sku.isNotEmpty && off.isNotEmpty)
                  pw.SizedBox(width: small ? 1.5 : 2.5),
                if (off.isNotEmpty)
                  pw.Container(
                    color: _ink,
                    padding: pw.EdgeInsets.symmetric(
                      horizontal: small ? 1.5 : 2.5,
                      vertical: small ? 0.2 : 0.5,
                    ),
                    child: pw.Text(
                      off,
                      style: pw.TextStyle(
                        fontSize: small ? 5 : 6.5,
                        color: PdfColors.white,
                        fontWeight: pw.FontWeight.bold,
                      ),
                    ),
                  ),
              ],
            ),
          ],
          if (o.showPrice) ...[
            pw.SizedBox(height: small ? 0.3 : 1),
            if (o.showDiscount && p.discount > 0)
              pw.RichText(
                maxLines: 1,
                overflow: pw.TextOverflow.clip,
                textAlign: pw.TextAlign.center,
                text: pw.TextSpan(
                  children: [
                    pw.TextSpan(
                      text: Formatters.currency(p.price),
                      style: pw.TextStyle(
                        fontSize: small ? 5.5 : 7.5,
                        color: _grey,
                        decoration: pw.TextDecoration.lineThrough,
                      ),
                    ),
                    pw.TextSpan(
                      text: '  ${Formatters.currency(p.discountedPrice)}',
                      style: pw.TextStyle(
                        fontSize: small ? 6.5 : 9,
                        color: _ink,
                        fontWeight: pw.FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              )
            else
              line(
                Formatters.currency(p.discountedPrice),
                small ? 6.5 : 9,
                bold: true,
              ),
          ],
        ],
      ),
    );
  }
}
