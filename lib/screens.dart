import 'package:flutter/material.dart';
import 'store.dart';

// ---------- utilitaires ----------
Color uColor(String u) => u == 'R' ? const Color(0xFF1565C0) : const Color(0xFFF9A825);
String cdf(num v) => '${fmt(v)} FC';
double? num_(String s) => double.tryParse(s.trim().replaceAll(',', '.').replaceAll(' ', ''));
void snack(BuildContext c, String m) => ScaffoldMessenger.of(c).showSnackBar(SnackBar(content: Text(m)));

class Live extends StatelessWidget {
  final Store s;
  final Widget Function(BuildContext) b;
  const Live(this.s, this.b, {super.key});
  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: s, builder: (c, _) => b(c));
}

Future<bool?> confirm(BuildContext c, String title, String msg, {bool cancel = true}) => showDialog<bool>(
      context: c,
      builder: (d) => AlertDialog(
        title: Text(title),
        content: Text(msg),
        actions: [
          if (cancel) TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Annuler')),
          FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('OK')),
        ],
      ),
    );

Future<double?> askNumber(BuildContext c, String title, double init) {
  final ctl = TextEditingController(text: init.toString());
  return showDialog<double>(
    context: c,
    builder: (d) => AlertDialog(
      title: Text(title),
      content: TextField(controller: ctl, autofocus: true, keyboardType: const TextInputType.numberWithOptions(decimal: true)),
      actions: [
        TextButton(onPressed: () => Navigator.pop(d), child: const Text('Annuler')),
        FilledButton(onPressed: () => Navigator.pop(d, num_(ctl.text)), child: const Text('OK')),
      ],
    ),
  );
}

Widget kv(String k, String v) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SizedBox(width: 120, child: Text(k, style: const TextStyle(color: Colors.grey))),
        Expanded(child: Text(v)),
      ]),
    );

Widget stat(String l, String v, IconData i) => SizedBox(
      width: 175,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(i, size: 20),
            const SizedBox(height: 6),
            Text(v, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            Text(l, style: const TextStyle(color: Colors.grey)),
          ]),
        ),
      ),
    );

// ---------- connexion ----------
class LoginPage extends StatefulWidget {
  final Store s;
  const LoginPage(this.s, {super.key});
  @override
  State<LoginPage> createState() => _LoginState();
}

class _LoginState extends State<LoginPage> {
  String role = 'recouvreur';
  final ctl = TextEditingController();
  String? err;

  void enter() {
    final s = widget.s;
    final v = ctl.text.trim();
    if (role == 'abonne') {
      final m = s.subs.where((x) => x.clientNo == v).toList();
      if (m.isEmpty) {
        setState(() => err = 'N° client introuvable');
        return;
      }
      s.loginAbonne(m.first);
    } else {
      if (v.isEmpty) {
        setState(() => err = 'Saisissez votre nom');
        return;
      }
      s.loginStaff(role, v);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.all(24),
              children: [
                const Icon(Icons.receipt_long, size: 64, color: Color(0xFF1565C0)),
                const SizedBox(height: 8),
                Text('Facturation Eau & Électricité',
                    textAlign: TextAlign.center, style: Theme.of(context).textTheme.headlineSmall),
                const Text('REGIDESO · SNEL', textAlign: TextAlign.center),
                const SizedBox(height: 24),
                SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(value: 'abonne', label: Text('Abonné'), icon: Icon(Icons.person)),
                    ButtonSegment(value: 'recouvreur', label: Text('Recouvreur'), icon: Icon(Icons.badge)),
                    ButtonSegment(value: 'chef', label: Text('Chef'), icon: Icon(Icons.admin_panel_settings)),
                  ],
                  selected: {role},
                  onSelectionChanged: (v) => setState(() {
                    role = v.first;
                    err = null;
                  }),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: ctl,
                  onSubmitted: (_) => enter(),
                  decoration: InputDecoration(
                    labelText: role == 'abonne' ? 'N° client' : 'Votre nom',
                    errorText: err,
                    border: const OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 16),
                FilledButton(onPressed: enter, child: const Text('Entrer')),
                const SizedBox(height: 16),
                const Text('Démo : client 17491 (REGIDESO) ou 30211 (SNEL).\nLes données restent sur cet appareil.',
                    textAlign: TextAlign.center, style: TextStyle(color: Colors.grey)),
              ],
            ),
          ),
        ),
      );
}

// ---------- espace recouvreur / chef ----------
class StaffShell extends StatefulWidget {
  final Store s;
  const StaffShell(this.s, {super.key});
  @override
  State<StaffShell> createState() => _StaffState();
}

