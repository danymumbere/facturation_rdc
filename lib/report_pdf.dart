import 'dart:typed_data';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'store.dart';

String _l(String s) => s.replaceAll('→', '->').replaceAll('≈', '~').replaceAll('’', "'").replaceAll('œ', 'oe');

Future<Uint8List> buildReportPdf(Store s) async {
  final now = DateTime.now();
  final billed = s.billedTotal, coll = s.collectedTotal, unpaid = s.unpaidTotal;
  final byU = s.unpaidByUtility();
  final methods = s.paymentsByMethod();
  final debtors = s.topDebtors(15);
  final months = s.monthlyStats(6);
  final style = const pw.TextStyle(fontSize: 10);
  final blue = PdfColor.fromInt(0xFF0B5FD6);

  pw.Widget h(String t) => pw.Padding(
      padding: const pw.EdgeInsets.only(top: 14, bottom: 6),
      child: pw.Text(_l(t), style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold, color: blue)));

  final doc = pw.Document();
  doc.addPage(pw.MultiPage(
    pageFormat: PdfPageFormat.a4,
    margin: const pw.EdgeInsets.all(32),
    footer: (c) => pw.Align(alignment: pw.Alignment.centerRight, child: pw.Text('Page ${c.pageNumber}/${c.pagesCount}', style: const pw.TextStyle(fontSize: 8))),
    build: (c) => [
      pw.Container(
          color: blue,
          padding: const pw.EdgeInsets.all(14),
          child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            pw.Text('RAPPORT DE RECOUVREMENT', style: pw.TextStyle(color: PdfColors.white, fontSize: 18, fontWeight: pw.FontWeight.bold)),
            pw.Text('REGIDESO / SNEL - edite le ${fdate(now)} par ${_l(s.user)}', style: const pw.TextStyle(color: PdfColors.white, fontSize: 10)),
          ])),
      h('Indicateurs cles'),
      pw.TableHelper.fromTextArray(
        headers: ['Abonnes actifs', 'Facture (FC)', 'Encaisse (FC)', 'Impaye (FC)', 'Taux de recouvrement'],
        data: [
          ['${s.activeSubs.length}', fmt(billed), fmt(coll), fmt(unpaid), '${fmt(s.recoveryRate, 1)} %']
        ],
        cellStyle: style,
        headerStyle: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold),
        headerDecoration: const pw.BoxDecoration(color: PdfColors.grey200),
      ),
      h('Facture et encaisse par mois'),
      pw.TableHelper.fromTextArray(
        headers: ['Mois', 'Facture (FC)', 'Encaisse (FC)'],
        data: months.map((m) => [m.label, fmt(m.billed), fmt(m.collected)]).toList(),
        cellStyle: style,
        headerStyle: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold),
        headerDecoration: const pw.BoxDecoration(color: PdfColors.grey200),
      ),
      h('Impayes par fournisseur'),
      pw.TableHelper.fromTextArray(
        headers: ['Fournisseur', 'Impaye (FC)'],
        data: [
          ['REGIDESO', fmt(byU['R'] ?? 0)],
          ['SNEL', fmt(byU['S'] ?? 0)],
        ],
        cellStyle: style,
        headerStyle: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold),
        headerDecoration: const pw.BoxDecoration(color: PdfColors.grey200),
      ),
      h('Encaissements par mode de paiement'),
      pw.TableHelper.fromTextArray(
        headers: ['Mode', 'Montant (FC)'],
        data: methods.entries.map((e) => [_l(e.key), fmt(e.value)]).toList(),
        cellStyle: style,
        headerStyle: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold),
        headerDecoration: const pw.BoxDecoration(color: PdfColors.grey200),
      ),
      h('Principaux debiteurs'),
      pw.TableHelper.fromTextArray(
        headers: ['Abonne', 'N° client', 'Fournisseur', 'Factures echues', 'Solde (FC)'],
        data: debtors
            .map((e) => [_l(e.key.name), e.key.clientNo, utilName(e.key.utility), '${s.overdueInvoices(e.key.id).length}', fmt(e.value)])
            .toList(),
        cellStyle: style,
        headerStyle: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold),
        headerDecoration: const pw.BoxDecoration(color: PdfColors.grey200),
      ),
      h('Coupures'),
      pw.Text(
          'A couper : ${s.cuts.where((o) => o.status == 'ordered').length} - propositions a valider : ${s.cuts.where((o) => o.status == 'proposed').length} - abonnes coupes : ${s.activeSubs.where((x) => x.status == 'coupé').length}',
          style: style),
    ],
  ));
  return doc.save();
}

Future<void> printReport(Store s) async {
  final bytes = await buildReportPdf(s);
  await Printing.layoutPdf(onLayout: (_) async => bytes, name: 'Rapport-recouvrement-${fdate(DateTime.now()).replaceAll('/', '-')}.pdf');
}
