import 'package:flutter/material.dart';

import '../services/db.dart';
import '../services/format.dart';
import '../services/receipt.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'enrollment_form.dart';
import 'payment_form.dart';
import 'student_detail_screen.dart';

class PaymentsScreen extends StatefulWidget {
  const PaymentsScreen({super.key});

  @override
  State<PaymentsScreen> createState() => _PaymentsScreenState();
}

class _PaymentsScreenState extends State<PaymentsScreen> {
  int _version = 0;

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Paiements'),
          bottom: const TabBar(
            labelColor: Colors.white,
            unselectedLabelColor: Colors.white70,
            indicatorColor: BtlColors.red,
            tabs: [Tab(text: 'Encaissements'), Tab(text: 'Impayés')],
          ),
        ),
        floatingActionButton: Builder(
          builder: (context) => FloatingActionButton.extended(
            onPressed: () => _newPayment(context),
            icon: const Icon(Icons.add),
            label: const Text('Encaisser'),
          ),
        ),
        body: TabBarView(children: [
          _IncomeTab(key: ValueKey('income$_version')),
          _UnpaidTab(key: ValueKey('unpaid$_version')),
        ]),
      ),
    );
  }

  Future<void> _newPayment(BuildContext context) async {
    final s = await showDialog<Rec>(
        context: context, builder: (_) => const StudentPickerDialog());
    if (s == null || !context.mounted) return;
    final ok = await Navigator.push<bool>(
        context,
        pageRoute(
            builder: (_) => PaymentFormScreen(studentId: s['id'] as String)));
    if (ok == true && mounted) setState(() => _version++);
  }
}

// ---------------------------------------------------------------------------
//  Encaissements du mois
// ---------------------------------------------------------------------------

class _IncomeTab extends StatefulWidget {
  const _IncomeTab({super.key});

  @override
  State<_IncomeTab> createState() => _IncomeTabState();
}

