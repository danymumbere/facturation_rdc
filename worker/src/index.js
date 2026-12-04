// API REGIDESO / SNEL : authentification JWT, rôles appliqués côté serveur,
// synchronisation des documents (D1) et Mobile Money via agrégateur.
const enc = new TextEncoder();
const dec = new TextDecoder();
const KINDS = new Set(['sub', 'reading', 'invoice', 'payment', 'cut', 'audit', 'settings', 'correction', 'plan', 'photo']);
const MAX_CHANGES = 20; // plan gratuit : 50 requêtes D1 max par appel
const PAGE = 400;
const STAFF = new Set(['recouvreur', 'chef', 'admin']);
const CHEF = new Set(['chef', 'admin']);
const r2 = (n) => Math.round(n * 100) / 100;

// ---------- utilitaires ----------
const b64u = (buf) => btoa(String.fromCharCode(...new Uint8Array(buf))).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '');
const unb64u = (s) => Uint8Array.from(atob(s.replace(/-/g, '+').replace(/_/g, '/')), (c) => c.charCodeAt(0));
function safeEq(a, b) {
  a = String(a); b = String(b);
  if (a.length !== b.length) return false;
  let d = 0;
  for (let i = 0; i < a.length; i++) d |= a.charCodeAt(i) ^ b.charCodeAt(i);
  return d === 0;
}
const hmacKey = (secret) => crypto.subtle.importKey('raw', enc.encode(secret), { name: 'HMAC', hash: 'SHA-256' }, false, ['sign', 'verify']);
async function signJwt(payload, secret) {
  const h = b64u(enc.encode(JSON.stringify({ alg: 'HS256', typ: 'JWT' })));
  const p = b64u(enc.encode(JSON.stringify(payload)));
  const sig = await crypto.subtle.sign('HMAC', await hmacKey(secret), enc.encode(`${h}.${p}`));
  return `${h}.${p}.${b64u(sig)}`;
}
async function verifyJwt(token, secret) {
  try {
    const [h, p, s] = token.split('.');
    if (!h || !p || !s) return null;
    const ok = await crypto.subtle.verify('HMAC', await hmacKey(secret), unb64u(s), enc.encode(`${h}.${p}`));
    if (!ok) return null;
    const pl = JSON.parse(dec.decode(unb64u(p)));
    return pl.exp > Date.now() / 1000 ? pl : null;
  } catch { return null; }
}
async function hashPw(pw, saltB64, iter) {
  const key = await crypto.subtle.importKey('raw', enc.encode(pw), 'PBKDF2', false, ['deriveBits']);
  const bits = await crypto.subtle.deriveBits({ name: 'PBKDF2', hash: 'SHA-256', salt: unb64u(saltB64), iterations: iter }, key, 256);
  return b64u(bits);
}
const newSalt = () => b64u(crypto.getRandomValues(new Uint8Array(16)));
function genPassword() {
  const a = 'ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnpqrstuvwxyz23456789';
  return Array.from(crypto.getRandomValues(new Uint8Array(10)), (x) => a[x % a.length]).join('');
}
const iterOf = (env) => Number(env.PBKDF2_ITER) || 60000;
// CORS : ALLOWED_ORIGIN accepte une ou plusieurs adresses séparées par des virgules ; un éventuel chemin (/depot) est ignoré
// (le navigateur n'envoie que « https://compte.github.io »). localhost est toujours accepté pour les tests.
const normOrigin = (x) => { try { return new URL(x.trim()).origin; } catch { return x.trim(); } };
const cors = (env, req) => {
  const list = String(env.ALLOWED_ORIGIN || '*').split(',').map(normOrigin).filter(Boolean);
  const o = (req && req.headers.get('Origin')) || '';
  const allow = list.includes('*') ? '*'
    : o && (list.includes(o) || /^https?:\/\/(localhost|127\.0\.0\.1)(:\d+)?$/.test(o)) ? o : list[0];
  return {
    'Access-Control-Allow-Origin': allow, Vary: 'Origin',
    'Access-Control-Allow-Headers': 'Content-Type, Authorization',
    'Access-Control-Allow-Methods': 'GET, POST, OPTIONS',
  };
};
const resp = (env, req, o, s = 200) =>
  new Response(JSON.stringify(o), { status: s, headers: { ...cors(env, req), 'Content-Type': 'application/json' } });
const getDoc = async (env, kind, id) => {
  const r = await env.DB.prepare('SELECT data FROM docs WHERE kind=? AND id=?').bind(kind, id).first();
  return r ? JSON.parse(r.data) : null;
};

