import 'package:flutter/material.dart';
import 'common.dart';
import 'store.dart';
import 'screens_b.dart';
import 'ui.dart';

// ---------- synchronisation ----------
class SyncButton extends StatelessWidget {
  final Store s;
  const SyncButton(this.s, {super.key});
  @override
  Widget build(BuildContext context) => Live(
      s,
      (c) => IconButton(
            tooltip: s.syncMsg,
            icon: s.syncing
                ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                : Icon(!s.online ? Icons.cloud_off : (s.dirty.isEmpty ? Icons.cloud_done : Icons.cloud_upload)),
            onPressed: () => showSyncDialog(c, s),
          ));
}

Future<void> showSyncDialog(BuildContext c, Store s) {
  final url = TextEditingController(text: s.apiUrl);
  return showDialog(
    context: c,
    builder: (d) => AlertDialog(
      title: const Text('Synchronisation'),
      content: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(s.syncMsg, style: const TextStyle(fontWeight: FontWeight.bold)),
          Text("${s.dirty.length} modification(s) en attente d'envoi · appareil ${s.deviceId}"),
          if (s.syncWarn.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Text(s.syncWarn, style: const TextStyle(color: Colors.deepOrange))),
          const SizedBox(height: 12),
          TextField(
              controller: url,
              decoration: const InputDecoration(labelText: 'URL du serveur', hintText: 'https://….workers.dev', border: OutlineInputBorder())),
        ]),
      ),
      actions: [
        TextButton(
            onPressed: () async {
              if (s.dirty.isNotEmpty) {
                await confirm(d, 'Données non envoyées', "Des modifications n'ont pas encore été envoyées au serveur. Connectez-vous et synchronisez avant d'effacer.", cancel: false);
                return;
              }
              final ok = await confirm(d, 'Effacer les données locales', 'Efface les données de CET appareil. Les données du serveur ne sont pas touchées.');
              if (ok == true && d.mounted) {
                s.resetLocal();
                Navigator.pop(d);
              }
            },
            child: const Text('Effacer les données locales')),
        if (s.token.isNotEmpty) TextButton(onPressed: () { Navigator.pop(d); s.sync(); }, child: const Text('Synchroniser')),
        TextButton(onPressed: () => Navigator.pop(d), child: const Text('Fermer')),
        FilledButton(
            onPressed: () {
              s.setConfig(url.text);
              Navigator.pop(d);
            },
            child: const Text('Enregistrer')),
      ],
    ),
  );
}

// ---------- compte ----------
Future<void> showPasswordDialog(BuildContext c, Store s) {
  final old = TextEditingController(), neu = TextEditingController();
  return showDialog(
    context: c,
    builder: (d) => AlertDialog(
      title: const Text('Changer mon mot de passe'),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        TextField(controller: old, obscureText: true, decoration: const InputDecoration(labelText: 'Mot de passe actuel', border: OutlineInputBorder())),
        const SizedBox(height: 12),
        TextField(controller: neu, obscureText: true, decoration: const InputDecoration(labelText: 'Nouveau mot de passe (8 caractères min.)', border: OutlineInputBorder())),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(d), child: const Text('Annuler')),
        FilledButton(
            onPressed: () async {
              final e = await s.changePassword(old.text, neu.text);
              if (d.mounted) Navigator.pop(d);
              if (c.mounted) snack(c, e ?? 'Mot de passe modifié');
            },
            child: const Text('Valider')),
      ],
    ),
  );
}

class UsersPage extends StatefulWidget {
  final Store s;
  const UsersPage(this.s, {super.key});
  @override
  State<UsersPage> createState() => _UsersState();
}

class _UsersState extends State<UsersPage> {
  late Future<List<Map<String, dynamic>>> f;
  @override
  void initState() {
    super.initState();
    f = widget.s.listUsers();
  }

  void reload() => setState(() => f = widget.s.listUsers());

