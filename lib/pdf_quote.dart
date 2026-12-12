import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import 'l10n.dart';
import 'models.dart';
import 'store.dart';
import 'utils.dart';
import 'widgets.dart' show totalLines, qtyWithUnit, warrantyLabel;

final _accent = PdfColor.fromInt(0xFF1565C0);
final _grey = PdfColor.fromInt(0xFF616161);

Future<pw.Document> _newDoc() async {
  final regular = pw.Font.ttf(await rootBundle.load('assets/fonts/DejaVuSans.ttf'));
  final bold = pw.Font.ttf(await rootBundle.load('assets/fonts/DejaVuSans-Bold.ttf'));
  return pw.Document(theme: pw.ThemeData.withFont(base: regular, bold: bold));
}

Future<pw.MemoryImage?> _logo(AppStore store) async {
  if (!store.settings.hasLogo) return null;
  try {
    final f = store.logoFile;
    if (!await f.exists()) return null;
    return pw.MemoryImage(await f.readAsBytes());
  } catch (_) {
    return null;
  }
}

pw.Widget _header({
  required AppSettings s,
  required L10n l,
  required pw.MemoryImage? logo,
  required String title,
  required List<String> rightLines,
}) {
  return pw.Row(
    crossAxisAlignment: pw.CrossAxisAlignment.start,
    children: [
      if (logo != null) ...[
        pw.SizedBox(width: 64, height: 64, child: pw.Image(logo, fit: pw.BoxFit.contain)),
        pw.SizedBox(width: 12),
      ],
      pw.Expanded(
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Text(s.businessName.isEmpty ? l.t('appName') : s.businessName,
                style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold, color: _accent)),
            if (s.ownerName.isNotEmpty) pw.Text(s.ownerName),
            if (s.phone.isNotEmpty) pw.Text(s.phone, style: pw.TextStyle(color: _grey)),
          ],
        ),
      ),
      pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.end,
        children: [
          pw.Text(title, style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold)),
          ...rightLines.map((t) => pw.Text(t)),
        ],
      ),
    ],
  );
}

pw.Widget _customerBox(Job job, Customer? customer, L10n l) => pw.Container(
      width: double.infinity,
      padding: const pw.EdgeInsets.all(10),
      decoration: pw.BoxDecoration(
        border: pw.Border.all(color: PdfColors.grey400),
        borderRadius: const pw.BorderRadius.all(pw.Radius.circular(4)),
      ),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Text(l.t('customer'), style: pw.TextStyle(color: _grey, fontSize: 9)),
          pw.Text(customer?.name ?? '-', style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
          if ((customer?.phone ?? '').isNotEmpty) pw.Text(customer!.phone),
          if (job.address.isNotEmpty) pw.Text(job.address),
        ],
      ),
    );

pw.Widget _itemsTable(Job job, AppSettings s, L10n l) {
  String m(double v) => formatMoney(v, s);
  final rows = <List<String>>[
    for (final it in job.materials) [it.name, qtyWithUnit(l, it.qty, it.unit), m(it.unitPrice), m(it.total)],
    if (job.laborCost > 0) [l.t('labor'), '1', m(job.laborCost), m(job.laborCost)],
  ];
  return pw.TableHelper.fromTextArray(
    headers: [l.t('pdfItem'), l.t('qty'), l.t('pdfUnit'), l.t('pdfLineTotal')],
    data: rows,
    headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, color: PdfColors.white),
    headerDecoration: pw.BoxDecoration(color: _accent),
    cellAlignments: {
      0: pw.Alignment.centerLeft,
      1: pw.Alignment.center,
      2: pw.Alignment.centerRight,
      3: pw.Alignment.centerRight,
    },
    cellPadding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 5),
  );
}

/// İskonto ve KDV varsa ara satırlar (toplamdan önce).
pw.Widget _breakdown(Job job, AppSettings s, L10n l) {
  if (job.discount <= 0 && job.vatRate <= 0) return pw.SizedBox();
  final lines = totalLines(job, l).where((e) => !e.$3).toList();
  return pw.Align(
    alignment: pw.Alignment.centerRight,
    child: pw.SizedBox(
      width: 260,
      child: pw.Column(
        children: lines
            .map((e) => pw.Padding(
                  padding: const pw.EdgeInsets.symmetric(vertical: 1.5),
                  child: pw.Row(children: [
                    pw.Expanded(child: pw.Text(e.$1, style: pw.TextStyle(color: _grey))),
                    pw.Text(formatMoney(e.$2, s)),
                  ]),
                ))
            .toList(),
      ),
    ),
  );
}

