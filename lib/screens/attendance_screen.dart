import 'package:flutter/material.dart';

import '../services/db.dart';
import '../services/format.dart';
import '../theme.dart';
import '../widgets/common.dart';

/// Faire l'appel d'un groupe pour une date.
class AttendanceScreen extends StatefulWidget {
  final String groupId;
  final String groupName;
  final String? teacherId;
  final String? initialDate;
  const AttendanceScreen(
      {super.key,
      required this.groupId,
      required this.groupName,
      this.teacherId,
      this.initialDate});

  @override
  State<AttendanceScreen> createState() => _AttendanceScreenState();
}

class _AttendanceScreenState extends State<AttendanceScreen> {
  late String _date = widget.initialDate ?? isoDate(DateTime.now());
  final _topic = TextEditingController();
  List<Rec> _students = [];
  final Map<String, String> _status = {};
  String? _sessionId;
  bool _saving = false;
  late Future<void> _future = _load();

  static const _short = {
    'present': 'P',
    'absent': 'A',
    'late': 'R',
    'excused': 'E',
  };

  Future<void> _load() async {
    _status.clear();
    _sessionId = null;
    _topic.clear();
    final session = await db
        .from('sessions')
        .select('id, topic, attendance(student_id, status)')
        .eq('group_id', widget.groupId)
        .eq('session_date', _date)
        .maybeSingle();
    final students = await db
        .from('v_enrollments')
        .select('student_id, student_name, enrolled_at')
        .eq('group_id', widget.groupId)
        .eq('status', 'active')
        .lte('enrolled_at', _date)
        .order('student_name');
    _students = students;
    for (final s in students) {
      _status[s['student_id'] as String] = 'present';
    }
    if (session != null) {
      _sessionId = session['id'] as String;
      _topic.text = session['topic']?.toString() ?? '';
      for (final a in (session['attendance'] as List? ?? const [])) {
        _status[a['student_id'] as String] = a['status'] as String;
      }
    }
  }

  void _changeDate() async {
    final d = await pickDate(context, _date);
    if (d == null) return;
    setState(() {
      _date = d;
      _future = _load();
    });
  }

  void _setAll(String status) {
    setState(() {
      for (final s in _students) {
        _status[s['student_id'] as String] = status;
      }
    });
  }

  Future<void> _save() async {
    if (_students.isEmpty) return;
    setState(() => _saving = true);
    try {
      var sessionId = _sessionId;
      if (sessionId == null) {
        final s = await db
            .from('sessions')
            .insert({
              'group_id': widget.groupId,
              'teacher_id': widget.teacherId,
              'session_date': _date,
              'topic': _topic.text.trim().isEmpty ? null : _topic.text.trim(),
            })
            .select()
            .single();
        sessionId = s['id'] as String;
        _sessionId = sessionId;
      } else {
        await db.from('sessions').update({
          'topic': _topic.text.trim().isEmpty ? null : _topic.text.trim(),
        }).eq('id', sessionId);
      }
      await db.from('attendance').upsert(
        [
          for (final s in _students)
            {
              'session_id': sessionId,
              'student_id': s['student_id'],
              'status': _status[s['student_id']] ?? 'present',
            }
        ],
        onConflict: 'session_id,student_id',
      );
      if (mounted) {
        toast(context, 'Appel enregistré');
        Navigator.pop(context, true);
      }
    } catch (e) {
      if (mounted) toast(context, errorText(e), error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _deleteSession() async {
    if (_sessionId == null) return;
    if (!await confirmDialog(context, 'Supprimer la séance du ${fmtDate(_date)} ?')) {
      return;
    }
    try {
      await deleteRow('sessions', _sessionId!);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) toast(context, errorText(e), error: true);
    }
  }

  @override
  void dispose() {
    _topic.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Appel — ${widget.groupName}'),
        actions: [
          if (_sessionId != null)
            IconButton(
                icon: const Icon(Icons.delete_outline),
                tooltip: 'Supprimer la séance',
                onPressed: _deleteSession),
        ],
      ),
      bottomNavigationBar: SaveBar(saving: _saving, onPressed: _save),
      body: FutureBuilder<void>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const LoadingView();
          }
          if (snap.hasError) {
            return ErrorView(
                error: snap.error!,
                onRetry: () => setState(() => _future = _load()));
          }
          final counts = <String, int>{};
          for (final v in _status.values) {
            counts[v] = (counts[v] ?? 0) + 1;
          }
          return ListView(
            padding: const EdgeInsets.only(bottom: 24),
            children: [
              ListTile(
                tileColor: Colors.white,
                leading: const Icon(Icons.calendar_today, color: BtlColors.navy),
                title: Text(fmtDateLong(_date)),
                subtitle: Text(_sessionId == null
                    ? 'Nouvelle séance'
                    : 'Séance déjà enregistrée — vous pouvez la modifier'),
                trailing: const Icon(Icons.edit_calendar),
                onTap: _changeDate,
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
                child: TextField(
                  controller: _topic,
                  decoration: const InputDecoration(
                      labelText: 'Sujet de la séance (facultatif)'),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        children: [
                          for (final k in attendanceLabels.keys)
                            if ((counts[k] ?? 0) > 0)
                              StatusChip('${attendanceLabels[k]} : ${counts[k]}',
                                  statusColor(k)),
                        ],
                      ),
                    ),
                    TextButton(
                        onPressed: () => _setAll('present'),
                        child: const Text('Tous présents')),
                  ],
                ),
              ),
              if (_students.isEmpty)
                const EmptyView(
                    icon: Icons.people_outline,
                    text: 'Aucun élève actif dans ce groupe à cette date.'),
              for (final s in _students)
                Container(
                  color: Colors.white,
                  margin: const EdgeInsets.only(bottom: 1),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  child: Row(
                    children: [
                      Avatar(s['student_name'] as String?,
                          color: statusColor(_status[s['student_id']])),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(s['student_name']?.toString() ?? '',
                            style: const TextStyle(fontWeight: FontWeight.w600)),
                      ),
                      for (final k in _short.keys)
                        Padding(
                          padding: const EdgeInsets.only(left: 4),
                          child: _StatusButton(
                            label: _short[k]!,
                            tooltip: attendanceLabels[k]!,
                            selected: _status[s['student_id']] == k,
                            color: statusColor(k),
                            onTap: () => setState(
                                () => _status[s['student_id'] as String] = k),
                          ),
                        ),
                    ],
                  ),
                ),
              const Padding(
                padding: EdgeInsets.all(16),
                child: Text('P = Présent · A = Absent · R = Retard · E = Excusé',
                    style: TextStyle(color: BtlColors.grey, fontSize: 12)),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _StatusButton extends StatelessWidget {
  final String label;
  final String tooltip;
  final bool selected;
  final Color color;
  final VoidCallback onTap;
  const _StatusButton(
      {required this.label,
      required this.tooltip,
      required this.selected,
      required this.color,
      required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(22),
        child: Container(
          width: 40,
          height: 40,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: selected ? color : Colors.transparent,
            border: Border.all(color: color, width: 1.5),
          ),
          child: Text(label,
              style: TextStyle(
                  color: selected ? Colors.white : color,
                  fontWeight: FontWeight.bold)),
        ),
      ),
    );
  }
}
