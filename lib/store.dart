import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'dart:typed_data';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:http/http.dart' as http;

const big = 1e12;
const kApi = String.fromEnvironment('API_URL');

double r2(num v) => (v * 100).round() / 100;

String fmt(num v, [int d = 2]) {
  final neg = v < 0;
  final parts = v.abs().toStringAsFixed(d).split('.');
  final ip = parts[0];
  final b = StringBuffer();
  for (var i = 0; i < ip.length; i++) {
    if (i > 0 && (ip.length - i) % 3 == 0) b.write(' ');
    b.write(ip[i]);
  }
  return '${neg ? '-' : ''}$b${d > 0 ? ',${parts[1]}' : ''}';
}

String fdate(DateTime d) =>
    '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';
String unitOf(String u) => u == 'R' ? 'm³' : 'kWh';
String utilName(String u) => u == 'R' ? 'REGIDESO' : 'SNEL';
List<String> cats(String u) => u == 'R'
    ? ['Domestique', 'Borne-fontaine', 'Commercial', 'Industriel', 'Administration']
    : ['Domestique (BT)', 'Commercial', 'Industriel (MT/HT)', 'Administration', 'Agent SNEL'];

class Subscriber {
  String id, utility, name, phone, address, quarter, clientNo, siteNo, meterNo, category, status;
  bool meterWorking, prepaid, archived;
  double forfait, lastIndex;
  Subscriber({
    required this.id, required this.utility, required this.name, this.phone = '',
    this.address = '', this.quarter = '', required this.clientNo, this.siteNo = '',
    this.meterNo = '', required this.category, this.status = 'actif',
    this.meterWorking = true, this.prepaid = false, this.archived = false, this.forfait = 0, this.lastIndex = 0,
  });
  Map<String, dynamic> toJson() => {
        'id': id, 'utility': utility, 'name': name, 'phone': phone, 'address': address,
        'quarter': quarter, 'clientNo': clientNo, 'siteNo': siteNo, 'meterNo': meterNo,
        'category': category, 'status': status, 'meterWorking': meterWorking, 'prepaid': prepaid, 'archived': archived,
        'forfait': forfait, 'lastIndex': lastIndex,
      };
  factory Subscriber.fromJson(Map<String, dynamic> j) => Subscriber(
        id: j['id'], utility: j['utility'], name: j['name'], phone: j['phone'],
        address: j['address'], quarter: j['quarter'], clientNo: j['clientNo'],
        siteNo: j['siteNo'], meterNo: j['meterNo'], category: j['category'],
        status: j['status'], meterWorking: j['meterWorking'], prepaid: j['prepaid'] ?? false, archived: j['archived'] ?? false,
        forfait: (j['forfait'] as num).toDouble(), lastIndex: (j['lastIndex'] as num).toDouble(),
      );
}

class Reading {
  String id, subId, period, anomaly, agent, note, invoiceId, photoId;
  double oldIndex, newIndex, consumption;
  double? lat, lng;
  DateTime date;
  DateTime? gpsAt;
  Reading({
    required this.id, required this.subId, required this.period, required this.oldIndex,
    required this.newIndex, required this.consumption, required this.anomaly,
    required this.agent, required this.note, required this.date, required this.invoiceId,
    this.photoId = '', this.lat, this.lng, this.gpsAt,
  });
  Map<String, dynamic> toJson() => {
        'id': id, 'subId': subId, 'period': period, 'oldIndex': oldIndex, 'newIndex': newIndex,
        'consumption': consumption, 'anomaly': anomaly, 'agent': agent, 'note': note,
        'date': date.toIso8601String(), 'invoiceId': invoiceId, 'photoId': photoId,
        'lat': lat, 'lng': lng, 'gpsAt': gpsAt?.toIso8601String(),
      };
  factory Reading.fromJson(Map<String, dynamic> j) => Reading(
        id: j['id'], subId: j['subId'], period: j['period'],
        oldIndex: (j['oldIndex'] as num).toDouble(), newIndex: (j['newIndex'] as num).toDouble(),
        consumption: (j['consumption'] as num).toDouble(), anomaly: j['anomaly'],
        agent: j['agent'], note: j['note'], date: DateTime.parse(j['date']),
        invoiceId: j['invoiceId'], photoId: j['photoId'] ?? '',
        lat: (j['lat'] as num?)?.toDouble(), lng: (j['lng'] as num?)?.toDouble(),
        gpsAt: j['gpsAt'] == null ? null : DateTime.parse(j['gpsAt']),
      );
}

class InvLine {
  String label;
  double base, unit, amount;
  InvLine({required this.label, this.base = 0, this.unit = 0, required this.amount});
  Map<String, dynamic> toJson() => {'label': label, 'base': base, 'unit': unit, 'amount': amount};
  factory InvLine.fromJson(Map<String, dynamic> j) => InvLine(
        label: j['label'], base: (j['base'] as num).toDouble(),
        unit: (j['unit'] as num).toDouble(), amount: (j['amount'] as num).toDouble());
}

class Invoice {
  String id, number, subId, utility, period, kind;
  List<InvLine> lines;
  double ht, tva, penalty, paid;
  DateTime date, due;
  bool cancelled;
  Invoice({
    required this.id, required this.number, required this.subId, required this.utility,
    required this.period, this.kind = 'conso', required this.lines, required this.ht,
    required this.tva, this.penalty = 0, this.paid = 0, required this.date, required this.due,
    this.cancelled = false,
  });
  double get total => r2(ht + tva + penalty);
  double get balance => cancelled ? 0 : r2(total - paid);
  String get status => cancelled ? 'Annulée' : balance <= 0 ? 'Soldée' : (paid > 0 ? 'Partielle' : 'Impayée');
  Map<String, dynamic> toJson() => {
        'id': id, 'number': number, 'subId': subId, 'utility': utility, 'period': period,
        'kind': kind, 'lines': lines.map((e) => e.toJson()).toList(), 'ht': ht, 'tva': tva,
        'penalty': penalty, 'paid': paid, 'date': date.toIso8601String(),
        'due': due.toIso8601String(), 'cancelled': cancelled,
      };
  factory Invoice.fromJson(Map<String, dynamic> j) => Invoice(
        id: j['id'], number: j['number'], subId: j['subId'], utility: j['utility'],
        period: j['period'], kind: j['kind'],
        lines: (j['lines'] as List).map((e) => InvLine.fromJson(e as Map<String, dynamic>)).toList(),
        ht: (j['ht'] as num).toDouble(), tva: (j['tva'] as num).toDouble(),
        penalty: (j['penalty'] as num).toDouble(), paid: (j['paid'] as num).toDouble(),
        date: DateTime.parse(j['date']), due: DateTime.parse(j['due']), cancelled: j['cancelled'],
      );
}

