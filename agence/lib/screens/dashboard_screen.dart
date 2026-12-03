import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../services/db.dart';
import '../services/format.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'appointments_screen.dart';
import 'dossier_detail_screen.dart';
import 'leads_screen.dart';

class DashboardData {
  final Rec stats;
  final List<Rec> income;
  final List<Rec> appointments;
  DashboardData(this.stats, this.income, this.appointments);
}

class DashboardScreen extends StatefulWidget {
  final ValueChanged<int> onNavigate;
  const DashboardScreen({super.key, required this.onNavigate});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  late Future<DashboardData> _future = _load();

  Future<DashboardData> _load() async {
    final stats = await db.rpc('ag_dashboard_stats');
    final income = await db.rpc('ag_income_by_month', params: {'months': 6});
    final since = DateTime.now().subtract(const Duration(hours: 12));
    final appts = await db
        .from('ag_appointments')
        .select('*, ag_dossiers!dossier_id(id, title, country, '
            'ag_clients!client_id(full_name))')
        .eq('done', false)
        .gte('starts_at', since.toUtc().toIso8601String())
        .order('starts_at')
        .limit(8);
    return DashboardData(
      Map<String, dynamic>.from(stats as Map),
      (income as List).map((e) => Map<String, dynamic>.from(e as Map)).toList(),
      appts,
    );
  }

  Future<void> _reload() async {
    setState(() => _future = _load());
    await _future.catchError((_) => DashboardData({}, [], []));
  }

  String _capitalize(String s) =>
      s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

