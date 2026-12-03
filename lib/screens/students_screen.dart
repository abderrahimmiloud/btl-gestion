import 'dart:async';

import 'package:flutter/material.dart';

import '../services/db.dart';
import '../services/format.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'student_detail_screen.dart';

class StudentsScreen extends StatefulWidget {
  const StudentsScreen({super.key});

  @override
  State<StudentsScreen> createState() => _StudentsScreenState();
}

class _StudentsScreenState extends State<StudentsScreen> {
  final _search = TextEditingController();
  Timer? _debounce;
  String _filter = 'active';
  late Future<List<Rec>> _future = _load();

  static const _filters = {
    'active': 'Actifs',
    'unpaid': 'Impayés',
    'inactive': 'Inactifs',
    'all': 'Tous',
  };

  @override
  void dispose() {
    _search.dispose();
    _debounce?.cancel();
    super.dispose();
  }

  Future<List<Rec>> _load() async {
    var q = db.from('v_student_balances').select();
    final s = searchTerm(_search.text);
    if (s.isNotEmpty) {
      q = q.or('full_name.ilike.*$s*,phone.ilike.*$s*');
    }
    switch (_filter) {
      case 'active':
        q = q.eq('status', 'active');
        break;
      case 'inactive':
        q = q.eq('status', 'inactive');
        break;
      case 'unpaid':
        q = q.gt('balance', 0);
        break;
    }
    if (_filter == 'unpaid') {
      return await q.order('balance', ascending: false).limit(1000);
    }
    return await q.order('full_name').limit(1000);
  }

  void _reload() => setState(() => _future = _load());

  void _onSearch(String _) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), _reload);
    setState(() {});
  }

  Future<void> _openStudent(String id) async {
    await Navigator.push(context,
        pageRoute(builder: (_) => StudentDetailScreen(studentId: id)));
    _reload();
  }

  Future<void> _add() async {
    final created = await Navigator.push<Rec>(
        context, pageRoute(builder: (_) => const StudentFormScreen()));
    if (created != null) {
      await _openStudent(created['id'] as String);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Élèves')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _add,
        icon: const Icon(Icons.person_add),
        label: const Text('Nouvel élève'),
      ),
      body: Column(
        children: [
          SearchBox(
              controller: _search,
              hint: 'Rechercher un nom ou un téléphone',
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
                      icon: Icons.people_outline, text: 'Aucun élève trouvé.');
                }
                return RefreshIndicator(
                  onRefresh: () async => _reload(),
                  child: ListView.separated(
                    padding: const EdgeInsets.only(bottom: 96),
                    itemCount: rows.length + 1,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (context, i) {
                      if (i == 0) {
                        return Padding(
                          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                          child: Text('${rows.length} élève(s)',
                              style: const TextStyle(color: BtlColors.grey)),
                        );
                      }
                      final r = rows[i - 1];
                      final balance = toNum(r['balance']);
                      return ListTile(
                        tileColor: Colors.white,
                        leading: Avatar(r['full_name'] as String?),
                        title: Text(r['full_name']?.toString() ?? ''),
                        subtitle: Text([
                          r['phone'],
                          r['level'],
                          if (r['status'] == 'inactive') 'Inactif',
                        ].where((x) => x != null).join(' · ')),
                        trailing: balance > 0
                            ? Text(money(balance),
                                style: TextStyle(
                                    color: Colors.red.shade700,
                                    fontWeight: FontWeight.bold))
                            : (toNum(r['active_enrollments']) > 0
                                ? const Icon(Icons.check_circle,
                                    color: BtlColors.green, size: 20)
                                : null),
                        onTap: () => _openStudent(r['id'] as String),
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
//  Formulaire élève (création et modification)
// ---------------------------------------------------------------------------

class StudentFormScreen extends StatefulWidget {
  final Rec? student;
  final Rec? prefill;
  const StudentFormScreen({super.key, this.student, this.prefill});

  @override
  State<StudentFormScreen> createState() => _StudentFormScreenState();
}

class _StudentFormScreenState extends State<StudentFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late final FormCtl _c;
  String? _birthDate;
  String? _gender;
  String _status = 'active';
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final s = widget.student ?? widget.prefill;
    _c = FormCtl(s, [
      'full_name', 'phone', 'parent_phone', 'email', 'address', 'level', 'notes'
    ]);
    _birthDate = s?['birth_date'] as String?;
    _gender = s?['gender'] as String?;
    _status = (s?['status'] as String?) ?? 'active';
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
        'students',
        {
          'full_name': _c.text('full_name'),
          'phone': _c.text('phone'),
          'parent_phone': _c.text('parent_phone'),
          'email': _c.text('email'),
          'address': _c.text('address'),
          'level': _c.text('level'),
          'notes': _c.text('notes'),
          'birth_date': _birthDate,
          'gender': _gender,
          'status': _status,
        },
        id: widget.student?['id'] as String?,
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
          title: Text(
              widget.student == null ? 'Nouvel élève' : 'Modifier l\'élève')),
      bottomNavigationBar: SaveBar(saving: _saving, onPressed: _save),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            TextInput(_c['full_name'], 'Nom et prénom', required: true),
            TextInput(_c['phone'], 'Téléphone',
                keyboard: TextInputType.phone, icon: Icons.phone),
            TextInput(_c['parent_phone'], 'Téléphone du parent',
                keyboard: TextInputType.phone, icon: Icons.family_restroom),
            TextInput(_c['email'], 'E-mail',
                keyboard: TextInputType.emailAddress, icon: Icons.email),
            DateInput(
                label: 'Date de naissance',
                value: _birthDate,
                onChanged: (v) => setState(() => _birthDate = v)),
            SelectInput<String>(
              label: 'Sexe',
              value: _gender,
              items: genderLabels,
              allowEmpty: true,
              onChanged: (v) => setState(() => _gender = v),
            ),
            TextInput(_c['level'], 'Niveau (ex. A2, B1…)'),
            TextInput(_c['address'], 'Adresse'),
            SelectInput<String>(
              label: 'Statut',
              value: _status,
              items: studentStatusLabels,
              onChanged: (v) => setState(() => _status = v ?? 'active'),
            ),
            TextInput(_c['notes'], 'Remarques', maxLines: 3),
          ],
        ),
      ),
    );
  }
}