class Payment {
  String id, invoiceId, subId, currency, method, agent;
  double amountCdf, orig;
  DateTime date;
  Payment({
    required this.id, required this.invoiceId, required this.subId, required this.amountCdf,
    required this.orig, required this.currency, required this.method, required this.date,
    required this.agent,
  });
  Map<String, dynamic> toJson() => {
        'id': id, 'invoiceId': invoiceId, 'subId': subId, 'amountCdf': amountCdf, 'orig': orig,
        'currency': currency, 'method': method, 'date': date.toIso8601String(), 'agent': agent,
      };
  factory Payment.fromJson(Map<String, dynamic> j) => Payment(
        id: j['id'], invoiceId: j['invoiceId'], subId: j['subId'],
        amountCdf: (j['amountCdf'] as num).toDouble(), orig: (j['orig'] as num).toDouble(),
        currency: j['currency'], method: j['method'], date: DateTime.parse(j['date']),
        agent: j['agent'],
      );
}

class CutOrder {
  String id, subId, status, feeInvoiceId;
  DateTime date;
  CutOrder({required this.id, required this.subId, this.status = 'ordered', this.feeInvoiceId = '', required this.date});
  Map<String, dynamic> toJson() => {
        'id': id, 'subId': subId, 'status': status, 'feeInvoiceId': feeInvoiceId,
        'date': date.toIso8601String(),
      };
  factory CutOrder.fromJson(Map<String, dynamic> j) => CutOrder(
        id: j['id'], subId: j['subId'], status: j['status'], feeInvoiceId: j['feeInvoiceId'],
        date: DateTime.parse(j['date']));
}

class Audit {
  String id, user, action;
  DateTime date;
  Audit(this.id, this.date, this.user, this.action);
  Map<String, dynamic> toJson() => {'id': id, 'date': date.toIso8601String(), 'user': user, 'action': action};
  factory Audit.fromJson(Map<String, dynamic> j) =>
      Audit(j['id'] ?? j['date'], DateTime.parse(j['date']), j['user'], j['action']);
}

const legalKeys = {
  'name': 'Raison sociale', 'address': 'Adresse', 'idNat': 'Id. nationale', 'nif': "N° d'impôt (NIF)",
  'rccm': 'N° RCCM', 'tva': 'N° TVA', 'capital': 'Capital social', 'email': 'E-mail', 'notice': 'Avis de paiement (pied de facture)',
};

class Settings {
  double rate, tva, penaltyRate, meterRent, snelFixed, snelMeter, reconnectFee;
  int dueDays, cutThreshold, rateAt;
  Map<String, List<List<double>>> tariffs;
  Map<String, Map<String, String>> legal;
  Settings({
    this.rate = 2800, this.tva = 16, this.penaltyRate = 2, this.meterRent = 1000,
    this.snelFixed = 2000, this.snelMeter = 500, this.reconnectFee = 20000,
    this.dueDays = 27, this.cutThreshold = 2, this.rateAt = 0,
    required this.tariffs, Map<String, Map<String, String>>? legal,
  }) : legal = legal ?? defaultLegal();

  // Mentions de la facture REGIDESO fournie (à vérifier) ; SNEL à compléter par le chef.
  static Map<String, Map<String, String>> defaultLegal() => {
        'R': {
          'name': 'REGIDESO S.A.', 'address': '', 'idNat': '01-95-A01918K', 'nif': 'K02A0346Q',
          'rccm': 'CD/KIN/RCCM/14-B-3298K', 'tva': '0780/DGI/DGE/DIG/MB/TVA/2011',
          'capital': '735.622.150.000 FC', 'email': 'dpkatanga@regideso.com',
          'notice': 'Facture payable aux caisses REGIDESO moyennant acquit ou a la banque, au plus tard a la date d\'echeance.',
        },
        'S': {
          'name': 'SNEL S.A.', 'address': '', 'idNat': '', 'nif': '', 'rccm': '', 'tva': '', 'capital': '', 'email': '',
          'notice': 'Facture payable aux caisses SNEL ou par Mobile Money, au plus tard a la date d\'echeance.',
        },
      };

  // REGIDESO domestique : valeurs de la facture fournie. Le reste : VALEURS D'EXEMPLE à remplacer.
  static Map<String, List<List<double>>> defaultTariffs() {
    final m = <String, List<List<double>>>{};
    const rf = {'Domestique': 1.0, 'Borne-fontaine': 0.8, 'Commercial': 1.3, 'Industriel': 1.5, 'Administration': 1.3};
    rf.forEach((k, f) {
      m['R|$k'] = [
        [10.0, r2(503.2 * f)], [25.0, r2(902.2 * f)], [40.0, r2(1145.1 * f)], [big, r2(1318.6 * f)],
      ];
    });
    const sf = {'Domestique (BT)': 1.0, 'Commercial': 1.4, 'Industriel (MT/HT)': 1.2, 'Administration': 1.3, 'Agent SNEL': 0.5};
    sf.forEach((k, f) {
      m['S|$k'] = [
        [50.0, r2(95 * f)], [150.0, r2(140 * f)], [big, r2(190 * f)],
      ];
    });
    return m;
  }

  Map<String, dynamic> toJson() => {
        'rate': rate, 'tva': tva, 'penaltyRate': penaltyRate, 'meterRent': meterRent,
        'snelFixed': snelFixed, 'snelMeter': snelMeter, 'reconnectFee': reconnectFee,
        'dueDays': dueDays, 'cutThreshold': cutThreshold, 'rateAt': rateAt, 'tariffs': tariffs, 'legal': legal,
      };
  factory Settings.fromJson(Map<String, dynamic> j) {
    final t = <String, List<List<double>>>{};
    (j['tariffs'] as Map).forEach((k, v) {
      t[k as String] = (v as List).map((e) => (e as List).map((x) => (x as num).toDouble()).toList()).toList();
    });
    final lg = defaultLegal();
    if (j['legal'] is Map) {
      (j['legal'] as Map).forEach((u, m) {
        (m as Map).forEach((k, v) => (lg[u as String] ??= {})[k as String] = v as String);
      });
    }
    double n(String k, double d) => (j[k] as num?)?.toDouble() ?? d;
    return Settings(
      rate: n('rate', 2800), tva: n('tva', 16), penaltyRate: n('penaltyRate', 2), meterRent: n('meterRent', 1000),
      snelFixed: n('snelFixed', 2000), snelMeter: n('snelMeter', 500), reconnectFee: n('reconnectFee', 20000),
      dueDays: j['dueDays'] ?? 27, cutThreshold: j['cutThreshold'] ?? 2, rateAt: j['rateAt'] ?? 0,
      tariffs: t.isEmpty ? defaultTariffs() : t, legal: lg,
    );
  }
}