  Future<void> create() async {
    final s = widget.s;
    final user = TextEditingController(), name = TextEditingController();
    final roles = s.role == 'admin' ? ['recouvreur', 'chef', 'admin'] : ['recouvreur'];
    var role = roles.first;
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => StatefulBuilder(
        builder: (d, set) => AlertDialog(
          title: const Text('Nouveau compte du personnel'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(controller: user, decoration: const InputDecoration(labelText: 'Identifiant (sans espace)', border: OutlineInputBorder())),
            const SizedBox(height: 12),
            TextField(controller: name, decoration: const InputDecoration(labelText: 'Nom complet', border: OutlineInputBorder())),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
                value: role,
                items: roles.map((e) => DropdownMenuItem(value: e, child: Text(e))).toList(),
                onChanged: (v) => set(() => role = v!)),
            const SizedBox(height: 8),
            const Text('Un mot de passe sera généré et affiché une seule fois.', style: TextStyle(fontSize: 12, color: Colors.grey)),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Annuler')),
            FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('Créer')),
          ],
        ),
      ),
    );
    if (ok != true) return;
    try {
      final r = await s.createUser(user.text.trim().toLowerCase(), name.text.trim(), role);
      if (mounted) await showSecret(context, 'Compte créé', r['username'] as String, r['password'] as String);
      reload();
    } catch (e) {
      if (mounted) snack(context, '$e');
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Comptes utilisateurs')),
        floatingActionButton: FloatingActionButton.extended(onPressed: create, icon: const Icon(Icons.person_add), label: const Text('Nouveau compte')),
        body: FutureBuilder<List<Map<String, dynamic>>>(
          future: f,
          builder: (_, snap) {
            if (snap.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
            if (snap.hasError) return Center(child: Padding(padding: const EdgeInsets.all(24), child: Text('${snap.error}')));
            final list = snap.data!;
            return ListView(children: [
              const Padding(
                  padding: EdgeInsets.all(12),
                  child: Text("Les comptes des abonnés se créent depuis leur fiche (bouton « Créer / réinitialiser l'accès de l'abonné »).", style: TextStyle(color: Colors.grey))),
              ...list.map((u) {
                final active = u['active'] == 1 || u['active'] == true;
                return ListTile(
                  leading: CircleAvatar(child: Icon(u['role'] == 'abonne' ? Icons.person : Icons.badge)),
                  title: Text('${u['name']}'),
                  subtitle: Text('${u['username']} · ${u['role']}${active ? '' : ' · désactivé'}'),
                  trailing: PopupMenuButton<String>(
                    onSelected: (v) async {
                      try {
                        if (v == 'reset') {
                          final r = await widget.s.updateUser(u['id'] as String, {'reset': true});
                          if (context.mounted) await showSecret(context, 'Nouveau mot de passe', '${u['username']}', r['password'] as String);
                        } else if (v == 'delete') {
                          final ok = await confirm(context, 'Supprimer le compte', 'Supprimer définitivement le compte « ${u['username']} » ? Ses actions passées restent dans le journal d\'audit.');
                          if (ok != true) return;
                          await widget.s.updateUser(u['id'] as String, {'delete': true});
                        } else {
                          await widget.s.updateUser(u['id'] as String, {'active': !active});
                        }
                        reload();
                      } catch (e) {
                        if (context.mounted) snack(context, '$e');
                      }
                    },
                    itemBuilder: (_) => [
                      const PopupMenuItem(value: 'reset', child: Text('Réinitialiser le mot de passe')),
                      PopupMenuItem(value: 'toggle', child: Text(active ? 'Désactiver' : 'Réactiver')),
                      const PopupMenuItem(value: 'delete', child: Text('Supprimer le compte')),
                    ],
                  ),
                );
              }),
            ]);
          },
        ),
      );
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
          appBar: AppBar(title: const Text('Paramètres, tarifs, mentions légales')),
          body: ListView(children: [
            const Card(
                margin: EdgeInsets.all(12),
                color: Color(0xFFFFF3CD),
                child: Padding(
                    padding: EdgeInsets.all(12),
                    child: Text(
                        "Seuls les tarifs REGIDESO « Domestique » viennent de la facture fournie. Tous les autres tarifs (SNEL et catégories non domestiques) sont des VALEURS D'EXEMPLE : saisissez les tarifs officiels en vigueur. Vérifiez aussi les mentions légales.",
                        style: TextStyle(color: Colors.black87)))),
            ListTile(
              title: const Text('Taux de change (FC pour 1 USD)'),
              subtitle: Text(s.st.rateAt == 0 ? 'jamais mis à jour' : 'mis à jour le ${fdate(DateTime.fromMillisecondsSinceEpoch(s.st.rateAt))}'),
              trailing: Text(fmt(s.st.rate, 0)),
              onTap: () async {
                final r = await askNumber(c, 'Taux du jour (FC pour 1 USD)', s.st.rate);
                if (r != null && r > 0) {
                  s.st.rate = r;
                  s.st.rateAt = DateTime.now().millisecondsSinceEpoch;
                  s.touch('Taux de change mis à jour : ${fmt(r, 0)} FC');
                }
              },
            ),
            nt(c, 'TVA (%)', s.st.tva, (v) => s.st.tva = v),
            nt(c, 'Pénalité de retard (% du HT)', s.st.penaltyRate, (v) => s.st.penaltyRate = v),
            nt(c, 'Délai de paiement (jours)', s.st.dueDays.toDouble(), (v) => s.st.dueDays = v.round()),
            nt(c, 'Seuil de coupure (factures échues impayées)', s.st.cutThreshold.toDouble(), (v) => s.st.cutThreshold = v.round()),
            nt(c, 'Frais de rétablissement (FC)', s.st.reconnectFee, (v) => s.st.reconnectFee = v),
            nt(c, 'REGIDESO : location de compteur (FC)', s.st.meterRent, (v) => s.st.meterRent = v),
            nt(c, 'SNEL : abonnement fixe (FC)', s.st.snelFixed, (v) => s.st.snelFixed = v),
            nt(c, 'SNEL : entretien compteur (FC)', s.st.snelMeter, (v) => s.st.snelMeter = v),
            const Divider(),
            ListTile(
              leading: const Icon(Icons.auto_awesome),
              title: const Text('Générer des données de démonstration'),
              subtitle: const Text('8 abonnés, 3 mois de relevés, factures et paiements : idéal pour une présentation'),
              onTap: () async {
                final ok = await confirm(c, 'Données de démonstration', 'Ajoute des abonnés fictifs à la base partagée. À utiliser uniquement pour tester ou présenter. Continuer ?');
                if (ok == true) {
                  s.loadDemo();
                  if (c.mounted) snack(c, 'Données de démonstration générées');
                }
              },
            ),
            const Divider(),
            for (final u in ['R', 'S'])
              ExpansionTile(
                title: Text('Mentions légales de la facture : ${utilName(u)}'),
                children: legalKeys.entries.map((e) {
                  final v = s.st.legal[u]?[e.key] ?? '';
                  return ListTile(
                    title: Text(e.value),
                    subtitle: Text(v.isEmpty ? '(vide)' : v),
                    onTap: () async {
                      final r = await askText(c, e.value, v);
                      if (r != null) {
                        (s.st.legal[u] ??= {})[e.key] = r;
                        s.touch('Mention légale modifiée : ${utilName(u)} / ${e.value}');
                      }
                    },
                  );
                }).toList(),
              ),
            const Divider(),
            ...keys.map((k) {
              final p = k.split('|');
              final tr = s.st.tariffs[k]!;
              return ExpansionTile(
                title: Text('${p[0] == 'R' ? 'REGIDESO' : 'SNEL'} — ${p[1]}'),
                children: [
                  for (var i = 0; i < tr.length; i++)
                    nt(c, tr[i][0] >= big ? 'Au-delà : prix unitaire (FC)' : "Jusqu'à ${fmt(tr[i][0], 0)} : prix unitaire (FC)", tr[i][1], (v) => tr[i][1] = v),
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
        final appBar = AppBar(title: const Text('Mon espace'), actions: [
          SyncButton(s),
          if (s.serverMode) IconButton(tooltip: 'Mon mot de passe', icon: const Icon(Icons.key), onPressed: () => showPasswordDialog(c, s)),
          IconButton(tooltip: 'Déconnexion', icon: const Icon(Icons.logout), onPressed: s.logout),
        ]);
        if (!s.subs.any((e) => e.id == s.meId)) {
          return Scaffold(
              appBar: appBar,
              body: Center(
                  child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        if (s.syncing) const CircularProgressIndicator(),
                        const SizedBox(height: 16),
                        Text(s.syncing ? 'Récupération de vos données…' : 'Vos données ne sont pas encore disponibles (${s.syncMsg}).', textAlign: TextAlign.center),
                        if (!s.syncing) FilledButton(onPressed: s.sync, child: const Text('Réessayer')),
                      ]))));
        }
        final x = s.sub(s.meId);
        final inv = s.invoices.where((i) => i.subId == x.id).toList().reversed.toList();
        final unpaid = s.invoices.where((i) => i.subId == x.id && i.balance > 0).toList();
        final rd = s.readings.where((r) => r.subId == x.id).toList().reversed.take(6).toList();
        final due = s.totalDue(x.id);
        return Scaffold(
          appBar: appBar,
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
            if (unpaid.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: FilledButton.icon(
                    onPressed: () => showPay(c, s, unpaid.first),
                    icon: const Icon(Icons.phone_android),
                    label: Text('Payer ma facture la plus ancienne (${cdf(unpaid.first.balance)})')),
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
