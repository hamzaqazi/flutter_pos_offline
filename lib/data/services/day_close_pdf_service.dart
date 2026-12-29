import 'dart:typed_data';

import 'package:ad_shop_pos/data/models/payment_model.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../app/utils/formatters.dart';
import '../models/day_close_model.dart';
import '../models/shift_model.dart';
import 'day_closing.dart';
import 'license_service.dart';
import 'settings_service.dart';
import 'shifts.dart';

/// A one-page A4 summary of a day's close, to print or send to the owner.
///
/// Plain text only: the built-in Helvetica has no en dash or minus sign, so
/// ranges and subtractions use '-'.
class DayClosePdfService {
  static const _ink = PdfColor.fromInt(0xFF111827);
  static const _grey = PdfColor.fromInt(0xFF6B7280);
  static const _line = PdfColor.fromInt(0xFFE5E7EB);
  static const _red = PdfColor.fromInt(0xFFDC2626);
  static const _amber = PdfColor.fromInt(0xFFD97706);
  static const _green = PdfColor.fromInt(0xFF059669);

  static String _money(num v) => Formatters.currency(v);

  static Future<Uint8List> generate(
    DayCloseModel c, {
    List<DayPersonLine> people = const [],
    List<ShiftModel> shifts = const [],
  }) async {
    final s = SettingsService.getSettings();
    final pdf = pw.Document();
    final diff = c.difference;
    final diffColor = diff.abs() < 1
        ? _green
        : diff < 0
        ? _red
        : _amber;

    pdf.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4.copyWith(
          marginLeft: 40,
          marginRight: 40,
          marginTop: 36,
          marginBottom: 36,
        ),
        build: (context) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(
                      s.shopName.isEmpty ? 'My Shop' : s.shopName,
                      style: pw.TextStyle(
                        fontSize: 16,
                        fontWeight: pw.FontWeight.bold,
                        color: _ink,
                      ),
                    ),
                    if (s.address.isNotEmpty)
                      pw.Text(
                        s.address,
                        style: const pw.TextStyle(fontSize: 9, color: _grey),
                      ),
                  ],
                ),
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.end,
                  children: [
                    pw.Text(
                      'DAY CLOSE',
                      style: pw.TextStyle(
                        fontSize: 9,
                        fontWeight: pw.FontWeight.bold,
                        color: _grey,
                        letterSpacing: 2,
                      ),
                    ),
                    pw.SizedBox(height: 3),
                    pw.Text(
                      Formatters.dateShort(c.day),
                      style: pw.TextStyle(
                        fontSize: 12,
                        fontWeight: pw.FontWeight.bold,
                        color: _ink,
                      ),
                    ),
                  ],
                ),
              ],
            ),
            pw.SizedBox(height: 18),

            // The result, big.
            pw.Container(
              padding: const pw.EdgeInsets.all(14),
              decoration: pw.BoxDecoration(
                border: pw.Border.all(color: _line),
                borderRadius: pw.BorderRadius.circular(6),
              ),
              child: pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  _figure('Expected', _money(c.expected)),
                  _figure('Counted', _money(c.counted)),
                  _figure(
                    'Drawer',
                    Shifts.drawerLabel(diff, _money),
                    color: diffColor,
                  ),
                ],
              ),
            ),
            pw.SizedBox(height: 18),

            _title('Takings'),
            _kv('Sales (${c.sales})', _money(c.sold)),
            if (c.onCredit > 0) _kv('On credit', '- ${_money(c.onCredit)}'),
            if (c.nonCashSales > 0)
              _kv('Paid other ways', '- ${_money(c.nonCashSales)}'),
            _kv(
              'Cash from sales',
              _money(c.sold - c.onCredit - c.nonCashSales),
            ),
            if (c.paymentsReceived - c.nonCashPayments > 0.005)
              _kv(
                c.nonCashPayments > 0
                    ? 'Khata payments in cash'
                    : 'Khata payments in',
                _money(c.paymentsReceived - c.nonCashPayments),
              ),
            if (c.cashRefunds > 0)
              _kv('Cash refunds', '- ${_money(c.cashRefunds)}'),
            if (c.expenses > 0)
              _kv(
                c.expensesFromDrawer
                    ? 'Expenses from the drawer'
                    : 'Expenses (not from the drawer)',
                '${c.expensesFromDrawer ? '- ' : ''}${_money(c.expenses)}',
              ),
            if (c.paidToSuppliers > 0)
              _kv('Paid to suppliers', '- ${_money(c.paidToSuppliers)}'),
            if (c.otherMethods.isNotEmpty) ...[
              pw.SizedBox(height: 14),
              _title('Paid other ways (not in the drawer)'),
              for (final e in c.otherMethods.entries)
                _kv(
                  PaymentMethod.byName(e.key)?.label ?? e.key,
                  _money(e.value),
                ),
            ],
            pw.SizedBox(height: 14),

            _title('Drawer'),
            _kv('Opening cash', _money(c.openingCash)),
            _kv('Expected in drawer', _money(c.expected), bold: true),
            _kv('Counted', _money(c.counted), bold: true),
            _kv(
              'Difference',
              Shifts.drawerLabel(diff, _money),
              color: diffColor,
            ),
            _kv('Left in drawer', _money(c.floatLeft)),
            _kv('Taken out', _money(c.takenOut)),

            if (people.length > 1 ||
                (people.length == 1 && people.first.personId != 'owner')) ...[
              pw.SizedBox(height: 14),
              _title('By person'),
              for (final p in people)
                _kv(
                  '${p.name}  (${p.sales == 1 ? '1 sale' : '${p.sales} sales'})',
                  _money(p.moneyIn),
                ),
            ],

            if (shifts.isNotEmpty) ...[
              pw.SizedBox(height: 14),
              _title('Shifts'),
              for (final sh in shifts)
                _kv(
                  '${sh.name}  ${Shifts.time(sh.clockIn)} - '
                  '${sh.clockOut == null ? 'on shift' : Shifts.time(sh.clockOut!)}',
                  Shifts.hours(sh.length(c.closedAt)),
                ),
            ],

            if (c.note.isNotEmpty) ...[
              pw.SizedBox(height: 14),
              _title('Note'),
              pw.Text(
                c.note,
                style: const pw.TextStyle(fontSize: 10, color: _ink),
              ),
            ],

            pw.Spacer(),
            pw.Divider(color: _line, thickness: 0.5),
            pw.Text(
              'Closed by ${c.closedBy} - ${Formatters.dateTime(c.closedAt)}'
              '${LicenseService.isPayingCustomer ? '' : ' - Codynest POS'}',
              style: const pw.TextStyle(fontSize: 8, color: _grey),
            ),
          ],
        ),
      ),
    );
    return pdf.save();
  }

  static pw.Widget _figure(String label, String value, {PdfColor? color}) =>
      pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Text(
            label,
            style: const pw.TextStyle(fontSize: 8.5, color: _grey),
          ),
          pw.SizedBox(height: 3),
          pw.Text(
            value,
            style: pw.TextStyle(
              fontSize: 14,
              fontWeight: pw.FontWeight.bold,
              color: color ?? _ink,
            ),
          ),
        ],
      );

  static pw.Widget _title(String t) => pw.Padding(
    padding: const pw.EdgeInsets.only(bottom: 4),
    child: pw.Text(
      t.toUpperCase(),
      style: pw.TextStyle(
        fontSize: 9,
        fontWeight: pw.FontWeight.bold,
        color: _grey,
        letterSpacing: 1,
      ),
    ),
  );

  static pw.Widget _kv(
    String label,
    String value, {
    bool bold = false,
    PdfColor? color,
  }) => pw.Container(
    padding: const pw.EdgeInsets.symmetric(vertical: 5),
    decoration: const pw.BoxDecoration(
      border: pw.Border(bottom: pw.BorderSide(color: _line, width: 0.5)),
    ),
    child: pw.Row(
      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
      children: [
        pw.Text(label, style: const pw.TextStyle(fontSize: 10, color: _ink)),
        pw.Text(
          value,
          style: pw.TextStyle(
            fontSize: 10,
            fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
            color: color ?? _ink,
          ),
        ),
      ],
    ),
  );
}