class Correction {
  String id, readingId, subId, reason, status, by, decidedBy;
  double newIndex;
  DateTime date;
  Correction({required this.id, required this.readingId, required this.subId, required this.newIndex,
      required this.reason, this.status = 'pending', this.by = '', this.decidedBy = '', required this.date});
  Map<String, dynamic> toJson() => {
        'id': id, 'readingId': readingId, 'subId': subId, 'newIndex': newIndex, 'reason': reason,
        'status': status, 'by': by, 'decidedBy': decidedBy, 'date': date.toIso8601String(),
      };
  factory Correction.fromJson(Map<String, dynamic> j) => Correction(
        id: j['id'], readingId: j['readingId'], subId: j['subId'], newIndex: (j['newIndex'] as num).toDouble(),
        reason: j['reason'], status: j['status'], by: j['by'] ?? '', decidedBy: j['decidedBy'] ?? '',
        date: DateTime.parse(j['date']));
}

class Installment {
  DateTime due;
  double amount;
  Installment(this.due, this.amount);
}

class Plan {
  String id, subId, status, by;
  List<String> invoiceIds;
  double total;
  DateTime date;
  List<Installment> inst;
  Plan({required this.id, required this.subId, required this.invoiceIds, required this.total,
      required this.date, required this.inst, this.status = 'active', this.by = ''});
  Map<String, dynamic> toJson() => {
        'id': id, 'subId': subId, 'invoiceIds': invoiceIds, 'total': total, 'status': status, 'by': by,
        'date': date.toIso8601String(),
        'inst': inst.map((e) => {'due': e.due.toIso8601String(), 'amount': e.amount}).toList(),
      };
  factory Plan.fromJson(Map<String, dynamic> j) => Plan(
        id: j['id'], subId: j['subId'], invoiceIds: (j['invoiceIds'] as List).map((e) => e as String).toList(),
        total: (j['total'] as num).toDouble(), status: j['status'], by: j['by'] ?? '', date: DateTime.parse(j['date']),
        inst: (j['inst'] as List)
            .map((e) => Installment(DateTime.parse(e['due']), (e['amount'] as num).toDouble()))
            .toList());
}

class MonthStat {
  final String label;
  final double billed, collected;
  MonthStat(this.label, this.billed, this.collected);
}

class ApiError implements Exception {
  final int code;
  final String msg;
  ApiError(this.code, this.msg);
  @override
  String toString() => msg;
}

class Store extends ChangeNotifier {
  List<Subscriber> subs = [];
  List<Reading> readings = [];
  List<Invoice> invoices = [];
  List<Payment> payments = [];
  List<CutOrder> cuts = [];
  List<Audit> audit = [];
  List<Correction> corrections = [];
  List<Plan> plans = [];
  Settings st = Settings(tariffs: Settings.defaultTariffs());
  int counter = 0, _n = 0, since = 0;
  String role = '', user = '', meId = '', userId = '', token = '', deviceId = '', apiUrl = '';
  String syncMsg = 'Non connecté', syncWarn = '', loginNotice = '';
  bool syncing = false, online = false;
  Map<String, int> ts = {}; // updated_at local de chaque document ('kind|id')
  Set<String> dirty = {}; // documents à envoyer au serveur
  Timer? _timer, _debounce;
  late Box<String> kv, photos;

  bool get serverMode => apiUrl.isNotEmpty;
  bool get isChef => role == 'chef' || role == 'admin';
  bool get isStaff => role == 'recouvreur' || isChef;

  String newId() => '${DateTime.now().microsecondsSinceEpoch}$deviceId${_n++}';
  Subscriber sub(String id) => subs.firstWhere((e) => e.id == id,
      orElse: () => Subscriber(id: id, utility: 'R', name: '(abonné inconnu)', clientNo: '?', category: 'Domestique'));

  void mark(String kind, String id) {
    final k = '$kind|$id';
    ts[k] = DateTime.now().millisecondsSinceEpoch;
    dirty.add(k);
  }

  List<String> _allKeys() => [
        ...subs.map((e) => 'sub|${e.id}'),
        ...readings.map((e) => 'reading|${e.id}'),
        ...invoices.map((e) => 'invoice|${e.id}'),
        ...payments.map((e) => 'payment|${e.id}'),
        ...cuts.map((e) => 'cut|${e.id}'),
        ...audit.map((e) => 'audit|${e.id}'),
        ...corrections.map((e) => 'correction|${e.id}'),
        ...plans.map((e) => 'plan|${e.id}'),
      ];

  // ---------- persistance locale (IndexedDB via Hive : pas de limite de 5 Mo) ----------
  Future<void> load() async {
    await Hive.initFlutter();
    kv = await Hive.openBox<String>('kv');
    photos = await Hive.openBox<String>('photos');
    apiUrl = kv.get('apiUrl') ?? kApi;
    var dev = kv.get('deviceId');
    if (dev == null) {
      final r = DateTime.now().microsecondsSinceEpoch.toRadixString(36).toUpperCase();
      dev = r.substring(r.length - 4);
      await kv.put('deviceId', dev);
    }
    deviceId = dev;
    final sj = kv.get('session');
    if (sj != null) {
      try {
        final j = jsonDecode(sj) as Map<String, dynamic>;
        token = j['token'];
        _applyUser(j['user'] as Map<String, dynamic>);
      } catch (_) {}
    }
    final raw = kv.get('db');
    if (raw == null) return;
    try {
      final j = jsonDecode(raw) as Map<String, dynamic>;
      List<T> l<T>(String k, T Function(Map<String, dynamic>) f) =>
          ((j[k] as List?) ?? []).map((e) => f(e as Map<String, dynamic>)).toList();
      subs = l('subs', Subscriber.fromJson);
      readings = l('readings', Reading.fromJson);
      invoices = l('invoices', Invoice.fromJson);
      payments = l('payments', Payment.fromJson);
      cuts = l('cuts', CutOrder.fromJson);
      audit = l('audit', Audit.fromJson);
      corrections = l('corrections', Correction.fromJson);
      plans = l('plans', Plan.fromJson);
      st = Settings.fromJson(j['st'] as Map<String, dynamic>);
      counter = j['counter'];
      (j['ts'] as Map).forEach((k, v) => ts[k as String] = (v as num).toInt());
      dirty = (j['dirty'] as List).map((e) => e as String).toSet();
      since = j['since'];
      _refreshStatus();
    } catch (_) {}
  }

  Future<void> _persist() => kv.put(
      'db',
      jsonEncode({
        'subs': subs.map((e) => e.toJson()).toList(),
        'readings': readings.map((e) => e.toJson()).toList(),
        'invoices': invoices.map((e) => e.toJson()).toList(),
        'payments': payments.map((e) => e.toJson()).toList(),
        'cuts': cuts.map((e) => e.toJson()).toList(),
        'audit': audit.map((e) => e.toJson()).toList(),
        'corrections': corrections.map((e) => e.toJson()).toList(),
        'plans': plans.map((e) => e.toJson()).toList(),
        'st': st.toJson(),
        'counter': counter,
        'ts': ts,
        'dirty': dirty.toList(),
        'since': since,
      }));

  Future<void> save() async {
    await _persist();
    _debounce?.cancel();
    if (apiUrl.isNotEmpty && token.isNotEmpty) _debounce = Timer(const Duration(seconds: 2), sync);
  }

