// Test de bout en bout du Worker avec une base SQLite locale simulant D1.
import { DatabaseSync } from 'node:sqlite';
import { readFileSync } from 'node:fs';
import worker from '../src/index.js';

const sqlite = new DatabaseSync(':memory:');
sqlite.exec(readFileSync(new URL('../schema.sql', import.meta.url), 'utf8'));
class Stmt {
  constructor(sql) { this.sql = sql; this.p = []; }
  bind(...a) { this.p = a; return this; }
  async first() { return sqlite.prepare(this.sql).get(...this.p) ?? null; }
  async all() { return { results: sqlite.prepare(this.sql).all(...this.p).map((r) => ({ ...r })) }; }
  async run() { const r = sqlite.prepare(this.sql).run(...this.p); return { meta: { changes: Number(r.changes) } }; }
}
const env = {
  DB: { prepare: (s) => new Stmt(s), batch: async (a) => { for (const s of a) await s.run(); } },
  JWT_SECRET: 'x'.repeat(40), SETUP_CODE: 'setup-123', MM_PROVIDER: 'mock', MM_CALLBACK_SECRET: 'cb-secret', PBKDF2_ITER: '1000',
};
let fails = 0;
const ok = (c, m) => { console.log((c ? 'OK   ' : 'ECHEC') + ' ' + m); if (!c) fails++; };
async function call(path, { method = 'GET', body, token } = {}) {
  const r = await worker.fetch(new Request('https://api.test' + path, {
    method, headers: { 'Content-Type': 'application/json', ...(token ? { Authorization: 'Bearer ' + token } : {}) },
    body: body ? JSON.stringify(body) : undefined,
  }), env);
  return { s: r.status, j: await r.json() };
}
const now = Date.now();
const sync = (token, changes, since = 0) => call('/sync', { method: 'POST', token, body: { since, changes } });
const ch = (kind, id, data, ts = now) => ({ kind, id, data: { id, ...data }, updated_at: ts });

ok((await call('/auth/status')).j.initialized === false, 'statut : non initialisé avant la création de l\'admin');
// --- comptes
ok((await call('/auth/bootstrap', { method: 'POST', body: { setup_code: 'faux', username: 'admin', password: 'motdepasse1' } })).s === 403, 'bootstrap refusé avec un mauvais code');
ok((await call('/auth/bootstrap', { method: 'POST', body: { setup_code: 'setup-123', username: 'admin', password: 'motdepasse1' } })).s === 200, 'bootstrap admin');
ok((await call('/auth/bootstrap', { method: 'POST', body: { setup_code: 'setup-123', username: 'x2', password: 'motdepasse1' } })).s === 409, 'bootstrap impossible une 2e fois');
const adm = (await call('/auth/login', { method: 'POST', body: { username: 'admin', password: 'motdepasse1' } })).j.token;
ok(!!adm, 'login admin');
ok((await call('/auth/status')).j.initialized === true, 'statut : initialisé après la création de l\'admin');
const mk = async (role, username, extra = {}) => (await call('/admin/users', { method: 'POST', token: adm, body: { role, username, name: username, ...extra } })).j;
const chefU = await mk('chef', 'chef1'); const recU = await mk('recouvreur', 'rec1');
const chef = (await call('/auth/login', { method: 'POST', body: { username: 'chef1', password: chefU.password } })).j.token;
const rec = (await call('/auth/login', { method: 'POST', body: { username: 'rec1', password: recU.password } })).j.token;
ok(!!chef && !!rec, 'comptes chef et recouvreur générés');
ok((await call('/admin/users', { method: 'POST', token: chef, body: { role: 'admin', username: 'hack', name: 'h' } })).s === 403, 'un chef ne peut pas créer un admin');
ok((await call('/admin/users', { method: 'POST', token: rec, body: { role: 'abonne', username: 'z' } })).s === 403, 'un recouvreur ne peut pas créer de comptes');
for (let i = 0; i < 5; i++) await call('/auth/login', { method: 'POST', body: { username: 'rec1', password: 'mauvais' + i } });
ok((await call('/auth/login', { method: 'POST', body: { username: 'rec1', password: recU.password } })).s === 429, 'verrouillage après 5 échecs');
ok((await call('/sync', { method: 'POST', body: {} })).s === 401, 'sync sans jeton refusée');

