import 'package:flutter/material.dart';

import '../services/db.dart';
import '../services/format.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'attendance_screen.dart';
import 'enrollment_form.dart';
import 'groups_screen.dart';
import 'student_detail_screen.dart';

class GroupData {
  final Rec group;
  final List<Rec> schedules;
  final List<Rec> students;
  final List<Rec> sessions;
  GroupData(this.group, this.schedules, this.students, this.sessions);
}

class GroupDetailScreen extends StatefulWidget {
  final String groupId;
  const GroupDetailScreen({super.key, required this.groupId});

  @override
  State<GroupDetailScreen> createState() => _GroupDetailScreenState();
}

class _GroupDetailScreenState extends State<GroupDetailScreen> {
  late Future<GroupData> _future = _load();

  Future<GroupData> _load() async {
    final id = widget.groupId;
    final group = await db
        .from('groups')
        .select('*, courses!course_id(name, payment_mode, monthly_fee, full_price), '
            'teachers!teacher_id(full_name, phone), rooms!room_id(name)')
        .eq('id', id)
        .single();
    final schedules = await db
        .from('schedules')
        .select()
        .eq('group_id', id)
        .order('weekday')
        .order('start_time');
    final students = await db
        .from('v_enrollments')
        .select()
        .eq('group_id', id)
        .order('status')
        .order('student_name');
    final sessions = await db
        .from('sessions')
        .select('*, attendance(status)')
        .eq('group_id', id)
        .order('session_date', ascending: false)
        .limit(30);
    return GroupData(group, schedules, students, sessions);
  }

  void _reload() => setState(() => _future = _load());

  Future<void> _edit(Rec group) async {
    final r = await Navigator.push<Rec>(context,
        pageRoute(builder: (_) => GroupFormScreen(group: group)));
    if (r != null) _reload();
  }

