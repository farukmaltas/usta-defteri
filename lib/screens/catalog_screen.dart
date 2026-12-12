import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../actions.dart';
import '../l10n.dart';
import '../models.dart';
import '../store.dart';
import '../utils.dart';
import '../widgets.dart';

class CatalogScreen extends StatefulWidget {
  const CatalogScreen({super.key});

  @override
  State<CatalogScreen> createState() => _CatalogScreenState();
}

class _CatalogScreenState extends State<CatalogScreen> {
  String _query = '';

  Future<void> _edit([CatalogItem? item]) async {
    final store = context.read<AppStore>();
    final l = context.l;
    final name = TextEditingController(text: item?.name ?? '');
    final price = TextEditingController(text: item == null || item.unitPrice == 0 ? '' : formatQty(item.unitPrice));
    var unit = item?.unit ?? 'pcs';
    final cost = TextEditingController(text: item == null || item.costPrice == 0 ? '' : formatQty(item.costPrice));
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(builder: (ctx, setD) => AlertDialog(
        title: Text(item == null ? l.t('add') : l.t('edit')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: name,
              autofocus: true,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(labelText: l.t('materialName')),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: price,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(labelText: l.t('unitPrice'), suffixText: store.settings.currencySymbol),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: cost,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(labelText: l.t('costPrice'), suffixText: store.settings.currencySymbol),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: materialUnits.contains(unit) ? unit : 'pcs',
              decoration: InputDecoration(labelText: l.t('unit')),
              items: materialUnits.map((u) => DropdownMenuItem(value: u, child: Text(unitLabel(l, u)))).toList(),
              onChanged: (v) => setD(() => unit = v ?? 'pcs'),
            ),
          ],
        ),
        actions: [
          TextButton.icon(onPressed: () => Navigator.pop(ctx, false), icon: const Icon(Icons.close), label: Text(l.t('cancel'))),
          FilledButton.icon(onPressed: () => Navigator.pop(ctx, true), icon: const Icon(Icons.check), label: Text(l.t('save'))),
        ],
      )),
    );
    if (ok == true && name.text.trim().isNotEmpty) {
      final it = item ?? CatalogItem(id: store.newId(), name: '');
      it
        ..name = name.text.trim()
        ..unitPrice = parseAmount(price.text) ?? 0
        ..unit = unit
        ..costPrice = parseAmount(cost.text) ?? 0;
      store.saveCatalogItem(it);
    }
  }

  Future<void> _bulkRaise(BuildContext context) async {
    final store = context.read<AppStore>();
    final l = context.l;
    final pct = TextEditingController(text: '10');
    var includeCost = false;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          icon: const Icon(Icons.trending_up, size: 36),
          title: Text(l.t('bulkRaise')),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(l.t('bulkRaiseHint', {'count': '${store.catalog.length}'})),
              const SizedBox(height: 12),
              TextField(
                controller: pct,
                autofocus: true,
                keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
                decoration: const InputDecoration(prefixText: '% ', labelText: '%'),
              ),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                title: Text(l.t('bulkRaiseCost')),
                value: includeCost,
                onChanged: (v) => setD(() => includeCost = v ?? false),
              ),
            ],
          ),
          actions: [
            TextButton.icon(onPressed: () => Navigator.pop(ctx, false), icon: const Icon(Icons.close), label: Text(l.t('cancel'))),
            FilledButton.icon(onPressed: () => Navigator.pop(ctx, true), icon: const Icon(Icons.check), label: Text(l.t('apply'))),
          ],
        ),
      ),
    );
    final p = parseAmount(pct.text.replaceAll('%', ''));
    if (ok == true && p != null && p != 0) {
      store.raiseCatalogPrices(p, includeCost: includeCost);
      if (context.mounted) showSnack(context, l.t('bulkRaiseDone', {'pct': formatQty(p)}));
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final s = store.settings;
    final l = context.l;
    final q = _query.toLowerCase();
    final list = store.catalog.where((c) => q.isEmpty || c.name.toLowerCase().contains(q)).toList();

    return Scaffold(
      appBar: AppBar(
        title: Text(l.t('catalog')),
        actions: [
          TextButton.icon(
            style: appBarButtonStyle(),
            onPressed: store.catalog.isEmpty ? null : () => _bulkRaise(context),
            icon: const Icon(Icons.trending_up),
            label: Text(l.t('bulkRaise')),
          ),
          const SizedBox(width: 4),
        ],
      ),
      floatingActionButton: FloatingActionButton(onPressed: () => _edit(), child: const Icon(Icons.add)),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Text(l.t('catalogHint'), style: Theme.of(context).textTheme.bodySmall),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
            child: TextField(
              decoration: InputDecoration(hintText: l.t('search'), prefixIcon: const Icon(Icons.search), isDense: true),
              onChanged: (v) => setState(() => _query = v.trim()),
            ),
          ),
          Expanded(
            child: list.isEmpty
                ? EmptyState(l.t('noCatalog'), icon: Icons.inventory_2_outlined)
                : ListView.builder(
                    padding: const EdgeInsets.only(bottom: 88),
                    itemCount: list.length,
                    itemBuilder: (ctx, i) {
                      final it = list[i];
                      return ListTile(
                        title: Text(it.name),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Text('${formatMoney(it.unitPrice, s)} / ${unitLabel(l, it.unit)}',
                                    style: const TextStyle(fontWeight: FontWeight.w600)),
                                if (it.costPrice > 0)
                                  Text('${l.t('costPrice')}: ${formatMoney(it.costPrice, s)}',
                                      style: Theme.of(context).textTheme.bodySmall),
                              ],
                            ),
                            IconButton(
                              icon: const Icon(Icons.delete_outline),
                              onPressed: () async {
                                if (await confirmDialog(context, l.t('confirmDeleteCatalog'))) {
                                  store.deleteCatalogItem(it);
                                }
                              },
                            ),
                          ],
                        ),
                        onTap: () => _edit(it),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
