import 'package:flutter/material.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../actions.dart';
import '../l10n.dart';
import '../models.dart';
import '../receipt_parser.dart';
import '../store.dart';
import '../utils.dart';
import '../widgets.dart';

/// ML Kit satırlarını dikey konuma göre fiş satırlarına birleştirir
/// (ürün adı ve fiyat çoğu zaman ayrı blok olarak okunur).
List<String> rowsFromRecognized(RecognizedText rt) {
  final lines = [for (final b in rt.blocks) ...b.lines]
    ..sort((a, b) => a.boundingBox.center.dy.compareTo(b.boundingBox.center.dy));
  final rows = <List<TextLine>>[];
  for (final line in lines) {
    if (rows.isNotEmpty) {
      final last = rows.last;
      final cy = last.map((x) => x.boundingBox.center.dy).reduce((a, b) => a + b) / last.length;
      final h = line.boundingBox.height;
      if ((line.boundingBox.center.dy - cy).abs() < h * 0.6) {
        last.add(line);
        continue;
      }
    }
    rows.add([line]);
  }
  return rows.map((r) {
    r.sort((a, b) => a.boundingBox.left.compareTo(b.boundingBox.left));
    return r.map((x) => x.text).join('  ');
  }).toList();
}

class ReceiptScreen extends StatefulWidget {
  final String? jobId;
  const ReceiptScreen({super.key, this.jobId});

  @override
  State<ReceiptScreen> createState() => _ReceiptScreenState();
}

class _ReceiptScreenState extends State<ReceiptScreen> {
  ReceiptResult? _result;
  bool _busy = false;
  String? _error;
  String? _jobId;
  bool _updateCatalog = true;
  bool _addToJob = false;
  final _vendor = TextEditingController();
  final _total = TextEditingController();

  @override
  void initState() {
    super.initState();
    _jobId = widget.jobId;
  }

  @override
  void dispose() {
    _vendor.dispose();
    _total.dispose();
    super.dispose();
  }

  Future<void> _scan(ImageSource source) async {
    final x = await ImagePicker().pickImage(source: source, maxWidth: 2400, imageQuality: 95);
    if (x == null) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final recognizer = TextRecognizer(script: TextRecognitionScript.latin);
    try {
      final rt = await recognizer.processImage(InputImage.fromFilePath(x.path));
      final r = parseReceipt(rowsFromRecognized(rt));
      if (!mounted) return;
      setState(() {
        _result = r;
        _vendor.text = r.vendor;
        _total.text = formatQty(r.total ?? r.itemsSum);
        if (r.items.isEmpty) _error = context.l.t('receiptNoItems');
      });
    } catch (e) {
      if (mounted) setState(() => _error = '${context.l.t('receiptFailed')} ($e)');
    } finally {
      await recognizer.close();
      if (mounted) setState(() => _busy = false);
    }
  }

