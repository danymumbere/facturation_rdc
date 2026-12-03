import 'package:flutter/material.dart';
import 'common.dart';
import 'pdf_invoice.dart';
import 'store.dart';
import 'ui.dart';
import 'screens.dart' show SubscriberPage;

// ---------- factures ----------
class InvoiceTile extends StatelessWidget {
  final Store s;
  final Invoice i;
  const InvoiceTile(this.s, this.i, {super.key});
  @override
  Widget build(BuildContext context) {
    final x = s.sub(i.subId);
    final col = i.status == 'Soldée' ? Colors.green : (i.status == 'Annulée' ? Colors.grey : Colors.red);
    return panel(child: ListTile(
      leading: CircleAvatar(
          backgroundColor: uColor(i.utility),
          child: Icon(i.utility == 'R' ? Icons.water_drop : Icons.bolt, color: i.utility == 'R' ? Colors.white : Colors.black)),
      title: Text(x.name),
      subtitle: Text('${i.number} · ${i.period} · échéance ${fdate(i.due)}'),
      trailing: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
        Text(cdf(i.balance), style: const TextStyle(fontWeight: FontWeight.bold)),
        Text(i.status, style: TextStyle(color: col)),
      ]),
      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => InvoicePage(s, i.id))),
    ));
  }
}

class InvoicesTab extends StatefulWidget {
  final Store s;
  const InvoicesTab(this.s, {super.key});
  @override
  State<InvoicesTab> createState() => _InvoicesState();
}

class _InvoicesState extends State<InvoicesTab> {
  String q = '', f = '';
  @override
  Widget build(BuildContext context) => Live(widget.s, (c) {
        final list = widget.s.invoices.reversed.where((i) {
          final x = widget.s.sub(i.subId);
          final okF = f.isEmpty || (f == 'u' ? i.balance > 0 : i.status == 'Soldée');
          return okF && (q.isEmpty || '${i.number} ${x.name} ${x.clientNo}'.toLowerCase().contains(q.toLowerCase()));
        }).toList();
        return Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
            child: TextField(
              onChanged: (v) => setState(() => q = v),
              decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'N° facture, nom, n° client', border: OutlineInputBorder()),
            ),
          ),
          Wrap(spacing: 8, children: [
            ChoiceChip(label: const Text('Toutes'), selected: f == '', onSelected: (_) => setState(() => f = '')),
            ChoiceChip(label: const Text('Impayées'), selected: f == 'u', onSelected: (_) => setState(() => f = 'u')),
            ChoiceChip(label: const Text('Soldées'), selected: f == 'p', onSelected: (_) => setState(() => f = 'p')),
          ]),
          Expanded(
              child: list.isEmpty
                  ? const EmptyState(Icons.receipt_long_outlined, 'Aucune facture')
                  : ListView.builder(itemCount: list.length, itemBuilder: (_, k) => InvoiceTile(widget.s, list[k]))),
        ]);
      });
}