export default {
  async fetch(req, env) {
    try { return await route(req, env); }
    catch (e) { return resp(env, req, { error: 'erreur serveur : ' + e.message }, 500); }
  },
};

async function route(req, env) {
  const J = (o, s) => resp(env, req, o, s);
  if (req.method === 'OPTIONS') return new Response(null, { status: 204, headers: cors(env, req) });
  const url = new URL(req.url);
  const p = url.pathname;
  if (p === '/health') return J({ ok: true });
  if (!env.JWT_SECRET) return J({ error: 'JWT_SECRET non configuré' }, 500);
  if (p === '/auth/status') return J({ initialized: (await env.DB.prepare('SELECT COUNT(*) c FROM users').first()).c > 0 });
  if (p === '/auth/bootstrap' && req.method === 'POST') return bootstrap(req, env, J);
  if (p === '/auth/login' && req.method === 'POST') return login(req, env, J);
  if (p === '/mm/callback') return mmCallback(req, env, url, J);

  const u = await authenticate(req, env);
  if (!u) return J({ error: 'non authentifié' }, 401);
  if (p === '/auth/me') return J({ user: pub(u) });
  if (p === '/auth/password' && req.method === 'POST') return changePassword(req, env, u, J);
  if (p.startsWith('/admin/users')) return adminUsers(req, env, u, p, J);
  if (p === '/sync' && req.method === 'POST') return sync(req, env, u, J);
  if (p.startsWith('/api/') && req.method === 'GET') return restApi(env, u, p, url, J);
  if (p.startsWith('/photo/') && req.method === 'GET') return photo(env, u, decodeURIComponent(p.slice(7)), J);
  if (p === '/mm/initiate' && req.method === 'POST') return mmInitiate(req, env, u, url.origin, J);
  if (p.startsWith('/mm/status/') && req.method === 'GET') return mmStatus(env, u, p.slice(11), J);
  return J({ error: 'introuvable' }, 404);
}

// ---------- authentification ----------
const pub = (u) => ({ id: u.id, username: u.username, name: u.name, role: u.role, subId: u.sub_id || '' });

async function authenticate(req, env) {
  const h = req.headers.get('Authorization') || '';
  if (!h.startsWith('Bearer ')) return null;
  const pl = await verifyJwt(h.slice(7), env.JWT_SECRET);
  if (!pl) return null;
  const u = await env.DB.prepare('SELECT id,username,name,role,sub_id,active FROM users WHERE id=?').bind(pl.uid).first();
  return u && u.active ? u : null;
}

async function bootstrap(req, env, J) {
  const b = await req.json().catch(() => ({}));
  const n = await env.DB.prepare('SELECT COUNT(*) c FROM users').first();
  if (n.c > 0) return J({ error: 'déjà initialisé' }, 409);
  if (!env.SETUP_CODE || !safeEq(b.setup_code || '', env.SETUP_CODE)) return J({ error: 'code d\'installation invalide' }, 403);
  const username = String(b.username || '').trim().toLowerCase();
  if (!/^[a-z0-9._-]{1,40}$/.test(username) || String(b.password || '').length < 8) return J({ error: 'identifiant ou mot de passe invalide (8 caractères min.)' }, 400);
  await createUser(env, { username, name: b.name || username, role: 'admin', password: b.password });
  return J({ ok: true });
}

async function createUser(env, { username, name, role, subId = null, password }) {
  const salt = newSalt(), iter = iterOf(env);
  const id = crypto.randomUUID();
  await env.DB.prepare('INSERT INTO users (id,username,name,role,sub_id,pass_hash,salt,iter,created_at) VALUES (?,?,?,?,?,?,?,?,?)')
    .bind(id, username, name, role, subId, await hashPw(password, salt, iter), salt, iter, Date.now()).run();
  return id;
}