  void log(String a) {
    final x = Audit(newId(), DateTime.now(), user.isEmpty ? 'système' : user, a);
    audit.insert(0, x);
    mark('audit', x.id);
  }

  void touch(String a) {
    mark('settings', 'main');
    log(a);
    save();
    notifyListeners();
  }

  // ---------- API ----------
  Future<Map<String, dynamic>> api(String method, String path, {Map<String, dynamic>? body, bool auth = true}) async {
    final uri = Uri.parse('$apiUrl$path');
    final h = {'Content-Type': 'application/json', if (auth && token.isNotEmpty) 'Authorization': 'Bearer $token'};
    final res = await (method == 'GET' ? http.get(uri, headers: h) : http.post(uri, headers: h, body: jsonEncode(body ?? {})))
        .timeout(const Duration(seconds: 30));
    Map<String, dynamic> j = {};
    try {
      j = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
    } catch (_) {}
    if (res.statusCode >= 400) throw ApiError(res.statusCode, (j['error'] ?? 'erreur serveur (${res.statusCode})').toString());
    return j;
  }

  void _expire() {
    token = '';
    role = '';
    meId = '';
    kv.delete('session');
    _timer?.cancel();
    online = false;
    syncMsg = 'Session expirée';
    loginNotice = 'Session expirée : reconnectez-vous. Vos données locales sont conservées.';
  }

  // ---------- configuration & session ----------
  Future<void> setConfig(String url) async {
    apiUrl = url.trim().replaceAll(RegExp(r'/+$'), '');
    await kv.put('apiUrl', apiUrl);
    startAuto();
    notifyListeners();
  }

  void _applyUser(Map<String, dynamic> u) {
    role = u['role'];
    user = u['name'];
    meId = u['subId'] ?? '';
    userId = u['id'];
  }

  /// Connexion au serveur. Retourne un message d'erreur, ou null si OK.
  Future<String?> loginServer(String username, String password) async {
    try {
      final r = await api('POST', '/auth/login', body: {'username': username, 'password': password}, auth: false);
      final u = r['user'] as Map<String, dynamic>;
      final prev = kv.get('dbUser');
      if (prev != null && prev != u['id']) {
        if (dirty.isNotEmpty) {
          return "Cet appareil contient des données non synchronisées d'un autre utilisateur. Il doit d'abord se connecter pour les envoyer.";
        }
        resetLocal();
      }
      token = r['token'];
      await kv.put('dbUser', u['id']);
      await kv.put('session', jsonEncode({'token': token, 'user': u}));
      loginNotice = '';
      _applyUser(u);
      log('Connexion (${u['role']})');
      await save();
      startAuto();
      notifyListeners();
      return null;
    } on ApiError catch (e) {
      return e.msg;
    } catch (e) {
      return 'Serveur injoignable : vérifiez la connexion ($e)';
    }
  }

  String serverError = '';

  /// Le serveur a-t-il déjà un administrateur ? Retourne null si le serveur est injoignable (voir serverError).
  Future<bool?> serverInitialized() async {
    try {
      final v = (await api('GET', '/auth/status', auth: false))['initialized'] == true;
      serverError = '';
      return v;
    } catch (e) {
      serverError = '$e';
      return null;
    }
  }

  Future<String?> bootstrap(String code, String name, String username, String password) async {
    try {
      await api('POST', '/auth/bootstrap',
          body: {'setup_code': code, 'name': name, 'username': username, 'password': password}, auth: false);
      return null;
    } on ApiError catch (e) {
      return e.msg;
    } catch (e) {
      return 'Serveur injoignable ($e)';
    }
  }

  // Mode démonstration local (aucun serveur configuré)
  void loginStaff(String r, String n) {
    role = r;
    user = n;
    log('Connexion démo ($r)');
    save();
    notifyListeners();
  }

  void loginAbonne(Subscriber x) {
    role = 'abonne';
    meId = x.id;
    user = x.name;
    notifyListeners();
  }

  void logout() {
    log('Déconnexion');
    _persist();
    if (serverMode) sync();
    role = '';
    meId = '';
    user = '';
    token = '';
    kv.delete('session');
    _timer?.cancel();
    notifyListeners();
  }

  Future<String?> changePassword(String old, String neu) async {
    try {
      await api('POST', '/auth/password', body: {'old': old, 'new': neu});
      return null;
    } on ApiError catch (e) {
      return e.msg;
    } catch (e) {
      return '$e';
    }
  }

  // ---------- administration des comptes ----------
  Future<List<Map<String, dynamic>>> listUsers() async {
    final r = await api('GET', '/admin/users');
    return (r['users'] as List).map((e) => e as Map<String, dynamic>).toList();
  }

  Future<Map<String, dynamic>> createUser(String username, String name, String role, {String subId = '', String password = ''}) =>
      api('POST', '/admin/users', body: {'username': username, 'name': name, 'role': role, 'subId': subId, 'password': password});

  Future<Map<String, dynamic>> updateUser(String id, Map<String, dynamic> body) => api('POST', '/admin/users/$id', body: body);

  /// Crée (ou réinitialise) l'accès d'un abonné : identifiant = n° client. Retourne le mot de passe généré.
  Future<String> subscriberAccess(Subscriber x) async {
    final ex = (await listUsers()).where((u) => u['username'] == x.clientNo.toLowerCase()).toList();
    if (ex.isEmpty) {
      final r = await createUser(x.clientNo.toLowerCase(), x.name, 'abonne', subId: x.id);
      return r['password'] as String;
    }
    final r = await updateUser(ex.first['id'] as String, {'reset': true, 'active': true});
    return r['password'] as String;
  }

  // ---------- Mobile Money (via le Worker) ----------
  Future<String> mmInitiate(Invoice inv, String phone, String cur, double? amount) async {
    final r = await api('POST', '/mm/initiate',
        body: {'invoiceId': inv.id, 'phone': phone, 'currency': cur, if (amount != null) 'amount': amount});
    return r['ref'] as String;
  }

  Future<String> mmStatus(String ref) async => (await api('GET', '/mm/status/$ref'))['status'] as String;

  // ---------- photos ----------
  Future<Uint8List?> loadPhoto(String id) async {
    final local = photos.get(id);
    if (local != null) return base64Decode((jsonDecode(local) as Map<String, dynamic>)['b64'] as String);
    try {
      final r = await api('GET', '/photo/${Uri.encodeComponent(id)}');
      return base64Decode(r['b64'] as String);
    } catch (_) {
      return null;
    }
  }

  // ---------- synchronisation ----------
  void startAuto() {
    _timer?.cancel();
    if (apiUrl.isEmpty || token.isEmpty) {
      syncMsg = apiUrl.isEmpty ? 'Serveur non configuré' : 'Non connecté';
      online = false;
      return;
    }
    _timer = Timer.periodic(const Duration(seconds: 45), (_) => sync());
    sync();
  }

