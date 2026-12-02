import 'dart:typed_data';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'store.dart';

// Remarque : les polices PDF standard ne gèrent que le Latin-1 ; on évite donc →, ≈, ’ etc.
String _lat1(String s) => s.replaceAll('→', '->').replaceAll('≈', '~').replaceAll('’', "'").replaceAll('œ', 'oe');

Future<Uint8List> buildInvoicePdf(Store s, Invoice inv, {bool ticket = false}) async {
  final x = s.sub(inv.subId);
  final rd = s.readings.where((r) => r.invoiceId == inv.id).firstOrNull;
  final lg = s.st.legal[inv.utility] ?? {};
  final isR = inv.utility == 'R';
  final col = isR ? PdfColor.fromInt(0xFF1565C0) : PdfColor.fromInt(0xFFF9A825);
  final fg = isR ? PdfColors.white : PdfColors.black;
  final unit = unitOf(inv.utility);
  final due = s.totalDue(x.id);
  final others = s.invoices.where((i) => i.subId == x.id && i.id != inv.id && i.balance > 0).toList();
  final title = inv.kind == 'frais'
      ? 'FACTURE DE FRAIS DE RETABLISSEMENT'
      : isR ? "FACTURE DE CONSOMMATION D'EAU" : "FACTURE D'ENERGIE ELECTRIQUE BASSE TENSION";
  final t = DateTime.now();

  pw.Widget row(String a, String b, String c, String d, {bool bold = false}) {
    final st = pw.TextStyle(fontSize: ticket ? 8 : 10, fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal);
    return pw.Padding(
        padding: const pw.EdgeInsets.symmetric(vertical: 1.5),
        child: pw.Row(children: [
          pw.Expanded(flex: 5, child: pw.Text(_lat1(a), style: st)),
          pw.Expanded(flex: 2, child: pw.Text(b, textAlign: pw.TextAlign.right, style: st)),
          pw.Expanded(flex: 2, child: pw.Text(c, textAlign: pw.TextAlign.right, style: st)),
          pw.Expanded(flex: 3, child: pw.Text(d, textAlign: pw.TextAlign.right, style: st)),
        ]));
  }

  pw.Widget kvp(String k, String v) => pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 1),
      child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
        pw.SizedBox(width: ticket ? 60 : 90, child: pw.Text(_lat1(k), style: pw.TextStyle(fontSize: ticket ? 8 : 10, color: PdfColors.grey700))),
        pw.Expanded(child: pw.Text(_lat1(v), style: pw.TextStyle(fontSize: ticket ? 8 : 10))),
      ]));

  final legalLines = <String>[
    if ((lg['address'] ?? '').isNotEmpty) lg['address']!,
    if ((lg['idNat'] ?? '').isNotEmpty) 'Id. nationale : ${lg['idNat']}',
    if ((lg['nif'] ?? '').isNotEmpty) "N° d'impot : ${lg['nif']}",
    if ((lg['rccm'] ?? '').isNotEmpty) 'N° RCCM : ${lg['rccm']}',
    if ((lg['tva'] ?? '').isNotEmpty) 'N° TVA : ${lg['tva']}',
    if ((lg['capital'] ?? '').isNotEmpty) 'Capital social : ${lg['capital']}',
    if ((lg['email'] ?? '').isNotEmpty) lg['email']!,
  ];

  final doc = pw.Document();
  doc.addPage(pw.MultiPage(
    pageFormat: ticket ? PdfPageFormat.roll80 : PdfPageFormat.a4,
    margin: pw.EdgeInsets.all(ticket ? 8 : 32),
    build: (c) => [
      pw.Container(
          color: col,
          padding: const pw.EdgeInsets.all(8),
          child: pw.Center(child: pw.Text(title, textAlign: pw.TextAlign.center, style: pw.TextStyle(color: fg, fontWeight: pw.FontWeight.bold, fontSize: ticket ? 9 : 14)))),
      pw.SizedBox(height: 6),
      pw.Text(_lat1(lg['name'] ?? ''), style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: ticket ? 10 : 13)),
      ...legalLines.map((l) => pw.Text(_lat1(l), style: pw.TextStyle(fontSize: ticket ? 7 : 9))),
      pw.SizedBox(height: 8),
      kvp('Facture n°', inv.number),
      kvp('Date', fdate(inv.date)),
      kvp('Periode', inv.period),
      kvp('Payable avant le', fdate(inv.due)),
      pw.Divider(),
      kvp('Abonne', x.name),
      kvp('N° client', x.clientNo),
      kvp('N° site', x.siteNo),
      kvp('Adresse', '${x.address} ${x.quarter}'),
      kvp('Categorie', x.category),
      if (rd != null) ...[
        kvp('Compteur', x.meterNo),
        kvp('Index', '${fmt(rd.oldIndex, 0)} -> ${fmt(rd.newIndex, 0)}'),
        kvp('Consommation', '${fmt(rd.consumption)} $unit${rd.anomaly != 'none' ? ' (estimee)' : ''}'),
      ],
      pw.Divider(),
      row('Libelle', 'Base', 'P.U.', 'Montant (FC)', bold: true),
      ...inv.lines.map((l) => row(l.label, l.base > 0 ? fmt(l.base) : '', l.unit > 0 ? fmt(l.unit) : '', fmt(l.amount))),
      pw.Divider(),
      row('Montant hors TVA', '', '', fmt(inv.ht)),
      if (inv.tva > 0) row('TVA (${fmt(s.st.tva, 0)}%)', fmt(inv.ht), '', fmt(inv.tva)),
      if (inv.penalty > 0) row('Penalite de retard', '', '', fmt(inv.penalty)),
      row('MONTANT DE LA FACTURE (TTC)', '', '', fmt(inv.total), bold: true),
      if (inv.paid > 0) row('Deja paye', '', '', fmt(inv.paid)),
      row('Solde de cette facture', '', '', fmt(inv.balance), bold: true),
      if (others.isNotEmpty) ...[
        pw.SizedBox(height: 6),
        pw.Text('Rappel : autres factures impayees', style: pw.TextStyle(fontSize: ticket ? 8 : 10, fontStyle: pw.FontStyle.italic)),
        ...others.map((o) => row(o.number, '', o.period, fmt(o.balance))),
      ],
      pw.SizedBox(height: 6),
      pw.Container(
          color: PdfColors.grey300,
          padding: const pw.EdgeInsets.all(6),
          child: pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
            pw.Text('TOTAL A PAYER', style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: ticket ? 10 : 13)),
            pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.end, children: [
              pw.Text('${fmt(due)} FC', style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: ticket ? 10 : 13)),
              pw.Text('~ ${fmt(due / s.st.rate)} USD (taux ${fmt(s.st.rate, 0)})', style: pw.TextStyle(fontSize: ticket ? 7 : 9)),
            ]),
          ])),
      pw.SizedBox(height: 8),
      if ((lg['notice'] ?? '').isNotEmpty) pw.Text(_lat1(lg['notice']!), style: pw.TextStyle(fontSize: ticket ? 7 : 9)),
      pw.SizedBox(height: 4),
      pw.Text('Edite le ${fdate(t)} par ${_lat1(s.user)}', style: pw.TextStyle(fontSize: ticket ? 7 : 8, color: PdfColors.grey700)),
      pw.SizedBox(height: 6),
      pw.BarcodeWidget(barcode: pw.Barcode.code128(), data: inv.number, height: ticket ? 24 : 34, drawText: true, textStyle: pw.TextStyle(fontSize: 7)),
    ],
  ));
  return doc.save();
}

Future<void> printInvoice(Store s, Invoice inv, {bool ticket = false}) async {
  final bytes = await buildInvoicePdf(s, inv, ticket: ticket);
  await Printing.layoutPdf(
      onLayout: (_) async => bytes,
      name: 'Facture-${inv.number}${ticket ? '-ticket' : ''}.pdf',
      format: ticket ? PdfPageFormat.roll80 : PdfPageFormat.a4);
}
