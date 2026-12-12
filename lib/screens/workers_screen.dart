import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../actions.dart';
import '../l10n.dart';
import '../models.dart';
import '../store.dart';
import '../utils.dart';
import '../widgets.dart';

/// Çalışan ekle/düzenle.
Future<void> showWorkerDialog(BuildContext context, {Worker? existing}) async {
  final store = context.read<AppStore>();
  final l = context.l;
  final name = TextEditingController(text: existing?.name ?? '');
  final phone = TextEditingController(text: existing?.phone ?? '');
  final wage = TextEditingController(
      text: existing == null || existing.dailyWage == 0 ? '' : formatQty(existing.dailyWage));
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(existing == null ? l.t('addWorker') : l.t('edit')),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: name,
            autofocus: true,
            textCapitalization: TextCapitalization.words,
            decoration: InputDecoration(labelText: l.t('name'), prefixIcon: const Icon(Icons.person_outline)),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: phone,
            keyboardType: TextInputType.phone,
            decoration: InputDecoration(labelText: l.t('phone'), prefixIcon: const Icon(Icons.phone_outlined)),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: wage,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
              labelText: l.t('dailyWage'),
              suffixText: store.settings.currencySymbol,
              prefixIcon: const Icon(Icons.payments_outlined),
            ),
          ),
        ],
      ),
      actions: [
        TextButton.icon(onPressed: () => Navigator.pop(ctx, false), icon: const Icon(Icons.close), label: Text(l.t('cancel'))),
        FilledButton.icon(onPressed: () => Navigator.pop(ctx, true), icon: const Icon(Icons.check), label: Text(l.t('save'))),
      ],
    ),
  );
  if (ok == true && name.text.trim().isNotEmpty) {
    final w = existing ?? Worker(id: store.newId(), name: '');
    w
      ..name = name.text.trim()
      ..phone = phone.text.trim()
      ..dailyWage = parseAmount(wage.text) ?? 0;
    store.saveWorker(w);
  }
}

/// Çalışana iş günü (yevmiye) ya da ödeme yazar.
Future<void> showWorkerEntryDialog(BuildContext context,
    {String? workerId, String? jobId, bool payment = false, WorkerEntry? existing}) {
  return showDialog<void>(
    context: context,
    builder: (_) => _WorkerEntryDialog(workerId: workerId, jobId: jobId, payment: payment, existing: existing),
  );
}

class _WorkerEntryDialog extends StatefulWidget {
  final String? workerId;
  final String? jobId;
  final bool payment;
  final WorkerEntry? existing;
  const _WorkerEntryDialog({this.workerId, this.jobId, this.payment = false, this.existing});

  @override
  State<_WorkerEntryDialog> createState() => _WorkerEntryDialogState();
}

class _WorkerEntryDialogState extends State<_WorkerEntryDialog> {
  final _form = GlobalKey<FormState>();
  String? _workerId;
  String? _jobId;
  late bool _payment;
  late DateTime _date;
  late final TextEditingController _days;
  late final TextEditingController _amount;
  late final TextEditingController _note;

  @override
  void initState() {
    super.initState();
    final store = context.read<AppStore>();
    final e = widget.existing;
    _workerId = e?.workerId ?? widget.workerId ?? (store.workers.length == 1 ? store.workers.first.id : null);
    _jobId = e?.jobId ?? widget.jobId;
    _payment = e?.isPayment ?? widget.payment;
    _date = e?.date ?? DateTime.now();
    _days = TextEditingController(text: e == null ? '1' : formatQty(e.days));
    _amount = TextEditingController(text: e == null ? '' : formatQty(e.amount));
    _note = TextEditingController(text: e?.note ?? '');
    if (e == null) _fillAmount();
  }

  void _fillAmount() {
    if (_payment) return;
    final w = _workerId == null ? null : context.read<AppStore>().workerById(_workerId!);
    final d = parseAmount(_days.text) ?? 1;
    if (w != null && w.dailyWage > 0) _amount.text = formatQty(w.dailyWage * d);
  }

