import 'dart:async';

import 'package:flutter/material.dart';

import '../services/db.dart';
import '../services/format.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'dossier_detail_screen.dart';
import 'dossier_form.dart';

const activeStatuses = ['open', 'in_progress', 'accepted', 'visa_ok'];

class DossiersScreen extends StatefulWidget {
  const DossiersScreen({super.key});

  @override
  State<DossiersScreen> createState() => _DossiersScreenState();
}

class _DossiersScreenState extends State<DossiersScreen> {
  final _search = TextEditingController();
  Timer? _debounce;
  String _filter = 'active';
  late Future<List<Rec>> _future = _load();

  static const _filters = {
    'active': 'En cours',
    'missing': 'Documents manquants',
    'unpaid': 'À encaisser',
    'visa_ok': 'Visa obtenu',
    'closed': 'Clôturés',
    'all': 'Tous',
  };

  @override
  void dispose() {
    _search.dispose();
    _debounce?.cancel();
    super.dispose();
  }

  Future<List<Rec>> _load() async {
    var q = db.from('v_ag_dossiers').select();
    final s = searchTerm(_search.text);
    if (s.isNotEmpty) {
      q = q.or('client_name.ilike.*$s*,title.ilike.*$s*,country.ilike.*$s*,client_phone.ilike.*$s*');
    }
    switch (_filter) {
      case 'active':
        q = q.inFilter('status', activeStatuses);
        break;
      case 'missing':
        q = q.inFilter('status', activeStatuses).gt('docs_missing', 0);
        break;
      case 'unpaid':
        q = q.neq('status', 'cancelled').gt('balance_now', 0);
        break;
      case 'visa_ok':
        q = q.eq('status', 'visa_ok');
        break;
      case 'closed':
        q = q.inFilter('status', ['done', 'refused', 'cancelled']);
        break;
    }
    return await q.order('opened_at', ascending: false).limit(1000);
  }

  void _reload() => setState(() => _future = _load());

  void _onSearch(String _) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), _reload);
    setState(() {});
  }

  Future<void> _open(String id) async {
    await Navigator.push(
        context, pageRoute(builder: (_) => DossierDetailScreen(dossierId: id)));
    _reload();
  }

  Future<void> _add() async {
    final row = await Navigator.push<Rec>(
        context, pageRoute(builder: (_) => const DossierFormScreen()));
    if (row != null) await _open(row['id'] as String);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Dossiers')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _add,
        icon: const Icon(Icons.create_new_folder),
        label: const Text('Nouveau dossier'),
      ),
      body: Column(
        children: [
          SearchBox(
              controller: _search,
              hint: 'Client, pays ou prestation',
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
                      icon: Icons.folder_off_outlined,
                      text: 'Aucun dossier.\nCréez un dossier pour un client : '
                          'les étapes et la liste des documents se remplissent '
                          'à partir de la prestation choisie.');
                }
                return RefreshIndicator(
                  onRefresh: () async => _reload(),
                  child: ListView.builder(
                    padding: const EdgeInsets.only(bottom: 96, top: 4),
                    itemCount: rows.length,
                    itemBuilder: (context, i) => DossierCard(
                      d: rows[i],
                      onTap: () => _open(rows[i]['id'] as String),
                    ),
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

/// Carte d'un dossier (liste des dossiers, fiche client).
class DossierCard extends StatelessWidget {
  final Rec d;
  final VoidCallback onTap;
  final bool showClient;
  const DossierCard(
      {super.key, required this.d, required this.onTap, this.showClient = true});

  @override
  Widget build(BuildContext context) {
    final total = toNum(d['stages_total']).toInt();
    final done = toNum(d['stages_done']).toInt();
    final missing = toNum(d['docs_missing']).toInt();
    final balanceNow = toNum(d['balance_now']);
    final status = d['status'] as String?;
    return Card(
      color: Colors.white,
      elevation: 0,
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      showClient
                          ? (d['client_name']?.toString() ?? '')
                          : (d['title']?.toString() ?? ''),
                      style: const TextStyle(
                          fontWeight: FontWeight.bold, fontSize: 15.5),
                    ),
                  ),
                  StatusChip(dossierStatusLabels[status] ?? '',
                      statusColor(status)),
                ],
              ),
              const SizedBox(height: 3),
              Text(
                [
                  if (showClient) d['title'],
                  d['country'],
                  d['target_intake'],
                ].where((x) => x != null).join(' · '),
                style: const TextStyle(color: AppColors.grey, fontSize: 13),
              ),
              if (total > 0) ...[
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(6),
                        child: LinearProgressIndicator(
                          value: done / total,
                          minHeight: 7,
                          backgroundColor:
                              AppColors.navy.withValues(alpha: 0.08),
                          color: AppColors.brand,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Text('$done/$total',
                        style: const TextStyle(
                            fontSize: 12.5, fontWeight: FontWeight.w600)),
                  ],
                ),
                if (d['current_stage'] != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text('Étape : ${d['current_stage']}',
                        style: const TextStyle(
                            fontSize: 12.5, color: AppColors.navy)),
                  ),
              ],
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                children: [
                  if (missing > 0)
                    StatusChip('$missing document(s) manquant(s)', AppColors.orange),
                  if (balanceNow > 0)
                    StatusChip('À encaisser ${money(balanceNow)}',
                        Colors.red.shade700),
                  if (d['next_appointment'] != null)
                    StatusChip('RDV ${fmtDate(d['next_appointment'])}',
                        Colors.blue.shade700),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