// ---------- paiement ----------
Future<void> showPay(BuildContext c, Store s, Invoice inv) async {
  final amt = TextEditingController(text: inv.balance.toString());
  final phone = TextEditingController();
  var cur = 'CDF';
  final methods = <String>[
    if (s.isStaff) ...['Espèces', 'Banque'],
    if (s.serverMode) 'Mobile Money' else if (!s.isStaff) 'Mobile Money (démo)',
  ];
  var m = methods.first;
  await showDialog(
    context: c,
    builder: (d) => StatefulBuilder(
      builder: (d, set) => AlertDialog(
        title: const Text('Paiement'),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text('Solde de la facture : ${cdf(inv.balance)}'),
            const SizedBox(height: 8),
            TextField(
                controller: amt,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: 'Montant (paiement partiel possible)', border: OutlineInputBorder())),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
                value: cur,
                items: const [DropdownMenuItem(value: 'CDF', child: Text('CDF')), DropdownMenuItem(value: 'USD', child: Text('USD'))],
                onChanged: (v) => set(() => cur = v!)),
            if (cur == 'USD') Text('Taux : 1 USD = ${fmt(s.st.rate, 0)} FC'),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
                value: m,
                items: methods.map((e) => DropdownMenuItem(value: e, child: Text(e))).toList(),
                onChanged: (v) => set(() => m = v!)),
            if (m == 'Mobile Money') ...[
              const SizedBox(height: 8),
              TextField(
                  controller: phone,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(
                      labelText: 'Numéro Mobile Money', hintText: '0991234567', helperText: "Vous recevrez une demande de confirmation sur ce téléphone.", border: OutlineInputBorder())),
            ],
            if (m == 'Mobile Money (démo)')
              const Padding(padding: EdgeInsets.only(top: 8), child: Text('Mode démonstration : aucun débit réel.', style: TextStyle(color: Colors.grey, fontSize: 12))),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d), child: const Text('Annuler')),
          FilledButton(
              onPressed: () {
                final a = num_(amt.text);
                if (a == null || a <= 0) return;
                if (m == 'Mobile Money') {
                  if (phone.text.trim().isEmpty) return;
                  Navigator.pop(d);
                  _mmFlow(c, s, inv, phone.text.trim(), cur, a);
                  return;
                }
                s.pay(inv, a, cur, m);
                Navigator.pop(d);
                snack(c, 'Paiement enregistré');
              },
              child: const Text('Valider')),
        ],
      ),
    ),
  );
}

// Le paiement Mobile Money est créé UNIQUEMENT par le serveur après confirmation de l'opérateur.
Future<void> _mmFlow(BuildContext c, Store s, Invoice inv, String phone, String cur, double amount) async {
  String ref;
  try {
    ref = await s.mmInitiate(inv, phone, cur, amount);
  } catch (e) {
    if (c.mounted) snack(c, '$e');
    return;
  }
  if (!c.mounted) return;
  showDialog(
      context: c,
      barrierDismissible: false,
      builder: (_) => const AlertDialog(
              content: Row(children: [
            CircularProgressIndicator(),
            SizedBox(width: 16),
            Expanded(child: Text('Validez le paiement sur votre téléphone (confirmation / PIN Mobile Money)…')),
          ])));
  var st = 'pending';
  for (var i = 0; i < 40 && st == 'pending'; i++) {
    await Future.delayed(const Duration(seconds: 4));
    try {
      st = await s.mmStatus(ref);
    } catch (_) {}
  }
  if (!c.mounted) return;
  Navigator.pop(c); // ferme la fenêtre d'attente
  if (st == 'success') {
    await s.sync();
    if (c.mounted) snack(c, 'Paiement reçu. Merci !');
  } else if (st == 'pending') {
    snack(c, "Pas encore de confirmation. Si le paiement aboutit, la facture sera soldée automatiquement.");
  } else {
    snack(c, 'Paiement refusé ou annulé.');
  }
}

Future<void> showPhoto(BuildContext c, Store s, String id) => showDialog(
      context: c,
      builder: (d) => AlertDialog(
        title: const Text('Photo du compteur'),
        content: FutureBuilder(
          future: s.loadPhoto(id),
          builder: (_, snap) {
            if (snap.connectionState != ConnectionState.done) return const SizedBox(height: 80, child: Center(child: CircularProgressIndicator()));
            if (snap.data == null) return const Text('Photo indisponible (hors-ligne ou non envoyée).');
            return Image.memory(snap.data!, fit: BoxFit.contain);
          },
        ),
        actions: [FilledButton(onPressed: () => Navigator.pop(d), child: const Text('Fermer'))],
      ),
    );