class _StaffState extends State<StaffShell> {
  int i = 0;
  @override
  Widget build(BuildContext context) {
    final s = widget.s;
    final pages = [DashboardTab(s), SubscribersTab(s), ReadingsTab(s), InvoicesTab(s), CutsTab(s)];
    const titles = ['Accueil', 'Abonnés', 'Relevés', 'Factures', 'Coupures'];
    return Scaffold(
      appBar: AppBar(title: Text(titles[i]), actions: [
        IconButton(
            tooltip: "Journal d'audit",
            icon: const Icon(Icons.history),
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => AuditPage(s)))),
        if (s.role == 'chef')
          IconButton(
              tooltip: 'Paramètres et tarifs',
              icon: const Icon(Icons.settings),
              onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => SettingsPage(s)))),
        IconButton(tooltip: 'Déconnexion', icon: const Icon(Icons.logout), onPressed: s.logout),
      ]),
      body: pages[i],
      bottomNavigationBar: NavigationBar(
        selectedIndex: i,
        onDestinationSelected: (v) => setState(() => i = v),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.dashboard_outlined), selectedIcon: Icon(Icons.dashboard), label: 'Accueil'),
          NavigationDestination(icon: Icon(Icons.people_outline), selectedIcon: Icon(Icons.people), label: 'Abonnés'),
          NavigationDestination(icon: Icon(Icons.speed_outlined), selectedIcon: Icon(Icons.speed), label: 'Relevés'),
          NavigationDestination(icon: Icon(Icons.receipt_long_outlined), selectedIcon: Icon(Icons.receipt_long), label: 'Factures'),
          NavigationDestination(icon: Icon(Icons.power_off_outlined), selectedIcon: Icon(Icons.power_off), label: 'Coupures'),
        ],
      ),
    );
  }
}

class DashboardTab extends StatelessWidget {
  final Store s;
  const DashboardTab(this.s, {super.key});
  @override
  Widget build(BuildContext context) => Live(s, (c) {
        final unpaid = s.invoices.where((i) => !i.cancelled).fold<double>(0, (a, i) => a + i.balance);
        final t = DateTime.now();
        final today = s.payments
            .where((p) => p.date.year == t.year && p.date.month == t.month && p.date.day == t.day)
            .fold<double>(0, (a, p) => a + p.amountCdf);
        return ListView(padding: const EdgeInsets.all(12), children: [
          Text('Bonjour ${s.user}', style: Theme.of(c).textTheme.headlineSmall),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: [
            stat('Abonnés', '${s.subs.length}', Icons.people),
            stat('Impayés', cdf(unpaid), Icons.warning_amber),
            stat("Encaissé aujourd'hui", cdf(today), Icons.payments),
            stat('Abonnés coupés', '${s.subs.where((x) => x.status == 'coupé').length}', Icons.power_off),
          ]),
          const SizedBox(height: 16),
          Text('Derniers paiements', style: Theme.of(c).textTheme.titleMedium),
          if (s.payments.isEmpty) const Padding(padding: EdgeInsets.all(16), child: Text('Aucun paiement enregistré.')),
          ...s.payments.take(10).map((p) {
            final x = s.subs.firstWhere((e) => e.id == p.subId);
            return ListTile(
              dense: true,
              leading: const Icon(Icons.check_circle, color: Colors.green),
              title: Text(x.name),
              subtitle: Text('${p.method} · ${fdate(p.date)}'),
              trailing: Text(cdf(p.amountCdf)),
            );
          }),
        ]);
      });
}

// ---------- abonnés ----------
class SubList extends StatefulWidget {
  final Store s;
  final void Function(Subscriber) onTap;
  final bool readingMode;
  const SubList({super.key, required this.s, required this.onTap, this.readingMode = false});
  @override
  State<SubList> createState() => _SubListState();
}

