import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../pickers.dart';
import '../actions.dart';
import '../l10n.dart';
import '../models.dart';
import '../store.dart';
import '../utils.dart';
import '../widgets.dart';
import 'receipt_screen.dart';

IconData expenseIcon(String cat) => switch (cat) {
      'fuel' => Icons.local_gas_station_outlined,
      'materials' => Icons.inventory_2_outlined,
      'tools' => Icons.construction,
      'food' => Icons.restaurant_outlined,
      _ => Icons.receipt_long_outlined,
    };

String expenseLabel(L10n l, String cat) => l.t('cat_$cat');

Future<void> showExpenseDialog(BuildContext context, {Expense? existing, String? jobId}) {
  return showDialog<void>(context: context, builder: (_) => _ExpenseDialog(existing: existing, jobId: jobId));
}

class _ExpenseDialog extends StatefulWidget {
  final Expense? existing;
  final String? jobId;
  const _ExpenseDialog({this.existing, this.jobId});

  @override
  State<_ExpenseDialog> createState() => _ExpenseDialogState();
}

class _ExpenseDialogState extends State<_ExpenseDialog> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _amount;
  late final TextEditingController _note;
  late String _category;
  late DateTime _date;
  String? _jobId;
  late double _vat;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _amount = TextEditingController(text: e == null ? '' : formatQty(e.amount));
    _note = TextEditingController(text: e?.note ?? '');
    _category = e?.category ?? 'materials';
    _date = e?.date ?? DateTime.now();
    _jobId = e?.jobId ?? widget.jobId;
    _vat = e?.vatRate ?? 20; // yeni giderlerde fiş/faturaların çoğu %20
  }

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  void _save() {
    if (!_form.currentState!.validate()) return;
    final store = context.read<AppStore>();
    final e = widget.existing ?? Expense(id: store.newId(), date: _date, amount: 0);
    e
      ..amount = parseAmount(_amount.text)!
      ..category = _category
      ..date = _date
      ..note = _note.text.trim()
      ..jobId = _jobId
      ..vatRate = _vat;
    store.saveExpense(e);
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final store = context.read<AppStore>();
    final s = store.settings;
    final l = context.l;
    final jobExists = _jobId != null && store.jobById(_jobId!) != null;
    return AlertDialog(
      title: Text(widget.existing == null ? l.t('addExpense') : l.t('editExpense')),
      content: SingleChildScrollView(
        child: Form(
          key: _form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: _amount,
                autofocus: widget.existing == null,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(labelText: l.t('amount'), suffixText: s.currencySymbol),
                validator: (v) {
                  final a = parseAmount(v ?? '');
                  return (a == null || a <= 0) ? l.t('invalidNumber') : null;
                },
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: _category,
                isExpanded: true,
                decoration: InputDecoration(labelText: l.t('category')),
                items: expenseCategories
                    .map((c) => DropdownMenuItem(
                        value: c,
                        child: Row(children: [Icon(expenseIcon(c), size: 18), const SizedBox(width: 8), Text(expenseLabel(l, c))])))
                    .toList(),
                onChanged: (v) => setState(() => _category = v ?? _category),
              ),
              const SizedBox(height: 12),
              // Tutarın içindeki KDV: kâr ve KDV raporu için
              DropdownButtonFormField<double>(
                initialValue: [0.0, 1.0, 10.0, 20.0].contains(_vat) ? _vat : 0.0,
                isExpanded: true,
                decoration: InputDecoration(labelText: l.t('expenseVat')),
                items: [0.0, 1.0, 10.0, 20.0]
                    .map((r) => DropdownMenuItem(value: r, child: Text(r == 0 ? l.t('expenseVatNone') : l.t('expenseVatIncl', {'r': r.round().toString()}))))
                    .toList(),
                onChanged: (v) => setState(() => _vat = v ?? _vat),
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: () async {
                  final d = await showDatePicker(
                      context: context, initialDate: _date, firstDate: DateTime(2020), lastDate: DateTime(2100));
                  if (d != null) setState(() => _date = d);
                },
                icon: const Icon(Icons.event),
                label: Text(formatDate(_date, s.languageCode)),
              ),
              const SizedBox(height: 12),
              PickerField(
                label: l.t('linkedJob'),
                icon: Icons.handyman_outlined,
                value: jobExists ? jobLabel(store, store.jobById(_jobId!)!) : null,
                emptyText: l.t('noJob'),
                onTap: () async {
                  final r = await pickJob(context, selectedId: _jobId);
                  if (r != null && mounted) setState(() => _jobId = r.id);
                },
                onClear: () => setState(() => _jobId = null),
              ),
              const SizedBox(height: 12),
              TextFormField(controller: _note, decoration: InputDecoration(labelText: l.t('note'))),
            ],
          ),
        ),
      ),
      actions: [
        TextButton.icon(onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close), label: Text(l.t('cancel'))),
        FilledButton.icon(onPressed: _save, icon: const Icon(Icons.check), label: Text(l.t('save'))),
      ],
    );
  }
}

/// Bir gider satırı (gider listesi ve iş detayında kullanılır).
class ExpenseTile extends StatelessWidget {
  final Expense expense;
  final bool showJob;
  const ExpenseTile({super.key, required this.expense, this.showJob = true});

  @override
  Widget build(BuildContext context) {
    final store = context.read<AppStore>();
    final s = store.settings;
    final l = context.l;
    final job = expense.jobId == null ? null : store.jobById(expense.jobId!);
    return ListTile(
      dense: true,
      leading: Icon(expenseIcon(expense.category)),
      title: Text(expenseLabel(l, expense.category)),
      subtitle: Text([
        formatDate(expense.date, s.languageCode),
        if (showJob && job != null) '#${job.no} ${job.title}',
        if (expense.note.isNotEmpty) expense.note,
      ].join(' • ')),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('-${formatMoney(expense.amount, s)}',
              style: TextStyle(color: Colors.red.shade400, fontWeight: FontWeight.bold)),
          IconButton(
            icon: const Icon(Icons.delete_outline, size: 20),
            onPressed: () async {
              if (await confirmDialog(context, l.t('confirmDeleteExpense'))) store.deleteExpense(expense);
            },
          ),
        ],
      ),
      onTap: () => showExpenseDialog(context, existing: expense),
    );
  }
}

class ExpensesScreen extends StatelessWidget {
  const ExpensesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final s = store.settings;
    final l = context.l;
    final list = store.expenses;

    return Scaffold(
      appBar: AppBar(
        title: Text(l.t('expenses')),
        actions: [
          TextButton.icon(
            style: appBarButtonStyle(),
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ReceiptScreen())),
            icon: const Icon(Icons.document_scanner_outlined),
            label: Text(l.t('scanReceipt')),
          ),
          const SizedBox(width: 4),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => showExpenseDialog(context),
        icon: const Icon(Icons.receipt_long),
        label: Text(l.t('addExpense')),
      ),
      body: list.isEmpty
          ? EmptyState(l.t('noExpenses'), icon: Icons.receipt_long_outlined)
          : ListView(
              padding: const EdgeInsets.only(bottom: 88, top: 8),
              children: [
                Card(
                  margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                  color: Theme.of(context).colorScheme.primaryContainer,
                  child: ListTile(
                    title: Text(l.t('expenseMonth')),
                    trailing: Text(formatMoney(store.expenseThisMonth, s),
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold)),
                  ),
                ),
                ...list.map((e) => Card(
                      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
                      child: ExpenseTile(expense: e),
                    )),
              ],
            ),
    );
  }
}
