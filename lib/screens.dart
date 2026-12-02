import 'dart:convert';
import 'package:flutter/material.dart';
import 'capture.dart';
import 'common.dart';
import 'store.dart';
import 'screens_b.dart';
import 'screens_c.dart';

export 'screens_b.dart';
export 'screens_c.dart';
export 'common.dart';

// ---------- connexion ----------
class LoginPage extends StatefulWidget {
  final Store s;
  const LoginPage(this.s, {super.key});
  @override
  State<LoginPage> createState() => _LoginState();
}

class _LoginState extends State<LoginPage> {
  String role = 'recouvreur';
  final user = TextEditingController(), pass = TextEditingController();
  String? err;
  bool busy = false;

  Future<void> enter() async {
    final s = widget.s;
    final u = user.text.trim();
    if (s.serverMode) {
      if (u.isEmpty || pass.text.isEmpty) {
        setState(() => err = 'Identifiant et mot de passe requis');
        return;
      }
      setState(() {
        busy = true;
        err = null;
      });
      final e = await s.loginServer(u, pass.text);
      if (mounted) {
        setState(() {
          busy = false;
          err = e;
        });
      }
      return;
    }
    // Mode démonstration local (aucun serveur configuré)
    if (role == 'abonne') {
      final m = s.subs.where((x) => x.clientNo == u).toList();
      if (m.isEmpty) {
        setState(() => err = 'N° client introuvable');
        return;
      }
      s.loginAbonne(m.first);
    } else {
      if (u.isEmpty) {
        setState(() => err = 'Saisissez votre nom');
        return;
      }
      s.loginStaff(role, u);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.s;
    return Scaffold(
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
              if (!s.serverMode) ...[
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
              ],
              if (s.loginNotice.isNotEmpty)
                Padding(padding: const EdgeInsets.only(bottom: 12), child: Text(s.loginNotice, style: const TextStyle(color: Colors.deepOrange))),
              TextField(
                controller: user,
                autofillHints: const [AutofillHints.username],
                onSubmitted: (_) => enter(),
                decoration: InputDecoration(
                  labelText: s.serverMode ? 'Identifiant (abonné : n° client)' : (role == 'abonne' ? 'N° client' : 'Votre nom'),
                  border: const OutlineInputBorder(),
                ),
              ),
              if (s.serverMode) ...[
                const SizedBox(height: 12),
                TextField(
                  controller: pass,
                  obscureText: true,
                  autofillHints: const [AutofillHints.password],
                  onSubmitted: (_) => enter(),
                  decoration: const InputDecoration(labelText: 'Mot de passe', border: OutlineInputBorder()),
                ),
              ],
              if (err != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(err!, style: const TextStyle(color: Colors.red))),
              const SizedBox(height: 16),
              FilledButton(onPressed: busy ? null : enter, child: Text(busy ? 'Connexion…' : 'Se connecter')),
              const SizedBox(height: 8),
              TextButton.icon(
                  onPressed: () => showSyncDialog(context, s),
                  icon: const Icon(Icons.cloud_sync),
                  label: const Text('Serveur de synchronisation')),
              if (!s.serverMode && s.subs.isEmpty)
                TextButton(onPressed: s.loadDemo, child: const Text('Charger des données de démonstration')),
              if (!s.serverMode)
                const Text('Mode démonstration local : aucun serveur configuré, aucune vraie authentification.',
                    textAlign: TextAlign.center, style: TextStyle(color: Colors.grey, fontSize: 12)),
            ],
          ),
        ),
      ),
    );
  }
}

