import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

const big = 1e12;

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
  bool meterWorking;
  double forfait, lastIndex;
  Subscriber({
    required this.id, required this.utility, required this.name, this.phone = '',
    this.address = '', this.quarter = '', required this.clientNo, this.siteNo = '',
    this.meterNo = '', required this.category, this.status = 'actif',
    this.meterWorking = true, this.forfait = 0, this.lastIndex = 0,
  });
  Map<String, dynamic> toJson() => {
        'id': id, 'utility': utility, 'name': name, 'phone': phone, 'address': address,
        'quarter': quarter, 'clientNo': clientNo, 'siteNo': siteNo, 'meterNo': meterNo,
        'category': category, 'status': status, 'meterWorking': meterWorking,
        'forfait': forfait, 'lastIndex': lastIndex,
      };
  factory Subscriber.fromJson(Map<String, dynamic> j) => Subscriber(
        id: j['id'], utility: j['utility'], name: j['name'], phone: j['phone'],
        address: j['address'], quarter: j['quarter'], clientNo: j['clientNo'],
        siteNo: j['siteNo'], meterNo: j['meterNo'], category: j['category'],
        status: j['status'], meterWorking: j['meterWorking'],
        forfait: (j['forfait'] as num).toDouble(), lastIndex: (j['lastIndex'] as num).toDouble(),
      );
}

class Reading {
  String id, subId, period, anomaly, agent, note, invoiceId;
  double oldIndex, newIndex, consumption;
  DateTime date;
  Reading({
    required this.id, required this.subId, required this.period, required this.oldIndex,
    required this.newIndex, required this.consumption, required this.anomaly,
    required this.agent, required this.note, required this.date, required this.invoiceId,
  });
  Map<String, dynamic> toJson() => {
        'id': id, 'subId': subId, 'period': period, 'oldIndex': oldIndex, 'newIndex': newIndex,
        'consumption': consumption, 'anomaly': anomaly, 'agent': agent, 'note': note,
        'date': date.toIso8601String(), 'invoiceId': invoiceId,
      };
  factory Reading.fromJson(Map<String, dynamic> j) => Reading(
        id: j['id'], subId: j['subId'], period: j['period'],
        oldIndex: (j['oldIndex'] as num).toDouble(), newIndex: (j['newIndex'] as num).toDouble(),
        consumption: (j['consumption'] as num).toDouble(), anomaly: j['anomaly'],
        agent: j['agent'], note: j['note'], date: DateTime.parse(j['date']),
        invoiceId: j['invoiceId'],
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
  DateTime date;
  String user, action;
  Audit(this.date, this.user, this.action);
  Map<String, dynamic> toJson() => {'date': date.toIso8601String(), 'user': user, 'action': action};
  factory Audit.fromJson(Map<String, dynamic> j) =>
      Audit(DateTime.parse(j['date']), j['user'], j['action']);
}

class Settings {
  double rate, tva, penaltyRate, meterRent, snelFixed, snelMeter, reconnectFee;
  int dueDays, cutThreshold;
  Map<String, List<List<double>>> tariffs;
  Settings({
    this.rate = 2800, this.tva = 16, this.penaltyRate = 2, this.meterRent = 1000,
    this.snelFixed = 2000, this.snelMeter = 500, this.reconnectFee = 20000,
    this.dueDays = 27, this.cutThreshold = 2, required this.tariffs,
  });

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
        'dueDays': dueDays, 'cutThreshold': cutThreshold, 'tariffs': tariffs,
      };
  factory Settings.fromJson(Map<String, dynamic> j) {
    final t = <String, List<List<double>>>{};
    (j['tariffs'] as Map).forEach((k, v) {
      t[k as String] = (v as List).map((e) => (e as List).map((x) => (x as num).toDouble()).toList()).toList();
    });
    return Settings(
      rate: (j['rate'] as num).toDouble(), tva: (j['tva'] as num).toDouble(),
      penaltyRate: (j['penaltyRate'] as num).toDouble(), meterRent: (j['meterRent'] as num).toDouble(),
      snelFixed: (j['snelFixed'] as num).toDouble(), snelMeter: (j['snelMeter'] as num).toDouble(),
      reconnectFee: (j['reconnectFee'] as num).toDouble(), dueDays: j['dueDays'],
      cutThreshold: j['cutThreshold'], tariffs: t,
    );
  }
}