  @override
  void dispose() {
    _days.dispose();
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  void _save() {
    if (!_form.currentState!.validate() || _workerId == null) return;
    final store = context.read<AppStore>();
    final e = widget.existing ?? WorkerEntry(id: store.newId(), workerId: _workerId!, date: _date, amount: 0);
    e
      ..date = _date
      ..isPayment = _payment
      ..days = _payment ? 0 : (parseAmount(_days.text) ?? 1)
      ..amount = parseAmount(_amount.text)!
      ..jobId = _payment ? null : _jobId
      ..note = _note.text.trim();
    store.saveWorkerEntry(e);
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final store = context.read<AppStore>();
    final s = store.settings;
    final l = context.l;
    return AlertDialog(
      title: Text(_payment ? l.t('payWorker') : l.t('addWorkDay')),
      content: SingleChildScrollView(
        child: Form(
          key: _form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (widget.workerId == null && widget.existing == null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: DropdownButtonFormField<String>(
                    initialValue: _workerId,
                    isExpanded: true,
                    decoration: InputDecoration(labelText: l.t('worker'), prefixIcon: const Icon(Icons.engineering_outlined)),
                    items: store.workers.map((w) => DropdownMenuItem(value: w.id, child: Text(w.name))).toList(),
                    validator: (v) => v == null ? l.t('required') : null,
                    onChanged: (v) => setState(() {
                      _workerId = v;
                      _fillAmount();
                    }),
                  ),
                ),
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
              if (!_payment) ...[
                TextFormField(
                  controller: _days,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(labelText: l.t('workDays'), prefixIcon: const Icon(Icons.today_outlined)),
                  onChanged: (_) => setState(_fillAmount),
                  validator: (v) => parseAmount(v ?? '') == null ? l.t('invalidNumber') : null,
                ),
                const SizedBox(height: 12),
              ],
              TextFormField(
                controller: _amount,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(labelText: l.t('amount'), suffixText: s.currencySymbol),
                validator: (v) {
                  final a = parseAmount(v ?? '');
                  return (a == null || a <= 0) ? l.t('invalidNumber') : null;
                },
              ),
              if (!_payment && widget.jobId == null) ...[
                const SizedBox(height: 12),
                DropdownButtonFormField<String?>(
                  initialValue: _jobId != null && store.jobById(_jobId!) != null ? _jobId : null,
                  isExpanded: true,
                  decoration: InputDecoration(labelText: l.t('linkedJob')),
                  items: [
                    DropdownMenuItem<String?>(value: null, child: Text(l.t('noJob'))),
                    ...store.jobs.take(100).map((j) => DropdownMenuItem<String?>(
                        value: j.id, child: Text('#${j.no} ${j.title}', overflow: TextOverflow.ellipsis))),
                  ],
                  onChanged: (v) => setState(() => _jobId = v),
                ),
              ],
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

class WorkerEntryTile extends StatelessWidget {
  final WorkerEntry entry;
  final bool showWorker;
  const WorkerEntryTile({super.key, required this.entry, this.showWorker = false});

  @override
  Widget build(BuildContext context) {
    final store = context.read<AppStore>();
    final s = store.settings;
    final l = context.l;
    final w = store.workerById(entry.workerId);
    final job = entry.jobId == null ? null : store.jobById(entry.jobId!);
    final title = entry.isPayment
        ? l.t('workerPayment')
        : l.t('workDaysValue', {'days': formatQty(entry.days)});
    return ListTile(
      dense: true,
      leading: Icon(entry.isPayment ? Icons.payments_outlined : Icons.engineering_outlined,
          color: entry.isPayment ? AppColors.green : AppColors.orange),
      title: Text(showWorker && w != null ? '${w.name} • $title' : title),
      subtitle: Text([
        formatDate(entry.date, s.languageCode),
        if (!showWorker && job != null) '#${job.no} ${job.title}',
        if (entry.note.isNotEmpty) entry.note,
      ].join(' • ')),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('${entry.isPayment ? '-' : ''}${formatMoney(entry.amount, s)}',
              style: TextStyle(
                  fontWeight: FontWeight.bold, color: entry.isPayment ? AppColors.green : null)),
          IconButton(
            icon: const Icon(Icons.delete_outline, size: 20),
            onPressed: () async {
              if (await confirmDialog(context, l.t('confirmDelete'))) store.deleteWorkerEntry(entry);
            },
          ),
        ],
      ),
      onTap: () => showWorkerEntryDialog(context, existing: entry),
    );
  }
}

class WorkersScreen extends StatelessWidget {
  const WorkersScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final s = store.settings;
    final l = context.l;
    return Scaffold(
      appBar: AppBar(title: Text(l.t('workers'))),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => showWorkerDialog(context),
        icon: const Icon(Icons.person_add_alt_1),
        label: Text(l.t('addWorker')),
      ),
      body: store.workers.isEmpty
          ? EmptyState(l.t('noWorkers'), icon: Icons.engineering_outlined)
          : ListView(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 88),
              children: store.workers.map((w) {
                final bal = store.workerBalance(w.id);
                return Card(
                  child: ListTile(
                    leading: const IconBadge(Icons.engineering_outlined, AppColors.orange),
                    title: Text(w.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                    subtitle: Text(w.dailyWage > 0 ? l.t('perDay', {'amount': formatMoney(w.dailyWage, s)}) : w.phone),
                    trailing: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(formatMoney(bal, s),
                            style: TextStyle(
                                fontWeight: FontWeight.bold, color: bal > 0.009 ? AppColors.red : AppColors.green)),
                        Text(l.t('owedToWorker'), style: Theme.of(context).textTheme.bodySmall),
                      ],
                    ),
                    onTap: () => Navigator.push(
                        context, MaterialPageRoute(builder: (_) => WorkerDetailScreen(workerId: w.id))),
                  ),
                );
              }).toList(),
            ),
    );
  }
}

