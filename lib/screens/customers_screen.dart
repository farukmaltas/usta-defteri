import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../actions.dart';
import '../l10n.dart';
import '../models.dart';
import '../store.dart';
import '../utils.dart';
import '../widgets.dart';
import 'jobs_screen.dart';
import '../manage_actions.dart';

/// Yeni müşteri ekler ya da [existing] verilirse düzenler.
Future<Customer?> showCustomerDialog(BuildContext context, {Customer? existing, String initialName = ''}) {
  return showDialog<Customer>(context: context, builder: (_) => _CustomerDialog(existing: existing, initialName: initialName));
}

class _CustomerDialog extends StatefulWidget {
  final Customer? existing;
  final String initialName;
  const _CustomerDialog({this.existing, this.initialName = ''});

  @override
  State<_CustomerDialog> createState() => _CustomerDialogState();
}

class _CustomerDialogState extends State<_CustomerDialog> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _phone;
  late final TextEditingController _address;
  late final TextEditingController _note;

  @override
  void initState() {
    super.initState();
    final c = widget.existing;
    _name = TextEditingController(text: c?.name ?? widget.initialName);
    _phone = TextEditingController(text: c?.phone ?? '');
    _address = TextEditingController(text: c?.address ?? '');
    _note = TextEditingController(text: c?.note ?? '');
  }

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _address.dispose();
    _note.dispose();
    super.dispose();
  }

  void _save() {
    if (!_form.currentState!.validate()) return;
    final store = context.read<AppStore>();
    final c = widget.existing;
    if (c != null) {
      c
        ..name = _name.text.trim()
        ..phone = _phone.text.trim()
        ..address = _address.text.trim()
        ..note = _note.text.trim();
      store.updateCustomer(c);
      Navigator.pop(context, c);
    } else {
      final created = store.addCustomer(
        name: _name.text.trim(),
        phone: _phone.text.trim(),
        address: _address.text.trim(),
        note: _note.text.trim(),
      );
      Navigator.pop(context, created);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    return AlertDialog(
      title: Text(widget.existing == null ? l.t('newCustomer') : l.t('editCustomer')),
      content: SingleChildScrollView(
        child: Form(
          key: _form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: _name,
                autofocus: true,
                textCapitalization: TextCapitalization.words,
                decoration: InputDecoration(labelText: l.t('name')),
                validator: (v) => (v == null || v.trim().isEmpty) ? l.t('required') : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _phone,
                keyboardType: TextInputType.phone,
                decoration: InputDecoration(labelText: l.t('phone'), hintText: '05xx xxx xx xx'),
              ),
              const SizedBox(height: 12),
              TextFormField(controller: _address, maxLines: 2, decoration: InputDecoration(labelText: l.t('address'))),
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

class CustomersScreen extends StatefulWidget {
  const CustomersScreen({super.key});

  @override
  State<CustomersScreen> createState() => _CustomersScreenState();
}

enum CustomerSort { recent, name, debt }

class _CustomersScreenState extends State<CustomersScreen> {
  String _query = '';
  CustomerSort _sort = CustomerSort.recent;

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final s = store.settings;
    final l = context.l;
    // Ad, telefon (boşluk/tire fark etmez), adres ve notta; Türkçe harf duyarsız arama
    final list = store.customers.where((c) => matchQuery(_query, [c.name, c.phone, c.address, c.note])).toList();
    final last = <String, DateTime>{};
    for (final j in store.jobs) {
      final id = j.customerId;
      if (id == null) continue;
      final d = j.scheduledDate ?? j.createdAt;
      if (last[id] == null || d.isAfter(last[id]!)) last[id] = d;
    }
    final debt = {for (final c in list) c.id: store.balanceForCustomer(c.id)};
    int byName(Customer a, Customer b) => foldTr(a.name).compareTo(foldTr(b.name));
    list.sort(switch (_sort) {
      CustomerSort.name => byName,
      CustomerSort.debt => (a, b) {
          final r = debt[b.id]!.compareTo(debt[a.id]!);
          return r != 0 ? r : byName(a, b);
        },
      CustomerSort.recent => (a, b) {
          final da = last[a.id], db = last[b.id];
          if (da != null && db != null) return db.compareTo(da);
          if (da != null) return -1;
          if (db != null) return 1;
          return byName(a, b);
        },
    });

    return Scaffold(
      appBar: AppBar(title: Text(l.t('navCustomers'))),
      floatingActionButton: FloatingActionButton(
        onPressed: () => showCustomerDialog(context),
        child: const Icon(Icons.person_add),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
            child: TextField(
              decoration: InputDecoration(
                  hintText: l.t('searchCustomerHint'), prefixIcon: const Icon(Icons.search), isDense: true),
              onChanged: (v) => setState(() => _query = v.trim()),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 4, 0),
            child: Row(children: [
              Text(l.t('customerCount', {'n': '${list.length}'}), style: Theme.of(context).textTheme.bodySmall),
              const Spacer(),
              PopupMenuButton<CustomerSort>(
                initialValue: _sort,
                onSelected: (v) => setState(() => _sort = v),
                itemBuilder: (_) => [
                  PopupMenuItem(value: CustomerSort.recent, child: Text(l.t('sortRecent'))),
                  PopupMenuItem(value: CustomerSort.name, child: Text(l.t('sortName'))),
                  PopupMenuItem(value: CustomerSort.debt, child: Text(l.t('sortDebt'))),
                ],
                child: Padding(
                  padding: const EdgeInsets.all(8),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    const Icon(Icons.sort, size: 18),
                    const SizedBox(width: 4),
                    Text(switch (_sort) {
                      CustomerSort.recent => l.t('sortRecent'),
                      CustomerSort.name => l.t('sortName'),
                      CustomerSort.debt => l.t('sortDebt'),
                    }),
                  ]),
                ),
              ),
            ]),
          ),
          Expanded(
            child: list.isEmpty
                ? EmptyState(l.t('noCustomers'), icon: Icons.people_outline)
                : ListView.builder(
                    padding: const EdgeInsets.only(bottom: 88),
                    itemCount: list.length,
                    itemBuilder: (ctx, i) {
                      final c = list[i];
                      final bal = store.balanceForCustomer(c.id);
                      return Dismissible(
                        key: ValueKey('cust_${c.id}'),
                        direction: DismissDirection.endToStart,
                        background: swipeDeleteBackground(context),
                        confirmDismiss: (_) => deleteCustomerWithUndo(context, c),
                        child: ListTile(
                        leading: CircleAvatar(child: Text(c.name.isEmpty ? '?' : c.name.substring(0, 1).toUpperCase())),
                        title: Text(c.name),
                        subtitle: c.phone.isEmpty ? null : Text(c.phone),
                        trailing: bal > 0.009
                            ? Text(formatMoney(bal, s), style: TextStyle(color: Colors.red.shade700, fontWeight: FontWeight.bold))
                            : null,
                        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => CustomerDetailScreen(customerId: c.id))),
                        onLongPress: () => showCustomerActions(context, c),
                      ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

class CustomerDetailScreen extends StatelessWidget {
  final String customerId;
  const CustomerDetailScreen({super.key, required this.customerId});

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final c = store.customerById(customerId);
    final l = context.l;
    if (c == null) return Scaffold(appBar: AppBar());
    final s = store.settings;
    final jobs = store.jobsForCustomer(c.id);
    final bal = store.balanceForCustomer(c.id);

    return Scaffold(
      appBar: AppBar(
        title: Text(c.name),
        actions: [
          IconButton(icon: const Icon(Icons.edit), onPressed: () => showCustomerDialog(context, existing: c)),
          IconButton(
            tooltip: l.t('deleteCustomer'),
            icon: const Icon(Icons.delete_outline),
            onPressed: () async {
              final nav = Navigator.of(context);
              if (await deleteCustomerWithUndo(context, c)) nav.pop();
            },
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => openNewJob(context, customerId: c.id),
        icon: const Icon(Icons.add_task),
        label: Text(l.t('newJob')),
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 88),
        children: [
          if (c.phone.isNotEmpty)
            ListTile(
              leading: const Icon(Icons.phone),
              title: Text(c.phone),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(icon: const Icon(Icons.call), onPressed: () => callCustomer(context, c.phone)),
                  IconButton(
                    icon: const Icon(Icons.chat, color: Color(0xFF25D366)),
                    onPressed: () async {
                      final ok = await openWhatsApp(c.phone, '');
                      if (!ok && context.mounted) showSnack(context, l.t('waFailed'));
                    },
                  ),
                ],
              ),
            ),
          if (c.address.isNotEmpty)
            ListTile(
              leading: const Icon(Icons.place),
              title: Text(c.address),
              onTap: () => openAddress(context, c.address),
              trailing: IconButton(
                tooltip: l.t('directions'),
                icon: const Icon(Icons.directions, color: AppColors.blue),
                onPressed: () => openAddress(context, c.address),
              ),
            ),
          if (c.note.isNotEmpty) ListTile(leading: const Icon(Icons.notes), title: Text(c.note)),
          if (bal > 0.009)
            ListTile(
              leading: Icon(Icons.account_balance_wallet, color: Colors.red.shade700),
              title: Text(l.t('balance')),
              trailing: Text(formatMoney(bal, s), style: TextStyle(color: Colors.red.shade700, fontWeight: FontWeight.bold)),
            ),
          Padding(padding: const EdgeInsets.symmetric(horizontal: 12), child: SectionTitle(l.t('jobs'))),
          ...jobs.map((j) => JobTile(job: j)),
        ],
      ),
    );
  }
}
