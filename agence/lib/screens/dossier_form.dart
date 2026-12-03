import 'package:flutter/material.dart';

import '../services/db.dart';
import '../services/format.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'clients_screen.dart';

/// Créer un dossier (copie les étapes et documents de la prestation),
/// ou modifier un dossier existant.
class DossierFormScreen extends StatefulWidget {
  final Rec? dossier;
  final Rec? client;
  const DossierFormScreen({super.key, this.dossier, this.client});

  @override
  State<DossierFormScreen> createState() => _DossierFormScreenState();
}

class _DossierFormScreenState extends State<DossierFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late final FormCtl _c;
  Rec? _client;
  String? _serviceId;
  String? _country;
  String _status = 'open';
  String _openedAt = isoDate(DateTime.now());
  bool _saving = false;
  late final Future<List<Rec>> _services;

  bool get _editing => widget.dossier != null;

  @override
  void initState() {
    super.initState();
    final d = widget.dossier;
    _c = FormCtl(d, ['title', 'target_intake', 'agreed_price', 'discount', 'notes']);
    if (d != null) {
      _country = d['country'] as String?;
      _status = (d['status'] as String?) ?? 'open';
      _openedAt = (d['opened_at'] as String?) ?? _openedAt;
      _serviceId = d['service_id'] as String?;
      if (toNum(d['discount']) == 0) _c['discount'].text = '';
    }
    _client = widget.client;
    _services = db
        .from('ag_services')
        .select('*, ag_service_stages(count), ag_service_documents(count)')
        .eq('active', true)
        .order('name');
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  Rec? _findService(List<Rec> list, String? id) {
    for (final s in list) {
      if (s['id'] == id) return s;
    }
    return null;
  }

  Future<void> _pickClient() async {
    final c = await showDialog<Rec>(
        context: context, builder: (_) => const ClientPickerDialog());
    if (c != null) setState(() => _client = c);
  }

  Future<void> _save(List<Rec> services) async {
    if (!_formKey.currentState!.validate()) return;
    if (!_editing && _client == null) {
      toast(context, 'Choisissez le client', error: true);
      return;
    }
    setState(() => _saving = true);
    try {
      if (_editing) {
        final closed = ['done', 'refused', 'cancelled'].contains(_status);
        final row = await saveRow(
          'ag_dossiers',
          {
            'title': _c.text('title'),
            'country': _country,
            'target_intake': _c.text('target_intake'),
            'agreed_price': _c.number('agreed_price'),
            'discount': _c.number('discount') ?? 0,
            'notes': _c.text('notes'),
            'status': _status,
            'opened_at': _openedAt,
            'closed_at': closed
                ? (widget.dossier!['closed_at'] ?? isoDate(DateTime.now()))
                : null,
          },
          id: widget.dossier!['id'] as String,
        );
        if (mounted) Navigator.pop(context, row);
        return;
      }

      final service = _findService(services, _serviceId);
      final dossier = await saveRow('ag_dossiers', {
        'client_id': _client!['id'],
        'service_id': _serviceId,
        'title': _c.text('title') ?? service?['name'] ?? 'Dossier',
        'kind': service?['kind'] ?? 'autre',
        'country': _country,
        'payment_mode': service?['payment_mode'] ?? 'installments',
        'price': service?['price'] ?? 0,
        'installments': service?['installments'] ?? 1,
        'agreed_price': _c.number('agreed_price'),
        'discount': _c.number('discount') ?? 0,
        'target_intake': _c.text('target_intake'),
        'notes': _c.text('notes'),
        'opened_at': _openedAt,
        'status': 'open',
      });
      final dossierId = dossier['id'] as String;

      // Copie des étapes et documents de la prestation
      if (_serviceId != null) {
        final stages = await db
            .from('ag_service_stages')
            .select()
            .eq('service_id', _serviceId!)
            .order('position');
        final docs = await db
            .from('ag_service_documents')
            .select()
            .eq('service_id', _serviceId!)
            .order('position');
        if (stages.isNotEmpty) {
          await db.from('ag_dossier_stages').insert([
            for (final s in stages)
              {
                'dossier_id': dossierId,
                'position': s['position'],
                'name': s['name'],
                'amount': s['amount'],
              }
          ]);
        }
        if (docs.isNotEmpty) {
          await db.from('ag_dossier_documents').insert([
            for (final x in docs)
              {
                'dossier_id': dossierId,
                'position': x['position'],
                'name': x['name'],
                'required': x['required'],
              }
          ]);
        }
      }
      if (mounted) Navigator.pop(context, dossier);
    } catch (e) {
      if (mounted) toast(context, errorText(e), error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<Rec>>(
      future: _services,
      builder: (context, snap) {
        final services = snap.data ?? const <Rec>[];
        final selected = _findService(services, _serviceId);
        return Scaffold(
          appBar: AppBar(
              title: Text(_editing ? 'Modifier le dossier' : 'Nouveau dossier')),
          bottomNavigationBar: SaveBar(
              saving: _saving || !snap.hasData,
              onPressed: () => _save(services)),
          body: snap.hasError
              ? ErrorView(error: snap.error!, onRetry: () {})
              : !snap.hasData
                  ? const LoadingView()
                  : Form(
                      key: _formKey,
                      child: ListView(
                        padding: const EdgeInsets.all(16),
                        children: [
                          if (!_editing) ...[
                            Padding(
                              padding: const EdgeInsets.only(bottom: 12),
                              child: OutlinedButton.icon(
                                onPressed:
                                    widget.client == null ? _pickClient : null,
                                style: OutlinedButton.styleFrom(
                                    minimumSize: const Size.fromHeight(52),
                                    alignment: Alignment.centerLeft),
                                icon: const Icon(Icons.person_search),
                                label: Text(_client == null
                                    ? 'Choisir le client *'
                                    : _client!['full_name'].toString()),
                              ),
                            ),
                            SelectInput<String>(
                              label: 'Prestation',
                              value: _serviceId,
                              allowEmpty: true,
                              items: {
                                for (final s in services)
                                  s['id'] as String: s['name'].toString()
                              },
                              onChanged: (v) => setState(() {
                                _serviceId = v;
                                final s = _findService(services, v);
                                if (s != null) {
                                  _c['title'].text = s['name'].toString();
                                  if (s['country'] != null) {
                                    _country = s['country'] as String;
                                  }
                                }
                              }),
                            ),
                            if (selected != null)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 12),
                                child: Text(
                                  '${embeddedCount(selected['ag_service_stages'])} étape(s) · '
                                  '${embeddedCount(selected['ag_service_documents'])} document(s) · '
                                  '${paymentModeLabels[selected['payment_mode']] ?? ''}'
                                  '${toNum(selected['price']) > 0 ? ' · ${money(selected['price'])}' : ''}',
                                  style: const TextStyle(
                                      color: AppColors.grey, fontSize: 12.5),
                                ),
                              ),
                          ],
                          TextInput(_c['title'], 'Intitulé du dossier',
                              required: true),
                          SelectInput<String>(
                            label: 'Pays',
                            value: _country,
                            allowEmpty: true,
                            items: {
                              for (final c in {
                                ...countries,
                                if (_country != null) _country!,
                              })
                                c: c
                            },
                            onChanged: (v) => setState(() => _country = v),
                          ),
                          TextInput(_c['target_intake'],
                              'Rentrée / objectif (ex. Septembre 2027)'),
                          DateInput(
                            label: 'Date d\'ouverture',
                            value: _openedAt,
                            clearable: false,
                            onChanged: (v) =>
                                setState(() => _openedAt = v ?? _openedAt),
                          ),
                          TextInput(_c['agreed_price'],
                              'Prix convenu (vide = prix de la prestation)',
                              number: true, suffix: 'DA'),
                          TextInput(_c['discount'], 'Remise',
                              number: true, suffix: 'DA'),
                          if (_editing)
                            SelectInput<String>(
                              label: 'Statut',
                              value: _status,
                              items: dossierStatusLabels,
                              onChanged: (v) =>
                                  setState(() => _status = v ?? 'open'),
                            ),
                          TextInput(_c['notes'], 'Remarques', maxLines: 3),
                        ],
                      ),
                    ),
        );
      },
    );
  }
}