class WorkerDetailScreen extends StatelessWidget {
  final String workerId;
  const WorkerDetailScreen({super.key, required this.workerId});

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final w = store.workerById(workerId);
    final l = context.l;
    if (w == null) return Scaffold(appBar: AppBar());
    final s = store.settings;
    final bal = store.workerBalance(w.id);
    final entries = store.entriesForWorker(w.id);
    final daysTotal = entries.where((e) => !e.isPayment).fold(0.0, (t, e) => t + e.days);
    return Scaffold(
      appBar: AppBar(
        title: Text(w.name),
        actions: [
          IconButton(icon: const Icon(Icons.edit), onPressed: () => showWorkerDialog(context, existing: w)),
          IconButton(
            icon: const Icon(Icons.delete_outline),
            onPressed: () async {
              if (await confirmDialog(context, l.t('confirmDelete'))) {
                store.deleteWorker(w);
                if (context.mounted) Navigator.pop(context);
              }
            },
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
          child: Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(backgroundColor: AppColors.orange),
                  onPressed: () => showWorkerEntryDialog(context, workerId: w.id),
                  icon: const Icon(Icons.engineering_outlined),
                  label: Text(l.t('addWorkDay')),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(backgroundColor: AppColors.green),
                  onPressed: () => showWorkerEntryDialog(context, workerId: w.id, payment: true),
                  icon: const Icon(Icons.payments_outlined),
                  label: Text(l.t('payWorker')),
                ),
              ),
            ],
          ),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          Row(children: [
            Expanded(
              child: StatCard(
                label: l.t('owedToWorker'),
                value: formatMoney(bal, s),
                icon: Icons.account_balance_wallet,
                gradient: AppColors.gPurplePink,
              ),
            ),
            Expanded(
              child: StatCard(
                label: l.t('totalDays'),
                value: formatQty(daysTotal),
                icon: Icons.today,
                gradient: AppColors.gBlue,
              ),
            ),
          ]),
          if (w.phone.isNotEmpty)
            Card(
              child: ListTile(
                leading: const Icon(Icons.phone),
                title: Text(w.phone),
                trailing: IconButton(icon: const Icon(Icons.call), onPressed: () => callCustomer(context, w.phone)),
              ),
            ),
          SectionTitle(l.t('history')),
          if (entries.isEmpty)
            Padding(padding: const EdgeInsets.all(8), child: Text(l.t('noData')))
          else
            ...entries.map((e) => Card(child: WorkerEntryTile(entry: e))),
        ],
      ),
    );
  }
}