// ---------- espace personnel (recouvreur, chef, admin) ----------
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
        SyncButton(s),
        PopupMenuButton<String>(
          onSelected: (v) {
            if (v == 'audit') Navigator.push(context, MaterialPageRoute(builder: (_) => AuditPage(s)));
            if (v == 'settings') Navigator.push(context, MaterialPageRoute(builder: (_) => SettingsPage(s)));
            if (v == 'users') Navigator.push(context, MaterialPageRoute(builder: (_) => UsersPage(s)));
            if (v == 'pw') showPasswordDialog(context, s);
            if (v == 'out') s.logout();
          },
          itemBuilder: (_) => [
            const PopupMenuItem(value: 'audit', child: Text("Journal d'audit")),
            if (s.isChef) const PopupMenuItem(value: 'settings', child: Text('Paramètres, tarifs, mentions légales')),
            if (s.isChef && s.serverMode) const PopupMenuItem(value: 'users', child: Text('Comptes utilisateurs')),
            if (s.serverMode) const PopupMenuItem(value: 'pw', child: Text('Changer mon mot de passe')),
            const PopupMenuItem(value: 'out', child: Text('Déconnexion')),
          ],
        ),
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
        final pend = s.corrections.where((x) => x.status == 'pending').toList();
        final proposed = s.cuts.where((o) => o.status == 'proposed').length;
        final rateOld = s.st.rateAt == 0 || t.difference(DateTime.fromMillisecondsSinceEpoch(s.st.rateAt)).inHours > 36;
        return ListView(padding: const EdgeInsets.all(12), children: [
          Text('Bonjour ${s.user}', style: Theme.of(c).textTheme.headlineSmall),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: [
            stat('Abonnés', '${s.subs.length}', Icons.people),
            stat('Impayés', cdf(unpaid), Icons.warning_amber),
            stat("Encaissé aujourd'hui", cdf(today), Icons.payments),
            stat('Abonnés coupés', '${s.subs.where((x) => x.status == 'coupé').length}', Icons.power_off),
          ]),
          Card(
            child: ListTile(
              leading: const Icon(Icons.currency_exchange),
              title: Text('Taux : 1 USD = ${fmt(s.st.rate, 0)} FC'),
              subtitle: Text(s.st.rateAt == 0
                  ? "Jamais mis à jour par le chef d'agence"
                  : 'Mis à jour le ${fdate(DateTime.fromMillisecondsSinceEpoch(s.st.rateAt))}'),
              trailing: rateOld ? const Icon(Icons.warning, color: Colors.orange) : null,
            ),
          ),
          if (!s.isChef && pend.isNotEmpty)
            Card(child: ListTile(leading: const Icon(Icons.hourglass_top), title: Text('${pend.length} correction(s) de relevé en attente de validation du chef'))),
          if (s.isChef && proposed > 0)
            Card(child: ListTile(leading: const Icon(Icons.power_off), title: Text('$proposed proposition(s) de coupure à valider'), subtitle: const Text('Onglet Coupures'))),
          if (s.isChef && pend.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text('Corrections de relevés à valider (${pend.length})', style: Theme.of(c).textTheme.titleMedium),
            ...pend.map((x) {
              final rd = s.readings.where((r) => r.id == x.readingId).firstOrNull;
              return Card(
                child: ListTile(
                  title: Text('${s.sub(x.subId).name} : index ${rd == null ? '?' : fmt(rd.newIndex, 0)} → ${fmt(x.newIndex, 0)}'),
                  subtitle: Text('Motif : ${x.reason}\nDemandé par ${x.by} le ${fdate(x.date)}'),
                  isThreeLine: true,
                  trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                    IconButton(
                        tooltip: 'Approuver',
                        icon: const Icon(Icons.check_circle, color: Colors.green),
                        onPressed: () {
                          final e = s.decideCorrection(x, true);
                          if (e != null) snack(c, e);
                        }),
                    IconButton(
                        tooltip: 'Refuser',
                        icon: const Icon(Icons.cancel, color: Colors.red),
                        onPressed: () {
                          final e = s.decideCorrection(x, false);
                          if (e != null) snack(c, e);
                        }),
                  ]),
                ),
              );
            }),
          ],
          const SizedBox(height: 16),
          Text('Derniers paiements', style: Theme.of(c).textTheme.titleMedium),
          if (s.payments.isEmpty) const Padding(padding: EdgeInsets.all(16), child: Text('Aucun paiement enregistré.')),
          ...s.payments.take(10).map((p) => ListTile(
                dense: true,
                leading: const Icon(Icons.check_circle, color: Colors.green),
                title: Text(s.sub(p.subId).name),
                subtitle: Text('${p.method} · ${fdate(p.date)}'),
                trailing: Text(cdf(p.amountCdf)),
              )),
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
                (!widget.readingMode || !x.prepaid) &&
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
                            : 'N° ${x.clientNo} · ${x.category}${x.prepaid ? ' · prépayé' : ''} · ${x.quarter}'),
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