class _SubListState extends State<SubList> {
  String q = '', f = '';
  @override
  Widget build(BuildContext context) => Live(widget.s, (c) {
        final list = widget.s.subs
            .where((x) =>
                (f.isEmpty || x.utility == f) &&
                (q.isEmpty || '${x.name} ${x.clientNo} ${x.meterNo}'.toLowerCase().contains(q.toLowerCase())))
            .toList();
        return Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
            child: TextField(
              onChanged: (v) => setState(() => q = v),
              decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.search), hintText: 'Nom, n° client, compteur', border: OutlineInputBorder()),
            ),
          ),
          Wrap(spacing: 8, children: [
            ChoiceChip(label: const Text('Tous'), selected: f == '', onSelected: (_) => setState(() => f = '')),
            ChoiceChip(label: const Text('REGIDESO'), selected: f == 'R', onSelected: (_) => setState(() => f = 'R')),
            ChoiceChip(label: const Text('SNEL'), selected: f == 'S', onSelected: (_) => setState(() => f = 'S')),
          ]),
          Expanded(
            child: list.isEmpty
                ? const Center(child: Text('Aucun abonné'))
                : ListView.builder(
                    itemCount: list.length,
                    itemBuilder: (_, k) {
                      final x = list[k];
                      return ListTile(
                        leading: CircleAvatar(
                            backgroundColor: uColor(x.utility),
                            child: Icon(x.utility == 'R' ? Icons.water_drop : Icons.bolt,
                                color: x.utility == 'R' ? Colors.white : Colors.black)),
                        title: Text(x.name),
                        subtitle: Text(widget.readingMode
                            ? 'Ancien index : ${fmt(x.lastIndex, 0)} ${unitOf(x.utility)} · compteur ${x.meterNo}'
                            : 'N° ${x.clientNo} · ${x.category} · ${x.quarter}'),
                        trailing: widget.readingMode
                            ? const Icon(Icons.edit_note)
                            : Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
                                Text(cdf(widget.s.totalDue(x.id)), style: const TextStyle(fontWeight: FontWeight.bold)),
                                Text(x.status, style: TextStyle(color: x.status == 'actif' ? Colors.green : Colors.red)),
                              ]),
                        onTap: () => widget.onTap(x),
                      );
                    },
                  ),
          ),
        ]);
      });
}

class SubscribersTab extends StatelessWidget {
  final Store s;
  const SubscribersTab(this.s, {super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
        floatingActionButton: FloatingActionButton.extended(
          onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => SubscriberForm(s))),
          icon: const Icon(Icons.person_add),
          label: const Text('Nouvel abonné'),
        ),
        body: SubList(
            s: s,
            onTap: (x) => Navigator.push(context, MaterialPageRoute(builder: (_) => SubscriberPage(s, x.id)))),
      );
}

class SubscriberPage extends StatelessWidget {
  final Store s;
  final String id;
  const SubscriberPage(this.s, this.id, {super.key});
  @override
  Widget build(BuildContext context) => Live(s, (c) {
        final x = s.subs.firstWhere((e) => e.id == id);
        final inv = s.invoices.where((i) => i.subId == id).toList().reversed.toList();
        return Scaffold(
          appBar: AppBar(title: Text(x.name), actions: [
            IconButton(
                icon: const Icon(Icons.edit),
                onPressed: () => Navigator.push(c, MaterialPageRoute(builder: (_) => SubscriberForm(s, edit: x)))),
          ]),
          body: ListView(padding: const EdgeInsets.all(12), children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(children: [
                  kv('Fournisseur', utilName(x.utility)),
                  kv('N° client', x.clientNo),
                  kv('N° site', x.siteNo),
                  kv('Compteur', x.meterNo),
                  kv('Catégorie', x.category),
                  kv('Adresse', '${x.address} ${x.quarter}'),
                  kv('Téléphone', x.phone),
                  kv('Statut', x.status),
                  kv('Dernier index', '${fmt(x.lastIndex, 0)} ${unitOf(x.utility)}'),
                  if (!x.meterWorking) kv('Forfait', '${fmt(x.forfait)} ${unitOf(x.utility)} / mois (compteur HS)'),
                  kv('Total dû', cdf(s.totalDue(x.id))),
                ]),
              ),
            ),
            const SizedBox(height: 8),
            FilledButton.icon(
                onPressed: () => Navigator.push(c, MaterialPageRoute(builder: (_) => ReadingPage(s, x))),
                icon: const Icon(Icons.speed),
                label: const Text('Nouveau relevé')),
            const SizedBox(height: 12),
            Text('Factures', style: Theme.of(c).textTheme.titleMedium),
            ...inv.map((i) => InvoiceTile(s, i)),
          ]),
        );
      });
}

class SubscriberForm extends StatefulWidget {
  final Store s;
  final Subscriber? edit;
  const SubscriberForm(this.s, {super.key, this.edit});
  @override
  State<SubscriberForm> createState() => _FormState();
}

class _FormState extends State<SubscriberForm> {
  late String u, cat;
  late bool working;
  final c = <String, TextEditingController>{};