async function login(req, env, J) {
  const b = await req.json().catch(() => ({}));
  const username = String(b.username || '').trim().toLowerCase();
  const u = await env.DB.prepare('SELECT * FROM users WHERE username=?').bind(username).first();
  const bad = () => J({ error: 'identifiant ou mot de passe incorrect' }, 401);
  if (!u || !u.active) return bad();
  const now = Date.now();
  if (u.locked_until > now) return J({ error: 'compte verrouillé 10 minutes (trop d\'essais)' }, 429);
  const h = await hashPw(String(b.password || ''), u.salt, u.iter);
  if (!safeEq(h, u.pass_hash)) {
    const f = u.fails + 1;
    await env.DB.prepare('UPDATE users SET fails=?, locked_until=? WHERE id=?').bind(f >= 5 ? 0 : f, f >= 5 ? now + 600000 : 0, u.id).run();
    return bad();
  }
  if (u.fails) await env.DB.prepare('UPDATE users SET fails=0, locked_until=0 WHERE id=?').bind(u.id).run();
  const token = await signJwt({ uid: u.id, role: u.role, exp: Math.floor(now / 1000) + 7 * 86400 }, env.JWT_SECRET);
  return J({ token, user: pub(u) });
}

async function changePassword(req, env, u, J) {
  const b = await req.json().catch(() => ({}));
  const row = await env.DB.prepare('SELECT * FROM users WHERE id=?').bind(u.id).first();
  if (!safeEq(await hashPw(String(b.old || ''), row.salt, row.iter), row.pass_hash)) return J({ error: 'ancien mot de passe incorrect' }, 403);
  if (String(b.new || '').length < 8) return J({ error: '8 caractères minimum' }, 400);
  await setPassword(env, u.id, b.new);
  return J({ ok: true });
}
async function setPassword(env, id, pw) {
  const salt = newSalt(), iter = iterOf(env);
  await env.DB.prepare('UPDATE users SET pass_hash=?, salt=?, iter=?, fails=0, locked_until=0 WHERE id=?').bind(await hashPw(pw, salt, iter), salt, iter, id).run();
}

async function adminUsers(req, env, u, p, J) {
  if (!CHEF.has(u.role)) return J({ error: 'réservé au chef' }, 403);
  const manageable = u.role === 'admin' ? ['abonne', 'recouvreur', 'chef', 'admin'] : ['abonne', 'recouvreur'];
  if (p === '/admin/users' && req.method === 'GET') {
    const { results } = await env.DB.prepare('SELECT id,username,name,role,sub_id,active FROM users ORDER BY role,username').all();
    return J({ users: results.filter((x) => manageable.includes(x.role)) });
  }
  const b = await req.json().catch(() => ({}));
  if (p === '/admin/users' && req.method === 'POST') {
    const username = String(b.username || '').trim().toLowerCase();
    if (!/^[a-z0-9._-]{1,40}$/.test(username)) return J({ error: 'identifiant invalide (1-40 caractères : lettres, chiffres, . _ -)' }, 400);
    if (!manageable.includes(b.role)) return J({ error: 'rôle non autorisé' }, 403);
    if (await env.DB.prepare('SELECT 1 x FROM users WHERE username=?').bind(username).first()) return J({ error: 'identifiant déjà utilisé' }, 409);
    let subId = null;
    if (b.role === 'abonne') {
      subId = String(b.subId || '');
      if (!(await getDoc(env, 'sub', subId))) return J({ error: 'abonné introuvable (synchronisez d\'abord)' }, 404);
    }
    const password = b.password ? String(b.password) : genPassword();
    if (password.length < 8) return J({ error: '8 caractères minimum' }, 400);
    const id = await createUser(env, { username, name: b.name || username, role: b.role, subId, password });
    return J({ id, username, password: b.password ? '' : password });
  }
  const m = p.match(/^\/admin\/users\/([\w-]+)$/);
  if (m && req.method === 'POST') {
    const t = await env.DB.prepare('SELECT * FROM users WHERE id=?').bind(m[1]).first();
    if (!t) return J({ error: 'introuvable' }, 404);
    if (!manageable.includes(t.role)) return J({ error: 'non autorisé' }, 403);
    if (b.delete === true) {
      if (t.id === u.id) return J({ error: 'vous ne pouvez pas supprimer votre propre compte' }, 400);
      await env.DB.prepare('DELETE FROM users WHERE id=?').bind(t.id).run();
      return J({ ok: true });
    }
    if (t.id === u.id && b.active === false) return J({ error: 'vous ne pouvez pas vous désactiver' }, 400);
    if (typeof b.active === 'boolean') await env.DB.prepare('UPDATE users SET active=? WHERE id=?').bind(b.active ? 1 : 0, t.id).run();
    if (b.name) await env.DB.prepare('UPDATE users SET name=? WHERE id=?').bind(String(b.name), t.id).run();
    if (u.role === 'admin' && ['recouvreur', 'chef', 'admin'].includes(b.role) && t.role !== 'abonne')
      await env.DB.prepare('UPDATE users SET role=? WHERE id=?').bind(b.role, t.id).run();
    let password = '';
    if (b.reset) { password = genPassword(); await setPassword(env, t.id, password); }
    return J({ ok: true, password });
  }
  return J({ error: 'introuvable' }, 404);
}