pw.Widget _totalBox(String text) => pw.Align(
      alignment: pw.Alignment.centerRight,
      child: pw.Container(
        padding: const pw.EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        color: PdfColors.grey200,
        child: pw.Text(text, style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold)),
      ),
    );

/// IBAN girilmişse ödeme bilgileri kutusu.
List<pw.Widget> _paymentInfo(AppSettings s, L10n l) {
  if (s.iban.trim().isEmpty) return const [];
  return [
    pw.SizedBox(height: 16),
    pw.Container(
      width: double.infinity,
      padding: const pw.EdgeInsets.all(10),
      decoration: pw.BoxDecoration(
        color: PdfColors.blue50,
        borderRadius: const pw.BorderRadius.all(pw.Radius.circular(4)),
      ),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Text(l.t('pdfPaymentInfo'), style: pw.TextStyle(fontWeight: pw.FontWeight.bold, color: _accent)),
          pw.SizedBox(height: 2),
          pw.Text('IBAN: ${s.iban.trim()}', style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
          if (s.ownerName.trim().isNotEmpty) pw.Text(s.ownerName.trim()),
        ],
      ),
    ),
  ];
}

String _safeName(String s) => s.replaceAll(RegExp(r'[^A-Za-z0-9]+'), '_');

/// Teklifi PDF olarak oluşturur ve paylaşım menüsünü açar (WhatsApp, e-posta vb.).
Future<void> shareQuotePdf({required AppStore store, required Job job, required L10n l}) async {
  final s = store.settings;
  final customer = store.customerById(job.customerId);
  final doc = await _newDoc();
  final logo = await _logo(store);

  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(36),
      build: (ctx) => [
        _header(s: s, l: l, logo: logo, title: l.t('pdfTitle'), rightLines: [
          '${l.t('pdfNo')}: ${job.no}',
          '${l.t('pdfDate')}: ${formatDate(DateTime.now(), s.languageCode)}',
        ]),
        pw.SizedBox(height: 20),
        _customerBox(job, customer, l),
        pw.SizedBox(height: 16),
        pw.Text(job.title, style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold)),
        if (job.description.isNotEmpty)
          pw.Padding(padding: const pw.EdgeInsets.only(top: 4), child: pw.Text(job.description)),
        pw.SizedBox(height: 12),
        _itemsTable(job, s, l),
        pw.SizedBox(height: 10),
        _breakdown(job, s, l),
        pw.SizedBox(height: 6),
        _totalBox('${l.t('total')}: ${formatMoney(job.total, s)}'),
        ..._paymentInfo(s, l),
        pw.SizedBox(height: 24),
        pw.Text(l.t('pdfValid', {'days': '${s.quoteValidityDays}'}), style: pw.TextStyle(color: _grey)),
        pw.Text(l.t('pdfThanks'), style: pw.TextStyle(color: _grey)),
      ],
    ),
  );

  await Printing.sharePdf(bytes: await doc.save(), filename: 'teklif_${job.no}_${_safeName(job.title)}.pdf');
}

Future<List<pw.MemoryImage>> _photos(AppStore store, List<String> names) async {
  final out = <pw.MemoryImage>[];
  for (final n in names.take(12)) {
    try {
      final File f = store.photoFile(n);
      if (await f.exists()) {
        final Uint8List bytes = await f.readAsBytes();
        out.add(pw.MemoryImage(bytes));
      }
    } catch (_) {}
  }
  return out;
}

pw.Widget _photoGrid(String title, List<pw.MemoryImage> images) => pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Text(title, style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold, color: _accent)),
        pw.SizedBox(height: 6),
        pw.Wrap(
          spacing: 8,
          runSpacing: 8,
          children: images
              .map((img) => pw.Container(
                    width: 160,
                    height: 120,
                    decoration: pw.BoxDecoration(border: pw.Border.all(color: PdfColors.grey300)),
                    child: pw.Image(img, fit: pw.BoxFit.cover),
                  ))
              .toList(),
        ),
        pw.SizedBox(height: 12),
      ],
    );