  @override
  void initState() {
    super.initState();
    final e = widget.edit;
    u = e?.utility ?? 'R';
    cat = e?.category ?? cats(u).first;
    working = e?.meterWorking ?? true;
    c['name'] = TextEditingController(text: e?.name ?? '');
    c['phone'] = TextEditingController(text: e?.phone ?? '');
    c['address'] = TextEditingController(text: e?.address ?? '');
    c['quarter'] = TextEditingController(text: e?.quarter ?? '');
    c['client'] = TextEditingController(text: e?.clientNo ?? '');
    c['site'] = TextEditingController(text: e?.siteNo ?? '');
    c['meter'] = TextEditingController(text: e?.meterNo ?? '');
    c['index'] = TextEditingController(text: e == null ? '0' : e.lastIndex.toString());
    c['forfait'] = TextEditingController(text: e == null ? '0' : e.forfait.toString());
  }

  Widget fld(String k, String label, {bool numeric = false}) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: TextField(
          controller: c[k],
          keyboardType: numeric ? const TextInputType.numberWithOptions(decimal: true) : null,
          decoration: InputDecoration(labelText: label, border: const OutlineInputBorder()),
        ),
      );

  void save() {
    final s = widget.s;
    final name = c['name']!.text.trim(), no = c['client']!.text.trim();
    if (name.isEmpty || no.isEmpty) {
      snack(context, 'Nom et n° client obligatoires');
      return;
    }
    if (widget.edit == null && s.subs.any((x) => x.clientNo == no)) {
      snack(context, 'Ce n° client existe déjà');
      return;
    }
    final x = widget.edit ?? Subscriber(id: s.newId(), utility: u, name: name, clientNo: no, category: cat);
    x.utility = u;
    x.category = cat;
    x.name = name;
    x.clientNo = no;
    x.phone = c['phone']!.text.trim();
    x.address = c['address']!.text.trim();
    x.quarter = c['quarter']!.text.trim();
    x.siteNo = c['site']!.text.trim();
    x.meterNo = c['meter']!.text.trim();
    x.meterWorking = working;
    x.lastIndex = num_(c['index']!.text) ?? 0;
    x.forfait = num_(c['forfait']!.text) ?? 0;
    s.saveSub(x, widget.edit == null);
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(widget.edit == null ? 'Nouvel abonné' : "Modifier l'abonné")),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          DropdownButtonFormField<String>(
            value: u,
            decoration: const InputDecoration(labelText: 'Fournisseur', border: OutlineInputBorder()),
            items: const [
              DropdownMenuItem(value: 'R', child: Text('REGIDESO (eau)')),
              DropdownMenuItem(value: 'S', child: Text('SNEL (électricité)')),
            ],
            onChanged: (v) => setState(() {
              u = v!;
              cat = cats(u).first;
            }),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            value: cat,
            decoration: const InputDecoration(labelText: 'Catégorie', border: OutlineInputBorder()),
            items: cats(u).map((e) => DropdownMenuItem(value: e, child: Text(e))).toList(),
            onChanged: (v) => setState(() => cat = v!),
          ),
          const SizedBox(height: 12),
          fld('name', 'Nom complet'),
          fld('client', 'N° client'),
          fld('site', 'N° site / point de livraison'),
          fld('meter', 'N° compteur'),
          fld('address', 'Adresse'),
          fld('quarter', 'Quartier'),
          fld('phone', 'Téléphone (Mobile Money)'),
          fld('index', 'Index initial / dernier index', numeric: true),
          SwitchListTile(
              title: const Text('Compteur fonctionnel'),
              subtitle: const Text('Sinon : facturation au forfait mensuel'),
              value: working,
              onChanged: (v) => setState(() => working = v)),
          if (!working) fld('forfait', 'Forfait mensuel (m³ ou kWh)', numeric: true),
          const SizedBox(height: 8),
          FilledButton(onPressed: save, child: const Text('Enregistrer')),
        ]),
      );
}

// ---------- relevés ----------
class ReadingsTab extends StatelessWidget {
  final Store s;
  const ReadingsTab(this.s, {super.key});
  @override
  Widget build(BuildContext context) => SubList(
        s: s,
        readingMode: true,
        onTap: (x) => Navigator.push(context, MaterialPageRoute(builder: (_) => ReadingPage(s, x))),
      );
}

class ReadingPage extends StatefulWidget {
  final Store s;
  final Subscriber sub;
  const ReadingPage(this.s, this.sub, {super.key});
  @override
  State<ReadingPage> createState() => _ReadingState();
}