class PlanCard extends StatelessWidget {
  final Store s;
  final Subscriber x;
  const PlanCard(this.s, this.x, {super.key});
  @override
  Widget build(BuildContext context) {
    final p = s.activePlan(x.id);
    if (p == null) {
      final od = s.overdueInvoices(x.id);
      if (!s.isChef || od.isEmpty) return const SizedBox.shrink();
      return OutlinedButton.icon(
        icon: const Icon(Icons.event_repeat),
        label: Text("Créer un plan d'apurement (${cdf(od.fold<double>(0, (a, i) => a + i.balance))})"),
        onPressed: () async {
          final n = await askNumber(context, "Nombre d'échéances mensuelles (2 à 12)", 3);
          if (n == null) return;
          final e = s.createPlan(x.id, n.round());
          if (e != null && context.mounted) snack(context, e);
        },
      );
    }
    final done = s.planDone(p), ok = s.planOk(p);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text("Plan d'apurement", style: TextStyle(fontWeight: FontWeight.bold)),
          Text('Dette de ${cdf(p.total)} · payé depuis la signature : ${cdf(s.planPaid(p))}'),
          Text(done ? 'Soldé' : (ok ? 'À jour : coupure suspendue' : 'EN RETARD : le plan ne protège plus de la coupure'),
              style: TextStyle(fontWeight: FontWeight.bold, color: done || ok ? Colors.green : Colors.red)),
          ...p.inst.map((i) => Text('• ${fdate(i.due)} : ${cdf(i.amount)}')),
          if (s.isChef) TextButton(onPressed: () => s.cancelPlan(p), child: const Text('Annuler le plan')),
        ]),
      ),
    );
  }
}

