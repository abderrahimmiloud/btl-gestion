import 'package:flutter/material.dart';

import '../services/db.dart';
import '../services/format.dart';
import '../services/receipt.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'enrollment_form.dart';
import 'payment_form.dart';
import 'students_screen.dart';

class StudentData {
  final Rec student;
  final List<Rec> enrollments;
  final List<Rec> payments;
  final Rec attendance;
  StudentData(this.student, this.enrollments, this.payments, this.attendance);
}

class StudentDetailScreen extends StatefulWidget {
  final String studentId;
  const StudentDetailScreen({super.key, required this.studentId});

  @override
  State<StudentDetailScreen> createState() => _StudentDetailScreenState();
}

class _StudentDetailScreenState extends State<StudentDetailScreen> {
  late Future<StudentData> _future = _load();

  Future<StudentData> _load() async {
    final id = widget.studentId;
    final student = await db.from('students').select().eq('id', id).single();
    final enrollments = await db
        .from('v_enrollments')
        .select()
        .eq('student_id', id)
        .order('status')
        .order('enrolled_at', ascending: false);
    final payments = await db
        .from('payments')
        .select('*, enrollments!enrollment_id(groups!group_id(name))')
        .eq('student_id', id)
        .order('paid_at', ascending: false)
        .order('receipt_no', ascending: false);
    final att = await db.from('attendance').select('status').eq('student_id', id);
    final counts = <String, dynamic>{};
    for (final a in att) {
      final s = a['status'] as String;
      counts[s] = (counts[s] ?? 0) + 1;
    }
    return StudentData(student, enrollments, payments, counts);
  }

  void _reload() => setState(() => _future = _load());

  Future<void> _edit(Rec student) async {
    final r = await Navigator.push<Rec>(context,
        pageRoute(builder: (_) => StudentFormScreen(student: student)));
    if (r != null) _reload();
  }