  Map<String, dynamic>? docOf(String kind, String id) {
    switch (kind) {
      case 'sub': return subs.where((e) => e.id == id).firstOrNull?.toJson();
      case 'reading': return readings.where((e) => e.id == id).firstOrNull?.toJson();
      case 'invoice':
        final i = invoices.where((e) => e.id == id).firstOrNull;
        return i == null ? null : {...i.toJson(), 'paid': 0};
      case 'payment': return payments.where((e) => e.id == id).firstOrNull?.toJson();
      case 'cut': return cuts.where((e) => e.id == id).firstOrNull?.toJson();
      case 'audit': return audit.where((e) => e.id == id).firstOrNull?.toJson();
      case 'correction': return corrections.where((e) => e.id == id).firstOrNull?.toJson();
      case 'plan': return plans.where((e) => e.id == id).firstOrNull?.toJson();
      case 'settings': return st.toJson();
      case 'photo':
        final v = photos.get(id);
        return v == null ? null : {'id': id, ...(jsonDecode(v) as Map<String, dynamic>)};
    }
    return null;
  }

  void _put<T>(List<T> l, T o, String id, String Function(T) idOf) {
    final i = l.indexWhere((e) => idOf(e) == id);
    if (i < 0) {
      l.add(o);
    } else {
      l[i] = o;
    }
  }

  void upsert(String kind, Map<String, dynamic> j) {
    switch (kind) {
      case 'sub':
        { final o = Subscriber.fromJson(j); _put<Subscriber>(subs, o, o.id, (e) => e.id); break; }
      case 'reading':
        { final o = Reading.fromJson(j); _put<Reading>(readings, o, o.id, (e) => e.id); break; }
      case 'invoice':
        { final o = Invoice.fromJson(j); _put<Invoice>(invoices, o, o.id, (e) => e.id); break; }
      case 'payment':
        { final o = Payment.fromJson(j); _put<Payment>(payments, o, o.id, (e) => e.id); break; }
      case 'cut':
        { final o = CutOrder.fromJson(j); _put<CutOrder>(cuts, o, o.id, (e) => e.id); break; }
      case 'audit':
        { final o = Audit.fromJson(j); _put<Audit>(audit, o, o.id, (e) => e.id); break; }
      case 'correction':
        { final o = Correction.fromJson(j); _put<Correction>(corrections, o, o.id, (e) => e.id); break; }
      case 'plan':
        { final o = Plan.fromJson(j); _put<Plan>(plans, o, o.id, (e) => e.id); break; }
      case 'settings':
        { st = Settings.fromJson(j); break; }
    }
  }

  void removeDoc(String kind, String id) {
    switch (kind) {
      case 'sub': subs.removeWhere((e) => e.id == id); break;
      case 'reading': readings.removeWhere((e) => e.id == id); break;
      case 'invoice': invoices.removeWhere((e) => e.id == id); break;
      case 'payment': payments.removeWhere((e) => e.id == id); break;
      case 'cut': cuts.removeWhere((e) => e.id == id); break;
      case 'audit': audit.removeWhere((e) => e.id == id); break;
      case 'correction': corrections.removeWhere((e) => e.id == id); break;
      case 'plan': plans.removeWhere((e) => e.id == id); break;
    }
    ts.remove('$kind|$id');
    dirty.remove('$kind|$id');
  }

  // Le montant payé est toujours déduit des paiements (ils s'ajoutent sans conflit).
  void _afterPull() {
    final m = <String, double>{};
    for (final p in payments) {
      m[p.invoiceId] = (m[p.invoiceId] ?? 0) + p.amountCdf;
    }
    for (final i in invoices) {
      i.paid = r2(m[i.id] ?? 0);
    }
    invoices.sort((a, b) => a.date.compareTo(b.date));
    readings.sort((a, b) => a.date.compareTo(b.date));
    cuts.sort((a, b) => a.date.compareTo(b.date));
    payments.sort((a, b) => b.date.compareTo(a.date));
    audit.sort((a, b) => b.date.compareTo(a.date));
    corrections.sort((a, b) => a.date.compareTo(b.date));
    _refreshStatus();
  }

  // Le statut « coupé » d'un abonné se déduit des ordres de coupure.
  void _refreshStatus() {
    for (final x in subs) {
      x.status = cuts.any((o) => o.subId == x.id && o.status == 'cut') ? 'coupé' : 'actif';
    }
  }

  Future<void> sync() async {
    if (apiUrl.isEmpty || token.isEmpty || syncing) return;
    syncing = true;
    syncMsg = 'Synchronisation…';
    notifyListeners();
    try {
      final pend = dirty.toList();
      var pos = 0, cur = since, guard = 0;
      var needFull = false;
      final warns = <String>[];
      while (guard++ < 500) {
        final changes = <Map<String, dynamic>>[];
        final sent = <String, int>{};
        var bytes = 0;
        while (pos < pend.length && changes.length < 20 && bytes < 350000) {
          final k = pend[pos++];
          final p = k.split('|');
          final d = docOf(p[0], p[1]);
          if (d == null) {
            dirty.remove(k);
            continue;
          }
          bytes += jsonEncode(d).length;
          sent[k] = ts[k] ?? 1;
          changes.add({'kind': p[0], 'id': p[1], 'data': d, 'updated_at': ts[k] ?? 1});
        }
        final j = await api('POST', '/sync', body: {'since': cur, 'changes': changes});
        sent.forEach((k, v) {
          if (ts[k] == v) {
            dirty.remove(k);
            if (k.startsWith('photo|')) photos.delete(k.substring(6));
          }
        });
        for (final r in (j['rejected'] as List)) {
          final m = r as Map<String, dynamic>;
          dirty.remove('${m['kind']}|${m['id']}');
          if (m['exists'] == false) removeDoc('${m['kind']}', '${m['id']}');
          warns.add('${m['kind']} : ${m['reason']}');
          needFull = true;
        }
        for (final c in (j['changes'] as List)) {
          final m = c as Map<String, dynamic>;
          final k = '${m['kind']}|${m['id']}';
          final up = (m['updated_at'] as num).toInt();
          if (dirty.contains(k) && (ts[k] ?? 0) > up) continue; // la version locale est plus récente
          upsert(m['kind'] as String, m['data'] as Map<String, dynamic>);
          ts[k] = up;
          dirty.remove(k);
        }
        cur = (j['cursor'] as num).toInt();
        if (!needFull) since = cur;
        if (pos >= pend.length && j['more'] != true) break;
      }
      if (needFull) since = 0; // le serveur a refusé des modifications : on se réaligne sur ses données
      syncWarn = warns.isEmpty ? '' : 'Refusé par le serveur : ${warns.take(3).join(' ; ')}';
      _afterPull();
      online = true;
      final t = DateTime.now();
      syncMsg = 'Synchronisé à ${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
      await _persist();
    } catch (e) {
      online = false;
      if (e is ApiError && e.code == 401) {
        _expire();
      } else {
        syncMsg = 'Hors-ligne : $e';
      }
    } finally {
      syncing = false;
      notifyListeners();
    }
  }

