import 'package:flutter/material.dart';

import '../services/db.dart';
import '../services/format.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'student_detail_screen.dart';
import 'students_screen.dart';

/// Prospects : personnes qui ont demandé des informations.
class LeadsScreen extends StatefulWidget {
  const LeadsScreen({super.key});

  @override
  State<LeadsScreen> createState() => _LeadsScreenState();
}

class _LeadsScreenState extends State<LeadsScreen> {
  String _filter = 'open';
  late Future<List<Rec>> _future = _load();

  static const _filters = {
    'open': 'À suivre',
    'new': 'Nouveaux',
    'contacted': 'Contactés',
    'test': 'Test de niveau',
    'enrolled': 'Inscrits',
    'lost': 'Perdus',
    'all': 'Tous',
  };

  Future<List<Rec>> _load() async {
    var q = db.from('leads').select();
    if (_filter == 'open') {
      q = q.inFilter('status', ['new', 'contacted', 'test']);
    } else if (_filter != 'all') {
      q = q.eq('status', _filter);
    }
    return await q.order('created_at', ascending: false).limit(500);
  }

  void _reload() => setState(() => _future = _load());

  Future<void> _open([Rec? lead]) async {
    final r = await Navigator.push<Rec>(
        context, pageRoute(builder: (_) => LeadFormScreen(lead: lead)));
    if (r != null) _reload();
  }

  Future<void> _setStatus(Rec lead, String status) async {
    try {
      await saveRow('leads', {'status': status}, id: lead['id'] as String);
      _reload();
    } catch (e) {
      if (mounted) toast(context, errorText(e), error: true);
    }
  }