// ---------- règles de permission (appliquées à chaque écriture) ----------
function cutRule(chef, d, ex) {
  if (!ex) return d.status === 'proposed' || (chef && d.status === 'ordered') ? null : 'statut initial invalide';
  if (d.status === ex.status) return chef || d.feeInvoiceId === ex.feeInvoiceId ? null : 'frais de rétablissement réservés au chef';
  const t = `${ex.status}>${d.status}`;
  if (['proposed>ordered', 'proposed>cancelled', 'ordered>cancelled', 'cut>reopened'].includes(t)) return chef ? null : 'validation réservée au chef';
  return t === 'ordered>cut' ? null : 'transition interdite';
}

function check(role, c, ex) {
  const d = c.data, chef = CHEF.has(role);
  if (!STAFF.has(role)) return 'accès en lecture seule';
  switch (c.kind) {
    case 'settings': case 'plan': return chef ? null : 'réservé au chef';
    case 'sub':
      if (!ex || chef) return null;
      for (const f of ['category', 'utility', 'clientNo', 'forfait', 'meterWorking', 'prepaid', 'archived']) if (d[f] !== ex[f]) return `le champ ${f} est réservé au chef`;
      return null;
    case 'reading': return !ex || chef ? null : 'correction de relevé réservée au chef';
    case 'invoice':
      if (ex) return chef ? null : 'modification de facture réservée au chef';
      return chef || (d.kind === 'conso' && !d.cancelled && !d.penalty) ? null : 'facture non autorisée';
    case 'payment':
      if (ex) return 'un paiement ne se modifie pas';
      return ['Espèces', 'Banque'].includes(d.method) && !String(c.id).startsWith('mm-') ? null : 'ce mode de paiement est réservé au serveur';
    case 'cut': return cutRule(chef, d, ex);
    case 'correction':
      if (!ex) return d.status === 'pending' ? null : 'statut invalide';
      if (d.status === ex.status) return null;
      return chef && ex.status === 'pending' && ['approved', 'rejected'].includes(d.status) ? null : 'décision réservée au chef';
    case 'audit': case 'photo': return ex ? 'non modifiable' : null;
  }
  return 'type inconnu';
}

// ---------- projection relationnelle ----------
const PROJ = {
  sub: ['subscribers', (d) => ({ client_no: d.clientNo, name: d.name, utility: d.utility, category: d.category, quarter: d.quarter,
    meter_no: d.meterNo, status: d.status, prepaid: d.prepaid ? 1 : 0, archived: d.archived ? 1 : 0, last_index: Number(d.lastIndex) || 0 })],
  invoice: ['invoices', (d) => ({ number: d.number, sub_id: d.subId, utility: d.utility, kind: d.kind, period: d.period, ht: Number(d.ht) || 0,
    tva: Number(d.tva) || 0, penalty: Number(d.penalty) || 0, total: r2((Number(d.ht) || 0) + (Number(d.tva) || 0) + (Number(d.penalty) || 0)),
    cancelled: d.cancelled ? 1 : 0, date: d.date, due: d.due })],
  payment: ['payments', (d) => ({ invoice_id: d.invoiceId, sub_id: d.subId, amount_cdf: Number(d.amountCdf) || 0, method: d.method, agent: d.agent, date: d.date })],
  reading: ['readings', (d) => ({ sub_id: d.subId, invoice_id: d.invoiceId, period: d.period, old_index: Number(d.oldIndex) || 0,
    new_index: Number(d.newIndex) || 0, consumption: Number(d.consumption) || 0, anomaly: d.anomaly, lat: d.lat, lng: d.lng,
    photo_id: d.photoId, agent: d.agent, date: d.date })],
};
function projStmt(env, c, updatedAt) {
  const p = PROJ[c.kind];
  if (!p) return null;
  const row = { id: c.id, ...p[1](c.data), updated_at: updatedAt };
  const cols = Object.keys(row);
  const set = cols.filter((k) => k !== 'id').map((k) => `${k}=excluded.${k}`).join(',');
  return env.DB.prepare(`INSERT INTO ${p[0]} (${cols.join(',')}) VALUES (${cols.map(() => '?').join(',')})
    ON CONFLICT(id) DO UPDATE SET ${set} WHERE excluded.updated_at >= ${p[0]}.updated_at`).bind(...cols.map((k) => row[k] ?? null));
}