// --- données de base (le recouvreur crée 2 abonnés et une facture)
const inv = { subId: 's1', utility: 'R', kind: 'conso', ht: 1000, tva: 160, penalty: 0, paid: 0, cancelled: false, period: '2026-11', number: 'RG-1', lines: [], date: new Date().toISOString(), due: new Date().toISOString() };
let r = await sync(rec, [ch('sub', 's1', { name: 'A', clientNo: '1', category: 'Domestique', utility: 'R', forfait: 0 }), ch('sub', 's2', { name: 'B', clientNo: '2', category: 'Domestique', utility: 'R', forfait: 0 }),
  ch('invoice', 'i1', inv), ch('invoice', 'i2', { ...inv, subId: 's2', number: 'RG-2' })]);
ok(r.j.rejected.length === 0, 'recouvreur : création abonnés + factures acceptée');

// --- permissions
r = await sync(rec, [ch('settings', 'main', { rate: 1 })]);
ok(r.j.rejected.length === 1, 'recouvreur : modification des tarifs refusée');
r = await sync(rec, [ch('invoice', 'i1', { ...inv, cancelled: true }, now + 10)]);
ok(r.j.rejected.length === 1, 'recouvreur : annulation de facture refusée');
r = await sync(rec, [ch('sub', 's1', { name: 'A', clientNo: '1', category: 'Industriel', utility: 'R', forfait: 0 }, now + 10)]);
ok(r.j.rejected.length === 1, 'recouvreur : changement de catégorie refusé');
r = await sync(rec, [ch('payment', 'mm-faux', { invoiceId: 'i1', subId: 's1', amountCdf: 100, method: 'M-Pesa' })]);
ok(r.j.rejected.length === 1, 'recouvreur : faux paiement Mobile Money refusé');
r = await sync(rec, [ch('payment', 'p1', { invoiceId: 'i1', subId: 's1', amountCdf: 5000, method: 'Espèces' })]);
ok(r.j.rejected.length === 1, 'paiement supérieur au solde refusé');
r = await sync(rec, [ch('payment', 'p1', { invoiceId: 'i1', subId: 's1', amountCdf: 160, method: 'Espèces' })]);
ok(r.j.rejected.length === 0, 'paiement espèces valide accepté');
r = await sync(rec, [ch('cut', 'c1', { subId: 's1', status: 'ordered' })]);
ok(r.j.rejected.length === 1, 'recouvreur : ordre de coupure direct refusé (doit être proposé)');
r = await sync(rec, [ch('cut', 'c1', { subId: 's1', status: 'proposed', feeInvoiceId: '' })]);
ok(r.j.rejected.length === 0, 'recouvreur : proposition de coupure acceptée');
r = await sync(rec, [ch('cut', 'c1', { subId: 's1', status: 'ordered', feeInvoiceId: '' }, now + 20)]);
ok(r.j.rejected.length === 1, 'recouvreur : validation de coupure refusée');
r = await sync(chef, [ch('cut', 'c1', { subId: 's1', status: 'ordered', feeInvoiceId: '' }, now + 30)]);
ok(r.j.rejected.length === 0, 'chef : validation de coupure acceptée');
r = await sync(rec, [ch('cut', 'c1', { subId: 's1', status: 'cut', feeInvoiceId: '' }, now + 40)]);
ok(r.j.rejected.length === 0, 'recouvreur : confirmation de coupure (ordre validé) acceptée');
r = await sync(chef, [ch('settings', 'main', { rate: 2900, tva: 16 })]);
ok(r.j.rejected.length === 0, 'chef : modification des tarifs acceptée');
r = await sync(rec, [ch('audit', 'a1', { user: 'usurpé', action: 'test', date: new Date().toISOString() })]);
const pulled = await sync(chef, [], 0);
ok(pulled.j.changes.find((c) => c.id === 'a1').data.user.includes('rec1'), 'identité de l\'auteur imposée par le serveur');

// --- abonné : accès limité à ses données
const ab = await mk('abonne', '1', { subId: 's1' });
const abT = (await call('/auth/login', { method: 'POST', body: { username: '1', password: ab.password } })).j.token;
r = await sync(abT, []);
const kinds = r.j.changes.map((c) => c.kind + ':' + c.id).sort();
ok(!kinds.some((k) => k.includes('s2') || k.includes('i2')), 'abonné : ne reçoit pas les données des autres');
ok(kinds.includes('sub:s1') && kinds.includes('invoice:i1') && kinds.includes('settings:main'), 'abonné : reçoit ses propres données');
ok(!kinds.some((k) => k.startsWith('audit')), 'abonné : pas de journal d\'audit');
ok((await sync(abT, [ch('payment', 'px', { invoiceId: 'i1', subId: 's1', amountCdf: 1, method: 'Espèces' })])).j.rejected.length === 1, 'abonné : écriture refusée');

