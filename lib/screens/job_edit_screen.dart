import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n.dart';
import '../models.dart';
import '../store.dart';
import '../utils.dart';
import '../widgets.dart';
import 'customers_screen.dart';
import 'job_detail_screen.dart';

class JobEditScreen extends StatefulWidget {
  final String? jobId;
  final String? initialCustomerId;
  final DateTime? initialDate;
  const JobEditScreen({super.key, this.jobId, this.initialCustomerId, this.initialDate});

  @override
  State<JobEditScreen> createState() => _JobEditScreenState();
}

class _JobEditScreenState extends State<JobEditScreen> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _title;
  late final TextEditingController _desc;
  late final TextEditingController _address;
  late final TextEditingController _labor;
  Job? _existing;
  String? _customerId;
  JobStatus _status = JobStatus.quote;
  DateTime? _date;
  List<MaterialItem> _materials = [];

  @override
  void initState() {
    super.initState();
    final store = context.read<AppStore>();
    _existing = widget.jobId == null ? null : store.jobById(widget.jobId!);
    final j = _existing;
    _title = TextEditingController(text: j?.title ?? '');
    _desc = TextEditingController(text: j?.description ?? '');
    _labor = TextEditingController(text: (j == null || j.laborCost == 0) ? '' : formatQty(j.laborCost));
    _customerId = j?.customerId ?? widget.initialCustomerId;
    _address = TextEditingController(text: j?.address ?? store.customerById(_customerId)?.address ?? '');
    _status = j?.status ?? JobStatus.quote;
    _date = j?.scheduledDate ?? widget.initialDate;
    _materials = j?.materials.map((m) => m.copy()).toList() ?? [];
  }

  @override
  void dispose() {
    _title.dispose();
    _desc.dispose();
    _address.dispose();
    _labor.dispose();
    super.dispose();
  }

  double get _materialsTotal => _materials.fold(0.0, (s, m) => s + m.total);

  Future<void> _addCustomer() async {
    final c = await showCustomerDialog(context);
    if (c == null) return;
    setState(() {
      _customerId = c.id;
      if (_address.text.trim().isEmpty) _address.text = c.address;
    });
  }

  Future<void> _editMaterial([int? index]) async {
    final m = await showDialog<MaterialItem>(
      context: context,
      builder: (_) => MaterialDialog(existing: index == null ? null : _materials[index]),
    );
    if (m == null) return;
    setState(() {
      if (index == null) {
        _materials.add(m);
      } else {
        _materials[index] = m;
      }
    });
  }

  Future<void> _pickDate() async {
    final d = await showDatePicker(
      context: context,
      initialDate: _date ?? DateTime.now(),
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );
    if (d == null) return;
    final old = _date;
    setState(() => _date = DateTime(d.year, d.month, d.day, old?.hour ?? 0, old?.minute ?? 0));
  }

  Future<void> _pickTime() async {
    final base = _date ?? DateTime.now();
    final t = await showTimePicker(
      context: context,
      initialTime: _date != null && hasTime(_date!) ? TimeOfDay.fromDateTime(_date!) : const TimeOfDay(hour: 9, minute: 0),
    );
    if (t == null) return;
    setState(() => _date = DateTime(base.year, base.month, base.day, t.hour, t.minute));
  }

  void _save() {
    if (!_form.currentState!.validate()) return;
    final store = context.read<AppStore>();
    final labor = parseAmount(_labor.text) ?? 0;
    final existing = _existing;
    store.learnMaterials(_materials);
    if (existing != null) {
      existing
        ..title = _title.text.trim()
        ..description = _desc.text.trim()
        ..address = _address.text.trim()
        ..customerId = _customerId
        ..status = _status
        ..scheduledDate = _date
        ..laborCost = labor
        ..materials = _materials;
      store.updateJob(existing);
      Navigator.pop(context);
    } else {
      final job = store.createJob(
        title: _title.text.trim(),
        customerId: _customerId,
        description: _desc.text.trim(),
        address: _address.text.trim(),
        status: _status,
        scheduledDate: _date,
        laborCost: labor,
        materials: _materials,
      );
      Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => JobDetailScreen(jobId: job.id)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final s = store.settings;
    final l = context.l;
    final labor = parseAmount(_labor.text) ?? 0;

    return Scaffold(
      appBar: AppBar(
        title: Text(_existing == null ? l.t('newJob') : l.t('editJob')),
        actions: [TextButton.icon(style: appBarButtonStyle(), onPressed: _save, icon: const Icon(Icons.save_outlined), label: Text(l.t('save'))), const SizedBox(width: 4)],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: FilledButton.icon(
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)),
            onPressed: _save,
            icon: const Icon(Icons.save),
            label: Text(l.t('save')),
          ),
        ),
      ),
      body: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<String?>(
                    key: ValueKey('cust_$_customerId'),
                    initialValue: store.customerById(_customerId) == null ? null : _customerId,
                    isExpanded: true,
                    decoration: InputDecoration(labelText: l.t('customer')),
                    items: [
                      DropdownMenuItem<String?>(value: null, child: Text(l.t('noCustomer'))),
                      ...store.customers.map((c) => DropdownMenuItem<String?>(value: c.id, child: Text(c.name))),
                    ],
                    onChanged: (v) => setState(() {
                      _customerId = v;
                      final c = store.customerById(v);
                      if (c != null && _address.text.trim().isEmpty) _address.text = c.address;
                    }),
                  ),
                ),
                IconButton(tooltip: l.t('newCustomer'), onPressed: _addCustomer, icon: const Icon(Icons.person_add)),
              ],
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _title,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(labelText: l.t('jobTitle')),
              validator: (v) => (v == null || v.trim().isEmpty) ? l.t('required') : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _desc,
              maxLines: 3,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(labelText: l.t('description')),
            ),
            const SizedBox(height: 12),
            TextFormField(controller: _address, decoration: InputDecoration(labelText: l.t('address'))),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _pickDate,
                    icon: const Icon(Icons.event),
                    label: Text(_date == null ? l.t('pickDate') : formatDate(_date!, s.languageCode)),
                  ),
                ),
                const SizedBox(width: 8),
                OutlinedButton.icon(
                  onPressed: _pickTime,
                  icon: const Icon(Icons.schedule),
                  label: Text(_date != null && hasTime(_date!) ? formatTime(_date!) : l.t('time')),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<JobStatus>(
                    key: ValueKey(_status),
                    initialValue: _status,
                    isExpanded: true,
                    decoration: InputDecoration(labelText: l.t('status'), isDense: true),
                    items: JobStatus.values
                        .map((st) => DropdownMenuItem(value: st, child: Text(statusLabel(l, st))))
                        .toList(),
                    onChanged: (v) => setState(() => _status = v ?? _status),
                  ),
                ),
              ],
            ),
            SectionTitle(
              l.t('materials'),
              trailing: TextButton.icon(onPressed: () => _editMaterial(), icon: const Icon(Icons.add_shopping_cart), label: Text(l.t('addMaterial'))),
            ),
            ..._materials.asMap().entries.map((e) => Card(
                  child: ListTile(
                    dense: true,
                    onTap: () => _editMaterial(e.key),
                    title: Text(e.value.name),
                    subtitle: Text('${formatQty(e.value.qty)} x ${formatMoney(e.value.unitPrice, s)}'),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(formatMoney(e.value.total, s)),
                        IconButton(
                          icon: const Icon(Icons.close),
                          onPressed: () => setState(() => _materials.removeAt(e.key)),
                        ),
                      ],
                    ),
                  ),
                )),
            const SizedBox(height: 12),
            TextFormField(
              controller: _labor,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(labelText: l.t('labor'), suffixText: s.currencySymbol),
              onChanged: (_) => setState(() {}),
              validator: (v) => (v != null && v.trim().isNotEmpty && parseAmount(v) == null) ? l.t('invalidNumber') : null,
            ),
            const SizedBox(height: 16),
            Card(
              color: Theme.of(context).colorScheme.primaryContainer,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    Expanded(child: Text(l.t('total'), style: Theme.of(context).textTheme.titleMedium)),
                    Text(formatMoney(_materialsTotal + labor, s),
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold)),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }
}

