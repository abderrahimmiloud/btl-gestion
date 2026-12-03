import 'package:flutter/material.dart';

import '../services/db.dart';
import '../services/format.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'group_detail_screen.dart';

class GroupsScreen extends StatefulWidget {
  const GroupsScreen({super.key});

  @override
  State<GroupsScreen> createState() => _GroupsScreenState();
}

class _GroupsScreenState extends State<GroupsScreen> {
  String _filter = 'active';
  late Future<List<Rec>> _future = _load();

  static const _filters = {
    'active': 'En cours',
    'planned': 'Prévus',
    'finished': 'Terminés',
    'all': 'Tous',
  };

  Future<List<Rec>> _load() async {
    var q = db.from('groups').select(
        '*, courses!course_id(name), teachers!teacher_id(full_name), '
        'rooms!room_id(name), enrollments(count), schedules(weekday, start_time)');
    if (_filter != 'all') q = q.eq('status', _filter);
    q = q.eq('enrollments.status', 'active');
    return await q.order('name');
  }

  void _reload() => setState(() => _future = _load());

  Future<void> _add() async {
    final row = await Navigator.push<Rec>(
        context, pageRoute(builder: (_) => const GroupFormScreen()));
    if (row != null && mounted) {
      await Navigator.push(
          context,
          pageRoute(
              builder: (_) => GroupDetailScreen(groupId: row['id'] as String)));
      _reload();
    }
  }

  String _scheduleText(dynamic schedules) {
    if (schedules is! List || schedules.isEmpty) return '';
    final list = schedules.cast<Map>().toList()
      ..sort((a, b) => toNum(a['weekday']).compareTo(toNum(b['weekday'])));
    return list
        .map((s) =>
            '${(weekdayLabels[toNum(s['weekday']).toInt()] ?? '').substring(0, 3)} ${fmtTime(s['start_time'])}')
        .join(', ');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Groupes')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _add,
        icon: const Icon(Icons.add),
        label: const Text('Nouveau groupe'),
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
                      icon: Icons.groups_outlined,
                      text: 'Aucun groupe.\nCréez d\'abord une formation '
                          '(menu Plus > Formations), puis un groupe.');
                }
                return RefreshIndicator(
                  onRefresh: () async => _reload(),
                  child: ListView.builder(
                    padding: const EdgeInsets.only(bottom: 96, top: 4),
                    itemCount: rows.length,
                    itemBuilder: (context, i) {
                      final g = rows[i];
                      final count = embeddedCount(g['enrollments']);
                      final cap = toNum(g['capacity']).toInt();
                      final schedule = _scheduleText(g['schedules']);
                      return Card(
                        color: Colors.white,
                        elevation: 0,
                        margin: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 5),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14)),
                        child: ListTile(
                          contentPadding: const EdgeInsets.symmetric(
                              horizontal: 16, vertical: 6),
                          title: Row(
                            children: [
                              Expanded(
                                child: Text(g['name']?.toString() ?? '',
                                    style: const TextStyle(
                                        fontWeight: FontWeight.bold)),
                              ),
                              StatusChip(
                                  groupStatusLabels[g['status']] ?? '',
                                  statusColor(g['status'] as String?)),
                            ],
                          ),
                          subtitle: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const SizedBox(height: 4),
                              Text([
                                dig(g, 'courses.name'),
                                g['level'],
                                dig(g, 'teachers.full_name'),
                              ].where((x) => x != null).join(' · ')),
                              if (schedule.isNotEmpty)
                                Text(schedule,
                                    style: const TextStyle(
                                        color: BtlColors.navy, fontSize: 12.5)),
                              const SizedBox(height: 4),
                              Row(
                                children: [
                                  const Icon(Icons.person,
                                      size: 16, color: BtlColors.grey),
                                  const SizedBox(width: 4),
                                  Text(cap > 0 ? '$count / $cap élèves' : '$count élève(s)'),
                                  if (dig(g, 'rooms.name') != null) ...[
                                    const SizedBox(width: 12),
                                    const Icon(Icons.meeting_room,
                                        size: 16, color: BtlColors.grey),
                                    const SizedBox(width: 4),
                                    Text(dig(g, 'rooms.name').toString()),
                                  ],
                                ],
                              ),
                            ],
                          ),
                          onTap: () async {
                            await Navigator.push(
                                context,
                                pageRoute(
                                    builder: (_) => GroupDetailScreen(
                                        groupId: g['id'] as String)));
                            _reload();
                          },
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