  void resetLocal() {
    subs = [];
    readings = [];
    invoices = [];
    payments = [];
    cuts = [];
    audit = [];
    corrections = [];
    plans = [];
    st = Settings(tariffs: Settings.defaultTariffs());
    counter = 0;
    ts = {};
    dirty = {};
    since = 0;
    photos.clear();
    kv.delete('dbUser');
    _persist();
    notifyListeners();
  }

  void loadDemo() {
    seed();
    save();
    notifyListeners();
  }

  // ---------- abonnés ----------
  void saveSub(Subscriber x, bool isNew) {
    final i = subs.indexWhere((e) => e.id == x.id);
    if (i < 0) {
      subs.add(x);
    } else {
      subs[i] = x;
    }
    mark('sub', x.id);
    log('${isNew ? 'Création' : 'Modification'} abonné ${x.name} (${x.clientNo})');
    save();
    notifyListeners();
  }

  List<Subscriber> get activeSubs => subs.where((x) => !x.archived).toList();

  /// Suppression d'un abonné : archivage (l'historique comptable est conservé). Réservé au chef.
  String? archiveSub(Subscriber x) {
    if (!isChef) return "Réservé au chef d'agence";
    final due = totalDue(x.id);
    if (due > 0.009) return 'Cet abonné a encore ${fmt(due)} FC à payer : soldez ou annulez ses factures avant suppression';
    final i = subs.indexWhere((e) => e.id == x.id);
    if (i < 0) return 'Abonné introuvable';
    subs[i].archived = true;
    mark('sub', x.id);
    log("Suppression (archivage) de l'abonné ${x.name}");
    save();
    notifyListeners();
    return null;
  }

  // ---------- statistiques du tableau de bord ----------
  Iterable<Invoice> get _live => invoices.where((i) => !i.cancelled);
  double get billedTotal => _live.fold<double>(0, (a, i) => a + i.total);
  double get collectedTotal => _live.fold<double>(0, (a, i) => a + i.paid);
  double get unpaidTotal => _live.fold<double>(0, (a, i) => a + i.balance);
  double get recoveryRate => billedTotal <= 0 ? 0 : collectedTotal / billedTotal * 100;

  List<MonthStat> monthlyStats(int n) {
    const names = ['janv', 'févr', 'mars', 'avr', 'mai', 'juin', 'juil', 'août', 'sept', 'oct', 'nov', 'déc'];
    final now = DateTime.now();
    return [
      for (var k = n - 1; k >= 0; k--)
        () {
          final d = DateTime(now.year, now.month - k, 1);
          bool same(DateTime x) => x.year == d.year && x.month == d.month;
          return MonthStat(
              names[d.month - 1],
              _live.where((i) => same(i.date)).fold<double>(0, (a, i) => a + i.total),
              payments.where((p) => same(p.date)).fold<double>(0, (a, p) => a + p.amountCdf));
        }(),
    ];
  }

  Map<String, double> unpaidByUtility() {
    final m = <String, double>{'R': 0, 'S': 0};
    for (final i in _live) {
      m[i.utility] = (m[i.utility] ?? 0) + i.balance;
    }
    return m;
  }

  Map<String, double> paymentsByMethod() {
    final m = <String, double>{};
    for (final p in payments) {
      m[p.method] = (m[p.method] ?? 0) + p.amountCdf;
    }
    return m;
  }

  List<MapEntry<Subscriber, double>> topDebtors(int n) {
    final m = <String, double>{};
    for (final i in _live) {
      m[i.subId] = (m[i.subId] ?? 0) + i.balance;
    }
    final l = m.entries.where((e) => e.value > 0.009).map((e) => MapEntry(sub(e.key), e.value)).toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return l.take(n).toList();
  }

  // ---------- calcul ----------
  List<InvLine> computeLines(Subscriber s, double cons) {
    final lines = <InvLine>[];
    final tr = st.tariffs['${s.utility}|${s.category}'] ?? st.tariffs.values.first;
    var rem = cons, lower = 0.0;
    for (final t in tr) {
      final up = t[0];
      final qty = math.min(rem, up - lower);
      if (qty > 0) {
        final label = up >= big
            ? 'Plus de ${fmt(lower, 0)} ${unitOf(s.utility)}'
            : (lower == 0 ? 'De 0 à ${fmt(up, 0)} ${unitOf(s.utility)}' : 'De ${fmt(lower + 1, 0)} à ${fmt(up, 0)} ${unitOf(s.utility)}');
        lines.add(InvLine(label: label, base: r2(qty), unit: t[1], amount: r2(qty * t[1])));
        rem -= qty;
      }
      lower = up;
    }
    if (s.utility == 'R') {
      lines.add(InvLine(label: 'Location de compteur', amount: st.meterRent));
    } else {
      lines.add(InvLine(label: 'Abonnement fixe', amount: st.snelFixed));
      lines.add(InvLine(label: 'Entretien compteur', amount: st.snelMeter));
    }
    return lines;
  }

  // Le n° de facture contient le code de l'appareil : pas de doublons entre appareils hors-ligne.
  String _number(String prefix, DateTime d) {
    counter++;
    return '$prefix-${d.year}-$deviceId-${counter.toString().padLeft(5, '0')}';
  }

  Invoice buildInvoice(Subscriber s, double cons, DateTime d, String period) {
    final lines = computeLines(s, cons);
    final ht = r2(lines.fold<double>(0, (a, l) => a + l.amount));
    return Invoice(
      id: newId(), number: _number(s.utility == 'R' ? 'RG' : 'SN', d),
      subId: s.id, utility: s.utility, period: period, lines: lines, ht: ht,
      tva: r2(ht * st.tva / 100), date: d, due: d.add(Duration(days: st.dueDays)),
    );
  }

  double avg3(String subId) {
    final r = readings.where((x) => x.subId == subId && x.anomaly == 'none').toList()
      ..sort((a, b) => b.date.compareTo(a.date));
    if (r.isEmpty) return 0;
    final t = r.take(3).toList();
    return t.fold<double>(0, (a, x) => a + x.consumption) / t.length;
  }

  Reading? latestReading(String subId) {
    Reading? best;
    for (final r in readings) {
      if (r.subId == subId && (best == null || r.date.isAfter(best.date))) best = r;
    }
    return best;
  }