r = await sync(rec, [ch('sub', 's1', { name: 'A', clientNo: '1', category: 'Domestique', utility: 'R', forfait: 0, meterWorking: false }, now + 50)]);
ok(r.j.rejected.length === 1, 'recouvreur : passage en compteur HS refusé');
r = await sync(rec, [ch('correction', 'k1', { readingId: 'r1', subId: 's1', newIndex: 5, status: 'pending' })]);
ok(r.j.rejected.length === 0, 'recouvreur : demande de correction acceptée');
r = await sync(rec, [ch('correction', 'k1', { readingId: 'r1', subId: 's1', newIndex: 5, status: 'approved' }, now + 60)]);
ok(r.j.rejected.length === 1, 'recouvreur : approbation de sa propre correction refusée');
r = await sync(chef, [ch('correction', 'k1', { readingId: 'r1', subId: 's1', newIndex: 5, status: 'approved' }, now + 70)]);
ok(r.j.rejected.length === 0, 'chef : approbation acceptée');
r = await sync(rec, [ch('plan', 'pl1', { subId: 's1', status: 'active' })]);
ok(r.j.rejected.length === 1, 'recouvreur : plan d\'apurement refusé');
r = await sync(chef, [ch('plan', 'pl1', { subId: 's1', status: 'active' })]);
ok(r.j.rejected.length === 0, 'chef : plan d\'apurement accepté');

// --- photo
await sync(rec, [ch('photo', 'ph1', { subId: 's1', b64: 'AAAA' })]);
ok((await call('/photo/ph1', { token: rec })).j.b64 === 'AAAA', 'photo lisible par le personnel');
ok((await call('/photo/ph1', { token: abT })).j.b64 === 'AAAA', 'photo lisible par l\'abonné concerné');

// --- Mobile Money (mode simulation)
ok((await call('/mm/initiate', { method: 'POST', token: abT, body: { invoiceId: 'i2', phone: '0991234567' } })).s === 403, 'abonné : paiement de la facture d\'un autre refusé');
ok((await call('/mm/initiate', { method: 'POST', token: abT, body: { invoiceId: 'i1', phone: '12' } })).s === 400, 'numéro invalide refusé');
const tx = await call('/mm/initiate', { method: 'POST', token: abT, body: { invoiceId: 'i1', phone: '0991234567', amount: 400 } });
ok(tx.s === 200 && tx.j.amount === 400, 'initiation Mobile Money 400 FC');
ok((await call('/mm/initiate', { method: 'POST', token: abT, body: { invoiceId: 'i1', phone: '0991234567' } })).s === 409, 'double demande simultanée refusée');
ok((await call('/mm/status/' + tx.j.ref, { token: abT })).j.status === 'pending', 'statut en attente');
ok((await call('/mm/callback?ref=' + tx.j.ref + '&k=faux', { method: 'POST' })).s === 403, 'webhook sans secret refusé');
await new Promise((res) => setTimeout(res, 5200));
ok((await call('/mm/callback?ref=' + tx.j.ref + '&k=cb-secret', { method: 'POST' })).s === 200, 'webhook valide');
ok((await call('/mm/callback?ref=' + tx.j.ref + '&k=cb-secret', { method: 'POST' })).s === 200, 'webhook rejoué (idempotent)');
ok((await call('/mm/status/' + tx.j.ref, { token: abT })).j.status === 'success', 'transaction confirmée');
const cnt = sqlite.prepare("SELECT COUNT(*) c, SUM(json_extract(data,'$.amountCdf')) s FROM docs WHERE kind='payment' AND id=?").get('mm-' + tx.j.ref);
ok(cnt.c === 1 && cnt.s === 400, 'un seul paiement de 400 FC créé malgré le webhook rejoué');
r = await sync(abT, [], 0);
ok(r.j.changes.some((c) => c.id === 'mm-' + tx.j.ref), 'l\'abonné reçoit son paiement par synchronisation');
r = await sync(rec, [ch('sub', 's9', { name: 'Z', clientNo: '9', category: 'Domestique', utility: 'R', forfait: 0 }),
  ch('invoice', 'i9', { ...inv, subId: 's9', number: 'RG-9' }), ch('payment', 'p9', { invoiceId: 'i9', subId: 's9', amountCdf: 100, method: 'Espèces' })]);
