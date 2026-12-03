import 'dart:async';

import 'package:flutter/material.dart';

import '../services/db.dart';
import '../services/format.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'client_detail_screen.dart';

class ClientsScreen extends StatefulWidget {
  const ClientsScreen({super.key});

  @override
  State<ClientsScreen> createState() => _ClientsScreenState();
}

class _ClientsScreenState extends State<ClientsScreen> {
  final _search = TextEditingController();
  Timer? _debounce;
  String _filter = 'active';
  late Future<List<Rec>> _future = _load();

  static const _filters = {
    'active': 'Actifs',
    'unpaid': 'Avec un reste à payer',
    'archived': 'Archivés',
    'all': 'Tous',
  };

  @override
  void dispose() {
    _search.dispose();
    _debounce?.cancel();
    super.dispose();
  }

  Future<List<Rec>> _load() async {
    var q = db.from('v_ag_clients').select();
    final s = searchTerm(_search.text);
    if (s.isNotEmpty) {
      q = q.or('full_name.ilike.*$s*,phone.ilike.*$s*,city.ilike.*$s*');
    }
    switch (_filter) {
      case 'active':
        q = q.eq('status', 'active');
        break;
      case 'archived':
        q = q.eq('status', 'archived');
        break;
      case 'unpaid':
        q = q.gt('balance', 0);
        break;
    }
    return await q.order('full_name').limit(1000);
  }

  void _reload() => setState(() => _future = _load());

