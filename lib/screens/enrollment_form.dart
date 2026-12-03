import 'package:flutter/material.dart';

import '../services/db.dart';
import '../services/format.dart';
import '../theme.dart';
import '../widgets/common.dart';

/// Inscrire un élève dans un groupe, ou modifier une inscription.
/// - studentId seul : on choisit le groupe.
/// - groupId seul   : on choisit l'élève.
/// - enrollment     : modification.
class EnrollmentFormScreen extends StatefulWidget {
  final String? studentId;
  final String? groupId;
  final Rec? enrollment;
  const EnrollmentFormScreen(
      {super.key, this.studentId, this.groupId, this.enrollment});

  @override
  State<EnrollmentFormScreen> createState() => _EnrollmentFormScreenState();
}

class _EnrollmentFormScreenState extends State<EnrollmentFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late final FormCtl _c;
  String? _groupId;
  Rec? _student;
  String _enrolledAt = isoDate(DateTime.now());
  String? _endedAt;
  String _status = 'active';
  bool _saving = false;
  late Future<List<Rec>> _groups;

  bool get _editing => widget.enrollment != null;

  @override
  void initState() {
    super.initState();
    final e = widget.enrollment;
    _c = FormCtl(e, ['agreed_price', 'discount']);
    if (e != null) {
      _groupId = e['group_id'] as String?;
      _enrolledAt = (e['enrolled_at'] as String?) ?? _enrolledAt;
      _endedAt = e['ended_at'] as String?;
      _status = (e['status'] as String?) ?? 'active';
      if (toNum(e['discount']) == 0) _c['discount'].text = '';
    } else {
      _groupId = widget.groupId;
    }
    _groups = db
        .from('groups')
        .select('id, name, status, courses!course_id(name, payment_mode, monthly_fee, full_price)')
        .neq('status', 'finished')
        .order('name');
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  String _groupLabel(Rec g) {
    final mode = dig(g, 'courses.payment_mode');
    final price = mode == 'monthly'
        ? '${money(dig(g, 'courses.monthly_fee'))}/mois'
        : money(dig(g, 'courses.full_price'));
    return '${g['name']} — ${dig(g, 'courses.name') ?? ''} ($price)';
  }

  Future<void> _pickStudent() async {
    final s = await showDialog<Rec>(
        context: context, builder: (_) => const StudentPickerDialog());
    if (s != null) setState(() => _student = s);
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final studentId = widget.enrollment?['student_id'] as String? ??
        widget.studentId ??
        _student?['id'] as String?;
    if (studentId == null) {
      toast(context, 'Choisissez un élève', error: true);
      return;
    }
    setState(() => _saving = true);
    try {
      final data = <String, dynamic>{
        'agreed_price': _c.number('agreed_price'),
        'discount': _c.number('discount') ?? 0,
        'enrolled_at': _enrolledAt,
        'ended_at': _status == 'active' ? null : (_endedAt ?? isoDate(DateTime.now())),
        'status': _status,
      };
      if (!_editing) {
        data['student_id'] = studentId;
        data['group_id'] = _groupId;
      }
      await saveRow('enrollments', data, id: widget.enrollment?['id'] as String?);
      if (mounted) Navigator.pop(context, true);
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
          title: Text(_editing ? 'Modifier l\'inscription' : 'Nouvelle inscription')),
      bottomNavigationBar: SaveBar(saving: _saving, onPressed: _save),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (_editing)
              Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: Text(
                  '${widget.enrollment!['student_name'] ?? ''}\n'
                  '${widget.enrollment!['group_name'] ?? ''} — ${widget.enrollment!['course_name'] ?? ''}',
                  style: const TextStyle(
                      fontWeight: FontWeight.bold, color: BtlColors.navy),
                ),
              ),
            if (!_editing && widget.studentId == null)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: OutlinedButton.icon(
                  onPressed: _pickStudent,
                  style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(50),
                      alignment: Alignment.centerLeft),
                  icon: const Icon(Icons.person_search),
                  label: Text(_student == null
                      ? 'Choisir l\'élève *'
                      : _student!['full_name'].toString()),
                ),
              ),
            if (!_editing && widget.groupId == null)
              FutureBuilder<List<Rec>>(
                future: _groups,
                builder: (context, snap) {
                  if (!snap.hasData) {
                    return const Padding(
                      padding: EdgeInsets.only(bottom: 12),
                      child: LinearProgressIndicator(),
                    );
                  }
                  return SelectInput<String>(
                    label: 'Groupe',
                    required: true,
                    value: _groupId,
                    items: {
                      for (final g in snap.data!) g['id'] as String: _groupLabel(g)
                    },
                    onChanged: (v) => setState(() => _groupId = v),
                  );
                },
              ),
            DateInput(
              label: 'Date d\'inscription',
              value: _enrolledAt,
              clearable: false,
              onChanged: (v) => setState(() => _enrolledAt = v ?? _enrolledAt),
            ),
            TextInput(_c['agreed_price'], 'Prix convenu (laisser vide = tarif normal)',
                number: true, suffix: 'DA'),
            TextInput(_c['discount'], 'Remise', number: true, suffix: 'DA'),
            const Padding(
              padding: EdgeInsets.only(bottom: 12),
              child: Text(
                'Formation mensuelle : le prix convenu remplace le tarif du mois.\n'
                'Prix total : il remplace le prix de la formation.',
                style: TextStyle(color: BtlColors.grey, fontSize: 12.5),
              ),
            ),
            if (_editing) ...[
              SelectInput<String>(
                label: 'Statut',
                value: _status,
                items: enrollStatusLabels,
                onChanged: (v) => setState(() => _status = v ?? 'active'),
              ),
              if (_status != 'active')
                DateInput(
                  label: 'Date de fin',
                  value: _endedAt ?? isoDate(DateTime.now()),
                  clearable: false,
                  onChanged: (v) => setState(() => _endedAt = v),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Recherche d'un élève (pour l'ajouter à un groupe).
class StudentPickerDialog extends StatefulWidget {
  const StudentPickerDialog({super.key});

  @override
  State<StudentPickerDialog> createState() => _StudentPickerDialogState();
}

class _StudentPickerDialogState extends State<StudentPickerDialog> {
  final _q = TextEditingController();
  late Future<List<Rec>> _future = _load();

  Future<List<Rec>> _load() async {
    var q = db.from('students').select('id, full_name, phone').eq('status', 'active');
    final s = searchTerm(_q.text);
    if (s.isNotEmpty) q = q.or('full_name.ilike.*$s*,phone.ilike.*$s*');
    return await q.order('full_name').limit(50);
  }

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      insetPadding: const EdgeInsets.all(16),
      child: SizedBox(
        height: 520,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(12),
              child: TextField(
                controller: _q,
                autofocus: true,
                decoration: const InputDecoration(
                    hintText: 'Nom ou téléphone', prefixIcon: Icon(Icons.search)),
                onChanged: (_) => setState(() => _future = _load()),
              ),
            ),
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
                    return const Center(child: Text('Aucun élève trouvé.'));
                  }
                  return ListView.builder(
                    itemCount: rows.length,
                    itemBuilder: (_, i) => ListTile(
                      leading: Avatar(rows[i]['full_name'] as String?),
                      title: Text(rows[i]['full_name'].toString()),
                      subtitle: Text(rows[i]['phone']?.toString() ?? ''),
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
