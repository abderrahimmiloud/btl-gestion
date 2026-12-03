import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../services/db.dart';
import '../services/format.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'group_detail_screen.dart';
import 'leads_screen.dart';

class DashboardData {
  final Rec stats;
  final List<Rec> income;
  final List<Rec> today;
  DashboardData(this.stats, this.income, this.today);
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
    final stats = await db.rpc('dashboard_stats');
    final income = await db.rpc('income_by_month', params: {'months': 6});
    final today = await db
        .from('schedules')
        .select('start_time, end_time, '
            'groups!inner(id, name, status, '
            'courses!course_id(name), teachers!teacher_id(full_name), rooms!room_id(name))')
        .eq('weekday', DateTime.now().weekday)
        .eq('groups.status', 'active')
        .order('start_time');
    return DashboardData(
      Map<String, dynamic>.from(stats as Map),
      (income as List).map((e) => Map<String, dynamic>.from(e as Map)).toList(),
      today,
    );
  }

  Future<void> _reload() async {
    setState(() => _future = _load());
    await _future.catchError((_) => DashboardData({}, [], []));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            ClipOval(
                child: Image.asset('assets/images/logo.png',
                    width: 32, height: 32)),
            const SizedBox(width: 10),
            const Text('BTL Gestion'),
          ],
        ),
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
                      color: BtlColors.navy),
                ),
              ),
              _statsGrid(d.stats),
              _incomeChart(d.income),
              _todaySessions(d.today),
            ],
          ),
        ),
      ),
    );
  }

  String _shortMonth(String? period) {
    final d = DateTime.tryParse('${period ?? ''}-01');
    if (d == null) return '';
    final s = DateFormat('MMM', 'fr_FR').format(d);
    return s[0].toUpperCase() + s.substring(1);
  }

  String _capitalize(String s) =>
      s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

  Widget _statsGrid(Rec s) {
    final cards = [
      _StatCard(
        icon: Icons.payments,
        label: 'Encaissé ce mois',
        value: money(s['income_month']),
        sub: 'Aujourd\'hui : ${money(s['income_today'])}',
        color: BtlColors.green,
        onTap: () => widget.onNavigate(3),
      ),
      _StatCard(
        icon: Icons.warning_amber_rounded,
        label: 'Impayés',
        value: money(s['unpaid_total']),
        sub: '${toNum(s['unpaid_students']).toInt()} élève(s)',
        color: Colors.red.shade700,
        onTap: () => widget.onNavigate(3),
      ),
      _StatCard(
        icon: Icons.people,
        label: 'Élèves actifs',
        value: '${toNum(s['active_students']).toInt()}',
        sub: '+${toNum(s['new_students_month']).toInt()} ce mois',
        color: BtlColors.navy,
        onTap: () => widget.onNavigate(1),
      ),
      _StatCard(
        icon: Icons.groups,
        label: 'Groupes en cours',
        value: '${toNum(s['active_groups']).toInt()}',
        sub: '${toNum(s['teachers']).toInt()} enseignant(s)',
        color: BtlColors.navy,
        onTap: () => widget.onNavigate(2),
      ),
      _StatCard(
        icon: Icons.person_add_alt_1,
        label: 'Nouveaux prospects',
        value: '${toNum(s['new_leads']).toInt()}',
        sub: 'À contacter',
        color: BtlColors.red,
        onTap: () => Navigator.push(context,
            pageRoute(builder: (_) => const LeadsScreen())),
      ),
    ];
    return LayoutBuilder(builder: (context, c) {
      final cols = c.maxWidth > 1100 ? 5 : (c.maxWidth > 700 ? 3 : 2);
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

  Widget _incomeChart(List<Rec> income) {
    final max = income.fold<num>(0, (m, r) => toNum(r['total']) > m ? toNum(r['total']) : m);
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
                              fontSize: 11, color: BtlColors.grey),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Container(
                        height: max == 0
                            ? 4
                            : 4 + 106 * (toNum(r['total']) / max).toDouble(),
                        decoration: BoxDecoration(
                          color: r == income.last
                              ? BtlColors.red
                              : BtlColors.navy.withValues(alpha: 0.75),
                          borderRadius: BorderRadius.circular(6),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        _shortMonth(r['period']?.toString()),
                        style: const TextStyle(fontSize: 12),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _todaySessions(List<Rec> today) {
    return SectionCard(
      title: 'Séances d\'aujourd\'hui',
      child: today.isEmpty
          ? const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Text('Aucune séance prévue aujourd\'hui.',
                  style: TextStyle(color: BtlColors.grey)),
            )
          : Column(
              children: [
                for (final s in today)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 6),
                      decoration: BoxDecoration(
                        color: BtlColors.navy.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        '${fmtTime(s['start_time'])}\n${fmtTime(s['end_time'])}',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: BtlColors.navy),
                      ),
                    ),
                    title: Text(dig(s, 'groups.name')?.toString() ?? ''),
                    subtitle: Text([
                      dig(s, 'groups.courses.name'),
                      dig(s, 'groups.teachers.full_name'),
                      dig(s, 'groups.rooms.name'),
                    ].where((x) => x != null).join(' · ')),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () {
                      final id = dig(s, 'groups.id')?.toString();
                      if (id == null) return;
                      Navigator.push(
                        context,
                        pageRoute(
                            builder: (_) => GroupDetailScreen(groupId: id)),
                      ).then((_) => _reload());
                    },
                  ),
              ],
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
                  style: const TextStyle(color: BtlColors.grey, fontSize: 12.5)),
              const SizedBox(height: 2),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(value,
                    style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        color: color)),
              ),
              const SizedBox(height: 2),
              Text(sub,
                  style: const TextStyle(fontSize: 12, color: BtlColors.grey)),
            ],
          ),
        ),
      ),
    );
  }
}