class SubscriberPage extends StatelessWidget {
  final Store s;
  final String id;
  const SubscriberPage(this.s, this.id, {super.key});
  @override
  Widget build(BuildContext context) => Live(s, (c) {
        final x = s.sub(id);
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
            if (x.prepaid)
              const Card(
                  child: Padding(
                      padding: EdgeInsets.all(12),
                      child: Text('Compteur prépayé (STS) : pas de relevé ni de facture mensuelle. La vente de crédit passe par le système de vente du fournisseur (voir la documentation).')))
            else
              FilledButton.icon(
                  onPressed: () => Navigator.push(c, MaterialPageRoute(builder: (_) => ReadingPage(s, x))),
                  icon: const Icon(Icons.speed),
                  label: const Text('Nouveau relevé')),
            const SizedBox(height: 8),
            PlanCard(s, x),
            if (s.isChef && s.serverMode)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.key),
                  label: const Text("Créer / réinitialiser l'accès de l'abonné"),
                  onPressed: () async {
                    try {
                      final pw = await s.subscriberAccess(x);
                      if (c.mounted) await showSecret(c, "Accès de l'abonné", x.clientNo.toLowerCase(), pw);
                    } catch (e) {
                      if (c.mounted) snack(c, '$e');
                    }
                  },
                ),
              ),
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
  late bool working, prepaid;
  final c = <String, TextEditingController>{};

  @override
  void initState() {
    super.initState();
    final e = widget.edit;
    u = e?.utility ?? 'R';
    cat = e?.category ?? cats(u).first;
    working = e?.meterWorking ?? true;
    prepaid = e?.prepaid ?? false;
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

  Widget fld(String k, String label, {bool numeric = false, bool enabled = true}) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: TextField(
          controller: c[k],
          enabled: enabled,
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
    // Les champs sensibles ne sont modifiables que par le chef (le serveur le vérifie aussi).
    if (widget.edit == null || s.isChef || !s.serverMode) {
      x.utility = u;
      x.category = cat;
      x.clientNo = no;
      x.forfait = num_(c['forfait']!.text) ?? 0;
      x.meterWorking = working;
      x.prepaid = prepaid;
    }
    x.name = name;
    x.phone = c['phone']!.text.trim();
    x.address = c['address']!.text.trim();
    x.quarter = c['quarter']!.text.trim();
    x.siteNo = c['site']!.text.trim();
    x.meterNo = c['meter']!.text.trim();
    if (widget.edit == null || s.isChef) x.lastIndex = num_(c['index']!.text) ?? 0;
    s.saveSub(x, widget.edit == null);
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.s;
    final locked = widget.edit != null && s.serverMode && !s.isChef;
    return Scaffold(
      appBar: AppBar(title: Text(widget.edit == null ? 'Nouvel abonné' : "Modifier l'abonné")),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        if (locked)
          const Padding(
              padding: EdgeInsets.only(bottom: 12),
              child: Text("Fournisseur, catégorie, n° client, type de compteur, forfait et index ne peuvent être modifiés que par le chef d'agence.", style: TextStyle(color: Colors.deepOrange))),
        DropdownButtonFormField<String>(
          value: u,
          decoration: const InputDecoration(labelText: 'Fournisseur', border: OutlineInputBorder()),
          items: const [
            DropdownMenuItem(value: 'R', child: Text('REGIDESO (eau)')),
            DropdownMenuItem(value: 'S', child: Text('SNEL (électricité)')),
          ],
          onChanged: locked ? null : (v) => setState(() {
            u = v!;
            cat = cats(u).first;
          }),
        ),
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(
          value: cat,
          decoration: const InputDecoration(labelText: 'Catégorie', border: OutlineInputBorder()),
          items: cats(u).map((e) => DropdownMenuItem(value: e, child: Text(e))).toList(),
          onChanged: locked ? null : (v) => setState(() => cat = v!),
        ),
        const SizedBox(height: 12),
        fld('name', 'Nom complet'),
        fld('client', 'N° client', enabled: !locked),
        fld('site', 'N° site / point de livraison'),
        fld('meter', 'N° compteur'),
        fld('address', 'Adresse'),
        fld('quarter', 'Quartier'),
        fld('phone', 'Téléphone (Mobile Money)'),
        fld('index', 'Index initial / dernier index', numeric: true, enabled: !locked),
        SwitchListTile(
            title: const Text('Compteur fonctionnel'),
            subtitle: const Text('Sinon : facturation au forfait mensuel'),
            value: working,
            onChanged: locked ? null : (v) => setState(() => working = v)),
        if (!working) fld('forfait', 'Forfait mensuel (m³ ou kWh)', numeric: true, enabled: !locked),
        SwitchListTile(
            title: const Text('Compteur prépayé (STS / Cashpower)'),
            subtitle: const Text('Pas de relevé ni de facture mensuelle'),
            value: prepaid,
            onChanged: locked ? null : (v) => setState(() => prepaid = v)),
        const SizedBox(height: 8),
        FilledButton(onPressed: save, child: const Text('Enregistrer')),
      ]),
    );
  }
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
  String? photo, gpsErr;
  Gps? gps;
  bool gpsBusy = false, saving = false;
  Subscriber get x => widget.sub;

  @override
  void initState() {
    super.initState();
    _locate();
  }

  Future<void> _locate() async {
    setState(() {
      gpsBusy = true;
      gpsErr = null;
    });
    try {
      final g = await getGps();
      if (mounted) {
        setState(() {
          gps = g;
          gpsBusy = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          gpsErr = '$e';
          gpsBusy = false;
        });
      }
    }
  }

  Future<void> _photo() async {
    try {
      final b = await takePhoto();
      if (b != null && mounted) setState(() => photo = b);
    } catch (e) {
      if (mounted) snack(context, '$e');
    }
  }

  Future<void> submit() async {
    final s = widget.s;
    double? idx;
    final a = x.meterWorking ? an : 'forfait';
    if (a != 'forfait' && photo == null) {
      snack(context, 'La photo du compteur est obligatoire');
      return;
    }
    if (x.meterWorking && an == 'none') {
      idx = num_(ctl.text);
      if (idx == null) {
        snack(context, 'Saisissez le nouvel index');
        return;
      }
      if (idx < x.lastIndex) {
        await confirm(context, 'Index refusé',
            "Le nouvel index est inférieur à l'ancien (${fmt(x.lastIndex, 0)}). Vérifiez la saisie. S'il s'agit d'un compteur remplacé, le chef d'agence doit le traiter.",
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
    var noteTxt = note.text.trim();
    if (gps == null) {
      if (!mounted) return;
      final ok = await confirm(context, 'GPS indisponible',
          'Le relevé sera enregistré SANS localisation et signalé au chef. Continuer ?');
      if (ok != true) return;
      noteTxt = '${noteTxt.isEmpty ? '' : '$noteTxt · '}GPS indisponible';
    }
    setState(() => saving = true);
    final inv = s.createReading(x,
        newIndex: idx ?? x.lastIndex, anomaly: a, note: noteTxt,
        lat: gps?.lat, lng: gps?.lng, gpsAt: gps?.at, photoB64: photo);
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
                trailing: Text('${fmt(x.lastIndex, 0)} $u', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)))),
        if (!x.meterWorking)
          Card(child: Padding(padding: const EdgeInsets.all(12), child: Text('Compteur non fonctionnel : facturation au forfait de ${fmt(x.forfait)} $u.')))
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
            const Card(child: Padding(padding: EdgeInsets.all(12), child: Text('Consommation estimée sur la moyenne des 3 derniers relevés (ou valeur par défaut).'))),
        ],
        if (cons != null)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Text(cons < 0 ? "Index inférieur à l'ancien !" : 'Consommation : ${fmt(cons)} $u · facture estimée : ${cdf(est!)}',
                style: TextStyle(fontWeight: FontWeight.bold, color: cons < 0 ? Colors.red : null)),
          ),
        const SizedBox(height: 8),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Preuve du relevé', style: Theme.of(context).textTheme.titleSmall),
              const SizedBox(height: 8),
              if (photo != null)
                Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: ClipRRect(borderRadius: BorderRadius.circular(8), child: Image.memory(base64Decode(photo!), height: 160, fit: BoxFit.cover))),
              OutlinedButton.icon(
                  onPressed: _photo,
                  icon: const Icon(Icons.photo_camera),
                  label: Text(photo == null ? (x.meterWorking ? 'Photo du compteur (obligatoire)' : 'Photo du compteur (facultative)') : 'Reprendre la photo')),
              const SizedBox(height: 8),
              Row(children: [
                Icon(gps != null ? Icons.gps_fixed : Icons.gps_off, color: gps != null ? Colors.green : Colors.red),
                const SizedBox(width: 8),
                Expanded(
                    child: Text(gpsBusy
                        ? 'Recherche de la position…'
                        : gps != null
                            ? 'GPS : ${gps!.lat.toStringAsFixed(5)}, ${gps!.lng.toStringAsFixed(5)} (±${gps!.accuracy.round()} m)'
                            : 'GPS : ${gpsErr ?? 'indisponible'}')),
                if (!gpsBusy) IconButton(tooltip: 'Réessayer', onPressed: _locate, icon: const Icon(Icons.refresh)),
              ]),
            ]),
          ),
        ),
        const SizedBox(height: 12),
        TextField(controller: note, decoration: const InputDecoration(labelText: 'Observation (facultatif)', border: OutlineInputBorder())),
        const SizedBox(height: 16),
        FilledButton.icon(
            onPressed: saving ? null : submit,
            icon: const Icon(Icons.receipt_long),
            label: const Text('Enregistrer et générer la facture')),
      ]),
    );
  }
}
