import 'package:flutter/material.dart';

import '../services/db.dart';
import '../services/format.dart';
import '../services/receipt.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'appointments_screen.dart';
import 'client_detail_screen.dart';
import 'dossier_form.dart';
import 'payment_form.dart';

class DossierData {
  final Rec d;
  final List<Rec> stages;
  final List<Rec> docs;
  final List<Rec> appointments;
  final List<Rec> payments;
  DossierData(this.d, this.stages, this.docs, this.appointments, this.payments);
}

class DossierDetailScreen extends StatefulWidget {
  final String dossierId;
  const DossierDetailScreen({super.key, required this.dossierId});

  @override
  State<DossierDetailScreen> createState() => _DossierDetailScreenState();
}

class _DossierDetailScreenState extends State<DossierDetailScreen> {
  late Future<DossierData> _future = _load();

  Future<DossierData> _load() async {
    final id = widget.dossierId;
    final d = await db.from('v_ag_dossiers').select().eq('id', id).single();
    final stages = await db
        .from('ag_dossier_stages')
        .select()
        .eq('dossier_id', id)
        .order('position');
    final docs = await db
        .from('ag_dossier_documents')
        .select()
        .eq('dossier_id', id)
        .order('position');
    final appts = await db
        .from('ag_appointments')
        .select()
        .eq('dossier_id', id)
        .order('starts_at');
    final payments = await db
        .from('ag_payments')
        .select('*, ag_dossier_stages!stage_id(name)')
        .eq('dossier_id', id)
        .order('paid_at', ascending: false)
        .order('receipt_no', ascending: false);
    return DossierData(d, stages, docs, appts, payments);
  }

  void _reload() => setState(() => _future = _load());

  Future<void> _run(Future<void> Function() action) async {
    try {
      await action();
      _reload();
    } catch (e) {
      if (mounted) toast(context, errorText(e), error: true);
    }
  }

  // --- Étapes -------------------------------------------------------------

  Future<void> _toggleStage(Rec s, bool done) => _run(() async {
        await db.from('ag_dossier_stages').update({
          'done': done,
          'done_at': done ? isoDate(DateTime.now()) : null,
        }).eq('id', s['id'] as String);
        // Passe le dossier « en cours » dès la première étape terminée
        if (done) {
          await db
              .from('ag_dossiers')
              .update({'status': 'in_progress'})
              .eq('id', widget.dossierId)
              .eq('status', 'open');
        }
      });