  Future<void> _delete(GroupData d) async {
    if (!await confirmDialog(
        context,
        'Supprimer le groupe « ${d.group['name']} » ?\n'
        'Les inscriptions et séances du groupe seront supprimées. '
        'Si des paiements existent, la suppression sera refusée : '
        'passez plutôt le groupe en « Terminé ».')) {
      return;
    }
    try {
      await deleteRow('groups', widget.groupId);
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) toast(context, errorText(e), error: true);
    }
  }

  Future<void> _addSchedule() async {
    final ok = await showDialog<bool>(
        context: context,
        builder: (_) => ScheduleDialog(groupId: widget.groupId));
    if (ok == true) _reload();
  }

  Future<void> _deleteSchedule(Rec s) async {
    if (!await confirmDialog(context,
        'Supprimer le créneau du ${weekdayLabels[s['weekday']]} ${fmtTime(s['start_time'])} ?')) {
      return;
    }
    try {
      await deleteRow('schedules', s['id'] as String);
      _reload();
    } catch (e) {
      if (mounted) toast(context, errorText(e), error: true);
    }
  }

  Future<void> _addStudent() async {
    final ok = await Navigator.push<bool>(
        context,
        pageRoute(
            builder: (_) => EnrollmentFormScreen(groupId: widget.groupId)));
    if (ok == true) _reload();
  }

  Future<void> _attendance(GroupData d, {String? date}) async {
    await Navigator.push(
      context,
      pageRoute(
        builder: (_) => AttendanceScreen(
          groupId: widget.groupId,
          groupName: d.group['name'].toString(),
          teacherId: d.group['teacher_id'] as String?,
          initialDate: date,
        ),
      ),
    );
    _reload();
  }

  @override
  Widget build(BuildContext context) {
    return AsyncBody<GroupData>(
      future: _future,
      onRetry: _reload,
      fullScreen: true,
      builder: (d) {
        final g = d.group;
        final activeStudents =
            d.students.where((s) => s['status'] == 'active').toList();
        final otherStudents =
            d.students.where((s) => s['status'] != 'active').toList();
        final unpaid = activeStudents.fold<num>(
            0, (a, s) => a + (toNum(s['balance']) > 0 ? toNum(s['balance']) : 0));
        final monthly = dig(g, 'courses.payment_mode') == 'monthly';

        return Scaffold(
          appBar: AppBar(
            title: Text(g['name']?.toString() ?? ''),
            actions: [
              IconButton(icon: const Icon(Icons.edit), onPressed: () => _edit(g)),
              PopupMenuButton<String>(
                onSelected: (v) {
                  if (v == 'delete') _delete(d);
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'delete', child: Text('Supprimer')),
                ],
              ),
            ],
          ),
          floatingActionButton: FloatingActionButton.extended(
            onPressed: () => _attendance(d),
            icon: const Icon(Icons.fact_check),
            label: const Text('Faire l\'appel'),
          ),
          body: RefreshIndicator(
            onRefresh: () async => _reload(),
            child: ListView(
              padding: const EdgeInsets.only(top: 6, bottom: 96),
              children: [
                SectionCard(
                  title: 'Informations',
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(children: [
                        StatusChip(groupStatusLabels[g['status']] ?? '',
                            statusColor(g['status'] as String?)),
                      ]),
                      const SizedBox(height: 6),
                      InfoLine('Formation', dig(g, 'courses.name')?.toString()),
                      InfoLine(
                          'Tarif',
                          monthly
                              ? '${money(dig(g, 'courses.monthly_fee'))} / mois'
                              : '${money(dig(g, 'courses.full_price'))} (prix total)'),
                      InfoLine('Enseignant', dig(g, 'teachers.full_name')?.toString()),
                      InfoLine('Salle', dig(g, 'rooms.name')?.toString()),
                      InfoLine('Niveau', g['level'] as String?),
                      InfoLine('Places',
                          g['capacity'] == null ? null : '${activeStudents.length} / ${g['capacity']}'),
                      InfoLine('Début', g['start_date'] == null ? null : fmtDate(g['start_date'])),
                      InfoLine('Fin', g['end_date'] == null ? null : fmtDate(g['end_date'])),
                    ],
                  ),
                ),
                SectionCard(
                  title: 'Emploi du temps',
                  action: TextButton.icon(
                      onPressed: _addSchedule,
                      icon: const Icon(Icons.add),
                      label: const Text('Créneau')),
                  child: d.schedules.isEmpty
                      ? const Padding(
                          padding: EdgeInsets.symmetric(vertical: 8),
                          child: Text('Aucun créneau. Ajoutez les jours et horaires.',
                              style: TextStyle(color: BtlColors.grey)),
                        )
                      : Column(
                          children: [
                            for (final s in d.schedules)
                              ListTile(
                                contentPadding: EdgeInsets.zero,
                                dense: true,
                                leading: const Icon(Icons.schedule,
                                    color: BtlColors.navy),
                                title: Text(
                                    weekdayLabels[toNum(s['weekday']).toInt()] ?? ''),
                                subtitle: Text(
                                    '${fmtTime(s['start_time'])} – ${fmtTime(s['end_time'])}'),
                                trailing: IconButton(
                                  icon: const Icon(Icons.delete_outline),
                                  onPressed: () => _deleteSchedule(s),
                                ),
                              ),
                          ],
                        ),
                ),
                SectionCard(
                  title: 'Élèves (${activeStudents.length})',
                  action: TextButton.icon(
                      onPressed: _addStudent,
                      icon: const Icon(Icons.person_add),
                      label: const Text('Ajouter')),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (unpaid > 0)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 6),
                          child: Text('Impayés du groupe : ${money(unpaid)}',
                              style: TextStyle(
                                  color: Colors.red.shade700,
                                  fontWeight: FontWeight.w600)),
                        ),
                      if (activeStudents.isEmpty)
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 8),
                          child: Text('Aucun élève inscrit.',
                              style: TextStyle(color: BtlColors.grey)),
                        ),
                      for (final s in [...activeStudents, ...otherStudents])
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: Avatar(s['student_name'] as String?),
                          title: Text(s['student_name']?.toString() ?? ''),
                          subtitle: Text(s['status'] == 'active'
                              ? (s['student_phone']?.toString() ?? '')
                              : enrollStatusLabels[s['status']] ?? ''),
                          trailing: toNum(s['balance']) > 0
                              ? Text(money(s['balance']),
                                  style: TextStyle(
                                      color: Colors.red.shade700,
                                      fontWeight: FontWeight.bold))
                              : const Icon(Icons.check_circle,
                                  color: BtlColors.green, size: 20),
                          onTap: () async {
                            await Navigator.push(
                                context,
                                pageRoute(
                                    builder: (_) => StudentDetailScreen(
                                        studentId: s['student_id'] as String)));
                            _reload();
                          },
                        ),
                    ],
                  ),
                ),
                SectionCard(
                  title: 'Séances récentes',
                  child: d.sessions.isEmpty
                      ? const Padding(
                          padding: EdgeInsets.symmetric(vertical: 8),
                          child: Text('Aucune séance. Utilisez « Faire l\'appel ».',
                              style: TextStyle(color: BtlColors.grey)),
                        )
                      : Column(
                          children: [
                            for (final s in d.sessions)
                              _SessionTile(
                                session: s,
                                onTap: () => _attendance(d,
                                    date: s['session_date'] as String?),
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

class _SessionTile extends StatelessWidget {
  final Rec session;
  final VoidCallback onTap;
  const _SessionTile({required this.session, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final att = (session['attendance'] as List?) ?? const [];
    final present = att.where((a) => a['status'] == 'present' || a['status'] == 'late').length;
    final absent = att.where((a) => a['status'] == 'absent').length;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      dense: true,
      leading: const Icon(Icons.event_available, color: BtlColors.navy),
      title: Text(fmtDate(session['session_date'])),
      subtitle: session['topic'] == null ? null : Text(session['topic'].toString()),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          StatusChip('$present P', BtlColors.green),
          const SizedBox(width: 4),
          if (absent > 0) StatusChip('$absent A', Colors.red.shade700),
        ],
      ),
      onTap: onTap,
    );
  }
}

/// Ajouter un créneau à l'emploi du temps d'un groupe.
class ScheduleDialog extends StatefulWidget {
  final String groupId;
  const ScheduleDialog({super.key, required this.groupId});

  @override
  State<ScheduleDialog> createState() => _ScheduleDialogState();
}

class _ScheduleDialogState extends State<ScheduleDialog> {
  int _weekday = DateTime.now().weekday;
  TimeOfDay _start = const TimeOfDay(hour: 17, minute: 0);
  TimeOfDay _end = const TimeOfDay(hour: 18, minute: 30);
  bool _saving = false;

  String _fmt(TimeOfDay t) =>
      '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

  Future<void> _pick(bool start) async {
    final t = await showTimePicker(
        context: context, initialTime: start ? _start : _end);
    if (t == null) return;
    setState(() {
      if (start) {
        _start = t;
      } else {
        _end = t;
      }
    });
  }

  Future<void> _save() async {
    if (_end.hour * 60 + _end.minute <= _start.hour * 60 + _start.minute) {
      toast(context, 'L\'heure de fin doit être après le début', error: true);
      return;
    }
    setState(() => _saving = true);
    try {
      await saveRow('schedules', {
        'group_id': widget.groupId,
        'weekday': _weekday,
        'start_time': '${_fmt(_start)}:00',
        'end_time': '${_fmt(_end)}:00',
      });
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        toast(context, errorText(e), error: true);
        setState(() => _saving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Nouveau créneau'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SelectInput<int>(
            label: 'Jour',
            value: _weekday,
            items: weekdayLabels,
            onChanged: (v) => setState(() => _weekday = v ?? _weekday),
          ),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => _pick(true),
                  child: Text('Début ${_fmt(_start)}'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton(
                  onPressed: () => _pick(false),
                  child: Text('Fin ${_fmt(_end)}'),
                ),
              ),
            ],
          ),
        ],
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Annuler')),
        FilledButton(
            onPressed: _saving ? null : _save, child: const Text('Ajouter')),
      ],
    );
  }
}