class _ReadingState extends State<ReadingPage> {
  final ctl = TextEditingController(), note = TextEditingController();
  String an = 'none';
  Subscriber get x => widget.sub;

  Future<void> submit() async {
    final s = widget.s;
    double? idx;
    final a = x.meterWorking ? an : 'forfait';
    if (x.meterWorking && an == 'none') {
      idx = num_(ctl.text);
      if (idx == null) {
        snack(context, 'Saisissez le nouvel index');
        return;
      }
      if (idx < x.lastIndex) {
        await confirm(context, 'Index refusé',
            "Le nouvel index est inférieur à l'ancien (${fmt(x.lastIndex, 0)}). Vérifiez la saisie, ou demandez au chef d'agence de valider un remplacement de compteur.",
            cancel: false);
        return;
      }
      final avg = s.avg3(x.id), cons = idx - x.lastIndex;
      if (avg > 0 && cons > avg * 2) {
        final ok = await confirm(context, 'Consommation anormale',
            'Consommation de ${fmt(cons)} ${unitOf(x.utility)} contre une moyenne de ${fmt(avg)}. Confirmer le relevé ?');
        if (ok != true) return;
      }
    }
    final inv = s.createReading(x, newIndex: idx ?? x.lastIndex, anomaly: a, note: note.text);
    if (!mounted) return;
    Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => InvoicePage(s, inv.id)));
  }

  @override
  Widget build(BuildContext context) {
    final u = unitOf(x.utility);
    final ni = num_(ctl.text);
    final cons = (ni == null || an != 'none') ? null : ni - x.lastIndex;
    double? est;
    if (cons != null && cons >= 0) {
      final ht = widget.s.computeLines(x, cons).fold<double>(0, (a, l) => a + l.amount);
      est = ht * (1 + widget.s.st.tva / 100);
    }
    return Scaffold(
      appBar: AppBar(title: const Text('Nouveau relevé')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Text(x.name, style: Theme.of(context).textTheme.titleLarge),
        Text('Compteur ${x.meterNo} · client ${x.clientNo}'),
        const SizedBox(height: 8),
        Card(
            child: ListTile(
                title: const Text('Ancien index'),
                trailing: Text('${fmt(x.lastIndex, 0)} $u',
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)))),
        if (!x.meterWorking)
          Card(
              child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text('Compteur non fonctionnel : facturation au forfait de ${fmt(x.forfait)} $u.')))
        else ...[
          DropdownButtonFormField<String>(
            value: an,
            decoration: const InputDecoration(labelText: 'Situation du compteur', border: OutlineInputBorder()),
            items: const [
              DropdownMenuItem(value: 'none', child: Text('Relevé normal')),
              DropdownMenuItem(value: 'bloqué', child: Text('Compteur bloqué')),
              DropdownMenuItem(value: 'illisible', child: Text('Compteur illisible')),
              DropdownMenuItem(value: 'maison fermée', child: Text('Maison fermée')),
            ],
            onChanged: (v) => setState(() => an = v!),
          ),
          const SizedBox(height: 12),
          if (an == 'none')
            TextField(
              controller: ctl,
              onChanged: (_) => setState(() {}),
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(labelText: 'Nouvel index', border: OutlineInputBorder()),
            )
          else
            const Card(
                child: Padding(
                    padding: EdgeInsets.all(12),
                    child: Text('Consommation estimée sur la moyenne des 3 derniers relevés (ou valeur par défaut).'))),
        ],
        if (cons != null)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Text(
                cons < 0
                    ? 'Index inférieur à l\'ancien !'
                    : 'Consommation : ${fmt(cons)} $u · facture estimée : ${cdf(est!)}',
                style: TextStyle(fontWeight: FontWeight.bold, color: cons < 0 ? Colors.red : null)),
          ),
        const SizedBox(height: 12),
        TextField(controller: note, decoration: const InputDecoration(labelText: 'Observation (facultatif)', border: OutlineInputBorder())),
        const SizedBox(height: 16),
        FilledButton.icon(onPressed: submit, icon: const Icon(Icons.receipt_long), label: const Text('Enregistrer et générer la facture')),
      ]),
    );
  }
}

// ---------- factures ----------
class InvoiceTile extends StatelessWidget {
  final Store s;
  final Invoice i;
  const InvoiceTile(this.s, this.i, {super.key});
  @override
  Widget build(BuildContext context) {
    final x = s.subs.firstWhere((e) => e.id == i.subId);
    final col = i.status == 'Soldée' ? Colors.green : (i.status == 'Annulée' ? Colors.grey : Colors.red);
    return ListTile(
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
    );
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
          final x = widget.s.subs.firstWhere((e) => e.id == i.subId);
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
                  ? const Center(child: Text('Aucune facture'))
                  : ListView.builder(itemCount: list.length, itemBuilder: (_, k) => InvoiceTile(widget.s, list[k]))),
        ]);
      });
}