  void _save() {
    final r = _result;
    if (r == null) return;
    final store = context.read<AppStore>();
    final l = context.l;
    final items = r.items.where((i) => i.include && i.name.trim().isNotEmpty).toList();
    final total = parseAmount(_total.text) ?? r.itemsSum;
    if (total > 0) {
      store.saveExpense(Expense(
        id: store.newId(),
        date: r.date ?? DateTime.now(),
        category: 'materials',
        amount: total,
        note: _vendor.text.trim(),
        jobId: _jobId,
      ));
    }
    if (_updateCatalog) store.learnPurchases([for (final i in items) (i.name.trim(), i.unitPrice)]);
    if (_addToJob && _jobId != null) {
      final job = store.jobById(_jobId!);
      if (job != null) {
        for (final i in items) {
          job.materials.add(MaterialItem(name: i.name.trim(), qty: i.qty, unitPrice: i.unitPrice, costPrice: i.unitPrice));
        }
        store.updateJob(job);
      }
    }
    showSnack(context, l.t('receiptSaved', {'count': '${items.length}'}));
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final s = store.settings;
    final l = context.l;
    final r = _result;
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: Text(l.t('scanReceipt'))),
      bottomNavigationBar: r == null
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)),
                  onPressed: _save,
                  icon: const Icon(Icons.check),
                  label: Text(l.t('receiptSave')),
                ),
              ),
            ),
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: [
                    const IconBadge(Icons.document_scanner_outlined, AppColors.teal),
                    const SizedBox(width: 12),
                    Expanded(child: Text(l.t('receiptHint'))),
                  ]),
                  const SizedBox(height: 12),
                  Row(children: [
                    Expanded(
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(backgroundColor: AppColors.teal),
                        onPressed: _busy ? null : () => _scan(ImageSource.camera),
                        icon: const Icon(Icons.photo_camera),
                        label: Text(l.t('camera')),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _busy ? null : () => _scan(ImageSource.gallery),
                        icon: const Icon(Icons.photo_library_outlined),
                        label: Text(l.t('gallery')),
                      ),
                    ),
                  ]),
                ],
              ),
            ),
          ),
          if (_busy) const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator())),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.all(8),
              child: Text(_error!, style: const TextStyle(color: AppColors.red)),
            ),
          if (r != null) ...[
            const SizedBox(height: 8),
            TextField(controller: _vendor, decoration: InputDecoration(labelText: l.t('receiptVendor'), prefixIcon: const Icon(Icons.store_outlined))),
            const SizedBox(height: 10),
            Row(children: [
              Expanded(
                child: InfoPill(
                  icon: Icons.event,
                  text: formatDate(r.date ?? DateTime.now(), s.languageCode),
                  color: AppColors.blue,
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(
                width: 150,
                child: TextField(
                  controller: _total,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(labelText: l.t('total'), suffixText: s.currencySymbol),
                ),
              ),
            ]),
            if (r.total != null && (r.total! - r.itemsSum).abs() > 0.5)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  l.t('receiptMismatch', {'sum': formatMoney(r.itemsSum, s), 'total': formatMoney(r.total!, s)}),
                  style: const TextStyle(color: AppColors.orange),
                ),
              ),
            SectionTitle(l.t('receiptItems', {'count': '${r.items.length}'})),
            ...r.items.map((it) => Card(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(4, 6, 10, 6),
                    child: Row(
                      children: [
                        Checkbox(value: it.include, onChanged: (v) => setState(() => it.include = v ?? true)),
                        Expanded(
                          flex: 5,
                          child: TextFormField(
                            initialValue: it.name,
                            decoration: const InputDecoration(isDense: true, border: InputBorder.none),
                            onChanged: (v) => it.name = v,
                          ),
                        ),
                        SizedBox(
                          width: 44,
                          child: TextFormField(
                            initialValue: formatQty(it.qty),
                            textAlign: TextAlign.center,
                            keyboardType: const TextInputType.numberWithOptions(decimal: true),
                            decoration: InputDecoration(isDense: true, labelText: l.t('qty')),
                            onChanged: (v) => setState(() => it.qty = parseAmount(v) ?? it.qty),
                          ),
                        ),
                        const SizedBox(width: 6),
                        SizedBox(
                          width: 84,
                          child: TextFormField(
                            initialValue: formatQty(it.unitPrice),
                            textAlign: TextAlign.end,
                            keyboardType: const TextInputType.numberWithOptions(decimal: true),
                            decoration: InputDecoration(isDense: true, labelText: l.t('costPrice')),
                            onChanged: (v) => setState(() => it.unitPrice = parseAmount(v) ?? it.unitPrice),
                          ),
                        ),
                      ],
                    ),
                  ),
                )),
            const SizedBox(height: 8),
            DropdownButtonFormField<String?>(
              initialValue: _jobId != null && store.jobById(_jobId!) != null ? _jobId : null,
              isExpanded: true,
              decoration: InputDecoration(labelText: l.t('linkedJob'), prefixIcon: const Icon(Icons.handyman_outlined)),
              items: [
                DropdownMenuItem<String?>(value: null, child: Text(l.t('noJob'))),
                ...store.jobs.take(100).map((j) => DropdownMenuItem<String?>(
                    value: j.id, child: Text('#${j.no} ${j.title}', overflow: TextOverflow.ellipsis))),
              ],
              onChanged: (v) => setState(() => _jobId = v),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(l.t('receiptUpdateCatalog')),
              subtitle: Text(l.t('receiptUpdateCatalogHint')),
              value: _updateCatalog,
              onChanged: (v) => setState(() => _updateCatalog = v),
            ),
            if (_jobId != null)
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(l.t('receiptAddToJob')),
                value: _addToJob,
                onChanged: (v) => setState(() => _addToJob = v),
              ),
            Padding(
              padding: const EdgeInsets.all(8),
              child: Text(l.t('receiptCheckNote'), style: theme.textTheme.bodySmall),
            ),
          ],
        ],
      ),
    );
  }
}