  String _shortMonth(String? period) {
    final d = DateTime.tryParse('${period ?? ''}-01');
    if (d == null) return '';
    final s = DateFormat('MMM', 'fr_FR').format(d);
    return s[0].toUpperCase() + s.substring(1);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Born To Leave — Gestion'),
        actions: [
          IconButton(icon: const Icon(Icons.refresh), onPressed: _reload),
        ],
      ),
      body: AsyncBody<DashboardData>(
        future: _future,
        onRetry: _reload,
        builder: (d) => RefreshIndicator(
          onRefresh: _reload,
          child: ListView(
            padding: const EdgeInsets.only(bottom: 24),
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                child: Text(
                  _capitalize(fmtDateLong(DateTime.now())),
                  style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: AppColors.navy),
                ),
              ),
              _statsGrid(d.stats),
              _countries(d.stats['by_country']),
              _appointments(d.appointments),
              _incomeChart(d.income),
            ],
          ),
        ),
      ),
    );
  }

  Widget _statsGrid(Rec s) {
    final cards = [
      _StatCard(
        icon: Icons.folder_open,
        label: 'Dossiers en cours',
        value: '${toNum(s['open_dossiers']).toInt()}',
        sub: '${toNum(s['visa_ok']).toInt()} visa(s) obtenu(s)',
        color: AppColors.navy,
        onTap: () => widget.onNavigate(1),
      ),
      _StatCard(
        icon: Icons.payments,
        label: 'Encaissé ce mois',
        value: money(s['income_month']),
        sub: 'Aujourd\'hui : ${money(s['income_today'])}',
        color: AppColors.green,
        onTap: () => widget.onNavigate(3),
      ),
      _StatCard(
        icon: Icons.warning_amber_rounded,
        label: 'Reste à encaisser',
        value: money(s['unpaid_total']),
        sub: '${toNum(s['unpaid_dossiers']).toInt()} dossier(s)',
        color: Colors.red.shade700,
        onTap: () => widget.onNavigate(3),
      ),
      _StatCard(
        icon: Icons.description_outlined,
        label: 'Documents manquants',
        value: '${toNum(s['docs_missing']).toInt()}',
        sub: 'Dans les dossiers en cours',
        color: AppColors.orange,
        onTap: () => widget.onNavigate(1),
      ),
      _StatCard(
        icon: Icons.event,
        label: 'Rendez-vous (7 jours)',
        value: '${toNum(s['appointments_week']).toInt()}',
        sub: 'Visa, dépôts, entretiens…',
        color: AppColors.navy,
        onTap: () => Navigator.push(context,
            pageRoute(builder: (_) => const AppointmentsScreen())),
      ),
      _StatCard(
        icon: Icons.person_add_alt_1,
        label: 'Nouveaux prospects',
        value: '${toNum(s['new_leads']).toInt()}',
        sub: 'À contacter',
        color: AppColors.orange,
        onTap: () => Navigator.push(
            context, pageRoute(builder: (_) => const LeadsScreen())),
      ),
    ];
    return LayoutBuilder(builder: (context, c) {
      final cols = c.maxWidth > 1100 ? 6 : (c.maxWidth > 700 ? 3 : 2);
      final w = (c.maxWidth - 24 - (cols - 1) * 10) / cols;
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [for (final card in cards) SizedBox(width: w, child: card)],
        ),
      );
    });
  }

  Widget _countries(dynamic byCountry) {
    final list = (byCountry is List) ? byCountry : const [];
    if (list.isEmpty) return const SizedBox(height: 6);
    return SectionCard(
      title: 'Dossiers en cours par pays',
      child: Wrap(
        spacing: 8,
        runSpacing: 6,
        children: [
          for (final c in list)
            Chip(
              backgroundColor: AppColors.brand.withValues(alpha: 0.12),
              side: BorderSide.none,
              label: Text('${c['country']}  ${c['n']}',
                  style: const TextStyle(
                      color: AppColors.navy, fontWeight: FontWeight.w600)),
            ),
        ],
      ),
    );
  }

  Widget _appointments(List<Rec> appts) {
    return SectionCard(
      title: 'Prochains rendez-vous',
      action: TextButton(
        onPressed: () => Navigator.push(context,
                pageRoute(builder: (_) => const AppointmentsScreen()))
            .then((_) => _reload()),
        child: const Text('Tout voir'),
      ),
      child: appts.isEmpty
          ? const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Text('Aucun rendez-vous à venir.',
                  style: TextStyle(color: AppColors.grey)),
            )
          : Column(
              children: [
                for (final a in appts)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.event, color: AppColors.brand),
                    title: Text(
                        '${a['title']} — ${dig(a, 'ag_dossiers.ag_clients.full_name') ?? ''}'),
                    subtitle: Text([
                      fmtDateTime(a['starts_at']),
                      dig(a, 'ag_dossiers.country'),
                      a['place'],
                    ].where((x) => x != null).join(' · ')),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () {
                      final id = dig(a, 'ag_dossiers.id')?.toString();
                      if (id == null) return;
                      Navigator.push(
                        context,
                        pageRoute(
                            builder: (_) => DossierDetailScreen(dossierId: id)),
                      ).then((_) => _reload());
                    },
                  ),
              ],
            ),
    );
  }

  Widget _incomeChart(List<Rec> income) {
    final max = income.fold<num>(
        0, (m, r) => toNum(r['total']) > m ? toNum(r['total']) : m);
    return SectionCard(
      title: 'Encaissements (6 derniers mois)',
      child: SizedBox(
        height: 170,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            for (final r in income)
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      FittedBox(
                        child: Text(
                          toNum(r['total']) == 0
                              ? ''
                              : '${(toNum(r['total']) / 1000).toStringAsFixed(0)}k',
                          style: const TextStyle(
                              fontSize: 11, color: AppColors.grey),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Container(
                        height: max == 0
                            ? 4
                            : 4 + 106 * (toNum(r['total']) / max).toDouble(),
                        decoration: BoxDecoration(
                          color: r == income.last
                              ? AppColors.brand
                              : AppColors.navy.withValues(alpha: 0.75),
                          borderRadius: BorderRadius.circular(6),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(_shortMonth(r['period']?.toString()),
                          style: const TextStyle(fontSize: 12)),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final String sub;
  final Color color;
  final VoidCallback? onTap;
  const _StatCard(
      {required this.icon,
      required this.label,
      required this.value,
      required this.sub,
      required this.color,
      this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, color: color),
              const SizedBox(height: 8),
              Text(label,
                  style: const TextStyle(color: AppColors.grey, fontSize: 12.5)),
              const SizedBox(height: 2),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(value,
                    style: TextStyle(
                        fontSize: 20, fontWeight: FontWeight.w800, color: color)),
              ),
              const SizedBox(height: 2),
              Text(sub,
                  style: const TextStyle(fontSize: 12, color: AppColors.grey)),
            ],
          ),
        ),
      ),
    );
  }
}