Widget tr(String a, String b, String c, String d, {bool bold = false}) {
  final st = TextStyle(fontWeight: bold ? FontWeight.bold : FontWeight.normal, fontSize: 13);
  return Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: Row(children: [
      Expanded(flex: 5, child: Text(a, style: st)),
      Expanded(flex: 2, child: Text(b, textAlign: TextAlign.right, style: st)),
      Expanded(flex: 2, child: Text(c, textAlign: TextAlign.right, style: st)),
      Expanded(flex: 3, child: Text(d, textAlign: TextAlign.right, style: st)),
    ]),
  );
}

Future<void> showPay(BuildContext c, Store s, Invoice inv) async {
  final amt = TextEditingController(text: inv.balance.toString());
  var cur = 'CDF';
  final methods = s.role == 'abonne'
      ? ['M-Pesa', 'Airtel Money', 'Orange Money', 'Afrimoney']
      : ['Espèces', 'M-Pesa', 'Airtel Money', 'Orange Money', 'Afrimoney', 'Banque'];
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
            if (cur == 'USD') Text('Taux : 1 USD = ${fmt(s.st.rate)} FC'),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
                value: m,
                items: methods.map((e) => DropdownMenuItem(value: e, child: Text(e))).toList(),
                onChanged: (v) => set(() => m = v!)),
            if (s.role == 'abonne')
              const Padding(
                  padding: EdgeInsets.only(top: 8),
                  child: Text('Mode démonstration : aucun débit réel. Le paiement Mobile Money réel nécessite une passerelle serveur.',
                      style: TextStyle(color: Colors.grey, fontSize: 12))),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d), child: const Text('Annuler')),
          FilledButton(
              onPressed: () {
                final a = num_(amt.text);
                if (a == null || a <= 0) return;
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

class InvoicePage extends StatelessWidget {
  final Store s;
  final String id;
  const InvoicePage(this.s, this.id, {super.key});
  @override
  Widget build(BuildContext context) => Live(s, (c) {
        final inv = s.invoices.firstWhere((e) => e.id == id);
        final x = s.subs.firstWhere((e) => e.id == inv.subId);
        final rd = s.readings.where((r) => r.invoiceId == inv.id).firstOrNull;
        final isR = inv.utility == 'R';
        final fg = isR ? Colors.white : Colors.black;
        final others = s.invoices.where((i) => i.subId == x.id && i.id != inv.id && i.balance > 0).toList();
        final pays = s.payments.where((p) => p.invoiceId == inv.id).toList();
        final u = unitOf(inv.utility);
        return Scaffold(
          appBar: AppBar(title: Text('Facture ${inv.number}')),
          body: ListView(padding: const EdgeInsets.all(12), children: [
            Container(
              color: uColor(inv.utility),
              padding: const EdgeInsets.all(14),
              child: Text(
                inv.kind == 'frais'
                    ? 'FACTURE DE FRAIS DE RÉTABLISSEMENT'
                    : isR ? "FACTURE DE CONSOMMATION D'EAU" : "FACTURE D'ÉNERGIE ÉLECTRIQUE BASSE TENSION",
                textAlign: TextAlign.center,
                style: TextStyle(color: fg, fontWeight: FontWeight.bold, fontSize: 16),
              ),
            ),
            const SizedBox(height: 8),
            Text(isR ? 'REGIDESO S.A.' : 'SNEL S.A.', style: const TextStyle(fontWeight: FontWeight.bold)),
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
            const Text(
                'Facture payable avant la date d\'échéance, aux caisses ou par Mobile Money. Au-delà, des pénalités de retard peuvent s\'appliquer et le service peut être coupé.',
                style: TextStyle(fontSize: 12, color: Colors.grey)),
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
                label: Text(s.role == 'abonne' ? 'Payer par Mobile Money' : 'Encaisser un paiement')),
            if (s.role == 'chef' && !inv.cancelled && inv.paid == 0)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.cancel),
                  label: const Text('Annuler la facture'),
                  onPressed: () async {
                    final ok = await confirm(c, 'Annuler la facture', 'Cette action sera enregistrée dans le journal d\'audit.');
                    if (ok == true) s.cancelInvoice(inv);
                  },
                ),
              ),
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
        return ListView(padding: const EdgeInsets.all(12), children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${cands.length} abonné(s) à couper (au moins ${s.st.cutThreshold} factures échues impayées)',
                    style: const TextStyle(fontWeight: FontWeight.bold)),
                ...cands.map((x) => Text('• ${x.name} — ${cdf(s.totalDue(x.id))}')),
                const SizedBox(height: 8),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  FilledButton.tonal(
                      onPressed: cands.isEmpty ? null : () => snack(c, '${s.generateCutOrders()} ordre(s) généré(s)'),
                      child: const Text('Générer les ordres de coupure')),
                  OutlinedButton(
                      onPressed: () => snack(c, '${s.applyPenalties()} pénalité(s) appliquée(s)'),
                      child: const Text('Appliquer les pénalités de retard')),
                ]),
              ]),
            ),
          ),
          const SizedBox(height: 8),
          Text('Ordres de coupure', style: Theme.of(c).textTheme.titleMedium),
          if (s.cuts.isEmpty) const Padding(padding: EdgeInsets.all(16), child: Text('Aucun ordre.')),
          ...s.cuts.reversed.map((o) {
            final x = s.subs.firstWhere((e) => e.id == o.subId);
            final label = {'ordered': 'À couper', 'cut': 'Coupé', 'reopened': 'Rétabli'}[o.status]!;
            return Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Expanded(child: Text(x.name, style: const TextStyle(fontWeight: FontWeight.bold))),
                    Chip(label: Text(label)),
                  ]),
                  Text('${x.quarter} · compteur ${x.meterNo}'),
                  Text('Dette : ${cdf(s.totalDue(x.id))} · ordre du ${fdate(o.date)}'),
                  const SizedBox(height: 8),
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    if (o.status == 'ordered')
                      FilledButton(onPressed: () => s.confirmCut(o), child: const Text('Confirmer la coupure (scellé posé)')),
                    if (o.status == 'cut' && o.feeInvoiceId.isEmpty)
                      FilledButton.tonal(
                          onPressed: () => s.billReconnectFee(o),
                          child: Text('Facturer le rétablissement (${cdf(s.st.reconnectFee)})')),
                    if (o.status == 'cut' && o.feeInvoiceId.isNotEmpty)
                      OutlinedButton(
                          onPressed: () => Navigator.push(c, MaterialPageRoute(builder: (_) => InvoicePage(s, o.feeInvoiceId))),
                          child: const Text('Voir la facture de rétablissement')),
                    if (o.status == 'cut')
                      FilledButton(
                          onPressed: s.totalDue(x.id) > 0 ? null : () => s.reopen(o),
                          child: const Text('Rétablir le service')),
                  ]),
                  if (o.status == 'cut' && s.totalDue(x.id) > 0)
                    const Text('Rétablissement possible une fois la dette et les frais soldés.',
                        style: TextStyle(fontSize: 12, color: Colors.grey)),
                ]),
              ),
            );
          }),
        ]);
      });
}