class _IncomeTabState extends State<_IncomeTab> {
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month, 1);
  late Future<List<Rec>> _future = _load();

  Future<List<Rec>> _load() async {
    final start = isoDate(_month);
    final end = isoDate(DateTime(_month.year, _month.month + 1, 1));
    return await db
        .from('payments')
        .select('*, students!student_id(full_name), '
            'enrollments!enrollment_id(groups!group_id(name))')
        .gte('paid_at', start)
        .lt('paid_at', end)
        .order('paid_at', ascending: false)
        .order('receipt_no', ascending: false);
  }

  void _reload() => setState(() => _future = _load());

  void _shift(int months) {
    _month = DateTime(_month.year, _month.month + months, 1);
    _reload();
  }

  Future<void> _actions(Rec p) async {
    final action = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              title: Text(
                  '${dig(p, 'students.full_name') ?? ''} — ${money(p['amount'])}',
                  style: const TextStyle(fontWeight: FontWeight.bold)),
              subtitle: Text('Reçu N° ${p['receipt_no']}'),
            ),
            ListTile(
              leading: const Icon(Icons.print),
              title: const Text('Imprimer le reçu'),
              onTap: () => Navigator.pop(ctx, 'print'),
            ),
            ListTile(
              leading: const Icon(Icons.person),
              title: const Text('Voir l\'élève'),
              onTap: () => Navigator.pop(ctx, 'student'),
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
    switch (action) {
      case 'print':
        try {
          await printReceipt(p['id'] as String);
        } catch (e) {
          if (mounted) toast(context, errorText(e), error: true);
        }
        break;
      case 'student':
        await Navigator.push(
            context,
            pageRoute(
                builder: (_) =>
                    StudentDetailScreen(studentId: p['student_id'] as String)));
        _reload();
        break;
      case 'delete':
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
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final period = isoDate(_month).substring(0, 7);
    return Column(
      children: [
        Container(
          color: Colors.white,
          child: Row(
            children: [
              IconButton(
                  icon: const Icon(Icons.chevron_left),
                  onPressed: () => _shift(-1)),
              Expanded(
                child: Text(monthLabel(period),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                        fontWeight: FontWeight.bold, fontSize: 16)),
              ),
              IconButton(
                  icon: const Icon(Icons.chevron_right),
                  onPressed: () => _shift(1)),
            ],
          ),
        ),
        Expanded(
          child: AsyncBody<List<Rec>>(
            future: _future,
            onRetry: _reload,
            builder: (rows) {
              final total = rows.fold<num>(0, (a, p) => a + toNum(p['amount']));
              final byMethod = <String, num>{};
              for (final p in rows) {
                final m = p['method'] as String? ?? 'autre';
                byMethod[m] = (byMethod[m] ?? 0) + toNum(p['amount']);
              }
              return RefreshIndicator(
                onRefresh: () async => _reload(),
                child: ListView(
                  padding: const EdgeInsets.only(bottom: 96),
                  children: [
                    Container(
                      margin: const EdgeInsets.all(12),
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: BtlColors.navy,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('Total encaissé',
                              style: TextStyle(color: Colors.white70)),
                          FittedBox(
                            child: Text(money(total),
                                style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 28,
                                    fontWeight: FontWeight.w900)),
                          ),
                          Text(
                            '${rows.length} paiement(s)'
                            '${byMethod.isEmpty ? '' : ' · '}'
                            '${byMethod.entries.map((e) => '${methodLabels[e.key] ?? e.key} ${money(e.value)}').join(' · ')}',
                            style: const TextStyle(
                                color: Colors.white70, fontSize: 12.5),
                          ),
                        ],
                      ),
                    ),
                    if (rows.isEmpty)
                      const EmptyView(
                          icon: Icons.receipt_long,
                          text: 'Aucun paiement ce mois-ci.'),
                    for (final p in rows)
                      ListTile(
                        tileColor: Colors.white,
                        leading: Avatar(dig(p, 'students.full_name') as String?,
                            color: BtlColors.green),
                        title: Text(dig(p, 'students.full_name')?.toString() ?? ''),
                        subtitle: Text([
                          fmtDate(p['paid_at']),
                          dig(p, 'enrollments.groups.name'),
                          'N° ${p['receipt_no']}',
                        ].where((x) => x != null).join(' · ')),
                        trailing: Text(money(p['amount']),
                            style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                color: BtlColors.green)),
                        onTap: () => _actions(p),
                      ),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
//  Impayés
// ---------------------------------------------------------------------------

class _UnpaidTab extends StatefulWidget {
  const _UnpaidTab({super.key});

  @override
  State<_UnpaidTab> createState() => _UnpaidTabState();
}

class _UnpaidTabState extends State<_UnpaidTab> {
  late Future<List<Rec>> _future = _load();

  Future<List<Rec>> _load() async {
    return await db
        .from('v_enrollments')
        .select()
        .eq('status', 'active')
        .gt('balance', 0)
        .order('balance', ascending: false)
        .limit(1000);
  }

  void _reload() => setState(() => _future = _load());

  @override
  Widget build(BuildContext context) {
    return AsyncBody<List<Rec>>(
      future: _future,
      onRetry: _reload,
      builder: (rows) {
        final total = rows.fold<num>(0, (a, r) => a + toNum(r['balance']));
        final students = rows.map((r) => r['student_id']).toSet().length;
        return RefreshIndicator(
          onRefresh: () async => _reload(),
          child: ListView(
            padding: const EdgeInsets.only(bottom: 96),
            children: [
              Container(
                margin: const EdgeInsets.all(12),
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.red.shade700,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Total des impayés',
                        style: TextStyle(color: Colors.white70)),
                    FittedBox(
                      child: Text(money(total),
                          style: const TextStyle(
                              color: Colors.white,
                              fontSize: 28,
                              fontWeight: FontWeight.w900)),
                    ),
                    Text('$students élève(s) · ${rows.length} inscription(s)',
                        style: const TextStyle(color: Colors.white70)),
                  ],
                ),
              ),
              if (rows.isEmpty)
                const EmptyView(
                    icon: Icons.verified, text: 'Aucun impayé. Bravo !'),
              for (final r in rows)
                ListTile(
                  tileColor: Colors.white,
                  leading: Avatar(r['student_name'] as String?,
                      color: Colors.red.shade700),
                  title: Text(r['student_name']?.toString() ?? ''),
                  subtitle: Text([
                    r['group_name'],
                    r['payment_mode'] == 'monthly'
                        ? '${toNum(r['months_due']).toInt()} mois dû(s)'
                        : 'Prix total',
                    'payé ${money(r['amount_paid'])}',
                  ].where((x) => x != null).join(' · ')),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(money(r['balance']),
                          style: TextStyle(
                              color: Colors.red.shade700,
                              fontWeight: FontWeight.bold)),
                      IconButton(
                        tooltip: 'WhatsApp',
                        icon: const Icon(Icons.chat, color: BtlColors.green),
                        onPressed: () => openWhatsApp(
                            context, r['student_phone'] as String?),
                      ),
                    ],
                  ),
                  onTap: () async {
                    await Navigator.push(
                        context,
                        pageRoute(
                            builder: (_) => PaymentFormScreen(
                                studentId: r['student_id'] as String,
                                enrollmentId: r['id'] as String)));
                    _reload();
                  },
                ),
            ],
          ),
        );
      },
    );
  }
}