class MaterialDialog extends StatefulWidget {
  final MaterialItem? existing;
  const MaterialDialog({super.key, this.existing});

  @override
  State<MaterialDialog> createState() => _MaterialDialogState();
}

class _MaterialDialogState extends State<MaterialDialog> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _qty;
  late final TextEditingController _price;
  final FocusNode _nameFocus = FocusNode();

  @override
  void initState() {
    super.initState();
    final m = widget.existing;
    _name = TextEditingController(text: m?.name ?? '');
    _qty = TextEditingController(text: m == null ? '1' : formatQty(m.qty));
    _price = TextEditingController(text: m == null || m.unitPrice == 0 ? '' : formatQty(m.unitPrice));
  }

  @override
  void dispose() {
    _name.dispose();
    _qty.dispose();
    _price.dispose();
    _nameFocus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final store = context.read<AppStore>();
    final catalog = store.catalog;
    final settings = store.settings;
    String? numValidator(String? v) => (v == null || parseAmount(v) == null) ? l.t('invalidNumber') : null;
    return AlertDialog(
      title: Text(widget.existing == null ? l.t('addMaterial') : l.t('edit')),
      content: Form(
        key: _form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            RawAutocomplete<CatalogItem>(
              textEditingController: _name,
              focusNode: _nameFocus,
              displayStringForOption: (c) => c.name,
              optionsBuilder: (value) {
                final q = value.text.trim().toLowerCase();
                if (q.isEmpty) return const Iterable<CatalogItem>.empty();
                return catalog.where((c) => c.name.toLowerCase().contains(q)).take(8);
              },
              onSelected: (c) {
                if (c.unitPrice > 0) _price.text = formatQty(c.unitPrice);
              },
              fieldViewBuilder: (ctx, controller, focus, onSubmit) => TextFormField(
                controller: controller,
                focusNode: focus,
                autofocus: true,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(labelText: l.t('materialName')),
                validator: (v) => (v == null || v.trim().isEmpty) ? l.t('required') : null,
              ),
              optionsViewBuilder: (ctx, onSelected, options) => Align(
                alignment: Alignment.topLeft,
                child: Material(
                  elevation: 4,
                  borderRadius: BorderRadius.circular(8),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 220, maxWidth: 280),
                    child: ListView(
                      padding: EdgeInsets.zero,
                      shrinkWrap: true,
                      children: options
                          .map((o) => ListTile(
                                dense: true,
                                title: Text(o.name),
                                trailing: Text(formatMoney(o.unitPrice, settings)),
                                onTap: () => onSelected(o),
                              ))
                          .toList(),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextFormField(
                    controller: _qty,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(labelText: l.t('qty')),
                    validator: numValidator,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextFormField(
                    controller: _price,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(labelText: l.t('unitPrice')),
                    validator: numValidator,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
      actions: [
        TextButton.icon(onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close), label: Text(l.t('cancel'))),
        FilledButton.icon(
          onPressed: () {
            if (!_form.currentState!.validate()) return;
            Navigator.pop(
              context,
              MaterialItem(name: _name.text.trim(), qty: parseAmount(_qty.text)!, unitPrice: parseAmount(_price.text)!),
            );
          },
          icon: const Icon(Icons.check),
          label: Text(l.t('save')),
        ),
      ],
    );
  }
}