// ---------------------------------------------------------------------------
//  Formulaire groupe
// ---------------------------------------------------------------------------

class GroupFormScreen extends StatefulWidget {
  final Rec? group;
  const GroupFormScreen({super.key, this.group});

  @override
  State<GroupFormScreen> createState() => _GroupFormScreenState();
}

class _GroupFormScreenState extends State<GroupFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late final FormCtl _c;
  String? _courseId, _teacherId, _roomId, _startDate, _endDate;
  String _status = 'active';
  bool _saving = false;
  late final Future<List<List<Rec>>> _options;

  @override
  void initState() {
    super.initState();
    final g = widget.group;
    _c = FormCtl(g, ['name', 'level', 'capacity']);
    _courseId = g?['course_id'] as String?;
    _teacherId = g?['teacher_id'] as String?;
    _roomId = g?['room_id'] as String?;
    _startDate = g?['start_date'] as String?;
    _endDate = g?['end_date'] as String?;
    _status = (g?['status'] as String?) ?? 'active';
    _options = Future.wait<List<Rec>>([
      db.from('courses').select('id, name, active').order('name'),
      db.from('teachers').select('id, full_name, active').order('full_name'),
      db.from('rooms').select('id, name').order('name'),
    ]);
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
        'groups',
        {
          'name': _c.text('name'),
          'level': _c.text('level'),
          'capacity': _c.number('capacity')?.toInt(),
          'course_id': _courseId,
          'teacher_id': _teacherId,
          'room_id': _roomId,
          'start_date': _startDate,
          'end_date': _endDate,
          'status': _status,
        },
        id: widget.group?['id'] as String?,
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
          title: Text(widget.group == null ? 'Nouveau groupe' : 'Modifier le groupe')),
      bottomNavigationBar: SaveBar(saving: _saving, onPressed: _save),
      body: FutureBuilder<List<List<Rec>>>(
        future: _options,
        builder: (context, snap) {
          if (snap.hasError) {
            return ErrorView(error: snap.error!, onRetry: () {});
          }
          if (!snap.hasData) return const LoadingView();
          final courses = snap.data![0]
              .where((c) => c['active'] == true || c['id'] == _courseId);
          final teachers = snap.data![1]
              .where((t) => t['active'] == true || t['id'] == _teacherId);
          final rooms = snap.data![2];
          return Form(
            key: _formKey,
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                TextInput(_c['name'], 'Nom du groupe (ex. Anglais B1 — Soir)',
                    required: true),
                if (courses.isEmpty)
                  const Padding(
                    padding: EdgeInsets.only(bottom: 12),
                    child: Text(
                        'Aucune formation. Ajoutez-en une dans Plus > Formations.',
                        style: TextStyle(color: Colors.red)),
                  ),
                SelectInput<String>(
                  label: 'Formation',
                  required: true,
                  value: _courseId,
                  items: {
                    for (final c in courses) c['id'] as String: c['name'].toString()
                  },
                  onChanged: (v) => setState(() => _courseId = v),
                ),
                SelectInput<String>(
                  label: 'Enseignant',
                  value: _teacherId,
                  allowEmpty: true,
                  items: {
                    for (final t in teachers)
                      t['id'] as String: t['full_name'].toString()
                  },
                  onChanged: (v) => setState(() => _teacherId = v),
                ),
                SelectInput<String>(
                  label: 'Salle',
                  value: _roomId,
                  allowEmpty: true,
                  items: {
                    for (final r in rooms) r['id'] as String: r['name'].toString()
                  },
                  onChanged: (v) => setState(() => _roomId = v),
                ),
                TextInput(_c['level'], 'Niveau (ex. A1, B2, Enfants…)'),
                TextInput(_c['capacity'], 'Nombre de places', number: true),
                DateInput(
                    label: 'Date de début',
                    value: _startDate,
                    onChanged: (v) => setState(() => _startDate = v)),
                DateInput(
                    label: 'Date de fin',
                    value: _endDate,
                    onChanged: (v) => setState(() => _endDate = v)),
                SelectInput<String>(
                  label: 'Statut',
                  value: _status,
                  items: groupStatusLabels,
                  onChanged: (v) => setState(() => _status = v ?? 'active'),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
