import 'package:flutter/material.dart';
import 'store.dart';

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

Future<String?> askText(BuildContext c, String title, String init) {
  final ctl = TextEditingController(text: init);
  return showDialog<String>(
    context: c,
    builder: (d) => AlertDialog(
      title: Text(title),
      content: TextField(controller: ctl, autofocus: true, maxLines: null),
      actions: [
        TextButton(onPressed: () => Navigator.pop(d), child: const Text('Annuler')),
        FilledButton(onPressed: () => Navigator.pop(d, ctl.text.trim()), child: const Text('OK')),
      ],
    ),
  );
}

/// Affiche un mot de passe généré (il n'est montré qu'une seule fois).
Future<void> showSecret(BuildContext c, String title, String login, String password) => showDialog(
      context: c,
      builder: (d) => AlertDialog(
        title: Text(title),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          SelectableText('Identifiant : $login\nMot de passe : $password',
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          const SizedBox(height: 12),
          const Text('Notez-le et transmettez-le à la personne concernée : il ne pourra plus être affiché. Elle pourra le changer après connexion.'),
        ]),
        actions: [FilledButton(onPressed: () => Navigator.pop(d), child: const Text('J\'ai noté'))],
      ),
    );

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
