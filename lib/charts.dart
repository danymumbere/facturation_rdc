import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'store.dart';
import 'theme.dart';

class BarPairChart extends StatelessWidget {
  final List<MonthStat> data;
  const BarPairChart(this.data, {super.key});

  Widget _bar(double h, Color c, String tip) => Tooltip(
        message: tip,
        child: Container(
            width: 13,
            height: math.max(h, 3),
            decoration: BoxDecoration(color: c, borderRadius: const BorderRadius.vertical(top: Radius.circular(5)))),
      );

  @override
  Widget build(BuildContext context) {
    final maxV = data.fold<double>(0, (a, m) => math.max(a, math.max(m.billed, m.collected)));
    if (maxV <= 0) return const Padding(padding: EdgeInsets.all(24), child: Center(child: Text('Pas encore de données', style: TextStyle(color: Colors.black45))));
    const h = 140.0;
    return Column(children: [
      SizedBox(
        height: h + 4,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: data
              .map((m) => Expanded(
                    child: Row(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
                      _bar(m.billed / maxV * h, kBlue, '${m.label} · facturé ${fmt(m.billed, 0)} FC'),
                      const SizedBox(width: 3),
                      _bar(m.collected / maxV * h, kTeal, '${m.label} · encaissé ${fmt(m.collected, 0)} FC'),
                    ]),
                  ))
              .toList(),
        ),
      ),
      const SizedBox(height: 6),
      Row(children: data.map((m) => Expanded(child: Text(m.label, textAlign: TextAlign.center, style: const TextStyle(fontSize: 11, color: Colors.black54)))).toList()),
      const SizedBox(height: 10),
      const Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        _Dot(kBlue, 'Facturé'),
        SizedBox(width: 16),
        _Dot(kTeal, 'Encaissé'),
      ]),
    ]);
  }
}

class _Dot extends StatelessWidget {
  final Color c;
  final String t;
  const _Dot(this.c, this.t);
  @override
  Widget build(BuildContext context) => Row(children: [
        Container(width: 10, height: 10, decoration: BoxDecoration(color: c, shape: BoxShape.circle)),
        const SizedBox(width: 6),
        Text(t, style: const TextStyle(fontSize: 12, color: Colors.black54)),
      ]);
}

class DonutPart {
  final String label;
  final double value;
  final Color color;
  DonutPart(this.label, this.value, this.color);
}

class DonutChart extends StatelessWidget {
  final List<DonutPart> parts;
  final String center, caption;
  const DonutChart(this.parts, {super.key, required this.center, required this.caption});
  @override
  Widget build(BuildContext context) => Row(children: [
        SizedBox(
          width: 130,
          height: 130,
          child: CustomPaint(
            painter: _DonutPainter(parts),
            child: Center(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text(center, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15, color: kInk)),
              Text(caption, style: const TextStyle(fontSize: 10, color: Colors.black45)),
            ])),
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: parts
                .map((p) => Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(children: [
                        Container(width: 12, height: 12, decoration: BoxDecoration(color: p.color, borderRadius: BorderRadius.circular(4))),
                        const SizedBox(width: 8),
                        Expanded(child: Text(p.label, style: const TextStyle(fontWeight: FontWeight.w600))),
                        Text('${fmt(p.value, 0)} FC', style: const TextStyle(color: Colors.black54, fontSize: 12)),
                      ]),
                    ))
                .toList(),
          ),
        ),
      ]);
}

class _DonutPainter extends CustomPainter {
  final List<DonutPart> parts;
  _DonutPainter(this.parts);
  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromCircle(center: size.center(Offset.zero), radius: size.width / 2 - 12);
    canvas.drawArc(rect, 0, 2 * math.pi, false, Paint()..style = PaintingStyle.stroke..strokeWidth = 22..color = const Color(0xFFE8EDF5));
    final total = parts.fold<double>(0, (a, p) => a + p.value);
    if (total <= 0) return;
    var start = -math.pi / 2;
    for (final p in parts) {
      final sweep = p.value / total * 2 * math.pi;
      canvas.drawArc(rect, start, sweep, false, Paint()..style = PaintingStyle.stroke..strokeWidth = 22..color = p.color);
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => true;
}

class RankBars extends StatelessWidget {
  final List<MapEntry<String, double>> items;
  final Color color;
  const RankBars(this.items, {super.key, this.color = kBlue});
  @override
  Widget build(BuildContext context) {
    final maxV = items.fold<double>(0, (a, e) => math.max(a, e.value));
    if (items.isEmpty || maxV <= 0) return const Padding(padding: EdgeInsets.all(16), child: Text('Aucune donnée', style: TextStyle(color: Colors.black45)));
    return Column(
      children: items
          .map((e) => Padding(
                padding: const EdgeInsets.symmetric(vertical: 5),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Expanded(child: Text(e.key, style: const TextStyle(fontWeight: FontWeight.w600), overflow: TextOverflow.ellipsis)),
                    Text('${fmt(e.value, 0)} FC', style: const TextStyle(fontSize: 12, color: Colors.black54)),
                  ]),
                  const SizedBox(height: 4),
                  ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: LinearProgressIndicator(value: e.value / maxV, minHeight: 8, color: color, backgroundColor: const Color(0xFFE8EDF5))),
                ]),
              ))
          .toList(),
    );
  }
}