// ---------- API REST de consultation (personnel) ----------
const UNPAID = '(SELECT invoice_id, SUM(amount_cdf) s FROM payments GROUP BY invoice_id)';
async function restApi(env, u, p, url, J) {
  if (!STAFF.has(u.role)) return J({ error: 'réservé au personnel' }, 403);
  const q = url.searchParams;
  const page = Math.max(1, Number(q.get('page')) || 1), size = Math.min(100, Number(q.get('size')) || 20);
  const like = '%' + (q.get('q') || '') + '%';
  if (p === '/api/stats') {
    const one = async (sql) => (await env.DB.prepare(sql).first()) || {};
    const all = async (sql) => (await env.DB.prepare(sql).all()).results;
    const [subs, billed, paid] = [
      await one('SELECT COUNT(*) n FROM subscribers WHERE archived=0'),
      await one('SELECT COALESCE(SUM(total),0) s FROM invoices WHERE cancelled=0'),
      await one('SELECT COALESCE(SUM(p.amount_cdf),0) s FROM payments p JOIN invoices i ON i.id=p.invoice_id WHERE i.cancelled=0'),
    ];
    return J({
      subscribers: subs.n, billed: billed.s, collected: paid.s, unpaid: r2(billed.s - paid.s),
      recovery_rate: billed.s ? r2((paid.s / billed.s) * 100) : 0,
      monthly_billed: await all('SELECT substr(date,1,7) month, SUM(total) amount FROM invoices WHERE cancelled=0 GROUP BY month ORDER BY month DESC LIMIT 6'),
      monthly_collected: await all('SELECT substr(date,1,7) month, SUM(amount_cdf) amount FROM payments GROUP BY month ORDER BY month DESC LIMIT 6'),
      unpaid_by_utility: await all(`SELECT i.utility, SUM(i.total - COALESCE(p.s,0)) amount FROM invoices i LEFT JOIN ${UNPAID} p ON p.invoice_id=i.id WHERE i.cancelled=0 GROUP BY i.utility`),
      by_method: await all('SELECT method, COUNT(*) n, SUM(amount_cdf) amount FROM payments GROUP BY method'),
      top_debtors: await all(`SELECT s.name, s.client_no, SUM(i.total - COALESCE(p.s,0)) balance FROM invoices i JOIN subscribers s ON s.id=i.sub_id
        LEFT JOIN ${UNPAID} p ON p.invoice_id=i.id WHERE i.cancelled=0 GROUP BY s.id HAVING balance > 0.009 ORDER BY balance DESC LIMIT 5`),
    });
  }
  if (p === '/api/subscribers') {
    const { results } = await env.DB.prepare(`SELECT s.id, s.client_no, s.name, s.utility, s.category, s.quarter, s.status,
      COALESCE(SUM(i.total - COALESCE(p.s,0)),0) AS balance FROM subscribers s
      LEFT JOIN invoices i ON i.sub_id=s.id AND i.cancelled=0 LEFT JOIN ${UNPAID} p ON p.invoice_id=i.id
      WHERE s.archived=0 AND (s.name LIKE ?1 OR s.client_no LIKE ?1 OR s.meter_no LIKE ?1) AND (?2='' OR s.utility=?2)
      GROUP BY s.id ORDER BY s.name LIMIT ?3 OFFSET ?4`).bind(like, q.get('utility') || '', size, (page - 1) * size).all();
    return J({ page, size, items: results });
  }
  if (p === '/api/invoices') {
    const { results } = await env.DB.prepare(`SELECT i.id, i.number, i.period, i.total, COALESCE(p.s,0) paid, i.total - COALESCE(p.s,0) balance,
      i.cancelled, i.due, s.name FROM invoices i JOIN subscribers s ON s.id=i.sub_id LEFT JOIN ${UNPAID} p ON p.invoice_id=i.id
      WHERE (i.number LIKE ?1 OR s.name LIKE ?1) AND (?2='' OR (?2='unpaid' AND i.cancelled=0 AND i.total - COALESCE(p.s,0) > 0.009)
        OR (?2='paid' AND i.cancelled=0 AND i.total - COALESCE(p.s,0) <= 0.009))
      ORDER BY i.date DESC LIMIT ?3 OFFSET ?4`).bind(like, q.get('status') || '', size, (page - 1) * size).all();
    return J({ page, size, items: results });
  }
  return J({ error: 'introuvable' }, 404);
}

