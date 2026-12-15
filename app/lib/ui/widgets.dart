import 'package:flutter/material.dart';

import '../api/api.dart';
import '../models.dart';
import 'theme.dart';

const serviceIcons = <String, IconData>{
  'Plumber': Icons.plumbing,
  'Electrician': Icons.electrical_services,
  'Handyman': Icons.handyman,
  'Carpenter': Icons.carpenter,
  'Painter': Icons.format_paint,
  'Tiler': Icons.grid_on,
  'Locksmith': Icons.key,
  'Cleaner / maid': Icons.cleaning_services,
  'Carpet cleaner': Icons.layers,
  'Gardener': Icons.yard,
  'Pest control': Icons.pest_control,
  'Fridge repair': Icons.kitchen,
  'Appliance repair': Icons.local_laundry_service,
  'Mobile mechanic': Icons.car_repair,
  'Hairdresser': Icons.content_cut,
  'Barber': Icons.face,
  'Makeup artist': Icons.face_retouching_natural,
  'Nail technician': Icons.back_hand,
};

IconData iconFor(String trade) => serviceIcons[trade] ?? Icons.home_repair_service;

String initials(String name) =>
    name.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).take(2).map((w) => w[0].toUpperCase()).join();

/// Shows an error from an action as a snack bar.
void showError(BuildContext context, Object e) {
  final msg = e is ApiException ? e.message : 'Something went wrong. Please try again.';
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
}

/// Runs an action, shows any error, and reports whether it worked.
Future<bool> attempt(BuildContext context, Future<void> Function() action) async {
  try {
    await action();
    return true;
  } catch (e) {
    if (context.mounted) showError(context, e);
    return false;
  }
}

class Avatar extends StatelessWidget {
  const Avatar({super.key, required this.name, required this.color, this.size = 44});
  final String name;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) => CircleAvatar(
        radius: size / 2,
        backgroundColor: color,
        child: Text(initials(name), style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: size * 0.36)),
      );
}

class Pill extends StatelessWidget {
  const Pill(this.text, {super.key, this.color = Brand.green, this.icon});
  final String text;
  final Color color;
  final IconData? icon;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
        decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(20)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (icon != null) ...[Icon(icon, size: 13, color: color), const SizedBox(width: 4)],
          Text(text, style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w700)),
        ]),
      );
}

class Stars extends StatelessWidget {
  const Stars(this.value, {super.key, this.size = 16});
  final int value;
  final double size;

  @override
  Widget build(BuildContext context) => Row(
        mainAxisSize: MainAxisSize.min,
        children: List.generate(5, (i) => Icon(i < value ? Icons.star_rounded : Icons.star_outline_rounded, size: size, color: Brand.gold)),
      );
}

/// A rounded panel with a pale fill.
class Panel extends StatelessWidget {
  const Panel({super.key, required this.child, this.padding = const EdgeInsets.all(14), this.color = Brand.card});
  final Widget child;
  final EdgeInsets padding;
  final Color color;

  @override
  Widget build(BuildContext context) =>
      Container(width: double.infinity, padding: padding, decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(16)), child: child);
}

/// White card with a thin border.
class Outlined extends StatelessWidget {
  const Outlined({super.key, required this.child, this.padding = const EdgeInsets.all(14), this.onTap});
  final Widget child;
  final EdgeInsets padding;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Material(
        color: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: const BorderSide(color: Color(0xFFE1E7ED))),
        clipBehavior: Clip.antiAlias,
        child: InkWell(onTap: onTap, child: Padding(padding: padding, child: child)),
      );
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key, this.top = 20});
  final String text;
  final double top;

  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.only(top: top, bottom: 8),
        child: Text(text, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
      );
}

class Muted extends StatelessWidget {
  const Muted(this.text, {super.key, this.size = 14, this.align});
  final String text;
  final double size;
  final TextAlign? align;

  @override
  Widget build(BuildContext context) => Text(text, textAlign: align, style: TextStyle(color: Brand.mute, fontSize: size, height: 1.35));
}

/// A provider in the results list, with its latest review and two actions.
class ProviderCard extends StatelessWidget {
  const ProviderCard({super.key, required this.item, required this.color, required this.onProfile, required this.onBook});
  final MatchItem item;
  final Color color;
  final VoidCallback onProfile;
  final VoidCallback onBook;

  @override
  Widget build(BuildContext context) {
    final r = item.latestReview;
    return Outlined(
      onTap: onProfile,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Avatar(name: item.name, color: color),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Flexible(child: Text(item.name, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800))),
                if (item.verified) ...[const SizedBox(width: 6), const Pill('Verified', icon: Icons.verified)],
              ]),
              const SizedBox(height: 2),
              Text(
                '★ ${item.rating.toStringAsFixed(1)} · ${item.ratingCount} ratings · ${priceLabel(item.fee, item.price)}',
                style: const TextStyle(color: Brand.mute, fontSize: 13),
              ),
              if (item.alsoDoes.isNotEmpty)
                Text('Also: ${item.alsoDoes.join(', ')}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Brand.mute, fontSize: 12)),
            ]),
          ),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text('${item.eta} min', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
            Text('${item.km.toStringAsFixed(1)} km', style: const TextStyle(color: Brand.mute, fontSize: 12)),
          ]),
        ]),
        if (r != null) ...[
          const SizedBox(height: 8),
          Text('“${r.text}” — ${r.by}', style: const TextStyle(fontStyle: FontStyle.italic, fontSize: 13, color: Color(0xFF3B4652))),
        ],
        const SizedBox(height: 10),
        Row(children: [
          Expanded(child: OutlinedButton(onPressed: onProfile, style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(46)), child: const Text('Profile & reviews'))),
          const SizedBox(width: 8),
          Expanded(child: FilledButton(onPressed: onBook, style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(46)), child: Text('Book ${item.firstName}'))),
        ]),
      ]),
    );
  }
}

class StatusChip extends StatelessWidget {
  const StatusChip(this.job, {super.key});
  final Job job;

  @override
  Widget build(BuildContext context) {
    final c = switch (job.status) {
      'offered' => const Color(0xFF8A5300),
      'onway' || 'arrived' => const Color(0xFF1D4F75),
      'done' => const Color(0xFF4A2F80),
      'rated' => Brand.green,
      _ => Brand.red,
    };
    return Pill(job.label, color: c);
  }
}
