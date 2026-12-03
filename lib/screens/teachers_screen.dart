import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../services/db.dart';
import '../services/format.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'group_detail_screen.dart';

class TeachersScreen extends StatefulWidget {
  const TeachersScreen({super.key});

  @override
  State<TeachersScreen> createState() => _TeachersScreenState();
}

class _TeachersScreenState extends State<TeachersScreen> {
  late Future<List<Rec>> _future = _load();

  Future<List<Rec>> _load() async {
    return await db
        .from('teachers')
        .select('*, groups!groups_teacher_id_fkey(count)')
        .eq('groups.status', 'active')
        .order('active', ascending: false)
        .order('full_name');
  }

  void _reload() => setState(() => _future = _load());

  Future<void> _open(String id) async {
    await Navigator.push(context,
        pageRoute(builder: (_) => TeacherDetailScreen(teacherId: id)));
    _reload();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Enseignants')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () async {
          final r = await Navigator.push<Rec>(context,
              pageRoute(builder: (_) => const TeacherFormScreen()));
          if (r != null) _reload();
        },
        icon: const Icon(Icons.add),
        label: const Text('Nouvel enseignant'),
      ),
      body: AsyncBody<List<Rec>>(
        future: _future,
        onRetry: _reload,
        builder: (rows) {
          if (rows.isEmpty) {
            return const EmptyView(
                icon: Icons.co_present, text: 'Aucun enseignant.');
          }
          return ListView.separated(
            padding: const EdgeInsets.only(bottom: 96),
            itemCount: rows.length,
            separatorBuilder: (_, __) => const Divider(height: 1),
            itemBuilder: (context, i) {
              final t = rows[i];
              return ListTile(
                tileColor: Colors.white,
                leading: Avatar(t['full_name'] as String?,
                    color: t['active'] == true ? BtlColors.navy : BtlColors.grey),
                title: Text(t['full_name']?.toString() ?? ''),
                subtitle: Text([
                  t['specialty'],
                  '${embeddedCount(t['groups'])} groupe(s) en cours',
                  '${numText(t['share_percent'])} %',
                  if (t['active'] != true) 'Inactif',
                ].where((x) => x != null).join(' · ')),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => _open(t['id'] as String),
              );
            },
          );
        },
      ),
    );
  }
}

// ---------------------------------------------------------------------------
//  Fiche enseignant : groupes, gains par mois, versements
// ---------------------------------------------------------------------------

class TeacherData {
  final Rec teacher;
  final List<Rec> groups;
  final List<Rec> earnings;
  final List<Rec> payouts;
  final Map<String, int> sessionsByMonth;
  TeacherData(this.teacher, this.groups, this.earnings, this.payouts,
      this.sessionsByMonth);
}

class TeacherDetailScreen extends StatefulWidget {
  final String teacherId;
  const TeacherDetailScreen({super.key, required this.teacherId});

  @override
  State<TeacherDetailScreen> createState() => _TeacherDetailScreenState();
}

class _TeacherDetailScreenState extends State<TeacherDetailScreen> {
  late Future<TeacherData> _future = _load();

  Future<TeacherData> _load() async {
    final id = widget.teacherId;
    final teacher = await db.from('teachers').select().eq('id', id).single();
    final groups = await db
        .from('groups')
        .select('id, name, status, courses!course_id(name)')
        .eq('teacher_id', id)
        .order('status')
        .order('name');
    final earnings = await db
        .from('v_teacher_earnings')
        .select()
        .eq('teacher_id', id)
        .order('period', ascending: false);
    final payouts = await db
        .from('teacher_payouts')
        .select()
        .eq('teacher_id', id)
        .order('paid_at', ascending: false);
    final sessions =
        await db.from('sessions').select('session_date').eq('teacher_id', id);
    final byMonth = <String, int>{};
    for (final s in sessions) {
      final p = s['session_date'].toString().substring(0, 7);
      byMonth[p] = (byMonth[p] ?? 0) + 1;
    }
    return TeacherData(teacher, groups, earnings, payouts, byMonth);
  }