// ---------- synchronisation ----------
async function sync(req, env, u, J) {
  const body = await req.json().catch(() => null);
  if (!body) return J({ error: 'json invalide' }, 400);
  const since = Number(body.since) || 0;
  const changes = Array.isArray(body.changes) ? body.changes : [];
  if (changes.length > MAX_CHANGES) return J({ error: 'trop de changements' }, 413);

  const rejected = [], valid = [];
  for (const c of changes) {
    const okShape = c && KINDS.has(c.kind) && typeof c.id === 'string' && c.id && c.id.length <= 100 && !c.id.includes('|') &&
      c.data && typeof c.data === 'object' && (c.kind === 'settings' || c.data.id === c.id);
    const size = okShape ? JSON.stringify(c.data).length : 0;
    if (!okShape || size > (c.kind === 'photo' ? 450000 : 60000)) rejected.push({ kind: c?.kind, id: c?.id, reason: 'format invalide', exists: true });
    else valid.push(c);
  }

  const known = new Map();
  const want = [];
  for (const c of valid) {
    want.push([c.kind, c.id]);
    if (c.kind === 'payment' && c.data.invoiceId) want.push(['invoice', c.data.invoiceId]);
  }
  if (want.length) {
    const { results } = await env.DB.prepare(`SELECT kind,id,data FROM docs WHERE (kind,id) IN (VALUES ${want.map(() => '(?,?)').join(',')})`).bind(...want.flat()).all();
    for (const r of results) known.set(`${r.kind}|${r.id}`, JSON.parse(r.data));
  }
  const paid = new Map();
  const invIds = [...new Set(valid.filter((c) => c.kind === 'payment').map((c) => c.data.invoiceId))];
  if (invIds.length) {
    const { results } = await env.DB.prepare(`SELECT ref_id, SUM(json_extract(data,'$.amountCdf')) s FROM docs WHERE kind='payment' AND ref_id IN (${invIds.map(() => '?').join(',')}) GROUP BY ref_id`).bind(...invIds).all();
    results.forEach((r) => paid.set(r.ref_id, r.s));
  }

  const base = Date.now() * 1000, stmts = [];
  valid.forEach((c, i) => {
    const ex = known.get(`${c.kind}|${c.id}`);
    let err = check(u.role, c, ex);
    if (!err && c.kind === 'payment') {
      const inv = known.get(`invoice|${c.data.invoiceId}`);
      if (!inv) err = 'facture inconnue';
      else if (inv.cancelled) err = 'facture annulée';
      else if (inv.subId !== c.data.subId) err = 'abonné incohérent';
      else {
        const total = inv.ht + inv.tva + inv.penalty;
        const sum = (paid.get(inv.id) || 0) + (Number(c.data.amountCdf) || 0);
        if (!(c.data.amountCdf > 0)) err = 'montant invalide';
        else if (sum > total + 0.01) err = 'paiement supérieur au solde';
        else paid.set(inv.id, sum);
      }
    }
    if (err) { rejected.push({ kind: c.kind, id: c.id, reason: err, exists: !!ex }); return; }
    known.set(`${c.kind}|${c.id}`, c.data); // visible par les changements suivants du même lot
    // champs d'identité imposés par le serveur (anti-usurpation)
    const who = `${u.name} (${u.role})`;
    if (c.kind === 'audit') c.data.user = who;
    if (c.kind === 'payment' || c.kind === 'reading') c.data.agent = who;
    if (c.kind === 'correction') { if (!ex) c.data.by = who; else if (c.data.status !== ex.status) c.data.decidedBy = who; }
    if (c.kind === 'invoice') c.data.paid = 0; // le montant payé est déduit des paiements
    const subId = c.kind === 'sub' ? c.id : c.data.subId || '';
    const ref = c.kind === 'payment' ? c.data.invoiceId || '' : '';
    stmts.push(env.DB.prepare(
      `INSERT INTO docs (kind,id,data,updated_at,server_ts,sub_id,ref_id) VALUES (?1,?2,?3,?4,?5,?6,?7)
       ON CONFLICT(kind,id) DO UPDATE SET data=excluded.data, updated_at=excluded.updated_at, server_ts=excluded.server_ts,
         sub_id=excluded.sub_id, ref_id=excluded.ref_id WHERE excluded.updated_at >= docs.updated_at`
    ).bind(c.kind, c.id, JSON.stringify(c.data), Math.floor(Number(c.updated_at) || 1), base + i, subId, ref));
    const pj = projStmt(env, c, Math.floor(Number(c.updated_at) || 1));
    if (pj) stmts.push(pj);
  });
  if (stmts.length) await env.DB.batch(stmts);

  let sql = "SELECT kind,id,data,updated_at,server_ts FROM docs WHERE server_ts > ? AND kind != 'photo'";
  const binds = [since];
  if (u.role === 'abonne') { sql += " AND kind NOT IN ('audit','correction') AND (sub_id = ? OR kind = 'settings')"; binds.push(u.sub_id || '-'); }
  sql += ' ORDER BY server_ts LIMIT ?';
  binds.push(PAGE + 1);
  const { results } = await env.DB.prepare(sql).bind(...binds).all();
  const more = results.length > PAGE;
  const page = more ? results.slice(0, PAGE) : results;
  return J({
    changes: page.map((r) => ({ kind: r.kind, id: r.id, data: JSON.parse(r.data), updated_at: r.updated_at })),
    cursor: more ? page[page.length - 1].server_ts : Date.now() * 1000 - 5_000_000,
    more, rejected, me: pub(u),
  });
}

