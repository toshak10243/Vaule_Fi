import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../domain/analytics_models.dart';

/// Local, in-memory PDF statement generator using `package:pdf`.
/// Embeds the bundled Noto Sans font for offline Unicode / INR (`₹`) support.
/// Never uploads financial records or silently persists plaintext files.
class PdfStatementGenerator {
  static Future<Uint8List> generate({
    required StatementSnapshot statement,
    required String currencyCode,
    Uint8List? fontBytes,
  }) async {
    final resolvedFontBytes =
        fontBytes ??
        (await rootBundle.load(
          'assets/fonts/NotoSans-Regular.ttf',
        )).buffer.asUint8List();
    final font = pw.Font.ttf(ByteData.sublistView(resolvedFontBytes));
    final doc = pw.Document(
      theme: pw.ThemeData.withFont(base: font, bold: font),
    );
    final symbol = currencyCode == 'INR' ? '₹' : '$currencyCode ';
    final rangeLabel =
        '${statement.range.startInclusive.toIsoString()} to ${statement.range.endExclusive.toIsoString()}';

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        footer: (context) => pw.Align(
          alignment: pw.Alignment.centerRight,
          child: pw.Text(
            'Page ${context.pageNumber} of ${context.pagesCount}',
            style: const pw.TextStyle(fontSize: 9),
          ),
        ),
        build: (context) => [
          pw.Header(
            level: 0,
            child: pw.Text('ValuFi Statement ($currencyCode)'),
          ),
          pw.Text('Period: $rangeLabel'),
          pw.SizedBox(height: 8),
          pw.Text(
            'Total Income: $symbol${statement.totalIncome.toDecimalString()}',
          ),
          pw.Text(
            'Total Expenses: $symbol${statement.totalExpense.toDecimalString()}',
          ),
          pw.Text(
            'Net Savings: $symbol${statement.netSavings.toDecimalString()}',
          ),
          pw.SizedBox(height: 16),
          if (statement.transactions.isEmpty)
            pw.Text('No transactions recorded for this period.')
          else
            pw.TableHelper.fromTextArray(
              headers: const [
                'Date',
                'Type',
                'Channel',
                'Category',
                'Remarks',
                'Amount',
              ],
              data: statement.transactions
                  .map(
                    (tx) => [
                      tx.date.toIsoString(),
                      tx.kind.name,
                      tx.channel.name,
                      tx.categoryId,
                      tx.remarks,
                      tx.amount.toDecimalString(),
                    ],
                  )
                  .toList(growable: false),
            ),
        ],
      ),
    );

    return doc.save();
  }
}