// ---------- audit & paramètres ----------
class AuditPage extends StatelessWidget {
  final Store s;
  const AuditPage(this.s, {super.key});
  @override
  Widget build(BuildContext context) => Live(
      s,
      (c) => Scaffold(
            appBar: AppBar(title: const Text("Journal d'audit")),
            body: ListView.builder(
              itemCount: s.audit.length,
              itemBuilder: (_, k) {
                final a = s.audit[k];
                return ListTile(
                    dense: true,
                    title: Text(a.action),
                    subtitle: Text('${a.user} · ${fdate(a.date)} ${a.date.hour.toString().padLeft(2, '0')}:${a.date.minute.toString().padLeft(2, '0')}'));
              },
            ),
          ));
}

class SettingsPage extends StatelessWidget {
  final Store s;
  const SettingsPage(this.s, {super.key});

  Widget nt(BuildContext c, String l, double v, void Function(double) set) => ListTile(
        title: Text(l),
        trailing: Text(fmt(v, v == v.roundToDouble() ? 0 : 2)),
        onTap: () async {
          final r = await askNumber(c, l, v);
          if (r != null) {
            set(r);
            s.touch('Paramètre modifié : $l = ${fmt(r)}');
          }
        },
      );

  @override
  Widget build(BuildContext context) => Live(s, (c) {
        final keys = s.st.tariffs.keys.toList()..sort();
        return Scaffold(
          appBar: AppBar(title: const Text('Paramètres et tarifs')),
          body: ListView(children: [
            const Card(
                margin: EdgeInsets.all(12),
                color: Color(0xFFFFF3CD),
                child: Padding(
                    padding: EdgeInsets.all(12),
                    child: Text(
                        "Seuls les tarifs REGIDESO « Domestique » viennent de la facture fournie. Tous les autres tarifs (SNEL et catégories non domestiques) sont des VALEURS D'EXEMPLE : saisissez les tarifs officiels en vigueur.",
                        style: TextStyle(color: Colors.black87)))),
            nt(c, 'Taux de change (FC pour 1 USD)', s.st.rate, (v) => s.st.rate = v),
            nt(c, 'TVA (%)', s.st.tva, (v) => s.st.tva = v),
            nt(c, 'Pénalité de retard (% du HT)', s.st.penaltyRate, (v) => s.st.penaltyRate = v),
            nt(c, "Délai de paiement (jours)", s.st.dueDays.toDouble(), (v) => s.st.dueDays = v.round()),
            nt(c, 'Seuil de coupure (factures échues impayées)', s.st.cutThreshold.toDouble(), (v) => s.st.cutThreshold = v.round()),
            nt(c, 'Frais de rétablissement (FC)', s.st.reconnectFee, (v) => s.st.reconnectFee = v),
            nt(c, 'REGIDESO : location de compteur (FC)', s.st.meterRent, (v) => s.st.meterRent = v),
            nt(c, 'SNEL : abonnement fixe (FC)', s.st.snelFixed, (v) => s.st.snelFixed = v),
            nt(c, 'SNEL : entretien compteur (FC)', s.st.snelMeter, (v) => s.st.snelMeter = v),
            const Divider(),
            ...keys.map((k) {
              final p = k.split('|');
              final tr = s.st.tariffs[k]!;
              return ExpansionTile(
                title: Text('${p[0] == 'R' ? 'REGIDESO' : 'SNEL'} — ${p[1]}'),
                children: [
                  for (var i = 0; i < tr.length; i++)
                    nt(c, tr[i][0] >= big ? 'Au-delà : prix unitaire (FC)' : "Jusqu'à ${fmt(tr[i][0], 0)} : prix unitaire (FC)", tr[i][1],
                        (v) => tr[i][1] = v),
                ],
              );
            }),
          ]),
        );
      });
}

