import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../config.dart';
import 'db.dart';
import 'format.dart';

const _navy = PdfColor.fromInt(0xFF0B0246);
const _red = PdfColor.fromInt(0xFFFE330A);
const _grey = PdfColor.fromInt(0xFF6B6880);
const _light = PdfColor.fromInt(0xFFF1F0F7);

/// Charge le paiement et ouvre l'écran d'impression du reçu.
Future<void> printReceipt(String paymentId) async {
  final p = await db
      .from('payments')
      .select('*, students!student_id(full_name, phone)')
      .eq('id', paymentId)
      .single();
  final e = await db
      .from('v_enrollments')
      .select()
      .eq('id', p['enrollment_id'] as String)
      .single();
  final bytes = await buildReceiptPdf(p, e);
  await Printing.layoutPdf(
    name: 'Recu_BTL_${p['receipt_no']}',
    format: PdfPageFormat.a5,
    onLayout: (_) async => bytes,
  );
}

Future<Uint8List> buildReceiptPdf(Rec p, Rec e) async {
  final regular = pw.Font.ttf(
      await rootBundle.load('assets/fonts/LiberationSans-Regular.ttf'));
  final bold =
      pw.Font.ttf(await rootBundle.load('assets/fonts/LiberationSans-Bold.ttf'));
  final logo = pw.MemoryImage(
      (await rootBundle.load('assets/images/logo.png')).buffer.asUint8List());

  final amount = toNum(p['amount']);
  final words = numberToFrench(amount.round());
  final period = p['period'] as String?;

  final doc = pw.Document(
    title: 'Reçu ${p['receipt_no']}',
    author: AppConfig.schoolName,
    theme: pw.ThemeData.withFont(base: regular, bold: bold),
  );

  pw.Widget row(String label, String? value) {
    if (value == null || value.trim().isEmpty) return pw.SizedBox();
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 3),
      child: pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.SizedBox(
            width: 105,
            child: pw.Text(label,
                style: const pw.TextStyle(color: _grey, fontSize: 10)),
          ),
          pw.Expanded(
            child: pw.Text(value,
                style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 10.5)),
          ),
        ],
      ),
    );
  }

  pw.Widget summaryCell(String label, String value, PdfColor color) =>
      pw.Expanded(
        child: pw.Column(children: [
          pw.Text(label, style: const pw.TextStyle(color: _grey, fontSize: 9)),
          pw.SizedBox(height: 2),
          pw.Text(value,
              style: pw.TextStyle(
                  color: color, fontWeight: pw.FontWeight.bold, fontSize: 11)),
        ]),
      );

  doc.addPage(
    pw.Page(
      pageFormat: PdfPageFormat.a5,
      margin: const pw.EdgeInsets.all(28),
      build: (context) => pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: [
          // En-tête
          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Image(logo, width: 58, height: 58),
              pw.SizedBox(width: 10),
              pw.Expanded(
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(AppConfig.schoolName,
                        style: pw.TextStyle(
                            fontWeight: pw.FontWeight.bold,
                            fontSize: 14,
                            color: _navy)),
                    pw.Text(AppConfig.schoolSlogan,
                        style: const pw.TextStyle(color: _red, fontSize: 9)),
                    pw.SizedBox(height: 4),
                    pw.Text(AppConfig.schoolAddress,
                        style: const pw.TextStyle(color: _grey, fontSize: 8.5)),
                    pw.Text('Tél. ${AppConfig.schoolPhone}',
                        style: const pw.TextStyle(color: _grey, fontSize: 8.5)),
                  ],
                ),
              ),
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.end,
                children: [
                  pw.Text('REÇU',
                      style: pw.TextStyle(
                          fontWeight: pw.FontWeight.bold,
                          fontSize: 18,
                          color: _navy)),
                  pw.Text('N° ${p['receipt_no']}',
                      style: pw.TextStyle(
                          fontWeight: pw.FontWeight.bold,
                          fontSize: 11,
                          color: _red)),
                  pw.SizedBox(height: 2),
                  pw.Text(fmtDate(p['paid_at']),
                      style: const pw.TextStyle(fontSize: 9, color: _grey)),
                ],
              ),
            ],
          ),
          pw.SizedBox(height: 10),
          pw.Container(height: 2.5, color: _red),
          pw.SizedBox(height: 12),

          // Détails
          row('Élève', dig(p, 'students.full_name')?.toString()),
          row('Téléphone', dig(p, 'students.phone')?.toString()),
          row('Formation', e['course_name']?.toString()),
          row('Groupe', e['group_name']?.toString()),
          row('Période', period == null ? null : monthLabel(period)),
          row('Mode de paiement', methodLabels[p['method']] ?? p['method']?.toString()),
          row('Remarque', p['note']?.toString()),
          pw.SizedBox(height: 12),

          // Montant
          pw.Container(
            padding: const pw.EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: pw.BoxDecoration(
              color: _navy,
              borderRadius: pw.BorderRadius.circular(8),
            ),
            child: pw.Row(
              children: [
                pw.Text('Montant reçu',
                    style: const pw.TextStyle(color: PdfColors.white, fontSize: 11)),
                pw.Spacer(),
                pw.Text(money(amount),
                    style: pw.TextStyle(
                        color: PdfColors.white,
                        fontWeight: pw.FontWeight.bold,
                        fontSize: 18)),
              ],
            ),
          ),
          pw.SizedBox(height: 6),
          pw.Text(
            'Arrêté le présent reçu à la somme de : '
            '${words[0].toUpperCase()}${words.substring(1)} dinars algériens.',
            style: pw.TextStyle(fontSize: 9, fontStyle: pw.FontStyle.normal),
          ),
          pw.SizedBox(height: 12),

          // Situation de l'inscription
          pw.Container(
            padding: const pw.EdgeInsets.symmetric(vertical: 8, horizontal: 6),
            decoration: pw.BoxDecoration(
                color: _light, borderRadius: pw.BorderRadius.circular(8)),
            child: pw.Row(children: [
              summaryCell('Total dû', money(e['amount_due']), _navy),
              summaryCell('Total payé', money(e['amount_paid']),
                  const PdfColor.fromInt(0xFF1B8A4B)),
              summaryCell(
                  'Reste à payer',
                  money(e['balance']),
                  toNum(e['balance']) > 0
                      ? const PdfColor.fromInt(0xFFC62828)
                      : const PdfColor.fromInt(0xFF1B8A4B)),
            ]),
          ),
          pw.SizedBox(height: 4),
          pw.Text('Situation au ${fmtDate(DateTime.now())}.',
              style: const pw.TextStyle(fontSize: 8, color: _grey)),

          pw.Spacer(),

          // Signatures
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Column(children: [
                pw.Text('Signature de l\'élève',
                    style: const pw.TextStyle(fontSize: 9, color: _grey)),
                pw.SizedBox(height: 40),
              ]),
              pw.Column(children: [
                pw.Text('Cachet et signature',
                    style: const pw.TextStyle(fontSize: 9, color: _grey)),
                pw.SizedBox(height: 40),
              ]),
            ],
          ),
          pw.Divider(color: _light),
          pw.Center(
            child: pw.Text(
                'Merci de votre confiance — ${AppConfig.schoolSlogan}',
                style: const pw.TextStyle(fontSize: 8.5, color: _grey)),
          ),
        ],
      ),
    ),
  );
  return doc.save();
}
