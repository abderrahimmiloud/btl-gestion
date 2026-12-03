import 'package:flutter/material.dart';

import '../services/db.dart';
import '../services/format.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'clients_screen.dart';
import 'dossier_detail_screen.dart';
import 'dossier_form.dart';
import 'dossiers_screen.dart';

class ClientData {
  final Rec client;
  final List<Rec> dossiers;
  final List<Rec> payments;
  ClientData(this.client, this.dossiers, this.payments);
}

class ClientDetailScreen extends StatefulWidget {
  final String clientId;
  const ClientDetailScreen({super.key, required this.clientId});

  @override
  State<ClientDetailScreen> createState() => _ClientDetailScreenState();
}

class _ClientDetailScreenState extends State<ClientDetailScreen> {
  late Future<ClientData> _future = _load();

  Future<ClientData> _load() async {
    final id = widget.clientId;
    final c = await db.from('ag_clients').select().eq('id', id).single();
    final dossiers = await db
        .from('v_ag_dossiers')
        .select()
        .eq('client_id', id)
        .order('opened_at', ascending: false);
    final payments = await db
        .from('ag_payments')
        .select('*, ag_dossiers!dossier_id(title)')
        .eq('client_id', id)
        .order('paid_at', ascending: false);
    return ClientData(c, dossiers, payments);
  }

  void _reload() => setState(() => _future = _load());

  Future<void> _newDossier(Rec client) async {
    final d = await Navigator.push<Rec>(context,
        pageRoute(builder: (_) => DossierFormScreen(client: client)));
    if (d != null && mounted) {
      await Navigator.push(
          context,
          pageRoute(
              builder: (_) => DossierDetailScreen(dossierId: d['id'] as String)));
    }
    _reload();
  }

  Future<void> _delete(ClientData data) async {
    if (data.payments.isNotEmpty) {
      toast(context, 'Ce client a des paiements : archivez-le plutôt.',
          error: true);
      return;
    }
    if (!await confirmDialog(
        context, 'Supprimer ${data.client['full_name']} et ses dossiers ?')) {
      return;
    }
    try {
      await deleteRow('ag_clients', widget.clientId);
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) toast(context, errorText(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AsyncBody<ClientData>(
      future: _future,
      onRetry: _reload,
      fullScreen: true,
      builder: (data) {
        final c = data.client;
        final balance = data.dossiers
            .where((d) => d['status'] != 'cancelled')
            .fold<num>(0, (a, d) => a + toNum(d['balance']));
        final paid = data.payments.fold<num>(0, (a, p) => a + toNum(p['amount']));
        return Scaffold(
          appBar: AppBar(
            title: Text(c['full_name']?.toString() ?? ''),
            actions: [
              IconButton(
                icon: const Icon(Icons.edit),
                onPressed: () async {
                  final r = await Navigator.push<Rec>(context,
                      pageRoute(builder: (_) => ClientFormScreen(client: c)));
                  if (r != null) _reload();
                },
              ),
              PopupMenuButton<String>(
                onSelected: (v) {
                  if (v == 'delete') _delete(data);
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'delete', child: Text('Supprimer')),
                ],
              ),
            ],
          ),
          floatingActionButton: FloatingActionButton.extended(
            onPressed: () => _newDossier(c),
            icon: const Icon(Icons.create_new_folder),
            label: const Text('Nouveau dossier'),
          ),
          body: RefreshIndicator(
            onRefresh: () async => _reload(),
            child: ListView(
              padding: const EdgeInsets.only(top: 6, bottom: 96),
              children: [
                SectionCard(
                  title: 'Informations',
                  action: PhoneActions(c['phone'] as String?),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      InfoLine('Téléphone', c['phone'] as String?),
                      InfoLine('E-mail', c['email'] as String?),
                      InfoLine('Naissance',
                          c['birth_date'] == null ? null : fmtDate(c['birth_date'])),
                      InfoLine('Passeport', c['passport_no'] as String?),
                      InfoLine('Ville', c['city'] as String?),
                      InfoLine('Études', c['education'] as String?),
                      InfoLine('Source', leadSourceLabels[c['source']]),
                      InfoLine('Client depuis', fmtDate(c['created_at'])),
                      InfoLine('Remarques', c['notes'] as String?),
                    ],
                  ),
                ),
                SectionCard(
                  title: 'Situation financière',
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: MoneySummary(
                        due: paid + balance, paid: paid, balance: balance),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                  child: Text('Dossiers (${data.dossiers.length})',
                      style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                          color: AppColors.navy)),
                ),
                if (data.dossiers.isEmpty)
                  const EmptyView(
                      icon: Icons.folder_off_outlined,
                      text: 'Aucun dossier pour ce client.'),
                for (final d in data.dossiers)
                  DossierCard(
                    d: d,
                    showClient: false,
                    onTap: () async {
                      await Navigator.push(
                          context,
                          pageRoute(
                              builder: (_) => DossierDetailScreen(
                                  dossierId: d['id'] as String)));
                      _reload();
                    },
                  ),
                if (data.payments.isNotEmpty)
                  SectionCard(
                    title: 'Paiements',
                    child: Column(
                      children: [
                        for (final p in data.payments)
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            dense: true,
                            leading: const Icon(Icons.receipt_long,
                                color: AppColors.navy),
                            title: Text(money(p['amount']),
                                style: const TextStyle(fontWeight: FontWeight.bold)),
                            subtitle: Text([
                              'N° ${p['receipt_no']}',
                              fmtDate(p['paid_at']),
                              dig(p, 'ag_dossiers.title'),
                            ].where((x) => x != null).join(' · ')),
                          ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}