async function photo(env, u, id, J) {
  const r = await env.DB.prepare("SELECT data, sub_id FROM docs WHERE kind='photo' AND id=?").bind(id).first();
  if (!r) return J({ error: 'photo introuvable' }, 404);
  if (!STAFF.has(u.role) && r.sub_id !== u.sub_id) return J({ error: 'interdit' }, 403);
  return J({ b64: JSON.parse(r.data).b64 });
}

// ---------- Mobile Money ----------
function normPhone(s) {
  let d = String(s || '').replace(/\D/g, '');
  if (d.startsWith('0')) d = '243' + d.slice(1);
  return /^243\d{9}$/.test(d) ? d : null;
}

async function mmInitiate(req, env, u, origin, J) {
  const b = await req.json().catch(() => ({}));
  const inv = await getDoc(env, 'invoice', String(b.invoiceId || ''));
  if (!inv) return J({ error: 'facture introuvable (synchronisez d\'abord)' }, 404);
  if (u.role === 'abonne' && inv.subId !== u.sub_id) return J({ error: 'interdit' }, 403);
  if (inv.cancelled) return J({ error: 'facture annulée' }, 400);
  const phone = normPhone(b.phone);
  if (!phone) return J({ error: 'numéro invalide (format 0XXXXXXXXX ou 243XXXXXXXXX)' }, 400);
  const cur = b.currency === 'USD' ? 'USD' : 'CDF';
  const st = await getDoc(env, 'settings', 'main');
  const rate = Number(st?.rate) || 2800;
  const paidRow = await env.DB.prepare("SELECT COALESCE(SUM(json_extract(data,'$.amountCdf')),0) s FROM docs WHERE kind='payment' AND ref_id=?").bind(inv.id).first();
  const balance = r2(inv.ht + inv.tva + inv.penalty - paidRow.s);
  if (balance <= 0) return J({ error: 'facture déjà soldée' }, 400);
  const pend = await env.DB.prepare("SELECT 1 x FROM mm_tx WHERE invoice_id=? AND status='pending' AND created_at>?").bind(inv.id, Date.now() - 180000).first();
  if (pend) return J({ error: 'une demande de paiement est déjà en cours pour cette facture' }, 409);

  let cdf = Number(b.amount) > 0 ? (cur === 'USD' ? Number(b.amount) * rate : Number(b.amount)) : balance;
  cdf = r2(Math.min(cdf, balance));
  const amount = cur === 'USD' ? r2(cdf / rate) : cdf;
  if (!(amount > 0)) return J({ error: 'montant invalide' }, 400);
  const ref = ('T' + Date.now().toString(36) + crypto.getRandomValues(new Uint32Array(1))[0].toString(36)).toUpperCase().slice(0, 24);
  const now = Date.now();
  await env.DB.prepare('INSERT INTO mm_tx (ref,invoice_id,sub_id,amount,currency,amount_cdf,phone,status,user_id,created_at,updated_at) VALUES (?,?,?,?,?,?,?,?,?,?,?)')
    .bind(ref, inv.id, inv.subId, amount, cur, cdf, phone, 'pending', u.id, now, now).run();

  let order = 'MOCK-' + ref;
  if (env.MM_PROVIDER !== 'mock') {
    const pub = env.PUBLIC_URL || origin;
    const r = await fetch(env.FLEXPAY_PAY_URL || 'https://corporateapi.flexpay.cd/api/rest/v1/paymentService', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json', Authorization: `Bearer ${env.FLEXPAY_TOKEN}` },
      body: JSON.stringify({
        merchant: env.FLEXPAY_MERCHANT, type: '1', phone, reference: ref, amount: String(amount), currency: cur,
        callbackUrl: `${pub}/mm/callback?ref=${ref}&k=${encodeURIComponent(env.MM_CALLBACK_SECRET || '')}`,
      }),
    }).catch(() => null);
    const d = r ? await r.json().catch(() => ({})) : {};
    if (!r || !r.ok || String(d.code) !== '0') {
      await env.DB.prepare("UPDATE mm_tx SET status='failed', updated_at=? WHERE ref=?").bind(Date.now(), ref).run();
      return J({ error: 'demande refusée par l\'opérateur : ' + (d.message || 'erreur réseau') }, 502);
    }
    order = d.orderNumber || '';
  }
  await env.DB.prepare('UPDATE mm_tx SET order_number=? WHERE ref=?').bind(order, ref).run();
  return J({ ref, status: 'pending', amount, currency: cur });
}

