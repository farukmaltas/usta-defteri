import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import 'l10n.dart';
import 'models.dart';
import 'utils.dart';

/// Teklifi PDF olarak oluşturur ve paylaşım menüsünü açar (WhatsApp, e-posta vb.).
Future<void> shareQuotePdf({
  required Job job,
  required Customer? customer,
  required AppSettings s,
  required L10n l,
}) async {
  final regular = pw.Font.ttf(await rootBundle.load('assets/fonts/DejaVuSans.ttf'));
  final bold = pw.Font.ttf(await rootBundle.load('assets/fonts/DejaVuSans-Bold.ttf'));
  final doc = pw.Document(theme: pw.ThemeData.withFont(base: regular, bold: bold));

  String m(double v) => formatMoney(v, s);
  final accent = PdfColor.fromInt(0xFF1565C0);
  final grey = PdfColor.fromInt(0xFF616161);

  final rows = <List<String>>[
    for (final it in job.materials) [it.name, formatQty(it.qty), m(it.unitPrice), m(it.total)],
    if (job.laborCost > 0) [l.t('labor'), '1', m(job.laborCost), m(job.laborCost)],
  ];

  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(36),
      build: (ctx) => [
        pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(s.businessName.isEmpty ? l.t('appName') : s.businessName,
                    style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold, color: accent)),
                if (s.ownerName.isNotEmpty) pw.Text(s.ownerName),
                if (s.phone.isNotEmpty) pw.Text(s.phone, style: pw.TextStyle(color: grey)),
              ],
            ),
            pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.end,
              children: [
                pw.Text(l.t('pdfTitle'), style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold)),
                pw.Text('${l.t('pdfNo')}: ${job.no}'),
                pw.Text('${l.t('pdfDate')}: ${formatDate(DateTime.now(), s.languageCode)}'),
              ],
            ),
          ],
        ),
        pw.SizedBox(height: 20),
        pw.Container(
          width: double.infinity,
          padding: const pw.EdgeInsets.all(10),
          decoration: pw.BoxDecoration(border: pw.Border.all(color: PdfColors.grey400), borderRadius: const pw.BorderRadius.all(pw.Radius.circular(4))),
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Text(l.t('customer'), style: pw.TextStyle(color: grey, fontSize: 9)),
              pw.Text(customer?.name ?? '-', style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
              if ((customer?.phone ?? '').isNotEmpty) pw.Text(customer!.phone),
              if (job.address.isNotEmpty) pw.Text(job.address),
            ],
          ),
        ),
        pw.SizedBox(height: 16),
        pw.Text(job.title, style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold)),
        if (job.description.isNotEmpty) pw.Padding(padding: const pw.EdgeInsets.only(top: 4), child: pw.Text(job.description)),
        pw.SizedBox(height: 12),
        pw.TableHelper.fromTextArray(
          headers: [l.t('pdfItem'), l.t('qty'), l.t('pdfUnit'), l.t('pdfLineTotal')],
          data: rows,
          headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, color: PdfColors.white),
          headerDecoration: pw.BoxDecoration(color: accent),
          cellAlignments: {
            0: pw.Alignment.centerLeft,
            1: pw.Alignment.center,
            2: pw.Alignment.centerRight,
            3: pw.Alignment.centerRight,
          },
          cellPadding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 5),
        ),
        pw.SizedBox(height: 10),
        pw.Align(
          alignment: pw.Alignment.centerRight,
          child: pw.Container(
            padding: const pw.EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            color: PdfColors.grey200,
            child: pw.Text('${l.t('total')}: ${m(job.total)}',
                style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold)),
          ),
        ),
        pw.SizedBox(height: 24),
        pw.Text(l.t('pdfValid', {'days': '${s.quoteValidityDays}'}), style: pw.TextStyle(color: grey)),
        pw.Text(l.t('pdfThanks'), style: pw.TextStyle(color: grey)),
      ],
    ),
  );

  final bytes = await doc.save();
  final safeTitle = job.title.replaceAll(RegExp(r'[^A-Za-z0-9]+'), '_');
  await Printing.sharePdf(bytes: bytes, filename: 'teklif_${job.no}_$safeTitle.pdf');
}
