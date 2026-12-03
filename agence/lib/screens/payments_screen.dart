import 'package:flutter/material.dart';

import '../services/db.dart';
import '../services/format.dart';
import '../services/receipt.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'dossier_detail_screen.dart';
import 'payment_form.dart';

class PaymentsScreen extends StatelessWidget {
  const PaymentsScreen({super.key});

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
            indicatorColor: AppColors.brand,
            tabs: [Tab(text: 'Encaissements'), Tab(text: 'À encaisser')],
          ),
        ),
        body: const TabBarView(children: [_IncomeTab(), _UnpaidTab()]),
      ),
    );
  }
}

class _IncomeTab extends StatefulWidget {
  const _IncomeTab();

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
        .from('ag_payments')
        .select('*, ag_clients!client_id(full_name), '
            'ag_dossiers!dossier_id(title, country)')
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
                  '${dig(p, 'ag_clients.full_name') ?? ''} — ${money(p['amount'])}',
                  style: const TextStyle(fontWeight: FontWeight.bold)),
              subtitle: Text('Reçu N° ${p['receipt_no']}'),
            ),
            ListTile(
              leading: const Icon(Icons.print),
              title: const Text('Imprimer le reçu'),
              onTap: () => Navigator.pop(ctx, 'print'),
            ),
            ListTile(
              leading: const Icon(Icons.folder_open),
              title: const Text('Ouvrir le dossier'),
              onTap: () => Navigator.pop(ctx, 'dossier'),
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
    } else if (action == 'dossier') {
      await Navigator.push(
          context,
          pageRoute(
              builder: (_) =>
                  DossierDetailScreen(dossierId: p['dossier_id'] as String)));
      _reload();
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
              return RefreshIndicator(
                onRefresh: () async => _reload(),
                child: ListView(
                  padding: const EdgeInsets.only(bottom: 24),
                  children: [
                    Container(
                      margin: const EdgeInsets.all(12),
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: AppColors.navy,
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
                          Text('${rows.length} paiement(s)',
                              style: const TextStyle(color: Colors.white70)),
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
                        leading: Avatar(dig(p, 'ag_clients.full_name') as String?,
                            color: AppColors.green),
                        title: Text(dig(p, 'ag_clients.full_name')?.toString() ?? ''),
                        subtitle: Text([
                          fmtDate(p['paid_at']),
                          dig(p, 'ag_dossiers.title'),
                          'N° ${p['receipt_no']}',
                        ].where((x) => x != null).join(' · ')),
                        trailing: Text(money(p['amount']),
                            style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                color: AppColors.green)),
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

class _UnpaidTab extends StatefulWidget {
  const _UnpaidTab();

  @override
  State<_UnpaidTab> createState() => _UnpaidTabState();
}

class _UnpaidTabState extends State<_UnpaidTab> {
  late Future<List<Rec>> _future = _load();

  Future<List<Rec>> _load() async {
    return await db
        .from('v_ag_dossiers')
        .select()
        .neq('status', 'cancelled')
        .gt('balance', 0)
        .order('balance_now', ascending: false)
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
        final now = rows.fold<num>(0, (a, r) => a + toNum(r['balance_now']));
        return RefreshIndicator(
          onRefresh: () async => _reload(),
          child: ListView(
            padding: const EdgeInsets.only(bottom: 24),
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
                    const Text('Reste à encaisser (tous dossiers)',
                        style: TextStyle(color: Colors.white70)),
                    FittedBox(
                      child: Text(money(total),
                          style: const TextStyle(
                              color: Colors.white,
                              fontSize: 28,
                              fontWeight: FontWeight.w900)),
                    ),
                    Text('Exigible maintenant : ${money(now)} · ${rows.length} dossier(s)',
                        style: const TextStyle(color: Colors.white70)),
                  ],
                ),
              ),
              if (rows.isEmpty)
                const EmptyView(icon: Icons.verified, text: 'Tout est payé.'),
              for (final r in rows)
                ListTile(
                  tileColor: Colors.white,
                  leading: Avatar(r['client_name'] as String?,
                      color: Colors.red.shade700),
                  title: Text(r['client_name']?.toString() ?? ''),
                  subtitle: Text([
                    r['title'],
                    r['country'],
                    'payé ${money(r['paid'])} / ${money(r['total'])}',
                  ].where((x) => x != null).join(' · ')),
                  trailing: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(money(r['balance']),
                          style: TextStyle(
                              color: Colors.red.shade700,
                              fontWeight: FontWeight.bold)),
                      if (r['payment_mode'] == 'stages')
                        Text('exigible ${money(r['balance_now'])}',
                            style: const TextStyle(
                                fontSize: 11.5, color: AppColors.grey)),
                    ],
                  ),
                  onTap: () async {
                    await Navigator.push<bool>(context,
                        pageRoute(builder: (_) => PaymentFormScreen(dossier: r)));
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