async function mmVerify(env, tx) {
  if (env.MM_PROVIDER === 'mock') return Date.now() - tx.created_at > 5000 ? 'success' : 'pending';
  if (!tx.order_number) return 'pending';
  const base = env.FLEXPAY_CHECK_URL || 'https://apicheck.flexpaie.com/api/rest/v1';
  const r = await fetch(`${base}/check/${encodeURIComponent(tx.order_number)}`, { headers: { Authorization: `Bearer ${env.FLEXPAY_TOKEN}` } }).catch(() => null);
  if (!r || !r.ok) return 'pending';
  const d = await r.json().catch(() => ({}));
  if (String(d.code) !== '0' || !d.transaction) return 'pending';
  const s = String(d.transaction.status);
  if (s === '0') { const a = Number(d.transaction.amount); return a && a < tx.amount - 0.01 ? 'failed' : 'success'; }
  return s === '1' ? 'failed' : 'pending';
}

async function mmSettle(env, tx, status) {
  if (status === 'pending') return;
  const r = await env.DB.prepare("UPDATE mm_tx SET status=?, updated_at=? WHERE ref=? AND status='pending'").bind(status, Date.now(), tx.ref).run();
  if (status !== 'success' || r.meta.changes !== 1) return; // idempotent : un seul crédit par transaction
  const id = `mm-${tx.ref}`;
  const doc = { id, invoiceId: tx.invoice_id, subId: tx.sub_id, amountCdf: tx.amount_cdf, orig: tx.amount, currency: tx.currency,
    method: 'Mobile Money', date: new Date().toISOString(), agent: 'Mobile Money' };
  await env.DB.prepare('INSERT OR IGNORE INTO docs (kind,id,data,updated_at,server_ts,sub_id,ref_id) VALUES (?,?,?,?,?,?,?)')
    .bind('payment', id, JSON.stringify(doc), Date.now(), Date.now() * 1000, tx.sub_id, tx.invoice_id).run();
  await projStmt(env, { kind: 'payment', id, data: doc }, Date.now()).run();
}

async function mmCallback(req, env, url, J) {
  if (!env.MM_CALLBACK_SECRET || !safeEq(url.searchParams.get('k') || '', env.MM_CALLBACK_SECRET)) return J({ error: 'interdit' }, 403);
  const tx = await env.DB.prepare('SELECT * FROM mm_tx WHERE ref=?').bind(url.searchParams.get('ref') || '').first();
  if (!tx) return J({ error: 'inconnue' }, 404);
  // on ne fait jamais confiance au contenu du webhook : on interroge l'opérateur
  await mmSettle(env, tx, await mmVerify(env, tx));
  return J({ ok: true });
}

async function mmStatus(env, u, ref, J) {
  let tx = await env.DB.prepare('SELECT * FROM mm_tx WHERE ref=?').bind(ref).first();
  if (!tx) return J({ error: 'inconnue' }, 404);
  if (u.role === 'abonne' && tx.sub_id !== u.sub_id) return J({ error: 'interdit' }, 403);
  if (tx.status === 'pending') {
    let s = await mmVerify(env, tx);
    if (s === 'pending' && Date.now() - tx.created_at > 600000) s = 'failed';
    await mmSettle(env, tx, s);
    tx = await env.DB.prepare('SELECT * FROM mm_tx WHERE ref=?').bind(ref).first();
  }
  return J({ status: tx.status });
}
