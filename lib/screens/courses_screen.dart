import 'package:flutter/material.dart';

import '../services/db.dart';
import '../services/format.dart';
import '../theme.dart';
import '../widgets/common.dart';

class CoursesScreen extends StatefulWidget {
  const CoursesScreen({super.key});

  @override
  State<CoursesScreen> createState() => _CoursesScreenState();
}

class _CoursesScreenState extends State<CoursesScreen> {
  late Future<List<Rec>> _future = _load();

  Future<List<Rec>> _load() async {
    return await db
        .from('courses')
        .select('*, groups(count)')
        .order('active', ascending: false)
        .order('category')
        .order('name');
  }

  void _reload() => setState(() => _future = _load());

  Future<void> _open([Rec? course]) async {
    final r = await Navigator.push<Rec>(context,
        pageRoute(builder: (_) => CourseFormScreen(course: course)));
    if (r != null) _reload();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Formations')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _open(),
        icon: const Icon(Icons.add),
        label: const Text('Nouvelle formation'),
      ),
      body: AsyncBody<List<Rec>>(
        future: _future,
        onRetry: _reload,
        builder: (rows) {
          if (rows.isEmpty) {
            return const EmptyView(
                icon: Icons.menu_book,
                text: 'Aucune formation.\nAjoutez vos cours : Anglais, Français, '
                    'IELTS, TCF, Informatique…');
          }
          return ListView.separated(
            padding: const EdgeInsets.only(bottom: 96),
            itemCount: rows.length,
            separatorBuilder: (_, __) => const Divider(height: 1),
            itemBuilder: (context, i) {
              final c = rows[i];
              final monthly = c['payment_mode'] == 'monthly';
              return ListTile(
                tileColor: Colors.white,
                leading: CircleAvatar(
                  backgroundColor: (monthly ? BtlColors.navy : BtlColors.red)
                      .withValues(alpha: 0.12),
                  child: Icon(monthly ? Icons.event_repeat : Icons.sell,
                      color: monthly ? BtlColors.navy : BtlColors.red, size: 20),
                ),
                title: Text(c['name']?.toString() ?? ''),
                subtitle: Text([
                  c['category'],
                  monthly
                      ? '${money(c['monthly_fee'])} / mois'
                      : '${money(c['full_price'])} en ${toNum(c['installments']).toInt()} tranche(s)',
                  if (c['duration_months'] != null)
                    '${c['duration_months']} mois',
                  '${embeddedCount(c['groups'])} groupe(s)',
                  if (c['active'] != true) 'Inactive',
                ].where((x) => x != null).join(' · ')),
                trailing: const Icon(Icons.edit, size: 20),
                onTap: () => _open(c),
              );
            },
          );
        },
      ),
    );
  }
}

class CourseFormScreen extends StatefulWidget {
  final Rec? course;
  const CourseFormScreen({super.key, this.course});

  @override
  State<CourseFormScreen> createState() => _CourseFormScreenState();
}

class _CourseFormScreenState extends State<CourseFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late final FormCtl _c;
  String _mode = 'monthly';
  bool _active = true;
  bool _saving = false;

  static const _categories = [
    'Langues', 'Préparation aux tests', 'Informatique', 'Art', 'Enfants',
    'Professionnel', 'Autre',
  ];

  @override
  void initState() {
    super.initState();
    final c = widget.course;
    _c = FormCtl(c, [
      'name', 'category', 'monthly_fee', 'full_price', 'installments',
      'duration_months', 'description'
    ]);
    if (c == null) _c['installments'].text = '1';
    _mode = (c?['payment_mode'] as String?) ?? 'monthly';
    _active = (c?['active'] as bool?) ?? true;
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
        'courses',
        {
          'name': _c.text('name'),
          'category': _c.text('category'),
          'payment_mode': _mode,
          'monthly_fee': _mode == 'monthly' ? (_c.number('monthly_fee') ?? 0) : 0,
          'full_price': _mode == 'full' ? (_c.number('full_price') ?? 0) : 0,
          'installments': _mode == 'full'
              ? ((_c.number('installments') ?? 1).toInt().clamp(1, 24))
              : 1,
          'duration_months': _c.number('duration_months')?.toInt(),
          'description': _c.text('description'),
          'active': _active,
        },
        id: widget.course?['id'] as String?,
      );
      if (mounted) Navigator.pop(context, row);
    } catch (e) {
      if (mounted) toast(context, errorText(e), error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _delete() async {
    if (!await confirmDialog(context, 'Supprimer cette formation ?')) return;
    try {
      await deleteRow('courses', widget.course!['id'] as String);
      if (mounted) Navigator.pop(context, <String, dynamic>{});
    } catch (e) {
      if (mounted) toast(context, errorText(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.course == null
            ? 'Nouvelle formation'
            : 'Modifier la formation'),
        actions: [
          if (widget.course != null)
            IconButton(icon: const Icon(Icons.delete_outline), onPressed: _delete),
        ],
      ),
      bottomNavigationBar: SaveBar(saving: _saving, onPressed: _save),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            TextInput(_c['name'], 'Nom (ex. Anglais — Niveau B1)', required: true),
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Autocomplete<String>(
                initialValue: TextEditingValue(text: _c['category'].text),
                optionsBuilder: (v) => _categories.where((c) =>
                    c.toLowerCase().contains(v.text.toLowerCase())),
                onSelected: (v) => _c['category'].text = v,
                fieldViewBuilder: (context, ctl, focus, onSubmit) {
                  return TextFormField(
                    controller: ctl,
                    focusNode: focus,
                    onChanged: (v) => _c['category'].text = v,
                    decoration: const InputDecoration(labelText: 'Catégorie'),
                  );
                },
              ),
            ),
            const Text('Mode de paiement',
                style: TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 6),
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(
                    value: 'monthly',
                    label: Text('Mensuel'),
                    icon: Icon(Icons.event_repeat)),
                ButtonSegment(
                    value: 'full',
                    label: Text('Prix total'),
                    icon: Icon(Icons.sell)),
              ],
              selected: {_mode},
              onSelectionChanged: (s) => setState(() => _mode = s.first),
            ),
            const SizedBox(height: 16),
            if (_mode == 'monthly')
              TextInput(_c['monthly_fee'], 'Tarif par mois',
                  number: true, required: true, suffix: 'DA')
            else ...[
              TextInput(_c['full_price'], 'Prix total de la formation',
                  number: true, required: true, suffix: 'DA'),
              TextInput(_c['installments'], 'Nombre de tranches',
                  number: true, required: true),
            ],
            TextInput(_c['duration_months'], 'Durée (en mois)', number: true),
            if (_mode == 'monthly')
              const Padding(
                padding: EdgeInsets.only(bottom: 12),
                child: Text(
                  'Si une durée est indiquée, l\'élève ne doit pas plus de mois que cette durée.',
                  style: TextStyle(color: BtlColors.grey, fontSize: 12.5),
                ),
              ),
            TextInput(_c['description'], 'Description', maxLines: 3),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Formation active'),
              value: _active,
              onChanged: (v) => setState(() => _active = v),
            ),
          ],
        ),
      ),
    );
  }
}