  Invoice createReading(Subscriber s,
      {required double newIndex, String anomaly = 'none', String note = '', DateTime? date, bool quiet = false,
      double? lat, double? lng, DateTime? gpsAt, String? photoB64}) {
    s = subs.firstWhere((e) => e.id == s.id, orElse: () => s);
    final d = date ?? DateTime.now();
    double oldI = s.lastIndex, ni = newIndex, cons;
    var an = anomaly;
    if (!s.meterWorking && s.forfait > 0) {
      an = 'forfait'; cons = s.forfait; ni = oldI;
    } else if (an != 'none') {
      var e = avg3(s.id);
      if (e <= 0) e = s.utility == 'R' ? 10 : 50;
      cons = r2(e); ni = oldI;
    } else {
      cons = r2(newIndex - oldI);
    }
    final period = '${d.year}-${d.month.toString().padLeft(2, '0')}';
    final inv = buildInvoice(s, cons, d, period);
    invoices.add(inv);
    var photoId = '';
    final rid = newId();
    if (photoB64 != null) {
      photoId = newId();
      photos.put(photoId, jsonEncode({'subId': s.id, 'readingId': rid, 'b64': photoB64}));
      mark('photo', photoId);
    }
    final rd = Reading(
      id: rid, subId: s.id, period: period, oldIndex: oldI, newIndex: ni, consumption: cons,
      anomaly: an, agent: user.isEmpty ? 'système' : user, note: note, date: d, invoiceId: inv.id,
      photoId: photoId, lat: lat, lng: lng, gpsAt: gpsAt);
    readings.add(rd);
    s.lastIndex = ni;
    mark('invoice', inv.id);
    mark('reading', rd.id);
    mark('sub', s.id);
    log('Relevé ${s.name}: ${fmt(oldI, 0)} → ${fmt(ni, 0)} (${fmt(cons)} ${unitOf(s.utility)}), facture ${inv.number}');
    if (!quiet) { save(); notifyListeners(); }
    return inv;
  }

  // ---------- corrections de relevé (validées par le chef) ----------
  Correction? pendingCorrection(String readingId) =>
      corrections.where((c) => c.readingId == readingId && c.status == 'pending').firstOrNull;

  String? requestCorrection(Reading rd, double newIndex, String reason) {
    if (reason.trim().isEmpty) return 'Indiquez le motif';
    if (newIndex < rd.oldIndex) return "Le nouvel index ne peut pas être inférieur à l'ancien (${fmt(rd.oldIndex, 0)})";
    if (latestReading(rd.subId)?.id != rd.id) return 'Seul le dernier relevé de l\'abonné peut être corrigé';
    final inv = invoices.where((i) => i.id == rd.invoiceId).firstOrNull;
    if (inv == null || inv.cancelled || inv.paid > 0) return 'Facture déjà payée ou annulée : correction impossible';
    if (pendingCorrection(rd.id) != null) return 'Une demande est déjà en attente';
    final c = Correction(id: newId(), readingId: rd.id, subId: rd.subId, newIndex: newIndex, reason: reason.trim(),
        by: user, date: DateTime.now());
    corrections.add(c);
    mark('correction', c.id);
    log('Demande de correction du relevé ${sub(rd.subId).name} → ${fmt(newIndex, 0)}');
    save();
    notifyListeners();
    return null;
  }

  String? decideCorrection(Correction c, bool approve) {
    if (!isChef) return 'Réservé au chef';
    if (c.status != 'pending') return 'Demande déjà traitée';
    if (approve) {
      final i = readings.indexWhere((r) => r.id == c.readingId);
      if (i < 0) return 'Relevé introuvable';
      final rd = readings[i];
      final s = sub(c.subId);
      final oi = invoices.indexWhere((v) => v.id == rd.invoiceId);
      if (oi < 0 || invoices[oi].cancelled || invoices[oi].paid > 0) return 'Facture déjà payée ou annulée';
      if (latestReading(rd.subId)?.id != rd.id) return 'Un relevé plus récent existe';
      invoices[oi].cancelled = true;
      mark('invoice', invoices[oi].id);
      final cons = r2(c.newIndex - rd.oldIndex);
      final inv = buildInvoice(s, cons, DateTime.now(), rd.period);
      invoices.add(inv);
      mark('invoice', inv.id);
      rd.newIndex = c.newIndex;
      rd.consumption = cons;
      rd.invoiceId = inv.id;
      mark('reading', rd.id);
      s.lastIndex = c.newIndex;
      mark('sub', s.id);
    }
    c.status = approve ? 'approved' : 'rejected';
    mark('correction', c.id);
    log('Correction ${approve ? 'approuvée' : 'refusée'} : ${sub(c.subId).name}');
    save();
    notifyListeners();
    return null;
  }

  // ---------- paiements ----------
  double totalDue(String subId) =>
      invoices.where((i) => i.subId == subId && !i.cancelled).fold<double>(0, (a, i) => a + i.balance);

  /// Paiement enregistré localement (espèces / banque) ; le Mobile Money passe par le serveur.
  Payment pay(Invoice inv, double amount, String cur, String method, {DateTime? date, bool quiet = false}) {
    inv = invoices.firstWhere((i) => i.id == inv.id, orElse: () => inv);
    var c = cur == 'USD' ? r2(amount * st.rate) : amount;
    c = r2(math.min(c, inv.balance));
    inv.paid = r2(inv.paid + c);
    final p = Payment(id: newId(), invoiceId: inv.id, subId: inv.subId, amountCdf: c, orig: amount,
        currency: cur, method: method, date: date ?? DateTime.now(), agent: user);
    payments.insert(0, p);
    mark('payment', p.id);
    log('Paiement ${fmt(c)} FC ($method) sur ${inv.number}');
    if (!quiet) {
      save();
      notifyListeners();
    }
    return p;
  }

  void cancelInvoice(Invoice inv) {
    inv = invoices.firstWhere((i) => i.id == inv.id, orElse: () => inv);
    inv.cancelled = true;
    mark('invoice', inv.id);
    log('Annulation facture ${inv.number}');
    save();
    notifyListeners();
  }

  int applyPenalties() {
    if (!isChef) return 0;
    var n = 0;
    for (final i in invoices) {
      if (i.kind == 'conso' && !i.cancelled && i.balance > 0 && i.penalty == 0 && i.due.isBefore(DateTime.now())) {
        i.penalty = r2(i.ht * st.penaltyRate / 100);
        mark('invoice', i.id);
        n++;
        log('Pénalité de retard ${fmt(i.penalty)} FC sur ${i.number}');
      }
    }
    save();
    notifyListeners();
    return n;
  }

  // ---------- plans d'apurement ----------
  Plan? activePlan(String subId) => plans.where((p) => p.subId == subId && p.status == 'active').lastOrNull;
  double planPaid(Plan p) => payments
      .where((x) => p.invoiceIds.contains(x.invoiceId) && !x.date.isBefore(p.date))
      .fold<double>(0, (a, x) => a + x.amountCdf);
  double planDue(Plan p) => p.inst.where((i) => !i.due.isAfter(DateTime.now())).fold<double>(0, (a, i) => a + i.amount);
  bool planOk(Plan p) => planPaid(p) + 0.01 >= planDue(p);
  bool planDone(Plan p) => p.invoiceIds.every((id) => (invoices.where((i) => i.id == id).firstOrNull?.balance ?? 0) <= 0);

  List<Invoice> overdueInvoices(String subId) => invoices
      .where((i) => i.subId == subId && i.kind == 'conso' && !i.cancelled && i.balance > 0 && i.due.isBefore(DateTime.now()))
      .toList();