class Store extends ChangeNotifier {
  List<Subscriber> subs = [];
  List<Reading> readings = [];
  List<Invoice> invoices = [];
  List<Payment> payments = [];
  List<CutOrder> cuts = [];
  List<Audit> audit = [];
  Settings st = Settings(tariffs: Settings.defaultTariffs());
  int counter = 0, _n = 0;
  String role = '', user = '', meId = '';

  String newId() => '${DateTime.now().microsecondsSinceEpoch}${_n++}';

  Future<void> load() async {
    final p = await SharedPreferences.getInstance();
    final raw = p.getString('db');
    if (raw != null) {
      try {
        final j = jsonDecode(raw) as Map<String, dynamic>;
        List<T> l<T>(String k, T Function(Map<String, dynamic>) f) =>
            (j[k] as List).map((e) => f(e as Map<String, dynamic>)).toList();
        subs = l('subs', Subscriber.fromJson);
        readings = l('readings', Reading.fromJson);
        invoices = l('invoices', Invoice.fromJson);
        payments = l('payments', Payment.fromJson);
        cuts = l('cuts', CutOrder.fromJson);
        audit = l('audit', Audit.fromJson);
        st = Settings.fromJson(j['st'] as Map<String, dynamic>);
        counter = j['counter'];
        return;
      } catch (_) {}
    }
    seed();
    await save();
  }

  Future<void> save() async {
    final p = await SharedPreferences.getInstance();
    await p.setString('db', jsonEncode({
      'subs': subs.map((e) => e.toJson()).toList(),
      'readings': readings.map((e) => e.toJson()).toList(),
      'invoices': invoices.map((e) => e.toJson()).toList(),
      'payments': payments.map((e) => e.toJson()).toList(),
      'cuts': cuts.map((e) => e.toJson()).toList(),
      'audit': audit.map((e) => e.toJson()).toList(),
      'st': st.toJson(),
      'counter': counter,
    }));
  }

  void log(String a) => audit.insert(0, Audit(DateTime.now(), user.isEmpty ? 'système' : user, a));
  void touch(String a) { log(a); save(); notifyListeners(); }

  // ---- session ----
  void loginStaff(String r, String n) { role = r; user = n; log('Connexion ($r)'); save(); notifyListeners(); }
  void loginAbonne(Subscriber x) { role = 'abonne'; meId = x.id; user = x.name; notifyListeners(); }
  void logout() { log('Déconnexion'); save(); role = ''; meId = ''; user = ''; notifyListeners(); }

  // ---- abonnés ----
  void saveSub(Subscriber x, bool isNew) {
    if (isNew) subs.add(x);
    log('${isNew ? 'Création' : 'Modification'} abonné ${x.name} (${x.clientNo})');
    save(); notifyListeners();
  }

  // ---- calcul ----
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

