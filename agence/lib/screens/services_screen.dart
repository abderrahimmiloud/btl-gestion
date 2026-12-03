import 'package:flutter/material.dart';

import '../services/db.dart';
import '../services/format.dart';
import '../theme.dart';
import '../widgets/common.dart';

/// Catalogue des prestations (modèles d'étapes, de documents et de prix).
class ServicesScreen extends StatefulWidget {
  const ServicesScreen({super.key});

  @override
  State<ServicesScreen> createState() => _ServicesScreenState();
}

class _ServicesScreenState extends State<ServicesScreen> {
  late Future<List<Rec>> _future = _load();

  Future<List<Rec>> _load() async => await db
      .from('ag_services')
      .select('*, ag_service_stages(count), ag_service_documents(count)')
      .order('active', ascending: false)
      .order('name');

  void _reload() => setState(() => _future = _load());

  Future<void> _open(String id) async {
    await Navigator.push(
        context, pageRoute(builder: (_) => ServiceScreen(serviceId: id)));
    _reload();
  }

  Future<void> _add() async {
    final name = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Nouvelle prestation'),
        content: TextInput(name, 'Nom (ex. Études en Italie)', required: true),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Annuler')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Créer')),
        ],
      ),
    );
    if (ok != true || name.text.trim().isEmpty) return;
    try {
      final row = await saveRow('ag_services', {'name': name.text.trim()});
      await _open(row['id'] as String);
    } catch (e) {
      if (mounted) toast(context, errorText(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Prestations')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _add,
        icon: const Icon(Icons.add),
        label: const Text('Nouvelle prestation'),
      ),
      body: AsyncBody<List<Rec>>(
        future: _future,
        onRetry: _reload,
        builder: (rows) {
          if (rows.isEmpty) {
            return const EmptyView(
                icon: Icons.inventory_2_outlined, text: 'Aucune prestation.');
          }
          return ListView.separated(
            padding: const EdgeInsets.only(bottom: 96),
            itemCount: rows.length + 1,
            separatorBuilder: (_, __) => const Divider(height: 1),
            itemBuilder: (context, i) {
              if (i == 0) {
                return const Padding(
                  padding: EdgeInsets.all(16),
                  child: Text(
                    'Chaque prestation sert de modèle : à la création d\'un dossier, '
                    'ses étapes et sa liste de documents sont copiées. '
                    'Pensez à indiquer vos prix.',
                    style: TextStyle(color: AppColors.grey),
                  ),
                );
              }
              final s = rows[i - 1];
              final price = toNum(s['price']);
              return ListTile(
                tileColor: Colors.white,
                leading: CircleAvatar(
                  backgroundColor: AppColors.brand.withValues(alpha: 0.15),
                  foregroundColor: AppColors.navy,
                  child: Icon(s['kind'] == 'immigration'
                      ? Icons.flight_takeoff
                      : Icons.school),
                ),
                title: Text(s['name']?.toString() ?? ''),
                subtitle: Text([
                  s['country'],
                  '${embeddedCount(s['ag_service_stages'])} étapes',
                  '${embeddedCount(s['ag_service_documents'])} documents',
                  s['payment_mode'] == 'stages'
                      ? 'Paiement par étape'
                      : (price > 0
                          ? '${money(price)} en ${toNum(s['installments']).toInt()} tranche(s)'
                          : 'Prix à compléter'),
                  if (s['active'] != true) 'Inactive',
                ].where((x) => x != null).join(' · ')),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => _open(s['id'] as String),
              );
            },
          );
        },
      ),
    );
  }
}

class ServiceData {
  final Rec service;
  final List<Rec> stages;
  final List<Rec> docs;
  ServiceData(this.service, this.stages, this.docs);
}

/// Fiche d'une prestation : réglages, étapes et documents.
class ServiceScreen extends StatefulWidget {
  final String serviceId;
  const ServiceScreen({super.key, required this.serviceId});

  @override
  State<ServiceScreen> createState() => _ServiceScreenState();
}

class _ServiceScreenState extends State<ServiceScreen> {
  late Future<ServiceData> _future = _load();
  FormCtl? _c;
  String _kind = 'etudes';
  String _mode = 'installments';
  String? _country;
  bool _active = true;
  bool _saving = false;

  Future<ServiceData> _load() async {
    final id = widget.serviceId;
    final s = await db.from('ag_services').select().eq('id', id).single();
    final stages = await db
        .from('ag_service_stages')
        .select()
        .eq('service_id', id)
        .order('position');
    final docs = await db
        .from('ag_service_documents')
        .select()
        .eq('service_id', id)
        .order('position');
    if (_c == null) {
      _c = FormCtl(s, ['name', 'price', 'installments', 'description']);
      _kind = (s['kind'] as String?) ?? 'etudes';
      _mode = (s['payment_mode'] as String?) ?? 'installments';
      _country = s['country'] as String?;
      _active = s['active'] == true;
    }
    return ServiceData(s, stages, docs);
  }

  void _reload() => setState(() => _future = _load());