Future<void> _askCorrection(BuildContext c, Store s, Reading rd) async {
  final idx = TextEditingController(), why = TextEditingController();
  await showDialog(
    context: c,
    builder: (d) => AlertDialog(
      title: const Text('Demande de correction du relevé'),
      content: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text('Index enregistré : ${fmt(rd.newIndex, 0)} (ancien : ${fmt(rd.oldIndex, 0)})'),
          const SizedBox(height: 8),
          TextField(controller: idx, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'Index correct', border: OutlineInputBorder())),
          const SizedBox(height: 8),
          TextField(controller: why, decoration: const InputDecoration(labelText: 'Motif', border: OutlineInputBorder())),
        ]),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(d), child: const Text('Annuler')),
        FilledButton(
            onPressed: () {
              final v = num_(idx.text);
              if (v == null) return;
              final e = s.requestCorrection(rd, v, why.text);
              Navigator.pop(d);
              snack(c, e ?? 'Demande envoyée au chef d\'agence');
            },
            child: const Text('Envoyer')),
      ],
    ),
  );
}

class InvoicePage extends StatelessWidget {
  final Store s;
  final String id;
  const InvoicePage(this.s, this.id, {super.key});
  @override
  Widget build(BuildContext context) => Live(s, (c) {
        final ix = s.invoices.indexWhere((e) => e.id == id);
        if (ix < 0) return Scaffold(appBar: AppBar(), body: const Center(child: Text('Facture introuvable')));
        final inv = s.invoices[ix];
        final x = s.sub(inv.subId);
        final rd = s.readings.where((r) => r.invoiceId == inv.id).firstOrNull;
        final isR = inv.utility == 'R';
        final fg = isR ? Colors.white : Colors.black;
        final others = s.invoices.where((i) => i.subId == x.id && i.id != inv.id && i.balance > 0).toList();
        final pays = s.payments.where((p) => p.invoiceId == inv.id).toList();
        final u = unitOf(inv.utility);
        final pc = rd == null ? null : s.pendingCorrection(rd.id);
        final canCorrect = s.isStaff && rd != null && pc == null && !inv.cancelled && inv.paid == 0 && s.latestReading(x.id)?.id == rd.id;
        return Scaffold(
          appBar: AppBar(title: Text('Facture ${inv.number}')),
          body: ListView(padding: const EdgeInsets.all(12), children: [
            Container(
              color: uColor(inv.utility),
              padding: const EdgeInsets.all(14),
              child: Text(
                inv.kind == 'frais' ? 'FACTURE DE FRAIS DE RÉTABLISSEMENT' : isR ? "FACTURE DE CONSOMMATION D'EAU" : "FACTURE D'ÉNERGIE ÉLECTRIQUE BASSE TENSION",
                textAlign: TextAlign.center,
                style: TextStyle(color: fg, fontWeight: FontWeight.bold, fontSize: 16),
              ),
            ),
            const SizedBox(height: 8),
            Text(s.st.legal[inv.utility]?['name'] ?? '', style: const TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 4),
            kv('Facture', inv.number),
            kv('Abonné', x.name),
            kv('N° client', x.clientNo),
            kv('N° site', x.siteNo),
            kv('Adresse', '${x.address} ${x.quarter}'),
            kv('Période', inv.period),
            kv('Date', fdate(inv.date)),
            kv('Payable avant', fdate(inv.due)),
            if (rd != null) ...[
              const Divider(),
              kv('Compteur', x.meterNo),
              kv('Index', '${fmt(rd.oldIndex, 0)} → ${fmt(rd.newIndex, 0)}'),
              kv('Consommation', '${fmt(rd.consumption)} $u${rd.anomaly != 'none' ? ' (estimée : ${rd.anomaly})' : ''}'),
            ],
            const Divider(),
            tr('Libellé', 'Base', 'P.U.', 'Montant', bold: true),
            ...inv.lines.map((l) => tr(l.label, l.base > 0 ? fmt(l.base) : '', l.unit > 0 ? fmt(l.unit) : '', fmt(l.amount))),
            if (inv.tva > 0) tr('TVA (${fmt(s.st.tva, 0)}%)', fmt(inv.ht), '', fmt(inv.tva)),
            if (inv.penalty > 0) tr('Pénalité de retard', '', '', fmt(inv.penalty)),
            const Divider(),
            tr('Montant de la FACTURE', '', '', fmt(inv.total), bold: true),
            if (inv.paid > 0) tr('Déjà payé', '', '', fmt(inv.paid)),
            tr('Solde de cette facture', '', '', fmt(inv.balance), bold: true),
            if (others.isNotEmpty) ...[
              const SizedBox(height: 12),
              const Text('Rappel : autres factures non payées', style: TextStyle(fontStyle: FontStyle.italic)),
              ...others.map((o) => tr(o.number, '', o.period, fmt(o.balance))),
            ],
            const Divider(),
            Container(
              color: Colors.black12,
              padding: const EdgeInsets.all(10),
              child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                const Text('TOTAL À PAYER', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  Text(cdf(s.totalDue(x.id)), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                  Text('≈ ${fmt(s.totalDue(x.id) / s.st.rate)} USD', style: const TextStyle(color: Colors.grey)),
                ]),
              ]),
            ),
            const SizedBox(height: 8),
            Text(s.st.legal[inv.utility]?['notice'] ?? '', style: const TextStyle(fontSize: 12, color: Colors.grey)),
            if (s.isStaff && rd != null) ...[
              const SizedBox(height: 12),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Text('Preuve du relevé', style: TextStyle(fontWeight: FontWeight.bold)),
                    Text('Agent : ${rd.agent} · ${fdate(rd.date)} ${rd.date.hour.toString().padLeft(2, '0')}:${rd.date.minute.toString().padLeft(2, '0')}'),
                    Text(rd.lat == null ? 'GPS : non enregistré' : 'GPS : ${rd.lat!.toStringAsFixed(5)}, ${rd.lng!.toStringAsFixed(5)}'),
                    if (rd.note.isNotEmpty) Text('Observation : ${rd.note}'),
                    if (rd.photoId.isNotEmpty)
                      TextButton.icon(onPressed: () => showPhoto(c, s, rd.photoId), icon: const Icon(Icons.photo), label: const Text('Voir la photo du compteur')),
                  ]),
                ),
              ),
            ],
            if (pc != null)
              Card(child: ListTile(leading: const Icon(Icons.hourglass_top), title: Text('Correction demandée : index → ${fmt(pc.newIndex, 0)}'), subtitle: const Text('En attente de validation du chef d\'agence'))),
            if (pays.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text('Paiements reçus', style: Theme.of(c).textTheme.titleSmall),
              ...pays.map((p) => ListTile(
                  dense: true,
                  leading: const Icon(Icons.check_circle, color: Colors.green),
                  title: Text('${cdf(p.amountCdf)} · ${p.method}'),
                  subtitle: Text('${fdate(p.date)} · ${p.agent}${p.currency == 'USD' ? ' · saisi ${fmt(p.orig)} USD' : ''}'))),
            ],
            const SizedBox(height: 12),
            FilledButton.icon(
                onPressed: inv.balance > 0 ? () => showPay(c, s, inv) : null,
                icon: const Icon(Icons.payments),
                label: Text(s.isStaff ? 'Encaisser un paiement' : 'Payer par Mobile Money')),
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 8, children: [
              OutlinedButton.icon(onPressed: () => printInvoice(s, inv), icon: const Icon(Icons.print), label: const Text('Imprimer / PDF (A4)')),
              OutlinedButton.icon(onPressed: () => printInvoice(s, inv, ticket: true), icon: const Icon(Icons.receipt), label: const Text('Ticket 80 mm')),
              if (canCorrect) OutlinedButton.icon(onPressed: () => _askCorrection(c, s, rd), icon: const Icon(Icons.edit_note), label: const Text('Demander une correction')),
              if (s.isChef && !inv.cancelled && inv.paid == 0)
                OutlinedButton.icon(
                  icon: const Icon(Icons.cancel),
                  label: const Text('Annuler la facture'),
                  onPressed: () async {
                    final ok = await confirm(c, 'Annuler la facture', "Cette action sera enregistrée dans le journal d'audit.");
                    if (ok == true) s.cancelInvoice(inv);
                  },
                ),
            ]),
          ]),
        );
      });
}