  Future<void> _delete(StudentData d) async {
    if (d.payments.isNotEmpty) {
      toast(context,
          'Cet élève a des paiements : passez-le plutôt en « Inactif ».',
          error: true);
      return;
    }
    if (!await confirmDialog(context,
        'Supprimer ${d.student['full_name']} et ses inscriptions ?')) {
      return;
    }
    try {
      await deleteRow('students', widget.studentId);
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) toast(context, errorText(e), error: true);
    }
  }

  Future<void> _enroll() async {
    final ok = await Navigator.push<bool>(
        context,
        pageRoute(
            builder: (_) => EnrollmentFormScreen(studentId: widget.studentId)));
    if (ok == true) _reload();
  }

  Future<void> _pay([String? enrollmentId]) async {
    final ok = await Navigator.push<bool>(
        context,
        pageRoute(
            builder: (_) => PaymentFormScreen(
                studentId: widget.studentId, enrollmentId: enrollmentId)));
    if (ok == true) _reload();
  }

  Future<void> _enrollmentMenu(Rec e, String action, bool hasPayments) async {
    switch (action) {
      case 'pay':
        await _pay(e['id'] as String);
        break;
      case 'edit':
        final ok = await Navigator.push<bool>(
            context,
            pageRoute(
                builder: (_) => EnrollmentFormScreen(enrollment: e)));
        if (ok == true) _reload();
        break;
      case 'delete':
        if (hasPayments) {
          toast(context,
              'Cette inscription a des paiements : changez son statut en « Abandon » ou « Terminé ».',
              error: true);
          return;
        }
        if (!await confirmDialog(context, 'Supprimer cette inscription ?')) {
          return;
        }
        try {
          await deleteRow('enrollments', e['id'] as String);
          _reload();
        } catch (err) {
          if (mounted) toast(context, errorText(err), error: true);
        }
        break;
    }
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
      try {
        await deleteRow('payments', p['id'] as String);
        _reload();
      } catch (e) {
        if (mounted) toast(context, errorText(e), error: true);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AsyncBody<StudentData>(
      future: _future,
      onRetry: _reload,
      fullScreen: true,
      builder: (d) {
        final s = d.student;
        final active = d.enrollments.where((e) => e['status'] == 'active');
        num due = 0, paid = 0, balance = 0;
        for (final e in active) {
          due += toNum(e['amount_due']);
          paid += toNum(e['amount_paid']);
          balance += toNum(e['balance']);
        }
        final paidEnrollments =
            d.payments.map((p) => p['enrollment_id']).toSet();
        final totalSessions =
            d.attendance.values.fold<num>(0, (a, b) => a + toNum(b));

        return Scaffold(
          appBar: AppBar(
            title: Text(s['full_name']?.toString() ?? ''),
            actions: [
              IconButton(
                  icon: const Icon(Icons.edit), onPressed: () => _edit(s)),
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
          floatingActionButton: d.enrollments.isEmpty
              ? FloatingActionButton.extended(
                  onPressed: _enroll,
                  icon: const Icon(Icons.add),
                  label: const Text('Inscrire'))
              : FloatingActionButton.extended(
                  onPressed: () => _pay(),
                  icon: const Icon(Icons.payments),
                  label: const Text('Encaisser')),
          body: RefreshIndicator(
            onRefresh: () async => _reload(),
            child: ListView(
              padding: const EdgeInsets.only(top: 6, bottom: 96),
              children: [
                SectionCard(
                  title: 'Informations',
                  action: PhoneActions(s['phone'] as String?),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(children: [
                        StatusChip(studentStatusLabels[s['status']] ?? '',
                            statusColor(s['status'] as String?)),
                      ]),
                      const SizedBox(height: 6),
                      InfoLine('Téléphone', s['phone'] as String?),
                      InfoLine('Parent', s['parent_phone'] as String?),
                      InfoLine('E-mail', s['email'] as String?),
                      InfoLine('Naissance',
                          s['birth_date'] == null ? null : fmtDate(s['birth_date'])),
                      InfoLine('Sexe', genderLabels[s['gender']]),
                      InfoLine('Niveau', s['level'] as String?),
                      InfoLine('Adresse', s['address'] as String?),
                      InfoLine('Inscrit le', fmtDate(s['created_at'])),
                      InfoLine('Remarques', s['notes'] as String?),
                      if (s['parent_phone'] != null &&
                          s['parent_phone'].toString().isNotEmpty)
                        Row(children: [
                          const Text('Appeler le parent',
                              style: TextStyle(color: BtlColors.grey)),
                          const Spacer(),
                          PhoneActions(s['parent_phone'] as String?),
                        ]),
                    ],
                  ),
                ),
                SectionCard(
                  title: 'Situation financière',
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: MoneySummary(due: due, paid: paid, balance: balance),
                  ),
                ),
                SectionCard(
                  title: 'Inscriptions',
                  action: TextButton.icon(
                      onPressed: _enroll,
                      icon: const Icon(Icons.add),
                      label: const Text('Inscrire')),
                  child: d.enrollments.isEmpty
                      ? const Padding(
                          padding: EdgeInsets.symmetric(vertical: 8),
                          child: Text('Pas encore inscrit dans un groupe.',
                              style: TextStyle(color: BtlColors.grey)),
                        )
                      : Column(
                          children: [
                            for (final e in d.enrollments)
                              _EnrollmentTile(
                                e: e,
                                onAction: (a) => _enrollmentMenu(
                                    e, a, paidEnrollments.contains(e['id'])),
                              ),
                          ],
                        ),
                ),
                if (totalSessions > 0)
                  SectionCard(
                    title: 'Présences',
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        for (final k in attendanceLabels.keys)
                          if (d.attendance[k] != null)
                            StatusChip(
                                '${attendanceLabels[k]} : ${d.attendance[k]}',
                                statusColor(k)),
                      ],
                    ),
                  ),
                SectionCard(
                  title: 'Paiements',
                  child: d.payments.isEmpty
                      ? const Padding(
                          padding: EdgeInsets.symmetric(vertical: 8),
                          child: Text('Aucun paiement.',
                              style: TextStyle(color: BtlColors.grey)),
                        )
                      : Column(
                          children: [
                            for (final p in d.payments)
                              ListTile(
                                contentPadding: EdgeInsets.zero,
                                leading: const Icon(Icons.receipt_long,
                                    color: BtlColors.navy),
                                title: Text(money(p['amount']),
                                    style: const TextStyle(
                                        fontWeight: FontWeight.bold)),
                                subtitle: Text([
                                  'N° ${p['receipt_no']}',
                                  fmtDate(p['paid_at']),
                                  dig(p, 'enrollments.groups.name'),
                                  if (p['period'] != null)
                                    monthLabel(p['period'] as String?),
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

class _EnrollmentTile extends StatelessWidget {
  final Rec e;
  final ValueChanged<String> onAction;
  const _EnrollmentTile({required this.e, required this.onAction});

  @override
  Widget build(BuildContext context) {
    final monthly = e['payment_mode'] == 'monthly';
    return Container(
      margin: const EdgeInsets.only(bottom: 8, right: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        border: Border.all(color: BtlColors.navy.withValues(alpha: 0.12)),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(e['group_name']?.toString() ?? '',
                        style: const TextStyle(fontWeight: FontWeight.bold)),
                    Text(
                      '${e['course_name'] ?? ''} · '
                      '${monthly ? 'Mensuel' : 'Prix total'} · depuis le ${fmtDate(e['enrolled_at'])}',
                      style: const TextStyle(color: BtlColors.grey, fontSize: 12.5),
                    ),
                  ],
                ),
              ),
              StatusChip(enrollStatusLabels[e['status']] ?? '',
                  statusColor(e['status'] as String?)),
              PopupMenuButton<String>(
                onSelected: onAction,
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'pay', child: Text('Encaisser')),
                  PopupMenuItem(value: 'edit', child: Text('Modifier')),
                  PopupMenuItem(value: 'delete', child: Text('Supprimer')),
                ],
              ),
            ],
          ),
          const SizedBox(height: 8),
          MoneySummary(
              due: e['amount_due'], paid: e['amount_paid'], balance: e['balance']),
          if (monthly)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text('${toNum(e['months_due']).toInt()} mois dû(s) à ce jour',
                  style: const TextStyle(color: BtlColors.grey, fontSize: 12)),
            ),
        ],
      ),
    );
  }
}