  Future<void> _editItem({
    required String table,
    required String title,
    Rec? item,
    bool withAmount = false,
    required int nextPosition,
  }) async {
    final name = TextEditingController(text: item?['name']?.toString() ?? '');
    final amount = TextEditingController(
        text: item == null || toNum(item['amount']) == 0
            ? ''
            : numText(item['amount']));
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextInput(name, 'Nom', required: true),
            if (withAmount)
              TextInput(amount, 'Montant de l\'étape', number: true, suffix: 'DA'),
          ],
        ),
        actions: [
          if (item != null)
            TextButton(
              onPressed: () => Navigator.pop(ctx, 'delete'),
              child: Text('Supprimer',
                  style: TextStyle(color: Colors.red.shade700)),
            ),
          TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Annuler')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, 'save'),
              child: const Text('Enregistrer')),
        ],
      ),
    );
    if (result == 'delete' && item != null) {
      if (!mounted) return;
      if (!await confirmDialog(context, 'Supprimer « ${item['name']} » ?')) return;
      await _run(() => deleteRow(table, item['id'] as String));
    } else if (result == 'save' && name.text.trim().isNotEmpty) {
      final data = <String, dynamic>{'name': name.text.trim()};
      if (withAmount) {
        data['amount'] = num.tryParse(
                amount.text.trim().replaceAll(' ', '').replaceAll(',', '.')) ??
            0;
      }
      if (item == null) {
        data['dossier_id'] = widget.dossierId;
        data['position'] = nextPosition;
      }
      await _run(() => saveRow(table, data, id: item?['id'] as String?));
    }
  }

  // --- Documents ----------------------------------------------------------

  Future<void> _toggleDoc(Rec x, bool received) => _run(() async {
        await db.from('ag_dossier_documents').update({
          'received': received,
          'received_at': received ? isoDate(DateTime.now()) : null,
        }).eq('id', x['id'] as String);
      });

  // --- Rendez-vous --------------------------------------------------------

  Future<void> _appointment([Rec? a]) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) =>
          AppointmentDialog(dossierId: widget.dossierId, appointment: a),
    );
    if (ok == true) _reload();
  }

  // --- Paiements ----------------------------------------------------------

  Future<void> _pay(Rec d) async {
    final ok = await Navigator.push<bool>(
        context, pageRoute(builder: (_) => PaymentFormScreen(dossier: d)));
    if (ok == true) _reload();
  }

  Future<void> _paymentActions(Rec p) async {
    final action = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              title: Text('Reçu N° ${p['receipt_no']} — ${money(p['amount'])}',
                  style: const TextStyle(fontWeight: FontWeight.bold)),
            ),
            ListTile(
              leading: const Icon(Icons.print),
              title: const Text('Imprimer le reçu'),
              onTap: () => Navigator.pop(ctx, 'print'),
            ),
            ListTile(
              leading: Icon(Icons.delete, color: Colors.red.shade700),
              title: const Text('Supprimer ce paiement'),
              onTap: () => Navigator.pop(ctx, 'delete'),
            ),
          ],
        ),
      ),
    );
    if (!mounted || action == null) return;
    if (action == 'print') {
      try {
        await printReceipt(p['id'] as String);
      } catch (e) {
        if (mounted) toast(context, errorText(e), error: true);
      }
    } else if (action == 'delete') {
      if (!await confirmDialog(context,
          'Supprimer le paiement N° ${p['receipt_no']} de ${money(p['amount'])} ?')) {
        return;
      }
      await _run(() => deleteRow('ag_payments', p['id'] as String));
    }
  }

  // --- Dossier ------------------------------------------------------------

  Future<void> _edit(Rec d) async {
    final r = await Navigator.push<Rec>(
        context, pageRoute(builder: (_) => DossierFormScreen(dossier: d)));
    if (r != null) _reload();
  }

  Future<void> _delete(DossierData data) async {
    if (data.payments.isNotEmpty) {
      toast(context,
          'Ce dossier a des paiements : passez-le plutôt en « Annulé » ou « Terminé ».',
          error: true);
      return;
    }
    if (!await confirmDialog(context,
        'Supprimer ce dossier, ses étapes, documents et rendez-vous ?')) {
      return;
    }
    try {
      await deleteRow('ag_dossiers', widget.dossierId);
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) toast(context, errorText(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AsyncBody<DossierData>(
      future: _future,
      onRetry: _reload,
      fullScreen: true,
      builder: (data) {
        final d = data.d;
        final stagesMode = d['payment_mode'] == 'stages';
        final docsReceived = data.docs.where((x) => x['received'] == true).length;
        final stagesDone = data.stages.where((s) => s['done'] == true).length;

        return Scaffold(
          appBar: AppBar(
            title: Text(d['client_name']?.toString() ?? ''),
            actions: [
              IconButton(icon: const Icon(Icons.edit), onPressed: () => _edit(d)),
              PopupMenuButton<String>(
                onSelected: (v) {
                  if (v == 'delete') _delete(data);
                  if (v == 'client') {
                    Navigator.push(
                        context,
                        pageRoute(
                            builder: (_) => ClientDetailScreen(
                                clientId: d['client_id'] as String)));
                  }
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'client', child: Text('Fiche du client')),
                  PopupMenuItem(value: 'delete', child: Text('Supprimer')),
                ],
              ),
            ],
          ),
          floatingActionButton: FloatingActionButton.extended(
            onPressed: () => _pay(d),
            icon: const Icon(Icons.payments),
            label: const Text('Encaisser'),
          ),
          body: RefreshIndicator(
            onRefresh: () async => _reload(),
            child: ListView(
              padding: const EdgeInsets.only(top: 6, bottom: 96),
              children: [
                SectionCard(
                  title: d['title']?.toString() ?? '',
                  action: PhoneActions(d['client_phone'] as String?),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(children: [
                        StatusChip(dossierStatusLabels[d['status']] ?? '',
                            statusColor(d['status'] as String?)),
                      ]),
                      const SizedBox(height: 6),
                      InfoLine('Pays', d['country'] as String?),
                      InfoLine('Type', kindLabels[d['kind']]),
                      InfoLine('Objectif', d['target_intake'] as String?),
                      InfoLine('Ouvert le', fmtDate(d['opened_at'])),
                      InfoLine('Paiement', paymentModeLabels[d['payment_mode']]),
                      InfoLine('Remarques', d['notes'] as String?),
                    ],
                  ),
                ),
                SectionCard(
                  title: 'Situation financière',
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: MoneySummary(
                            due: d['total'],
                            paid: d['paid'],
                            balance: d['balance']),
                      ),
                      if (stagesMode)
                        Text(
                          'Exigible à ce jour (étapes terminées) : ${money(d['due_now'])}'
                          ' · reste exigible : ${money(d['balance_now'])}',
                          style: const TextStyle(
                              color: AppColors.grey, fontSize: 12.5),
                        ),
                      if (toNum(d['total']) == 0)
                        const Text(
                          'Aucun prix : indiquez un prix convenu (Modifier) '
                          'ou le prix de la prestation.',
                          style: TextStyle(color: AppColors.orange, fontSize: 12.5),
                        ),
                    ],
                  ),
                ),
                SectionCard(
                  title: 'Étapes ($stagesDone/${data.stages.length})',
                  action: TextButton.icon(
                    onPressed: () => _editItem(
                        table: 'ag_dossier_stages',
                        title: 'Nouvelle étape',
                        withAmount: stagesMode,
                        nextPosition: data.stages.length + 1),
                    icon: const Icon(Icons.add),
                    label: const Text('Étape'),
                  ),
                  child: data.stages.isEmpty
                      ? const Padding(
                          padding: EdgeInsets.symmetric(vertical: 8),
                          child: Text('Aucune étape.',
                              style: TextStyle(color: AppColors.grey)),
                        )
                      : Column(
                          children: [
                            for (final s in data.stages)
                              CheckboxListTile(
                                contentPadding: EdgeInsets.zero,
                                controlAffinity: ListTileControlAffinity.leading,
                                activeColor: AppColors.green,
                                value: s['done'] == true,
                                onChanged: (v) => _toggleStage(s, v ?? false),
                                title: Text(s['name'].toString(),
                                    style: TextStyle(
                                        decoration: s['done'] == true
                                            ? TextDecoration.lineThrough
                                            : null)),
                                subtitle: Text([
                                  if (stagesMode && toNum(s['amount']) > 0)
                                    money(s['amount']),
                                  if (s['done_at'] != null)
                                    'fait le ${fmtDate(s['done_at'])}',
                                ].join(' · ')),
                                secondary: IconButton(
                                  icon: const Icon(Icons.more_horiz),
                                  onPressed: () => _editItem(
                                      table: 'ag_dossier_stages',
                                      title: 'Modifier l\'étape',
                                      item: s,
                                      withAmount: stagesMode,
                                      nextPosition: 0),
                                ),
                              ),
                          ],
                        ),
                ),
                SectionCard(
                  title: 'Documents ($docsReceived/${data.docs.length})',
                  action: TextButton.icon(
                    onPressed: () => _editItem(
                        table: 'ag_dossier_documents',
                        title: 'Nouveau document',
                        nextPosition: data.docs.length + 1),
                    icon: const Icon(Icons.add),
                    label: const Text('Document'),
                  ),
                  child: data.docs.isEmpty
                      ? const Padding(
                          padding: EdgeInsets.symmetric(vertical: 8),
                          child: Text('Aucun document dans la liste.',
                              style: TextStyle(color: AppColors.grey)),
                        )
                      : Column(
                          children: [
                            for (final x in data.docs)
                              CheckboxListTile(
                                contentPadding: EdgeInsets.zero,
                                dense: true,
                                controlAffinity: ListTileControlAffinity.leading,
                                activeColor: AppColors.green,
                                value: x['received'] == true,
                                onChanged: (v) => _toggleDoc(x, v ?? false),
                                title: Text(x['name'].toString()),
                                subtitle: Text(x['received'] == true
                                    ? 'Reçu le ${fmtDate(x['received_at'])}'
                                    : (x['required'] == true
                                        ? 'Manquant'
                                        : 'Facultatif'),
                                    style: TextStyle(
                                        color: x['received'] == true
                                            ? AppColors.green
                                            : AppColors.orange)),
                                secondary: IconButton(
                                  icon: const Icon(Icons.more_horiz),
                                  onPressed: () => _editItem(
                                      table: 'ag_dossier_documents',
                                      title: 'Modifier le document',
                                      item: x,
                                      nextPosition: 0),
                                ),
                              ),
                          ],
                        ),
                ),
                SectionCard(
                  title: 'Rendez-vous et échéances',
                  action: TextButton.icon(
                    onPressed: () => _appointment(),
                    icon: const Icon(Icons.add),
                    label: const Text('Ajouter'),
                  ),
                  child: data.appointments.isEmpty
                      ? const Padding(
                          padding: EdgeInsets.symmetric(vertical: 8),
                          child: Text('Aucun rendez-vous.',
                              style: TextStyle(color: AppColors.grey)),
                        )
                      : Column(
                          children: [
                            for (final a in data.appointments)
                              ListTile(
                                contentPadding: EdgeInsets.zero,
                                leading: Icon(
                                    a['done'] == true
                                        ? Icons.event_available
                                        : Icons.event,
                                    color: a['done'] == true
                                        ? AppColors.green
                                        : AppColors.brand),
                                title: Text(a['title'].toString()),
                                subtitle: Text([
                                  fmtDateTime(a['starts_at']),
                                  appointmentKindLabels[a['kind']],
                                  a['place'],
                                ].where((x) => x != null).join(' · ')),
                                trailing: const Icon(Icons.edit, size: 18),
                                onTap: () => _appointment(a),
                              ),
                          ],
                        ),
                ),
                SectionCard(
                  title: 'Paiements',
                  child: data.payments.isEmpty
                      ? const Padding(
                          padding: EdgeInsets.symmetric(vertical: 8),
                          child: Text('Aucun paiement.',
                              style: TextStyle(color: AppColors.grey)),
                        )
                      : Column(
                          children: [
                            for (final p in data.payments)
                              ListTile(
                                contentPadding: EdgeInsets.zero,
                                leading: const Icon(Icons.receipt_long,
                                    color: AppColors.navy),
                                title: Text(money(p['amount']),
                                    style: const TextStyle(
                                        fontWeight: FontWeight.bold)),
                                subtitle: Text([
                                  'N° ${p['receipt_no']}',
                                  fmtDate(p['paid_at']),
                                  dig(p, 'ag_dossier_stages.name'),
                                  methodLabels[p['method']],
                                ].where((x) => x != null).join(' · ')),
                                trailing: const Icon(Icons.more_vert),
                                onTap: () => _paymentActions(p),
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