ok(r.j.rejected.length === 0, 'facture + paiement envoyés dans le même lot : acceptés');
await sync(chef, [ch('sub', 's9', { name: 'Z', clientNo: '9', category: 'Domestique', utility: 'R', forfait: 0, archived: true }, now + 80000)]);
// --- API REST relationnelle et statistiques
const st = (await call('/api/stats', { token: chef })).j;
ok(st.subscribers === 2 && st.billed === 3480 && st.collected === 660 && st.unpaid === 2820, 'statistiques SQL : 2 abonnés actifs, facturé 3480, encaissé 660, impayé 2820');
ok(st.by_method.some((m) => m.method === 'Mobile Money') && st.top_debtors.length === 3, 'statistiques par mode de paiement et top débiteurs');
const sl = (await call('/api/subscribers?q=A', { token: rec })).j;
ok(sl.items.length === 1 && sl.items[0].id === 's1' && sl.items[0].balance === 600, 'recherche d\'abonnés avec solde calculé en SQL');
ok((await call('/api/invoices?status=unpaid', { token: chef })).j.items.length === 3, 'filtre des factures impayées');
ok((await call('/api/stats', { token: abT })).s === 403, 'abonné : API de statistiques refusée');
// --- archivage d'un abonné et suppression d'un compte
ok((await sync(rec, [ch('sub', 's2', { name: 'B', clientNo: '2', category: 'Domestique', utility: 'R', forfait: 0, archived: true }, now + 99000)])).j.rejected.length === 1, 'recouvreur : suppression (archivage) d\'un abonné refusée');
ok((await sync(chef, [ch('sub', 's2', { name: 'B', clientNo: '2', category: 'Domestique', utility: 'R', forfait: 0, archived: true }, now + 99000)])).j.rejected.length === 0, 'chef : archivage accepté');
ok((await call('/api/stats', { token: chef })).j.subscribers === 1, 'abonné archivé exclu des statistiques');
const recId = (await call('/admin/users', { token: chef })).j.users.find((x) => x.username === 'rec1').id;
ok((await call('/admin/users/' + recId, { method: 'POST', token: chef, body: { delete: true } })).j.ok === true, 'chef : suppression d\'un compte recouvreur');
// --- reprise de données (backfill) : mêmes totaux après reconstruction des tables relationnelles
const before = sqlite.prepare('SELECT (SELECT COUNT(*) FROM subscribers) a,(SELECT COUNT(*) FROM invoices) b,(SELECT COUNT(*) FROM payments) c,(SELECT SUM(total) FROM invoices) d').get();
sqlite.exec('DELETE FROM subscribers; DELETE FROM invoices; DELETE FROM payments; DELETE FROM readings;');
sqlite.exec(readFileSync(new URL('../backfill.sql', import.meta.url), 'utf8'));
const after = sqlite.prepare('SELECT (SELECT COUNT(*) FROM subscribers) a,(SELECT COUNT(*) FROM invoices) b,(SELECT COUNT(*) FROM payments) c,(SELECT SUM(total) FROM invoices) d').get();
ok(before.a === after.a && before.b === after.b && before.c === after.c && before.d === after.d, 'backfill.sql reconstruit les tables relationnelles à l\'identique');
// --- CORS : une adresse saisie avec un chemin doit quand même fonctionner
const corsEnv = { ...env, ALLOWED_ORIGIN: 'https://danymumbere.github.io/facturation_rdc' };
const cr = (origin) => worker.fetch(new Request('https://api.test/auth/status', { headers: { Origin: origin } }), corsEnv);
ok((await cr('https://danymumbere.github.io')).headers.get('Access-Control-Allow-Origin') === 'https://danymumbere.github.io', 'CORS : origine GitHub Pages acceptée même si ALLOWED_ORIGIN contient un chemin');
ok((await cr('http://localhost:50703')).headers.get('Access-Control-Allow-Origin') === 'http://localhost:50703', 'CORS : localhost accepté pour les tests');
ok((await cr('https://autre-site.com')).headers.get('Access-Control-Allow-Origin') === 'https://danymumbere.github.io', 'CORS : site étranger non autorisé');
console.log(fails ? `\n${fails} ÉCHEC(S)` : '\nTOUS LES TESTS PASSENT');
process.exit(fails ? 1 : 0);
