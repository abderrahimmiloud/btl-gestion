import 'package:flutter/material.dart';

import '../services/db.dart';
import '../services/format.dart';
import '../services/receipt.dart';
import '../theme.dart';
import '../widgets/common.dart';

/// Encaisser un paiement sur un dossier. Renvoie true si enregistré.
class PaymentFormScreen extends StatefulWidget {
  /// Ligne de v_ag_dossiers
  final Rec dossier;
  const PaymentFormScreen({super.key, required this.dossier});

  @override
  State<PaymentFormScreen> createState() => _PaymentFormScreenState();
}

class _PaymentFormScreenState extends State<PaymentFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _amount = TextEditingController();
  final _note = TextEditingController();
  String _method = 'cash';
  String _paidAt = isoDate(DateTime.now());
  String? _stageId;
  bool _saving = false;
  late final Future<List<Rec>> _stages;

  Rec get d => widget.dossier;
  bool get _stagesMode => d['payment_mode'] == 'stages';

  @override
  void initState() {
    super.initState();
    _stages = db
        .from('ag_dossier_stages')
        .select()
        .eq('dossier_id', d['id'] as String)
        .order('position');
    _amount.text = _suggested(null).round().toString();
    if (_amount.text == '0') _amount.text = '';
  }

  num _suggested(Rec? stage) {
    final balance = toNum(d['balance']);
    num s;
    if (_stagesMode) {
      s = stage != null ? toNum(stage['amount']) : toNum(d['balance_now']);
    } else {
      final parts = toNum(d['installments']).toInt().clamp(1, 24);
      s = (toNum(d['total']) / parts).ceil();
    }
    if (balance > 0 && s > balance) s = balance;
    return s < 0 ? 0 : s;
  }

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final amount = num.tryParse(
        _amount.text.trim().replaceAll(' ', '').replaceAll(',', '.'));
    if (amount == null || amount <= 0) {
      toast(context, 'Montant invalide', error: true);
      return;
    }
    setState(() => _saving = true);
    try {
      final row = await saveRow('ag_payments', {
        'dossier_id': d['id'],
        'client_id': d['client_id'],
        'stage_id': _stageId,
        'amount': amount,
        'paid_at': _paidAt,
        'method': _method,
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
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text('${d['client_name']} — ${d['title']}',
                style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                    color: AppColors.navy)),
            const SizedBox(height: 10),
            Card(
              color: Colors.white,
              elevation: 0,
              margin: const EdgeInsets.only(bottom: 16),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  children: [
                    Text(paymentModeLabels[d['payment_mode']] ?? '',
                        style: const TextStyle(color: AppColors.grey)),
                    const SizedBox(height: 8),
                    MoneySummary(
                        due: d['total'], paid: d['paid'], balance: d['balance']),
                    if (_stagesMode) ...[
                      const SizedBox(height: 6),
                      Text('Reste exigible (étapes terminées) : ${money(d['balance_now'])}',
                          style: const TextStyle(
                              color: AppColors.grey, fontSize: 12.5)),
                    ],
                  ],
                ),
              ),
            ),
            if (_stagesMode)
              FutureBuilder<List<Rec>>(
                future: _stages,
                builder: (context, snap) {
                  final stages = snap.data ?? const <Rec>[];
                  return SelectInput<String>(
                    label: 'Étape payée (facultatif)',
                    value: _stageId,
                    allowEmpty: true,
                    items: {
                      for (final s in stages)
                        s['id'] as String:
                            '${s['name']}${toNum(s['amount']) > 0 ? ' — ${money(s['amount'])}' : ''}'
                    },
                    onChanged: (v) => setState(() {
                      _stageId = v;
                      Rec? st;
                      for (final s in stages) {
                        if (s['id'] == v) st = s;
                      }
                      final sug = _suggested(st);
                      if (sug > 0) _amount.text = sug.round().toString();
                    }),
                  );
                },
              ),
            TextFormField(
              controller: _amount,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
              decoration:
                  const InputDecoration(labelText: 'Montant *', suffixText: 'DA'),
              validator: (v) => numberValidator(v, required: true),
            ),
            const SizedBox(height: 12),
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
      ),
    );
  }
}