  Invoice buildInvoice(Subscriber s, double cons, DateTime d, String period) {
    final lines = computeLines(s, cons);
    final ht = r2(lines.fold<double>(0, (a, l) => a + l.amount));
    counter++;
    return Invoice(
      id: newId(),
      number: '${s.utility == 'R' ? 'RG' : 'SN'}-${d.year}-${counter.toString().padLeft(6, '0')}',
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

  Invoice createReading(Subscriber s,
      {required double newIndex, String anomaly = 'none', String note = '', DateTime? date, bool quiet = false}) {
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
    readings.add(Reading(
      id: newId(), subId: s.id, period: period, oldIndex: oldI, newIndex: ni, consumption: cons,
      anomaly: an, agent: user.isEmpty ? 'système' : user, note: note, date: d, invoiceId: inv.id));
    s.lastIndex = ni;
    log('Relevé ${s.name}: ${fmt(oldI, 0)} → ${fmt(ni, 0)} (${fmt(cons)} ${unitOf(s.utility)}), facture ${inv.number}');
    if (!quiet) { save(); notifyListeners(); }
    return inv;
  }

  // ---- paiements ----
  double totalDue(String subId) =>
      invoices.where((i) => i.subId == subId && !i.cancelled).fold<double>(0, (a, i) => a + i.balance);

  Payment pay(Invoice inv, double amount, String cur, String method) {
    var c = cur == 'USD' ? r2(amount * st.rate) : amount;
    c = r2(math.min(c, inv.balance));
    inv.paid = r2(inv.paid + c);
    final p = Payment(id: newId(), invoiceId: inv.id, subId: inv.subId, amountCdf: c, orig: amount,
        currency: cur, method: method, date: DateTime.now(), agent: user);
    payments.insert(0, p);
    log('Paiement ${fmt(c)} FC ($method) sur ${inv.number}');
    save(); notifyListeners();
    return p;
  }

  void cancelInvoice(Invoice inv) {
    inv.cancelled = true;
    log('Annulation facture ${inv.number}');
    save(); notifyListeners();
  }

  int applyPenalties() {
    var n = 0;
    for (final i in invoices) {
      if (i.kind == 'conso' && !i.cancelled && i.balance > 0 && i.penalty == 0 && i.due.isBefore(DateTime.now())) {
        i.penalty = r2(i.ht * st.penaltyRate / 100);
        n++;
        log('Pénalité de retard ${fmt(i.penalty)} FC sur ${i.number}');
      }
    }
    save(); notifyListeners();
    return n;
  }

  // ---- coupures ----
  int overdueCount(String id) => invoices
      .where((i) => i.subId == id && i.kind == 'conso' && !i.cancelled && i.balance > 0 && i.due.isBefore(DateTime.now()))
      .length;

  List<Subscriber> cutCandidates() => subs
      .where((x) => x.status == 'actif' &&
          !cuts.any((o) => o.subId == x.id && o.status != 'reopened') &&
          overdueCount(x.id) >= st.cutThreshold)
      .toList();

  int generateCutOrders() {
    final c = cutCandidates();
    for (final x in c) {
      cuts.add(CutOrder(id: newId(), subId: x.id, date: DateTime.now()));
      log('Ordre de coupure généré pour ${x.name}');
    }
    save(); notifyListeners();
    return c.length;
  }

  void confirmCut(CutOrder o) {
    o.status = 'cut';
    subs.firstWhere((x) => x.id == o.subId).status = 'coupé';
    log('Coupure confirmée (scellé posé) ${o.subId}');
    save(); notifyListeners();
  }

  void billReconnectFee(CutOrder o) {
    final s = subs.firstWhere((x) => x.id == o.subId);
    counter++;
    final d = DateTime.now();
    final inv = Invoice(
      id: newId(), number: 'FR-${d.year}-${counter.toString().padLeft(6, '0')}', subId: s.id,
      utility: s.utility, period: 'RÉTABLISSEMENT', kind: 'frais',
      lines: [InvLine(label: 'Frais de rétablissement', amount: st.reconnectFee)],
      ht: st.reconnectFee, tva: 0, date: d, due: d);
    invoices.add(inv);
    o.feeInvoiceId = inv.id;
    log('Frais de rétablissement facturés à ${s.name}');
    save(); notifyListeners();
  }

  void reopen(CutOrder o) {
    o.status = 'reopened';
    subs.firstWhere((x) => x.id == o.subId).status = 'actif';
    log('Service rétabli ${o.subId}');
    save(); notifyListeners();
  }

  // ---- données de démonstration ----
  void seed() {
    final a = Subscriber(id: 's1', utility: 'R', name: 'M. MUZINGA KAMWENE', address: '12 Av des Collines',
        quarter: 'Kalemie B.A. Kataki I', clientNo: '17491', siteNo: '440006013', meterNo: '445-177130',
        category: 'Domestique', lastIndex: 600);
    final b = Subscriber(id: 's2', utility: 'S', name: 'Mme AMINA BAHATI', address: 'Av. de la Paix',
        quarter: 'Himbi, Goma', clientNo: '30211', siteNo: 'SN-0004521', meterNo: 'EL-889120',
        category: 'Domestique (BT)', lastIndex: 1200);
    subs.addAll([a, b]);
    final n = DateTime.now();
    createReading(a, newIndex: 640, date: DateTime(n.year, n.month - 3, 28), quiet: true);
    createReading(a, newIndex: 683, date: DateTime(n.year, n.month - 2, 28), quiet: true);
    createReading(b, newIndex: 1290, date: DateTime(n.year, n.month - 2, 28), quiet: true);
  }
}