  String? createPlan(String subId, int n) {
    if (!isChef) return 'Réservé au chef';
    final od = overdueInvoices(subId);
    if (od.isEmpty) return 'Aucune facture échue impayée';
    if (n < 2 || n > 12) return 'Entre 2 et 12 échéances';
    final total = r2(od.fold<double>(0, (a, i) => a + i.balance));
    final each = r2(total / n);
    final now = DateTime.now();
    final inst = <Installment>[
      for (var k = 1; k <= n; k++)
        Installment(now.add(Duration(days: 30 * k)), k == n ? r2(total - each * (n - 1)) : each),
    ];
    final p = Plan(id: newId(), subId: subId, invoiceIds: od.map((i) => i.id).toList(), total: total, date: now, inst: inst, by: user);
    plans.add(p);
    mark('plan', p.id);
    log('Plan d\'apurement créé pour ${sub(subId).name} : ${fmt(total)} FC en $n échéances');
    save();
    notifyListeners();
    return null;
  }

  void cancelPlan(Plan p) {
    p.status = 'cancelled';
    mark('plan', p.id);
    log('Plan d\'apurement annulé : ${sub(p.subId).name}');
    save();
    notifyListeners();
  }

  // ---------- coupures (propositions validées par le chef) ----------
  int overdueCount(String id) {
    final p = activePlan(id);
    final covered = (p != null && planOk(p)) ? p.invoiceIds : <String>[];
    return overdueInvoices(id).where((i) => !covered.contains(i.id)).length;
  }

  List<Subscriber> cutCandidates() => subs
      .where((x) => !x.prepaid && !x.archived && x.status == 'actif' &&
          !cuts.any((o) => o.subId == x.id && (o.status == 'proposed' || o.status == 'ordered' || o.status == 'cut')) &&
          overdueCount(x.id) >= st.cutThreshold)
      .toList();

  int generateCutOrders() {
    final c = cutCandidates();
    for (final x in c) {
      final o = CutOrder(id: newId(), subId: x.id, status: isChef ? 'ordered' : 'proposed', date: DateTime.now());
      cuts.add(o);
      mark('cut', o.id);
      log('${isChef ? 'Ordre de coupure' : 'Proposition de coupure'} pour ${x.name}');
    }
    save();
    notifyListeners();
    return c.length;
  }

  void decideCut(CutOrder o, bool approve) {
    if (!isChef) return;
    o.status = approve ? 'ordered' : 'cancelled';
    mark('cut', o.id);
    log('Coupure ${approve ? 'validée' : 'refusée'} : ${sub(o.subId).name}');
    save();
    notifyListeners();
  }

  void confirmCut(CutOrder o) {
    o.status = 'cut';
    mark('cut', o.id);
    log('Coupure confirmée (scellé posé) ${sub(o.subId).name}');
    _refreshStatus();
    save();
    notifyListeners();
  }

  void billReconnectFee(CutOrder o) {
    if (!isChef) return;
    final s = sub(o.subId);
    final d = DateTime.now();
    final inv = Invoice(
      id: newId(), number: _number('FR', d), subId: s.id,
      utility: s.utility, period: 'RÉTABLISSEMENT', kind: 'frais',
      lines: [InvLine(label: 'Frais de rétablissement', amount: st.reconnectFee)],
      ht: st.reconnectFee, tva: 0, date: d, due: d);
    invoices.add(inv);
    o.feeInvoiceId = inv.id;
    mark('invoice', inv.id);
    mark('cut', o.id);
    log('Frais de rétablissement facturés à ${s.name}');
    save();
    notifyListeners();
  }

  void reopen(CutOrder o) {
    if (!isChef) return;
    o.status = 'reopened';
    mark('cut', o.id);
    log('Service rétabli ${sub(o.subId).name}');
    _refreshStatus();
    save();
    notifyListeners();
  }

  // ---------- données de démonstration (présentation) ----------
  void seed() {
    final rows = [
      ['M. MUZINGA KAMWENE', 'R', 'Domestique', 'Kalemie B.A. Kataki I', '17491', '440006013', '445-177130'],
      ['Mme AMINA BAHATI', 'S', 'Domestique (BT)', 'Himbi', '30211', 'SN-0004521', 'EL-889120'],
      ['M. JEAN KAMBALE', 'R', 'Domestique', 'Katindo', '17502', '440006120', '445-177211'],
      ['Mme GRACE MUKESHIMANA', 'R', 'Commercial', 'Ndosho', '17533', '440006377', '445-178002'],
      ['M. PATRICK SHABANI', 'S', 'Domestique (BT)', 'Mabanga', '30288', 'SN-0004702', 'EL-889455'],
      ['Mme ESPERANCE NEEMA', 'R', 'Domestique', 'Virunga', '17571', '440006540', '445-178519'],
      ['M. DIEUDONNE MUHINDO', 'S', 'Commercial', 'Himbi', '30317', 'SN-0004866', 'EL-890002'],
      ['Mme CHANTAL BAHATI', 'R', 'Borne-fontaine', 'Les Volcans', '17610', '440006802', '445-178900'],
    ];
    final n = DateTime.now();
    // Schéma de paiement par abonné : 1 = payé, 0.5 = acompte, 0 = impayé (du mois -3 au mois -1)
    const plan = [
      [0.0, 0.0, 0.0], [1.0, 1.0, 0.0], [1.0, 1.0, 1.0], [1.0, 0.5, 0.0],
      [1.0, 1.0, 1.0], [1.0, 0.0, 0.0], [1.0, 1.0, 1.0], [1.0, 1.0, 0.0],
    ];
    for (var i = 0; i < rows.length; i++) {
      final r = rows[i];
      final x = Subscriber(
          id: 'demo${i + 1}', utility: r[1], name: r[0], category: r[2], quarter: r[3], clientNo: r[4], siteNo: r[5], meterNo: r[6],
          address: 'Av. ${r[3]} n° ${10 + i * 3}', phone: '09${10000000 + i * 1111111}',
          lastIndex: r[1] == 'R' ? 600.0 + i * 40 : 1200.0 + i * 90);
      subs.add(x);
      mark('sub', x.id);
      var idx = x.lastIndex;
      for (var k = 0; k < 3; k++) {
        final cons = (r[1] == 'R' ? 14 : 70) + ((i * 7 + k * 5) % (r[1] == 'R' ? 26 : 60));
        idx += cons;
        final d = DateTime(n.year, n.month - (3 - k), 5 + i);
        final inv = createReading(x, newIndex: idx.toDouble(), date: d, quiet: true);
        final frac = plan[i][k];
        if (frac > 0) {
          pay(inv, inv.total * frac, 'CDF', i % 2 == 0 ? 'Espèces' : 'Banque', date: d.add(Duration(days: 3 + i)), quiet: true);
        }
      }
    }
    log('Données de démonstration générées');
  }
}
