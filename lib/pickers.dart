import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'l10n.dart';
import 'models.dart';
import 'store.dart';
import 'utils.dart';
import 'widgets.dart';
import 'screens/customers_screen.dart' show showCustomerDialog;

/// Seçim sonucu: [id] null ise "seçim yok" (müşterisiz / işe bağlama) seçildi.
/// Diyalog kapatılırsa sonuç null döner (değişiklik yok).
class Picked {
  final String? id;
  const Picked(this.id);
}

/// Müşteri sayısı arttıkça da hızlı: arama kutusu (ad, telefon, adres; Türkçe harf duyarsız),
/// son iş yapılan müşteriler üstte, aranan ad yoksa tek dokunuşla yeni müşteri.
Future<Picked?> pickCustomer(BuildContext context, {String? selectedId, bool allowNone = true}) {
  final store = context.read<AppStore>();
  final l = context.l;
  // Son işlem tarihine göre sırala (yeni iş açılanlar üstte), sonra ada göre
  final last = <String, DateTime>{};
  for (final j in store.jobs) {
    final id = j.customerId;
    if (id == null) continue;
    final d = j.scheduledDate ?? j.createdAt;
    if (last[id] == null || d.isAfter(last[id]!)) last[id] = d;
  }
  final all = [...store.customers]..sort((a, b) {
      final da = last[a.id], db = last[b.id];
      if (da != null && db != null) return db.compareTo(da);
      if (da != null) return -1;
      if (db != null) return 1;
      return foldTr(a.name).compareTo(foldTr(b.name));
    });
  return _showPicker<Customer>(
    context,
    title: l.t('pickCustomer'),
    hint: l.t('searchCustomerHint'),
    items: all,
    selectedId: selectedId,
    idOf: (c) => c.id,
    match: (c, q) => matchQuery(q, [c.name, c.phone, c.address, c.note]),
    noneLabel: allowNone ? l.t('noCustomer') : null,
    tile: (c, selected) {
      final bal = store.balanceForCustomer(c.id);
      return ListTile(
        selected: selected,
        leading: CircleAvatar(child: Text(c.name.isEmpty ? '?' : c.name.characters.first.toUpperCase())),
        title: Text(c.name, maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: Text(
          [c.phone, c.address].where((e) => e.isNotEmpty).join(' • '),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        trailing: bal > 0.009
            ? Text(formatMoney(bal, store.settings),
                style: TextStyle(color: Colors.red.shade700, fontWeight: FontWeight.w600))
            : (selected ? const Icon(Icons.check) : null),
      );
    },
    create: (ctx, query) async {
      final c = await showCustomerDialog(ctx, initialName: query);
      return c?.id;
    },
    createLabel: (q) => q.isEmpty ? l.t('newCustomer') : l.t('addCustomerNamed', {'name': q}),
  );
}

/// İş seçici: numara (#12), başlık, müşteri adı/telefonu ve adresle arama; en yeni iş üstte.
Future<Picked?> pickJob(BuildContext context, {String? selectedId}) {
  final store = context.read<AppStore>();
  final l = context.l;
  final s = store.settings;
  final all = [...store.jobs]
    ..sort((a, b) => (b.scheduledDate ?? b.createdAt).compareTo(a.scheduledDate ?? a.createdAt));
  return _showPicker<Job>(
    context,
    title: l.t('pickJob'),
    hint: l.t('searchJobHint'),
    items: all,
    selectedId: selectedId,
    idOf: (j) => j.id,
    match: (j, q) {
      final c = store.customerById(j.customerId);
      return matchQuery(q, ['#${j.no}', j.title, j.description, j.address, c?.name, c?.phone]);
    },
    noneLabel: l.t('noJob'),
    tile: (j, selected) {
      final c = store.customerById(j.customerId);
      return ListTile(
        selected: selected,
        leading: CircleAvatar(
          backgroundColor: statusColor(j.status).withValues(alpha: 0.15),
          child: Text('${j.no}', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: statusColor(j.status))),
        ),
        title: Text(j.title, maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: Text(
          [c?.name ?? l.t('noCustomer'), formatDate(j.scheduledDate ?? j.createdAt, s.languageCode), statusLabel(l, j.status)]
              .join(' • '),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        trailing: selected ? const Icon(Icons.check) : null,
      );
    },
  );
}

Future<Picked?> _showPicker<T>(
  BuildContext context, {
  required String title,
  required String hint,
  required List<T> items,
  required String? selectedId,
  required String Function(T) idOf,
  required bool Function(T, String) match,
  required Widget Function(T, bool selected) tile,
  String? noneLabel,
  Future<String?> Function(BuildContext, String query)? create,
  String Function(String query)? createLabel,
}) {
  return showModalBottomSheet<Picked>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (ctx) => _PickerSheet<T>(
      title: title,
      hint: hint,
      items: items,
      selectedId: selectedId,
      idOf: idOf,
      match: match,
      tile: tile,
      noneLabel: noneLabel,
      create: create,
      createLabel: createLabel,
    ),
  );
}

class _PickerSheet<T> extends StatefulWidget {
  final String title, hint;
  final List<T> items;
  final String? selectedId;
  final String Function(T) idOf;
  final bool Function(T, String) match;
  final Widget Function(T, bool selected) tile;
  final String? noneLabel;
  final Future<String?> Function(BuildContext, String query)? create;
  final String Function(String query)? createLabel;
  const _PickerSheet({
    super.key,
    required this.title,
    required this.hint,
    required this.items,
    required this.selectedId,
    required this.idOf,
    required this.match,
    required this.tile,
    this.noneLabel,
    this.create,
    this.createLabel,
  });

  @override
  State<_PickerSheet<T>> createState() => _PickerSheetState<T>();
}

class _PickerSheetState<T> extends State<_PickerSheet<T>> {
  final _q = TextEditingController();

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final q = _q.text.trim();
    final list = widget.items.where((e) => widget.match(e, q)).toList();
    final theme = Theme.of(context);
    return SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.88,
      child: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: Row(children: [
            Expanded(child: Text(widget.title, style: theme.textTheme.titleLarge)),
            Text('${list.length}', style: theme.textTheme.bodySmall),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: TextField(
            controller: _q,
            autofocus: widget.items.length > 8,
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              hintText: widget.hint,
              prefixIcon: const Icon(Icons.search),
              suffixIcon: q.isEmpty
                  ? null
                  : IconButton(icon: const Icon(Icons.clear), onPressed: () => setState(_q.clear)),
              isDense: true,
            ),
            onChanged: (_) => setState(() {}),
          ),
        ),
        if (widget.create != null)
          ListTile(
            leading: const IconBadge(Icons.person_add_alt_1, AppColors.green),
            title: Text(widget.createLabel!(q), style: const TextStyle(fontWeight: FontWeight.w600)),
            onTap: () async {
              final id = await widget.create!(context, q);
              if (id != null && context.mounted) Navigator.pop(context, Picked(id));
            },
          ),
        if (widget.noneLabel != null && q.isEmpty)
          ListTile(
            leading: const Icon(Icons.block),
            title: Text(widget.noneLabel!),
            selected: widget.selectedId == null,
            onTap: () => Navigator.pop(context, const Picked(null)),
          ),
        const Divider(height: 1),
        Expanded(
          child: list.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(l.t('noResults'), style: theme.textTheme.bodyMedium),
                  ),
                )
              : ListView.builder(
                  keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                  itemCount: list.length,
                  itemBuilder: (_, i) {
                    final e = list[i];
                    final id = widget.idOf(e);
                    return InkWell(
                      onTap: () => Navigator.pop(context, Picked(id)),
                      child: IgnorePointer(child: widget.tile(e, id == widget.selectedId)),
                    );
                  },
                ),
        ),
      ]),
    );
  }
}

/// Form alanı gibi görünen, dokununca arama yapılabilen seçiciyi açan kutu.
class PickerField extends StatelessWidget {
  final String label;
  final String? value; // null → boş
  final String emptyText;
  final IconData icon;
  final VoidCallback onTap;
  final VoidCallback? onClear;
  const PickerField({
    super.key,
    required this.label,
    required this.value,
    required this.emptyText,
    required this.icon,
    required this.onTap,
    this.onClear,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: label,
          prefixIcon: Icon(icon),
          suffixIcon: value != null && onClear != null
              ? IconButton(icon: const Icon(Icons.clear), onPressed: onClear)
              : const Icon(Icons.search),
        ),
        child: Text(
          value ?? emptyText,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: value == null ? theme.textTheme.bodyLarge?.copyWith(color: theme.hintColor) : theme.textTheme.bodyLarge,
        ),
      ),
    );
  }
}

/// İşi seçici alanında göstermek için kısa metin.
String jobLabel(AppStore store, Job j) {
  final c = store.customerById(j.customerId);
  return '#${j.no} ${j.title}${c == null ? '' : ' • ${c.name}'}';
}
