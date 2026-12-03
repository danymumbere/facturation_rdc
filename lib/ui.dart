import 'package:flutter/material.dart';
import 'theme.dart';

const roleLabels = {'abonne': 'Abonné', 'recouvreur': 'Recouvreur', 'chef': "Chef d'agence", 'admin': 'Administrateur'};

String fdateLong(DateTime d) {
  const days = ['lundi', 'mardi', 'mercredi', 'jeudi', 'vendredi', 'samedi', 'dimanche'];
  const months = ['janvier', 'février', 'mars', 'avril', 'mai', 'juin', 'juillet', 'août', 'septembre', 'octobre', 'novembre', 'décembre'];
  return '${days[d.weekday - 1]} ${d.day} ${months[d.month - 1]} ${d.year}';
}

/// Carte arrondie à fine bordure : base visuelle de toutes les listes.
Widget panel({required Widget child, EdgeInsets margin = const EdgeInsets.symmetric(horizontal: 12, vertical: 4)}) => Card(
      margin: margin,
      elevation: 0,
      color: Colors.white,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: const BorderSide(color: Color(0xFFE3E9F2))),
      child: child,
    );

class SectionTitle extends StatelessWidget {
  final String text;
  final Widget? trailing;
  const SectionTitle(this.text, {super.key, this.trailing});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 20, 4, 8),
        child: Row(children: [
          Expanded(child: Text(text, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: kInk))),
          if (trailing != null) trailing!,
        ]),
      );
}

class BrandHeader extends StatelessWidget {
  const BrandHeader({super.key});
  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        padding: EdgeInsets.fromLTRB(24, MediaQuery.of(context).padding.top + 40, 24, 80),
        decoration: const BoxDecoration(
          gradient: LinearGradient(colors: [Color(0xFF0A3D91), kBlue, kTeal], begin: Alignment.topLeft, end: Alignment.bottomRight),
          borderRadius: BorderRadius.vertical(bottom: Radius.circular(36)),
        ),
        child: Column(children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
            child: const Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(Icons.water_drop, color: kBlue, size: 30),
              Icon(Icons.bolt, color: Color(0xFFF9A825), size: 30),
            ]),
          ),
          const SizedBox(height: 16),
          const Text('Facturation Eau & Électricité', textAlign: TextAlign.center, style: TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.w800)),
          const SizedBox(height: 4),
          const Text('REGIDESO · SNEL', style: TextStyle(color: Colors.white70, letterSpacing: 2, fontWeight: FontWeight.w600)),
        ]),
      );
}

class RoleChip extends StatelessWidget {
  final String role;
  const RoleChip(this.role, {super.key});
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(20)),
        child: Text(roleLabels[role] ?? role, style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600)),
      );
}

class KpiTile extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String label, value;
  final double width;
  final VoidCallback? onTap;
  const KpiTile({super.key, required this.icon, required this.color, required this.label, required this.value, required this.width, this.onTap});
  @override
  Widget build(BuildContext context) => SizedBox(
        width: width,
        child: panel(
          margin: EdgeInsets.zero,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(color: color.withOpacity(0.12), borderRadius: BorderRadius.circular(10)),
                    child: Icon(icon, color: color, size: 20)),
                const SizedBox(height: 10),
                FittedBox(fit: BoxFit.scaleDown, child: Text(value, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: kInk))),
                const SizedBox(height: 2),
                Text(label, style: const TextStyle(color: Colors.black54, fontSize: 12)),
              ]),
            ),
          ),
        ),
      );
}

class QuickAction extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  const QuickAction(this.icon, this.label, this.onTap, {super.key});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(right: 8),
        child: ActionChip(
          avatar: Icon(icon, size: 18, color: kBlue),
          label: Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
          backgroundColor: Colors.white,
          side: const BorderSide(color: Color(0xFFE3E9F2)),
          onPressed: onTap,
        ),
      );
}

class EmptyState extends StatelessWidget {
  final IconData icon;
  final String text;
  const EmptyState(this.icon, this.text, {super.key});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.all(32),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 44, color: Colors.black26),
          const SizedBox(height: 8),
          Text(text, textAlign: TextAlign.center, style: const TextStyle(color: Colors.black45)),
        ]),
      );
}