// ---------- coupures ----------
class CutsTab extends StatelessWidget {
  final Store s;
  const CutsTab(this.s, {super.key});
  @override
  Widget build(BuildContext context) => Live(s, (c) {
        final cands = s.cutCandidates();
        final orders = s.cuts.reversed.where((o) => o.status != 'cancelled').toList();
        return ListView(padding: const EdgeInsets.all(12), children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${cands.length} abonné(s) à couper (au moins ${s.st.cutThreshold} factures échues impayées, hors plan d\'apurement à jour)',
                    style: const TextStyle(fontWeight: FontWeight.bold)),
                ...cands.map((x) => Text('• ${x.name} : ${cdf(s.totalDue(x.id))}')),
                const SizedBox(height: 8),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  FilledButton.tonal(
                      onPressed: cands.isEmpty ? null : () => snack(c, '${s.generateCutOrders()} ${s.isChef ? 'ordre(s) de coupure généré(s)' : 'proposition(s) envoyée(s) au chef'}'),
                      child: Text(s.isChef ? 'Générer les ordres de coupure' : 'Proposer les coupures au chef')),
                  if (s.isChef)
                    OutlinedButton(onPressed: () => snack(c, '${s.applyPenalties()} pénalité(s) appliquée(s)'), child: const Text('Appliquer les pénalités de retard')),
                ]),
              ]),
            ),
          ),
          const SizedBox(height: 8),
          Text('Ordres de coupure', style: Theme.of(c).textTheme.titleMedium),
          if (orders.isEmpty) const Padding(padding: EdgeInsets.all(16), child: Text('Aucun ordre.')),
          ...orders.map((o) {
            final x = s.sub(o.subId);
            final label = {'proposed': 'À valider par le chef', 'ordered': 'À couper', 'cut': 'Coupé', 'reopened': 'Rétabli'}[o.status] ?? o.status;
            final due = s.totalDue(x.id);
            return Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Expanded(child: Text(x.name, style: const TextStyle(fontWeight: FontWeight.bold))),
                    Chip(label: Text(label)),
                  ]),
                  Text('${x.quarter} · compteur ${x.meterNo}'),
                  Text('Dette : ${cdf(due)} · ordre du ${fdate(o.date)}'),
                  const SizedBox(height: 8),
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    if (o.status == 'proposed' && s.isChef) ...[
                      FilledButton(onPressed: () => s.decideCut(o, true), child: const Text('Valider la coupure')),
                      OutlinedButton(onPressed: () => s.decideCut(o, false), child: const Text('Refuser')),
                    ],
                    if (o.status == 'ordered') FilledButton(onPressed: () => s.confirmCut(o), child: const Text('Confirmer la coupure (scellé posé)')),
                    if (o.status == 'cut' && s.isChef && o.feeInvoiceId.isEmpty)
                      FilledButton.tonal(onPressed: () => s.billReconnectFee(o), child: Text('Facturer le rétablissement (${cdf(s.st.reconnectFee)})')),
                    if (o.status == 'cut' && o.feeInvoiceId.isNotEmpty)
                      OutlinedButton(
                          onPressed: () => Navigator.push(c, MaterialPageRoute(builder: (_) => InvoicePage(s, o.feeInvoiceId))),
                          child: const Text('Voir la facture de rétablissement')),
                    if (o.status == 'cut' && s.isChef) FilledButton(onPressed: due > 0 ? null : () => s.reopen(o), child: const Text('Rétablir le service')),
                    OutlinedButton(onPressed: () => Navigator.push(c, MaterialPageRoute(builder: (_) => SubscriberPage(s, x.id))), child: const Text("Fiche de l'abonné")),
                  ]),
                  if (o.status == 'proposed' && !s.isChef) const Text('En attente de validation du chef d\'agence.', style: TextStyle(fontSize: 12, color: Colors.grey)),
                  if (o.status == 'cut')
                    Text(s.isChef ? 'Rétablissement possible une fois la dette et les frais soldés.' : 'Le rétablissement est ordonné par le chef d\'agence.',
                        style: const TextStyle(fontSize: 12, color: Colors.grey)),
                ]),
              ),
            );
          }),
        ]);
      });
}