  @override
  void dispose() {
    _c?.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final c = _c;
    if (c == null) return;
    if (c.text('name') == null) {
      toast(context, 'Le nom est obligatoire', error: true);
      return;
    }
    setState(() => _saving = true);
    try {
      await saveRow(
        'ag_services',
        {
          'name': c.text('name'),
          'kind': _kind,
          'country': _country,
          'payment_mode': _mode,
          'price': c.number('price') ?? 0,
          'installments': (c.number('installments') ?? 1).toInt().clamp(1, 24),
          'description': c.text('description'),
          'active': _active,
        },
        id: widget.serviceId,
      );
      if (mounted) toast(context, 'Prestation enregistrée');
    } catch (e) {
      if (mounted) toast(context, errorText(e), error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _editItem(String table, {Rec? item, required int next, bool amount = false}) async {
    final name = TextEditingController(text: item?['name']?.toString() ?? '');
    final amt = TextEditingController(
        text: item == null || toNum(item['amount']) == 0 ? '' : numText(item['amount']));
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(item == null ? 'Ajouter' : 'Modifier'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextInput(name, 'Nom', required: true),
            if (amount) TextInput(amt, 'Montant', number: true, suffix: 'DA'),
          ],
        ),
        actions: [
          if (item != null)
            TextButton(
              onPressed: () => Navigator.pop(ctx, 'delete'),
              child: Text('Supprimer', style: TextStyle(color: Colors.red.shade700)),
            ),
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Annuler')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, 'save'),
              child: const Text('Enregistrer')),
        ],
      ),
    );
    try {
      if (result == 'delete' && item != null) {
        await deleteRow(table, item['id'] as String);
      } else if (result == 'save' && name.text.trim().isNotEmpty) {
        final data = <String, dynamic>{'name': name.text.trim()};
        if (amount) {
          data['amount'] = num.tryParse(
                  amt.text.trim().replaceAll(' ', '').replaceAll(',', '.')) ??
              0;
        }
        if (item == null) {
          data['service_id'] = widget.serviceId;
          data['position'] = next;
        }
        await saveRow(table, data, id: item?['id'] as String?);
      } else {
        return;
      }
      _reload();
    } catch (e) {
      if (mounted) toast(context, errorText(e), error: true);
    }
  }

  Future<void> _delete() async {
    if (!await confirmDialog(context,
        'Supprimer cette prestation ?\nLes dossiers déjà créés ne changent pas.')) {
      return;
    }
    try {
      await deleteRow('ag_services', widget.serviceId);
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) toast(context, errorText(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AsyncBody<ServiceData>(
      future: _future,
      onRetry: _reload,
      fullScreen: true,
      builder: (data) {
        final c = _c!;
        final stagesTotal =
            data.stages.fold<num>(0, (a, s) => a + toNum(s['amount']));
        return Scaffold(
          appBar: AppBar(
            title: Text(data.service['name']?.toString() ?? ''),
            actions: [
              IconButton(
                  icon: const Icon(Icons.delete_outline), onPressed: _delete),
            ],
          ),
          bottomNavigationBar: SaveBar(saving: _saving, onPressed: _save),
          body: ListView(
            padding: const EdgeInsets.only(top: 6, bottom: 24),
            children: [
              SectionCard(
                title: 'Réglages',
                child: Padding(
                  padding: const EdgeInsets.only(right: 8, top: 6),
                  child: Column(
                    children: [
                      TextInput(c['name'], 'Nom', required: true),
                      SelectInput<String>(
                        label: 'Type',
                        value: _kind,
                        items: kindLabels,
                        onChanged: (v) => setState(() => _kind = v ?? 'etudes'),
                      ),
                      SelectInput<String>(
                        label: 'Pays',
                        value: _country,
                        allowEmpty: true,
                        items: {
                          for (final x in {...countries, if (_country != null) _country!})
                            x: x
                        },
                        onChanged: (v) => setState(() => _country = v),
                      ),
                      SelectInput<String>(
                        label: 'Mode de paiement',
                        value: _mode,
                        items: paymentModeLabels,
                        onChanged: (v) =>
                            setState(() => _mode = v ?? 'installments'),
                      ),
                      if (_mode == 'installments') ...[
                        TextInput(c['price'], 'Prix total', number: true, suffix: 'DA'),
                        TextInput(c['installments'], 'Nombre de tranches',
                            number: true),
                      ] else
                        Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: Text(
                            'Le prix est la somme des montants des étapes : ${money(stagesTotal)}.',
                            style: const TextStyle(color: AppColors.grey),
                          ),
                        ),
                      TextInput(c['description'], 'Description', maxLines: 2),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Prestation active'),
                        value: _active,
                        onChanged: (v) => setState(() => _active = v),
                      ),
                    ],
                  ),
                ),
              ),
              SectionCard(
                title: 'Étapes (${data.stages.length})',
                action: TextButton.icon(
                  onPressed: () => _editItem('ag_service_stages',
                      next: data.stages.length + 1, amount: _mode == 'stages'),
                  icon: const Icon(Icons.add),
                  label: const Text('Étape'),
                ),
                child: Column(
                  children: [
                    for (var i = 0; i < data.stages.length; i++)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        dense: true,
                        leading: CircleAvatar(
                          radius: 13,
                          backgroundColor: AppColors.navy,
                          foregroundColor: Colors.white,
                          child: Text('${i + 1}', style: const TextStyle(fontSize: 12)),
                        ),
                        title: Text(data.stages[i]['name'].toString()),
                        subtitle: _mode == 'stages'
                            ? Text(money(data.stages[i]['amount']))
                            : null,
                        trailing: const Icon(Icons.edit, size: 18),
                        onTap: () => _editItem('ag_service_stages',
                            item: data.stages[i],
                            next: 0,
                            amount: _mode == 'stages'),
                      ),
                  ],
                ),
              ),
              SectionCard(
                title: 'Documents demandés (${data.docs.length})',
                action: TextButton.icon(
                  onPressed: () => _editItem('ag_service_documents',
                      next: data.docs.length + 1),
                  icon: const Icon(Icons.add),
                  label: const Text('Document'),
                ),
                child: Column(
                  children: [
                    for (final x in data.docs)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        dense: true,
                        leading: const Icon(Icons.description_outlined,
                            color: AppColors.navy),
                        title: Text(x['name'].toString()),
                        trailing: const Icon(Icons.edit, size: 18),
                        onTap: () => _editItem('ag_service_documents',
                            item: x, next: 0),
                      ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