// ---------- espace abonné ----------
class AbonneShell extends StatelessWidget {
  final Store s;
  const AbonneShell(this.s, {super.key});
  @override
  Widget build(BuildContext context) => Live(s, (c) {
        final x = s.subs.firstWhere((e) => e.id == s.meId);
        final inv = s.invoices.where((i) => i.subId == x.id).toList().reversed.toList();
        final rd = s.readings.where((r) => r.subId == x.id).toList().reversed.take(6).toList();
        final due = s.totalDue(x.id);
        return Scaffold(
          appBar: AppBar(title: const Text('Mon espace'), actions: [
            IconButton(tooltip: 'Déconnexion', icon: const Icon(Icons.logout), onPressed: s.logout),
          ]),
          body: ListView(padding: const EdgeInsets.all(12), children: [
            Card(
              color: uColor(x.utility),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: DefaultTextStyle(
                  style: TextStyle(color: x.utility == 'R' ? Colors.white : Colors.black),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(x.name, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                    Text('${utilName(x.utility)} · client ${x.clientNo} · compteur ${x.meterNo}'),
                    const SizedBox(height: 12),
                    const Text('Total à payer'),
                    Text(cdf(due), style: const TextStyle(fontSize: 26, fontWeight: FontWeight.bold)),
                    Text('≈ ${fmt(due / s.st.rate)} USD'),
                    if (x.status != 'actif') const Text('Service coupé : régularisez votre situation.'),
                  ]),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Text('Mes factures', style: Theme.of(c).textTheme.titleMedium),
            if (inv.isEmpty) const Padding(padding: EdgeInsets.all(16), child: Text('Aucune facture.')),
            ...inv.map((i) => InvoiceTile(s, i)),
            const SizedBox(height: 12),
            Text('Historique de consommation', style: Theme.of(c).textTheme.titleMedium),
            ...rd.map((r) => ListTile(
                dense: true,
                leading: const Icon(Icons.show_chart),
                title: Text('${r.period} : ${fmt(r.consumption)} ${unitOf(x.utility)}'),
                subtitle: Text('Index ${fmt(r.oldIndex, 0)} → ${fmt(r.newIndex, 0)}${r.anomaly != 'none' ? ' (estimée)' : ''}'))),
          ]),
        );
      });
}