  Future<void> _convert(Rec lead) async {
    final student = await Navigator.push<Rec>(
      context,
      pageRoute(
        builder: (_) => StudentFormScreen(prefill: {
          'full_name': lead['full_name'],
          'phone': lead['phone'],
          'notes': [
            if (lead['course_interest'] != null)
              'Intéressé par : ${lead['course_interest']}',
            if (lead['note'] != null) lead['note'],
          ].join('\n'),
        }),
      ),
    );
    if (student == null) return;
    await _setStatus(lead, 'enrolled');
    if (!mounted) return;
    await Navigator.push(
        context,
        pageRoute(
            builder: (_) =>
                StudentDetailScreen(studentId: student['id'] as String)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Prospects')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _open(),
        icon: const Icon(Icons.person_add_alt),
        label: const Text('Nouveau prospect'),
      ),
      body: Column(
        children: [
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
                      icon: Icons.person_search,
                      text: 'Aucun prospect.\nNotez ici les personnes qui '
                          'demandent des informations (Instagram, Facebook, '
                          'téléphone…).');
                }
                return RefreshIndicator(
                  onRefresh: () async => _reload(),
                  child: ListView.separated(
                    padding: const EdgeInsets.only(bottom: 96),
                    itemCount: rows.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (context, i) {
                      final l = rows[i];
                      final follow = parseDate(l['follow_up_date']);
                      final overdue = follow != null &&
                          follow.isBefore(DateTime.now()) &&
                          ['new', 'contacted', 'test'].contains(l['status']);
                      return ListTile(
                        tileColor: Colors.white,
                        leading: Avatar(l['full_name'] as String?,
                            color: statusColor(l['status'] as String?)),
                        title: Row(
                          children: [
                            Expanded(child: Text(l['full_name']?.toString() ?? '')),
                            StatusChip(leadStatusLabels[l['status']] ?? '',
                                statusColor(l['status'] as String?)),
                          ],
                        ),
                        subtitle: Text(
                          [
                            leadSourceLabels[l['source']],
                            l['course_interest'],
                            l['phone'],
                            if (follow != null) 'Rappel : ${fmtDate(follow)}',
                          ].where((x) => x != null).join(' · '),
                          style: overdue ? TextStyle(color: Colors.red.shade700) : null,
                        ),
                        onTap: () => _open(l),
                        trailing: PopupMenuButton<String>(
                          onSelected: (v) {
                            switch (v) {
                              case 'call':
                                callPhone(context, l['phone'] as String?);
                                break;
                              case 'whatsapp':
                                openWhatsApp(context, l['phone'] as String?);
                                break;
                              case 'convert':
                                _convert(l);
                                break;
                              default:
                                _setStatus(l, v);
                            }
                          },
                          itemBuilder: (_) => <PopupMenuEntry<String>>[
                            if (l['phone'] != null) ...const [
                              PopupMenuItem<String>(
                                  value: 'call', child: Text('Appeler')),
                              PopupMenuItem<String>(
                                  value: 'whatsapp', child: Text('WhatsApp')),
                            ],
                            const PopupMenuItem<String>(
                                value: 'convert',
                                child: Text('Inscrire comme élève')),
                            const PopupMenuDivider(),
                            for (final e in leadStatusLabels.entries)
                              if (e.key != l['status'])
                                PopupMenuItem<String>(
                                    value: e.key,
                                    child: Text('Marquer : ${e.value}')),
                          ],
                        ),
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

class LeadFormScreen extends StatefulWidget {
  final Rec? lead;
  const LeadFormScreen({super.key, this.lead});

  @override
  State<LeadFormScreen> createState() => _LeadFormScreenState();
}

class _LeadFormScreenState extends State<LeadFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late final FormCtl _c;
  String _source = 'instagram';
  String _status = 'new';
  String? _followUp;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final l = widget.lead;
    _c = FormCtl(l, ['full_name', 'phone', 'course_interest', 'note']);
    _source = (l?['source'] as String?) ?? 'instagram';
    _status = (l?['status'] as String?) ?? 'new';
    _followUp = l?['follow_up_date'] as String?;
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
        'leads',
        {
          'full_name': _c.text('full_name'),
          'phone': _c.text('phone'),
          'course_interest': _c.text('course_interest'),
          'note': _c.text('note'),
          'source': _source,
          'status': _status,
          'follow_up_date': _followUp,
        },
        id: widget.lead?['id'] as String?,
      );
      if (mounted) Navigator.pop(context, row);
    } catch (e) {
      if (mounted) toast(context, errorText(e), error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _delete() async {
    if (!await confirmDialog(context, 'Supprimer ce prospect ?')) return;
    try {
      await deleteRow('leads', widget.lead!['id'] as String);
      if (mounted) Navigator.pop(context, <String, dynamic>{});
    } catch (e) {
      if (mounted) toast(context, errorText(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.lead == null ? 'Nouveau prospect' : 'Prospect'),
        actions: [
          if (widget.lead != null)
            IconButton(
                icon: const Icon(Icons.delete_outline), onPressed: _delete),
        ],
      ),
      bottomNavigationBar: SaveBar(saving: _saving, onPressed: _save),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            TextInput(_c['full_name'], 'Nom', required: true),
            TextInput(_c['phone'], 'Téléphone',
                keyboard: TextInputType.phone, icon: Icons.phone),
            TextInput(_c['course_interest'], 'Formation demandée'),
            SelectInput<String>(
              label: 'Source',
              value: _source,
              items: leadSourceLabels,
              onChanged: (v) => setState(() => _source = v ?? 'instagram'),
            ),
            SelectInput<String>(
              label: 'Statut',
              value: _status,
              items: leadStatusLabels,
              onChanged: (v) => setState(() => _status = v ?? 'new'),
            ),
            DateInput(
              label: 'Date de rappel',
              value: _followUp,
              onChanged: (v) => setState(() => _followUp = v),
            ),
            TextInput(_c['note'], 'Remarques', maxLines: 3),
            if (widget.lead != null)
              Text('Ajouté le ${fmtDate(widget.lead!['created_at'])}',
                  style: const TextStyle(color: BtlColors.grey)),
          ],
        ),
      ),
    );
  }
}
