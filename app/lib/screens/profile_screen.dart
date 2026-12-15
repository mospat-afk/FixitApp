import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models.dart';
import '../state/app_state.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart';

/// A provider's public profile: checks, ratings and reviews, before or during a booking.
class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key, required this.providerId, this.trade, this.onBook});
  final String providerId;

  /// The trade the customer is booking for: prices and labels follow it when the provider offers several.
  final String? trade;

  /// Shown as a Book button when the profile is opened from search results.
  final VoidCallback? onBook;

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  late Future<Profile> _future;

  @override
  void initState() {
    super.initState();
    _future = context.read<AppState>().profile(widget.providerId, trade: widget.trade);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Profile')),
      body: FutureBuilder<Profile>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
          if (snap.hasError || snap.data == null) {
            return const Center(child: Muted('This profile is not available right now.'));
          }
          final p = snap.data!;
          final color = Brand.forCategory(p.category);
          final total = p.breakdown.fold<int>(0, (a, b) => a + b);
          return Column(children: [
            Expanded(
              child: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 24), children: [
                Row(children: [
                  Avatar(name: p.name, color: color, size: 66),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(p.name, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
                      Muted('${joinTrades(p.trades.isEmpty ? [p.trade] : p.trades)} · based in ${p.areas.isEmpty ? 'Gaborone' : p.areas.first}'),
                    ]),
                  ),
                ]),
                const SizedBox(height: 12),
                Wrap(spacing: 6, runSpacing: 6, children: [for (final c in p.checks) Pill(c, icon: Icons.check)]),
                const SizedBox(height: 14),
                Row(children: [
                  _Stat(p.ratingCount == 0 ? 'New' : '${p.rating.toStringAsFixed(1)}★', '${p.ratingCount} ratings'),
                  const SizedBox(width: 8),
                  _Stat('${p.jobsDone}', 'jobs done'),
                  const SizedBox(width: 8),
                  _Stat(p.years == 0 ? '–' : '${p.years} yrs', 'experience'),
                ]),
                const SizedBox(height: 10),
                Panel(
                  child: Text(
                    p.busy
                        ? 'On another job right now'
                        : !p.online
                            ? 'Offline right now'
                            : 'Available now${p.eta != null ? ' · about ${p.eta} min away (${p.km?.toStringAsFixed(1)} km)' : ''}',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
                if (p.bio.isNotEmpty) ...[const SectionTitle('About'), Text(p.bio, style: const TextStyle(height: 1.4))],
                const SizedBox(height: 8),
                _Row('Price', priceLabel(p.fee, p.price)),
                if (p.languages.isNotEmpty) _Row('Languages', p.languages.join(', ')),
                const SectionTitle('Ratings'),
                for (var i = 0; i < 5; i++)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 3),
                    child: Row(children: [
                      SizedBox(width: 30, child: Text('${5 - i}★', style: const TextStyle(fontSize: 13))),
                      Expanded(
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(4),
                          child: LinearProgressIndicator(
                            value: total == 0 ? 0 : p.breakdown[i] / total,
                            minHeight: 8,
                            color: Brand.gold,
                            backgroundColor: const Color(0xFFEEF2F5),
                          ),
                        ),
                      ),
                      SizedBox(width: 36, child: Text('${p.breakdown[i]}', textAlign: TextAlign.right, style: const TextStyle(fontSize: 13))),
                    ]),
                  ),
                const SectionTitle('Reviews'),
                if (p.reviews.isEmpty) const Muted('No written reviews yet.'),
                for (final r in p.reviews)
                  Container(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    decoration: const BoxDecoration(border: Border(top: BorderSide(color: Color(0xFFEEF2F5)))),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Row(children: [Stars(r.stars, size: 15), const SizedBox(width: 8), Muted('${r.by} · ${r.ago}', size: 12.5)]),
                      const SizedBox(height: 4),
                      Text(r.text, style: const TextStyle(height: 1.35)),
                    ]),
                  ),
                const SizedBox(height: 8),
                Muted('Only customers who completed a job with ${p.firstName} can rate or review.', size: 12.5),
              ]),
            ),
            if (widget.onBook != null)
              SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                  child: FilledButton(
                    onPressed: p.bookable ? widget.onBook : null,
                    child: Text(p.bookable ? 'Book ${p.firstName}${p.eta != null ? ' · ${p.eta} min away' : ''}' : 'Not available right now'),
                  ),
                ),
              ),
          ]);
        },
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat(this.value, this.label);
  final String value, label;

  @override
  Widget build(BuildContext context) => Expanded(
        child: Panel(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
          child: Column(children: [
            Text(value, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
            Muted(label, size: 12, align: TextAlign.center),
          ]),
        ),
      );
}

class _Row extends StatelessWidget {
  const _Row(this.label, this.value);
  final String label, value;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: Color(0xFFEEF2F5)))),
        child: Row(children: [
          Expanded(child: Text(label)),
          Flexible(child: Text(value, textAlign: TextAlign.right, style: const TextStyle(fontWeight: FontWeight.w700))),
        ]),
      );
}