  void _reload() => setState(() => _future = _load());

  Future<void> _payout(String? period, num suggested) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => PayoutDialog(
          teacherId: widget.teacherId, period: period, suggested: suggested),
    );
    if (ok == true) _reload();
  }

  Future<void> _deletePayout(Rec p) async {
    if (!await confirmDialog(context,
        'Supprimer le versement de ${money(p['amount'])} (${monthLabel(p['period'] as String?)}) ?')) {
      return;
    }
    try {
      await deleteRow('teacher_payouts', p['id'] as String);
      _reload();
    } catch (e) {
      if (mounted) toast(context, errorText(e), error: true);
    }
  }

  Future<void> _delete(TeacherData d) async {
    if (!await confirmDialog(context,
        'Supprimer ${d.teacher['full_name']} ?\nSes groupes resteront, sans enseignant. '
        'Vous pouvez aussi le passer en « Inactif ».')) {
      return;
    }
    try {
      await deleteRow('teachers', widget.teacherId);
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) toast(context, errorText(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AsyncBody<TeacherData>(
      future: _future,
      onRetry: _reload,
      fullScreen: true,
      builder: (d) {
        final t = d.teacher;

        // Regroupe gains et versements par mois
        final months = <String>{
          currentPeriod(),
          ...d.earnings.map((e) => e['period'].toString()),
          ...d.payouts.map((p) => p['period'].toString()),
        }.toList()
          ..sort((a, b) => b.compareTo(a));
        num earnedOf(String m) => d.earnings
            .where((e) => e['period'] == m)
            .fold<num>(0, (a, e) => a + toNum(e['earned']));
        num paidOf(String m) => d.payouts
            .where((p) => p['period'] == m)
            .fold<num>(0, (a, p) => a + toNum(p['amount']));
        final totalDue = months.fold<num>(
            0, (a, m) => a + (earnedOf(m) - paidOf(m)));

        return Scaffold(
          appBar: AppBar(
            title: Text(t['full_name']?.toString() ?? ''),
            actions: [
              IconButton(
                icon: const Icon(Icons.edit),
                onPressed: () async {
                  final r = await Navigator.push<Rec>(
                      context,
                      pageRoute(
                          builder: (_) => TeacherFormScreen(teacher: t)));
                  if (r != null) _reload();
                },
              ),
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
            onPressed: () => _payout(currentPeriod(),
                earnedOf(currentPeriod()) - paidOf(currentPeriod())),
            icon: const Icon(Icons.payments),
            label: const Text('Verser'),
          ),
          body: RefreshIndicator(
            onRefresh: () async => _reload(),
            child: ListView(
              padding: const EdgeInsets.only(top: 6, bottom: 96),
              children: [
                SectionCard(
                  title: 'Informations',
                  action: PhoneActions(t['phone'] as String?),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      InfoLine('Téléphone', t['phone'] as String?),
                      InfoLine('E-mail', t['email'] as String?),
                      InfoLine('Spécialité', t['specialty'] as String?),
                      InfoLine('Pourcentage',
                          '${numText(t['share_percent'])} % des encaissements de ses groupes'),
                      InfoLine('Statut', t['active'] == true ? 'Actif' : 'Inactif'),
                      InfoLine('Remarques', t['notes'] as String?),
                    ],
                  ),
                ),
                SectionCard(
                  title: 'Reste à verser',
                  child: Text(money(totalDue),
                      style: TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.w900,
                          color: totalDue > 0
                              ? BtlColors.red
                              : BtlColors.green)),
                ),
                SectionCard(
                  title: 'Gains par mois',
                  child: Column(
                    children: [
                      for (final m in months)
                        _MonthTile(
                          period: m,
                          earned: earnedOf(m),
                          paid: paidOf(m),
                          sessions: d.sessionsByMonth[m] ?? 0,
                          groups: d.earnings
                              .where((e) => e['period'] == m)
                              .toList(),
                          onPay: () => _payout(m, earnedOf(m) - paidOf(m)),
                        ),
                    ],
                  ),
                ),
                SectionCard(
                  title: 'Groupes',
                  child: d.groups.isEmpty
                      ? const Padding(
                          padding: EdgeInsets.symmetric(vertical: 8),
                          child: Text('Aucun groupe.',
                              style: TextStyle(color: BtlColors.grey)),
                        )
                      : Column(
                          children: [
                            for (final g in d.groups)
                              ListTile(
                                contentPadding: EdgeInsets.zero,
                                dense: true,
                                title: Text(g['name'].toString()),
                                subtitle: Text(dig(g, 'courses.name')?.toString() ?? ''),
                                trailing: StatusChip(
                                    groupStatusLabels[g['status']] ?? '',
                                    statusColor(g['status'] as String?)),
                                onTap: () async {
                                  await Navigator.push(
                                      context,
                                      pageRoute(
                                          builder: (_) => GroupDetailScreen(
                                              groupId: g['id'] as String)));
                                  _reload();
                                },
                              ),
                          ],
                        ),
                ),
                SectionCard(
                  title: 'Versements',
                  child: d.payouts.isEmpty
                      ? const Padding(
                          padding: EdgeInsets.symmetric(vertical: 8),
                          child: Text('Aucun versement.',
                              style: TextStyle(color: BtlColors.grey)),
                        )
                      : Column(
                          children: [
                            for (final p in d.payouts)
                              ListTile(
                                contentPadding: EdgeInsets.zero,
                                dense: true,
                                leading: const Icon(Icons.outbox,
                                    color: BtlColors.navy),
                                title: Text(money(p['amount']),
                                    style: const TextStyle(
                                        fontWeight: FontWeight.bold)),
                                subtitle: Text(
                                    '${monthLabel(p['period'] as String?)} · versé le ${fmtDate(p['paid_at'])}'
                                    '${p['note'] == null ? '' : ' · ${p['note']}'}'),
                                trailing: IconButton(
                                  icon: const Icon(Icons.delete_outline),
                                  onPressed: () => _deletePayout(p),
                                ),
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

class _MonthTile extends StatelessWidget {
  final String period;
  final num earned;
  final num paid;
  final int sessions;
  final List<Rec> groups;
  final VoidCallback onPay;
  const _MonthTile(
      {required this.period,
      required this.earned,
      required this.paid,
      required this.sessions,
      required this.groups,
      required this.onPay});

  @override
  Widget build(BuildContext context) {
    final rest = earned - paid;
    return ExpansionTile(
      tilePadding: EdgeInsets.zero,
      title: Text(monthLabel(period),
          style: const TextStyle(fontWeight: FontWeight.w600)),
      subtitle: Text(
          'Gagné ${money(earned)} · Versé ${money(paid)} · $sessions séance(s)'),
      trailing: rest > 0
          ? Text(money(rest),
              style: const TextStyle(
                  color: BtlColors.red, fontWeight: FontWeight.bold))
          : const Icon(Icons.check_circle, color: BtlColors.green),
      children: [
        for (final g in groups)
          ListTile(
            dense: true,
            title: Text(g['group_name'].toString()),
            subtitle: Text(
                'Encaissé ${money(g['collected'])} × ${numText(g['share_percent'])} %'),
            trailing: Text(money(g['earned'])),
          ),
        if (rest > 0)
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: onPay,
              icon: const Icon(Icons.payments),
              label: Text('Verser ${money(rest)}'),
            ),
          ),
      ],
    );
  }
}

/// Enregistrer un versement à un enseignant.
class PayoutDialog extends StatefulWidget {
  final String teacherId;
  final String? period;
  final num suggested;
  const PayoutDialog(
      {super.key,
      required this.teacherId,
      required this.period,
      required this.suggested});

  @override
  State<PayoutDialog> createState() => _PayoutDialogState();
}

class _PayoutDialogState extends State<PayoutDialog> {
  final _formKey = GlobalKey<FormState>();
  late final _amount = TextEditingController(
      text: widget.suggested > 0 ? widget.suggested.round().toString() : '');
  final _note = TextEditingController();
  late String _period = widget.period ?? currentPeriod();
  bool _saving = false;

  Map<String, String> get _periods {
    final now = DateTime.now();
    final fmt = DateFormat('yyyy-MM');
    final map = <String, String>{};
    for (var i = 0; i < 12; i++) {
      final p = fmt.format(DateTime(now.year, now.month - i, 1));
      map[p] = monthLabel(p);
    }
    map.putIfAbsent(_period, () => monthLabel(_period));
    return map;
  }

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final amount =
        num.tryParse(_amount.text.trim().replaceAll(' ', '').replaceAll(',', '.'));
    if (amount == null || amount <= 0) {
      toast(context, 'Montant invalide', error: true);
      return;
    }
    setState(() => _saving = true);
    try {
      await saveRow('teacher_payouts', {
        'teacher_id': widget.teacherId,
        'period': _period,
        'amount': amount,
        'paid_at': isoDate(DateTime.now()),
        'note': _note.text.trim(),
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
      title: const Text('Versement à l\'enseignant'),
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SelectInput<String>(
              label: 'Mois',
              value: _period,
              items: _periods,
              onChanged: (v) => setState(() => _period = v ?? _period),
            ),
            TextInput(_amount, 'Montant', number: true, required: true, suffix: 'DA'),
            TextInput(_note, 'Remarque'),
          ],
        ),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Annuler')),
        FilledButton(
            onPressed: _saving ? null : _save, child: const Text('Enregistrer')),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
//  Formulaire enseignant
// ---------------------------------------------------------------------------

class TeacherFormScreen extends StatefulWidget {
  final Rec? teacher;
  const TeacherFormScreen({super.key, this.teacher});

  @override
  State<TeacherFormScreen> createState() => _TeacherFormScreenState();
}

class _TeacherFormScreenState extends State<TeacherFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late final FormCtl _c;
  bool _active = true;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final t = widget.teacher;
    _c = FormCtl(t,
        ['full_name', 'phone', 'email', 'specialty', 'share_percent', 'notes']);
    if (t == null) _c['share_percent'].text = '50';
    _active = (t?['active'] as bool?) ?? true;
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final share = _c.number('share_percent') ?? 50;
    if (share > 100) {
      toast(context, 'Le pourcentage doit être entre 0 et 100', error: true);
      return;
    }
    setState(() => _saving = true);
    try {
      final row = await saveRow(
        'teachers',
        {
          'full_name': _c.text('full_name'),
          'phone': _c.text('phone'),
          'email': _c.text('email'),
          'specialty': _c.text('specialty'),
          'share_percent': share,
          'notes': _c.text('notes'),
          'active': _active,
        },
        id: widget.teacher?['id'] as String?,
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
          title: Text(widget.teacher == null
              ? 'Nouvel enseignant'
              : 'Modifier l\'enseignant')),
      bottomNavigationBar: SaveBar(saving: _saving, onPressed: _save),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            TextInput(_c['full_name'], 'Nom et prénom', required: true),
            TextInput(_c['phone'], 'Téléphone',
                keyboard: TextInputType.phone, icon: Icons.phone),
            TextInput(_c['email'], 'E-mail',
                keyboard: TextInputType.emailAddress, icon: Icons.email),
            TextInput(_c['specialty'], 'Spécialité (ex. Anglais, Français)'),
            TextInput(_c['share_percent'], 'Pourcentage des encaissements du groupe',
                number: true, required: true, suffix: '%'),
            const Padding(
              padding: EdgeInsets.only(bottom: 12),
              child: Text(
                'Exemple : 50 % → si les élèves de ses groupes paient 40 000 DA '
                'dans le mois, l\'enseignant gagne 20 000 DA.',
                style: TextStyle(color: BtlColors.grey, fontSize: 12.5),
              ),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Actif'),
              value: _active,
              onChanged: (v) => setState(() => _active = v),
            ),
            TextInput(_c['notes'], 'Remarques', maxLines: 3),
          ],
        ),
      ),
    );
  }
}