  void _onSearch(String _) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), _reload);
    setState(() {});
  }

  Future<void> _open(String id) async {
    await Navigator.push(
        context, pageRoute(builder: (_) => ClientDetailScreen(clientId: id)));
    _reload();
  }

  Future<void> _add() async {
    final c = await Navigator.push<Rec>(
        context, pageRoute(builder: (_) => const ClientFormScreen()));
    if (c != null) await _open(c['id'] as String);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Clients')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _add,
        icon: const Icon(Icons.person_add),
        label: const Text('Nouveau client'),
      ),
      body: Column(
        children: [
          SearchBox(
              controller: _search,
              hint: 'Nom, téléphone ou ville',
              onChanged: _onSearch),
          FilterBar<String>(
            options: _filters,
            selected: _filter,
            onSelected: (f) {
              _filter = f;
              _reload();
            },
          ),
          Expanded(
            child: AsyncBody<List<Rec>>(
              future: _future,
              onRetry: _reload,
              builder: (rows) {
                if (rows.isEmpty) {
                  return const EmptyView(
                      icon: Icons.people_outline, text: 'Aucun client.');
                }
                return RefreshIndicator(
                  onRefresh: () async => _reload(),
                  child: ListView.separated(
                    padding: const EdgeInsets.only(bottom: 96),
                    itemCount: rows.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (context, i) {
                      final c = rows[i];
                      final balance = toNum(c['balance']);
                      return ListTile(
                        tileColor: Colors.white,
                        leading: Avatar(c['full_name'] as String?),
                        title: Text(c['full_name']?.toString() ?? ''),
                        subtitle: Text([
                          c['phone'],
                          c['countries'],
                          '${toNum(c['dossiers']).toInt()} dossier(s)',
                        ].where((x) => x != null).join(' · ')),
                        trailing: balance > 0
                            ? Text(money(balance),
                                style: TextStyle(
                                    color: Colors.red.shade700,
                                    fontWeight: FontWeight.bold))
                            : null,
                        onTap: () => _open(c['id'] as String),
                      );
                    },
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

// ---------------------------------------------------------------------------
//  Formulaire client
// ---------------------------------------------------------------------------

class ClientFormScreen extends StatefulWidget {
  final Rec? client;
  final Rec? prefill;
  const ClientFormScreen({super.key, this.client, this.prefill});

  @override
  State<ClientFormScreen> createState() => _ClientFormScreenState();
}

class _ClientFormScreenState extends State<ClientFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late final FormCtl _c;
  String? _birthDate;
  String? _source;
  String _status = 'active';
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final c = widget.client ?? widget.prefill;
    _c = FormCtl(c, [
      'full_name', 'phone', 'email', 'passport_no', 'city', 'education', 'notes'
    ]);
    _birthDate = c?['birth_date'] as String?;
    _source = c?['source'] as String?;
    _status = (c?['status'] as String?) ?? 'active';
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      final row = await saveRow(
        'ag_clients',
        {
          'full_name': _c.text('full_name'),
          'phone': _c.text('phone'),
          'email': _c.text('email'),
          'passport_no': _c.text('passport_no'),
          'city': _c.text('city'),
          'education': _c.text('education'),
          'notes': _c.text('notes'),
          'birth_date': _birthDate,
          'source': _source,
          'status': _status,
        },
        id: widget.client?['id'] as String?,
      );
      if (mounted) Navigator.pop(context, row);
    } catch (e) {
      if (mounted) toast(context, errorText(e), error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
          title: Text(widget.client == null ? 'Nouveau client' : 'Modifier le client')),
      bottomNavigationBar: SaveBar(saving: _saving, onPressed: _save),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            TextInput(_c['full_name'], 'Nom et prénom', required: true),
            TextInput(_c['phone'], 'Téléphone / WhatsApp',
                keyboard: TextInputType.phone, icon: Icons.phone),
            TextInput(_c['email'], 'E-mail',
                keyboard: TextInputType.emailAddress, icon: Icons.email),
            DateInput(
                label: 'Date de naissance',
                value: _birthDate,
                onChanged: (v) => setState(() => _birthDate = v)),
            TextInput(_c['passport_no'], 'N° de passeport'),
            TextInput(_c['city'], 'Ville / wilaya'),
            TextInput(_c['education'], 'Niveau d\'études (ex. Licence, Master)'),
            SelectInput<String>(
              label: 'Comment il nous a connus',
              value: _source,
              allowEmpty: true,
              items: leadSourceLabels,
              onChanged: (v) => setState(() => _source = v),
            ),
            SelectInput<String>(
              label: 'Statut',
              value: _status,
              items: const {'active': 'Actif', 'archived': 'Archivé'},
              onChanged: (v) => setState(() => _status = v ?? 'active'),
            ),
            TextInput(_c['notes'], 'Remarques', maxLines: 3),
          ],
        ),
      ),
    );
  }
}

/// Choisir un client (ou en créer un).
class ClientPickerDialog extends StatefulWidget {
  const ClientPickerDialog({super.key});

  @override
  State<ClientPickerDialog> createState() => _ClientPickerDialogState();
}

class _ClientPickerDialogState extends State<ClientPickerDialog> {
  final _q = TextEditingController();
  late Future<List<Rec>> _future = _load();

  Future<List<Rec>> _load() async {
    var q = db.from('ag_clients').select('id, full_name, phone, city');
    final s = searchTerm(_q.text);
    if (s.isNotEmpty) q = q.or('full_name.ilike.*$s*,phone.ilike.*$s*');
    return await q.order('full_name').limit(50);
  }

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  Future<void> _create() async {
    final c = await Navigator.push<Rec>(
        context,
        pageRoute(
            builder: (_) => ClientFormScreen(
                prefill: _q.text.trim().isEmpty
                    ? null
                    : {'full_name': _q.text.trim()})));
    if (c != null && mounted) Navigator.pop(context, c);
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      insetPadding: const EdgeInsets.all(16),
      child: SizedBox(
        height: 540,
        width: 480,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(12),
              child: TextField(
                controller: _q,
                autofocus: true,
                decoration: const InputDecoration(
                    hintText: 'Nom ou téléphone',
                    prefixIcon: Icon(Icons.search)),
                onChanged: (_) => setState(() => _future = _load()),
              ),
            ),
            ListTile(
              leading: const CircleAvatar(
                backgroundColor: AppColors.brand,
                foregroundColor: AppColors.navy,
                child: Icon(Icons.add),
              ),
              title: const Text('Nouveau client',
                  style: TextStyle(fontWeight: FontWeight.bold)),
              onTap: _create,
            ),
            const Divider(height: 1),
            Expanded(
              child: FutureBuilder<List<Rec>>(
                future: _future,
                builder: (context, snap) {
                  if (!snap.hasData) {
                    return snap.hasError
                        ? Center(child: Text(errorText(snap.error!)))
                        : const LoadingView();
                  }
                  final rows = snap.data!;
                  if (rows.isEmpty) {
                    return const Center(child: Text('Aucun client trouvé.'));
                  }
                  return ListView.builder(
                    itemCount: rows.length,
                    itemBuilder: (_, i) => ListTile(
                      leading: Avatar(rows[i]['full_name'] as String?),
                      title: Text(rows[i]['full_name'].toString()),
                      subtitle: Text([rows[i]['phone'], rows[i]['city']]
                          .where((x) => x != null)
                          .join(' · ')),
                      onTap: () => Navigator.pop(context, rows[i]),
                    ),
                  );
                },
              ),
            ),
            TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Annuler')),
          ],
        ),
      ),
    );
  }
}
