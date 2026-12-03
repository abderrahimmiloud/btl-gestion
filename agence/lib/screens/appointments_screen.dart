import 'package:flutter/material.dart';

import '../services/db.dart';
import '../services/format.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'dossier_detail_screen.dart';

/// Tous les rendez-vous et échéances.
class AppointmentsScreen extends StatefulWidget {
  const AppointmentsScreen({super.key});

  @override
  State<AppointmentsScreen> createState() => _AppointmentsScreenState();
}

class _AppointmentsScreenState extends State<AppointmentsScreen> {
  bool _done = false;
  late Future<List<Rec>> _future = _load();

  Future<List<Rec>> _load() async {
    return await db
        .from('ag_appointments')
        .select('*, ag_dossiers!dossier_id(id, title, country, '
            'ag_clients!client_id(full_name, phone))')
        .eq('done', _done)
        .order('starts_at', ascending: !_done)
        .limit(300);
  }

  void _reload() => setState(() => _future = _load());

  Future<void> _edit(Rec a) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AppointmentDialog(
          dossierId: a['dossier_id'] as String, appointment: a),
    );
    if (ok == true) _reload();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Rendez-vous')),
      body: Column(
        children: [
          FilterBar<bool>(
            options: const {false: 'À venir', true: 'Faits'},
            selected: _done,
            onSelected: (v) {
              _done = v;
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
                      icon: Icons.event_busy,
                      text: 'Aucun rendez-vous.\nAjoutez-les depuis la fiche '
                          'd\'un dossier.');
                }
                final now = DateTime.now();
                String? lastDay;
                final children = <Widget>[];
                for (final a in rows) {
                  final dt = parseDate(a['starts_at'])?.toLocal();
                  final day = dt == null ? '' : isoDate(dt);
                  if (day != lastDay) {
                    lastDay = day;
                    children.add(Padding(
                      padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
                      child: Text(fmtDateLong(dt),
                          style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              color: AppColors.navy)),
                    ));
                  }
                  final overdue = !_done && dt != null && dt.isBefore(now);
                  children.add(ListTile(
                    tileColor: Colors.white,
                    leading: Text(
                        dt == null
                            ? ''
                            : '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}',
                        style: TextStyle(
                            fontWeight: FontWeight.bold,
                            color: overdue ? Colors.red.shade700 : AppColors.navy)),
                    title: Text(
                        '${a['title']} — ${dig(a, 'ag_dossiers.ag_clients.full_name') ?? ''}'),
                    subtitle: Text([
                      appointmentKindLabels[a['kind']],
                      dig(a, 'ag_dossiers.title'),
                      dig(a, 'ag_dossiers.country'),
                      a['place'],
                      if (overdue) 'En retard',
                    ].where((x) => x != null).join(' · ')),
                    trailing: IconButton(
                      tooltip: 'Ouvrir le dossier',
                      icon: const Icon(Icons.folder_open),
                      onPressed: () async {
                        await Navigator.push(
                            context,
                            pageRoute(
                                builder: (_) => DossierDetailScreen(
                                    dossierId: a['dossier_id'] as String)));
                        _reload();
                      },
                    ),
                    onTap: () => _edit(a),
                  ));
                }
                return RefreshIndicator(
                  onRefresh: () async => _reload(),
                  child: ListView(
                    padding: const EdgeInsets.only(bottom: 24),
                    children: children,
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

/// Ajouter ou modifier un rendez-vous d'un dossier.
class AppointmentDialog extends StatefulWidget {
  final String dossierId;
  final Rec? appointment;
  const AppointmentDialog(
      {super.key, required this.dossierId, this.appointment});

  @override
  State<AppointmentDialog> createState() => _AppointmentDialogState();
}

class _AppointmentDialogState extends State<AppointmentDialog> {
  late final FormCtl _c;
  String _kind = 'rdv_visa';
  late String _date;
  TimeOfDay _time = const TimeOfDay(hour: 9, minute: 0);
  bool _done = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final a = widget.appointment;
    _c = FormCtl(a, ['title', 'place', 'note']);
    _kind = (a?['kind'] as String?) ?? 'rdv_visa';
    _done = a?['done'] == true;
    final dt = parseDate(a?['starts_at'])?.toLocal() ??
        DateTime.now().add(const Duration(days: 1));
    _date = isoDate(dt);
    if (a != null) _time = TimeOfDay(hour: dt.hour, minute: dt.minute);
    if (a == null) _c['title'].text = appointmentKindLabels[_kind] ?? '';
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final title = _c.text('title');
    if (title == null) {
      toast(context, 'Indiquez un titre', error: true);
      return;
    }
    final d = DateTime.parse(_date);
    final local = DateTime(d.year, d.month, d.day, _time.hour, _time.minute);
    setState(() => _saving = true);
    try {
      await saveRow(
        'ag_appointments',
        {
          if (widget.appointment == null) 'dossier_id': widget.dossierId,
          'title': title,
          'kind': _kind,
          'starts_at': local.toUtc().toIso8601String(),
          'place': _c.text('place'),
          'note': _c.text('note'),
          'done': _done,
        },
        id: widget.appointment?['id'] as String?,
      );
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        toast(context, errorText(e), error: true);
        setState(() => _saving = false);
      }
    }
  }

  Future<void> _delete() async {
    if (!await confirmDialog(context, 'Supprimer ce rendez-vous ?')) return;
    try {
      await deleteRow('ag_appointments', widget.appointment!['id'] as String);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) toast(context, errorText(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t =
        '${_time.hour.toString().padLeft(2, '0')}:${_time.minute.toString().padLeft(2, '0')}';
    return AlertDialog(
      title: Text(widget.appointment == null
          ? 'Nouveau rendez-vous'
          : 'Rendez-vous'),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SelectInput<String>(
                label: 'Type',
                value: _kind,
                items: appointmentKindLabels,
                onChanged: (v) => setState(() {
                  final old = appointmentKindLabels[_kind];
                  _kind = v ?? 'autre';
                  if (_c['title'].text.isEmpty || _c['title'].text == old) {
                    _c['title'].text = appointmentKindLabels[_kind] ?? '';
                  }
                }),
              ),
              TextInput(_c['title'], 'Titre', required: true),
              DateInput(
                label: 'Date',
                value: _date,
                clearable: false,
                onChanged: (v) => setState(() => _date = v ?? _date),
              ),
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(48)),
                  onPressed: () async {
                    final v =
                        await showTimePicker(context: context, initialTime: _time);
                    if (v != null) setState(() => _time = v);
                  },
                  icon: const Icon(Icons.schedule),
                  label: Text('Heure : $t'),
                ),
              ),
              TextInput(_c['place'], 'Lieu (ex. TLS Alger, VFS…)'),
              TextInput(_c['note'], 'Remarque', maxLines: 2),
              if (widget.appointment != null)
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Fait'),
                  value: _done,
                  onChanged: (v) => setState(() => _done = v),
                ),
            ],
          ),
        ),
      ),
      actions: [
        if (widget.appointment != null)
          TextButton(
            onPressed: _delete,
            child: Text('Supprimer', style: TextStyle(color: Colors.red.shade700)),
          ),
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Annuler')),
        FilledButton(
            onPressed: _saving ? null : _save, child: const Text('Enregistrer')),
      ],
    );
  }
}
