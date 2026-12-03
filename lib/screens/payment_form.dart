import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../services/db.dart';
import '../services/format.dart';
import '../services/receipt.dart';
import '../theme.dart';
import '../widgets/common.dart';

/// Encaisser un paiement pour un élève. Renvoie true si enregistré.
class PaymentFormScreen extends StatefulWidget {
  final String studentId;
  final String? enrollmentId;
  const PaymentFormScreen(
      {super.key, required this.studentId, this.enrollmentId});

  @override
  State<PaymentFormScreen> createState() => _PaymentFormScreenState();
}

class _PaymentFormScreenState extends State<PaymentFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _amount = TextEditingController();
  final _note = TextEditingController();
  late Future<List<Rec>> _future;
  List<Rec> _enrollments = [];
  String? _enrollmentId;
  String _method = 'cash';
  String _paidAt = isoDate(DateTime.now());
  String? _period = currentPeriod();
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<List<Rec>> _load() async {
    final rows = await db
        .from('v_enrollments')
        .select()
        .eq('student_id', widget.studentId)
        .order('status')
        .order('enrolled_at', ascending: false);
    _enrollments = rows;
    final initial = widget.enrollmentId ??
        (rows.isNotEmpty
            ? (rows.firstWhere((r) => r['status'] == 'active',
                orElse: () => rows.first))['id'] as String
            : null);
    if (initial != null) _select(initial, rebuild: false);
    return rows;
  }

  Rec? get _current {
    for (final e in _enrollments) {
      if (e['id'] == _enrollmentId) return e;
    }
    return null;
  }

  void _select(String id, {bool rebuild = true}) {
    _enrollmentId = id;
    final e = _current;
    if (e != null) {
      num suggested;
      if (e['payment_mode'] == 'monthly') {
        suggested = toNum(e['agreed_price']) > 0
            ? toNum(e['agreed_price'])
            : toNum(e['monthly_fee']);
        _period = currentPeriod();
      } else {
        final total = toNum(e['agreed_price']) > 0
            ? toNum(e['agreed_price'])
            : toNum(e['full_price']);
        final parts = toNum(e['installments']).toInt().clamp(1, 24);
        suggested = (total / parts).ceil();
        _period = null;
      }
      final balance = toNum(e['balance']);
      if (balance > 0 && balance < suggested) suggested = balance;
      _amount.text = suggested > 0 ? suggested.round().toString() : '';
    }
    if (rebuild) setState(() {});
  }

  /// 6 mois avant et 6 mois après le mois en cours.
  Map<String, String> get _periods {
    final now = DateTime.now();
    final fmt = DateFormat('yyyy-MM');
    final map = <String, String>{};
    for (var i = -6; i <= 6; i++) {
      final p = fmt.format(DateTime(now.year, now.month + i, 1));
      map[p] = monthLabel(p);
    }
    if (_period != null && !map.containsKey(_period)) {
      map[_period!] = monthLabel(_period);
    }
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
    final e = _current;
    setState(() => _saving = true);
    try {
      final row = await saveRow('payments', {
        'student_id': widget.studentId,
        'enrollment_id': _enrollmentId,
        'amount': amount,
        'paid_at': _paidAt,
        'method': _method,
        'period': e?['payment_mode'] == 'monthly' ? _period : null,
        'note': _note.text.trim(),
      });
      if (!mounted) return;
      final doPrint = await confirmDialog(
        context,
        'Paiement enregistré : reçu N° ${row['receipt_no']}.\n'
        'Voulez-vous imprimer le reçu ?',
        action: 'Imprimer',
        danger: false,
      );
      if (doPrint) {
        try {
          await printReceipt(row['id'] as String);
        } catch (err) {
          if (mounted) toast(context, errorText(err), error: true);
        }
      }
      if (mounted) Navigator.pop(context, true);
    } catch (err) {
      if (mounted) toast(context, errorText(err), error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Encaisser un paiement')),
      bottomNavigationBar:
          SaveBar(saving: _saving, onPressed: _save, label: 'Encaisser'),
      body: AsyncBody<List<Rec>>(
        future: _future,
        onRetry: () => setState(() => _future = _load()),
        builder: (rows) {
          if (rows.isEmpty) {
            return const EmptyView(
              icon: Icons.school_outlined,
              text: 'Cet élève n\'est inscrit dans aucun groupe.\n'
                  'Inscrivez-le d\'abord dans un groupe.',
            );
          }
          final e = _current;
          return Form(
            key: _formKey,
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                SelectInput<String>(
                  label: 'Inscription',
                  required: true,
                  value: _enrollmentId,
                  items: {
                    for (final r in rows)
                      r['id'] as String:
                          '${r['group_name']} — ${r['course_name']}'
                              '${r['status'] == 'active' ? '' : ' (${enrollStatusLabels[r['status']] ?? r['status']})'}'
                  },
                  onChanged: (v) {
                    if (v != null) _select(v);
                  },
                ),
                if (e != null)
                  Card(
                    color: Colors.white,
                    elevation: 0,
                    margin: const EdgeInsets.only(bottom: 16),
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        children: [
                          Text(
                            e['payment_mode'] == 'monthly'
                                ? 'Mensuel · ${toNum(e['months_due']).toInt()} mois dû(s) à ce jour'
                                : 'Prix total · ${toNum(e['installments']).toInt()} tranche(s)',
                            style: const TextStyle(color: BtlColors.grey),
                          ),
                          const SizedBox(height: 8),
                          MoneySummary(
                              due: e['amount_due'],
                              paid: e['amount_paid'],
                              balance: e['balance']),
                        ],
                      ),
                    ),
                  ),
                TextFormField(
                  controller: _amount,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  style: const TextStyle(
                      fontSize: 22, fontWeight: FontWeight.bold),
                  decoration: const InputDecoration(
                      labelText: 'Montant *', suffixText: 'DA'),
                  validator: (v) => numberValidator(v, required: true),
                ),
                const SizedBox(height: 12),
                if (e?['payment_mode'] == 'monthly')
                  SelectInput<String>(
                    label: 'Mois payé',
                    value: _period,
                    items: _periods,
                    onChanged: (v) => setState(() => _period = v),
                  ),
                SelectInput<String>(
                  label: 'Mode de paiement',
                  value: _method,
                  items: methodLabels,
                  onChanged: (v) => setState(() => _method = v ?? 'cash'),
                ),
                DateInput(
                  label: 'Date du paiement',
                  value: _paidAt,
                  clearable: false,
                  onChanged: (v) => setState(() => _paidAt = v ?? _paidAt),
                ),
                TextInput(_note, 'Remarque'),
              ],
            ),
          );
        },
      ),
    );
  }
}