/// İş bitince: malzemeler, tutarlar, ödemeler ve önce/sonra fotoğraflarıyla rapor.
Future<void> shareJobReportPdf({
  required AppStore store,
  required Job job,
  required L10n l,
  required String statusText,
}) async {
  final s = store.settings;
  final customer = store.customerById(job.customerId);
  final doc = await _newDoc();
  final logo = await _logo(store);
  final before = await _photos(store, job.beforePhotos);
  final signature = job.signature == null ? <pw.MemoryImage>[] : await _photos(store, [job.signature!]);
  final after = await _photos(store, job.afterPhotos);
  String m(double v) => formatMoney(v, s);
  final date = job.scheduledDate ?? job.createdAt;

  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(36),
      build: (ctx) => [
        _header(s: s, l: l, logo: logo, title: l.t('pdfReportTitle'), rightLines: [
          l.t('jobNo', {'no': '${job.no}'}),
          '${l.t('pdfDate')}: ${formatDate(date, s.languageCode)}',
          '${l.t('pdfStatus')}: $statusText',
          if (job.invoiced && job.invoiceNo.isNotEmpty) '${l.t('invoiceNo')}: ${job.invoiceNo}',
        ]),
        pw.SizedBox(height: 20),
        _customerBox(job, customer, l),
        pw.SizedBox(height: 16),
        pw.Text(job.title, style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold)),
        if (job.description.isNotEmpty)
          pw.Padding(padding: const pw.EdgeInsets.only(top: 4), child: pw.Text(job.description)),
        pw.SizedBox(height: 12),
        _itemsTable(job, s, l),
        pw.SizedBox(height: 10),
        _breakdown(job, s, l),
        pw.SizedBox(height: 6),
        _totalBox('${l.t('total')}: ${m(job.total)}   •   ${l.t('paid')}: ${m(job.paid)}   •   ${l.t('balance')}: ${m(job.balance)}'),
        if (job.payments.isNotEmpty) ...[
          pw.SizedBox(height: 16),
          pw.Text(l.t('pdfPayments'), style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
          ...job.payments.map((p) => pw.Text(
              '${formatDate(p.date, s.languageCode)}   ${m(p.amount)}${p.note.isEmpty ? '' : '   (${p.note})'}')),
        ],
        ..._paymentInfo(s, l),
        if (job.warrantyMonths > 0) ...[
          pw.SizedBox(height: 12),
          pw.Container(
            width: double.infinity,
            padding: const pw.EdgeInsets.all(10),
            decoration: pw.BoxDecoration(
              color: PdfColors.teal50,
              borderRadius: const pw.BorderRadius.all(pw.Radius.circular(4)),
            ),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(l.t('pdfWarrantyTitle'), style: pw.TextStyle(fontWeight: pw.FontWeight.bold, color: PdfColors.teal800)),
                pw.SizedBox(height: 2),
                pw.Text(l.t('pdfWarrantyText', {
                  'period': warrantyLabel(l, job.warrantyMonths),
                  'date': formatDate(job.warrantyEnd!, s.languageCode),
                })),
              ],
            ),
          ),
        ],
        pw.SizedBox(height: 20),
        if (before.isNotEmpty) _photoGrid(l.t('photosBefore'), before),
        if (after.isNotEmpty) _photoGrid(l.t('photosAfter'), after),
        if (signature.isNotEmpty) ...[
          pw.SizedBox(height: 12),
          pw.Text(l.t('pdfSignature'), style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
          pw.SizedBox(height: 4),
          pw.Container(
            width: 220,
            height: 90,
            decoration: pw.BoxDecoration(border: pw.Border(bottom: pw.BorderSide(color: PdfColors.grey600))),
            child: pw.Image(signature.first, fit: pw.BoxFit.contain),
          ),
          pw.Text(customer?.name ?? '', style: pw.TextStyle(color: _grey)),
        ],
        pw.SizedBox(height: 12),
        pw.Text(l.t('pdfThanks'), style: pw.TextStyle(color: _grey)),
      ],
    ),
  );

  await Printing.sharePdf(bytes: await doc.save(), filename: 'is_raporu_${job.no}_${_safeName(job.title)}.pdf');
}
