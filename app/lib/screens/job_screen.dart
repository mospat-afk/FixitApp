import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models.dart';
import '../state/app_state.dart';
import '../ui/ad_banner.dart';
import '../ui/map_view.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart';
import 'report_screen.dart';
import 'profile_screen.dart';

/// The customer's live view of one job: waiting, provider on the way, arrived, rate.
class JobScreen extends StatefulWidget {
  const JobScreen({super.key, required this.jobId});
  final int jobId;
  @override
  State<JobScreen> createState() => _JobScreenState();
}

class _JobScreenState extends State<JobScreen> {
  Timer? _tick;
  int _stars = 0;
  final _review = TextEditingController();
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      final j = context.read<AppState>().jobById(widget.jobId);
      if (mounted && j?.status == 'offered') setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    _review.dispose();
    super.dispose();
  }

  Future<void> _cancel(Job j) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Cancel this request?'),
        content: Text(j.provider != null && j.isLive ? '${j.provider!.firstName} is already on the way.' : 'No one will be sent.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Keep it')),
          TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Cancel request', style: TextStyle(color: Brand.red))),
        ],
      ),
    );
    if (ok == true && mounted) await attempt(context, () => context.read<AppState>().cancel(j.id));
  }

  Future<void> _rate(Job j) async {
    setState(() => _busy = true);
    await attempt(context, () => context.read<AppState>().rate(j.id, _stars, _review.text.trim()));
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _call(String phone) async {
    final ok = await launchUrl(Uri(scheme: 'tel', path: phone));
    if (!ok && mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Call $phone')));
  }

  /// A link a family member can open to see who is coming and where they are, until the job ends.
  Future<void> _share(Job j) async {
    String? url;
    await attempt(context, () async => url = await context.read<AppState>().shareTrip(j.id));
    if (url == null || !mounted) return;
    var copied = true;
    try {
      await Clipboard.setData(ClipboardData(text: url!));
    } catch (_) {
      copied = false; // some browsers refuse clipboard access: the link is shown below to copy by hand
    }
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Share my trip'),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('${copied ? 'Link copied. Paste it' : 'Copy this link and send it'} in WhatsApp or a message to someone you trust. They see who is coming and where they are, until the job ends.'),
          const SizedBox(height: 10),
          SelectableText(url!, style: const TextStyle(fontSize: 13, color: Brand.navy)),
        ]),
        actions: [TextButton(onPressed: () => Navigator.pop(c), child: const Text('Done'))],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final j = s.jobById(widget.jobId);
    if (j == null) {
      return Scaffold(appBar: AppBar(), body: const Center(child: Muted('This job is no longer available.')));
    }
    final p = j.provider;
    final t = j.track;
    final color = Brand.forCategory(s.service(j.trade)?.category);
    final pin = j.loc ?? s.myLocation;
    final markers = <Marker>[pinMarker(pin)];
    final lines = <Polyline>[];
    final frame = <LatLng>[pin];
    final at = t?.provider;
    if (t != null && at != null && p != null) {
      if (t.trail.length > 1) lines.add(trailLine(t.trail));
      lines.add(guideLine(at, pin));
      markers.add(providerMarker(at, p.name, color));
      frame.add(at);
    }

    return Scaffold(
      appBar: AppBar(title: Text('${j.trade} · #${j.id}')),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 24), children: [
        FixMap(
          height: 260,
          frame: frame,
          frameKey: '${j.status}${t?.provider != null}',
          markers: markers,
          lines: lines,
          circles: j.status == 'offered' ? [CircleMarker(point: pin, radius: 600, useRadiusInMeter: true, color: Brand.orange.withValues(alpha: 0.12))] : const [],
          caption: j.isLive ? 'Live position, updates every few seconds' : null,
        ),
        const SizedBox(height: 12),
        _Progress(step: j.step),
        const SizedBox(height: 12),
        ..._status(j),
        if (j.status == 'offered') ...[const SizedBox(height: 14), AdBanner(trade: j.trade)],
        if (j.forOther case final o?) ...[
          const SizedBox(height: 12),
          ForOtherCard(job: j, other: o, onCall: () => _call(o.phone ?? '')),
        ],
        if (p != null && j.isLive) ...[
          const SizedBox(height: 12),
          Outlined(
            onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => ProfileScreen(providerId: p.id))),
            child: Row(children: [
              Avatar(name: p.name, color: color),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [Text(p.name, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)), const SizedBox(width: 6), const Pill('Verified', icon: Icons.verified)]),
                  Muted('★ ${p.rating.toStringAsFixed(1)} · ${priceLabel(p.fee, p.price)} · tap for profile', size: 13),
                ]),
              ),
            ]),
          ),
          const SizedBox(height: 10),
          Row(children: [
            if (p.phone != null)
              Expanded(child: FilledButton.icon(style: FilledButton.styleFrom(backgroundColor: Brand.navy), onPressed: () => _call(p.phone!), icon: const Icon(Icons.call), label: const Text('Call'))),
            if (p.phone != null && j.status == 'onway') const SizedBox(width: 8),
            if (j.status == 'onway')
              Expanded(child: OutlinedButton(style: OutlinedButton.styleFrom(foregroundColor: Brand.red, side: const BorderSide(color: Brand.red)), onPressed: () => _cancel(j), child: const Text('Cancel'))),
          ]),
          const SizedBox(height: 8),
          OutlinedButton.icon(onPressed: () => _share(j), icon: const Icon(Icons.share_location), label: Text(j.shared ? 'Trip shared · copy link again' : 'Share my trip with family')),
        ],
        if (j.status == 'offered' || j.status == 'unmatched') ...[
          const SizedBox(height: 12),
          OutlinedButton(style: OutlinedButton.styleFrom(foregroundColor: Brand.red, side: const BorderSide(color: Brand.red)), onPressed: () => _cancel(j), child: const Text('Cancel request')),
        ],
        if (j.query case final q?) ...[
          const SizedBox(height: 14),
          QueryCard(query: q, forProvider: false),
        ],
        if (j.noProblemAt != null && j.query == null) ...[
          const SizedBox(height: 12),
          const Row(children: [
            Icon(Icons.task_alt, size: 18, color: Brand.green),
            SizedBox(width: 6),
            Expanded(child: Text('You confirmed there was no problem with this job.', style: TextStyle(fontWeight: FontWeight.w600))),
          ]),
        ],
        if (j.canReport) ...[
          const SizedBox(height: 12),
          if (j.status == 'rated' && (j.rating ?? 5) <= 2 && j.query == null)
            const Padding(padding: EdgeInsets.only(bottom: 8), child: Muted('Not happy with this job? Tell us what went wrong and our team will look into it.')),
          OutlinedButton.icon(
            onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => ReportProblemScreen(jobId: j.id))),
            icon: const Icon(Icons.report_problem_outlined),
            label: Text(j.query == null ? 'Report a problem' : 'Report another problem'),
          ),
        ],
        if (j.cover case final c?) ...[
          const SizedBox(height: 12),
          Row(children: [
            const Icon(Icons.shield_outlined, size: 18, color: Brand.green),
            const SizedBox(width: 6),
            Expanded(child: Muted('${c.name}: covered up to ${c.limitText} for ${c.days} days after the job.', size: 13)),
          ]),
        ],
        if (j.followUpOf != null) ...[
          const SizedBox(height: 8),
          Muted('Free follow-up for job #${j.followUpOf}.', size: 13),
        ],
        const SizedBox(height: 14),
        Muted(['#${j.id}', j.trade, j.area, if ((j.landmark ?? '').isNotEmpty) j.landmark!, if (j.note.isNotEmpty) '“${j.note}”'].join(' · '), size: 13),
      ]),
    );
  }

  List<Widget> _status(Job j) {
    final p = j.provider;
    final t = j.track;
    switch (j.status) {
      case 'offered':
        final left = j.offerExpires?.difference(DateTime.now());
        final s = context.read<AppState>();
        return [
          Muted('Asking ${p?.name ?? 'the nearest provider'}${j.distKm != null ? ' · ${j.distKm!.toStringAsFixed(1)} km away' : ''}'),
          Text(left != null ? 'Waiting · ${countdown(left)} left' : 'Waiting', style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800)),
          Muted('Providers are often busy on a job, so each one has up to ${s.offerMinutes} minutes to answer. '
              "If they don't, we ask the next-nearest ${s.service(j.trade)?.noun ?? 'provider'}."),
        ];
      case 'onway':
        return [
          Muted('${p?.name ?? 'Your provider'} is on the way'),
          Text(t?.etaMin != null ? '${t?.etaMin} min' : 'On the way', style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800)),
          if (t?.distKm != null) Muted('${t?.distKm?.toStringAsFixed(1)} km away'),
        ];
      case 'arrived':
        return [
          Muted(p?.name ?? ''),
          const Text('Has arrived', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800)),
          const Muted('Detected at your pin.'),
        ];
      case 'done':
        return [
          const Text('Job done', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800)),
          Muted('How did ${p?.firstName ?? 'they'} do?'),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: List.generate(5, (i) {
              final n = i + 1;
              return IconButton(
                iconSize: 40,
                tooltip: '$n stars',
                onPressed: () => setState(() => _stars = n),
                icon: Icon(n <= _stars ? Icons.star_rounded : Icons.star_outline_rounded, color: Brand.gold),
              );
            }),
          ),
          TextField(controller: _review, maxLength: 300, minLines: 2, maxLines: 4, decoration: const InputDecoration(hintText: 'Tell other customers what went well (optional)')),
          FilledButton(onPressed: _stars == 0 || _busy ? null : () => _rate(j), child: const Text('Submit rating')),
        ];
      case 'rated':
        return [
          const Text('Thank you', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800)),
          Muted('You rated this job ${j.rating ?? '-'} out of 5. Your review helps the next customer choose.'),
        ];
      case 'unmatched':
        return [
          const Text('No one free yet', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800)),
          Muted("We'll notify you when a ${context.read<AppState>().service(j.trade)?.noun ?? 'provider'} comes online nearby."),
        ];
      default:
        return [const Text('Cancelled', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800))];
    }
  }
}

class _Progress extends StatelessWidget {
  const _Progress({required this.step});
  final int step;

  @override
  Widget build(BuildContext context) => Row(
        children: List.generate(
          4,
          (i) => Expanded(
            child: Container(
              height: 5,
              margin: EdgeInsets.only(right: i < 3 ? 4 : 0),
              decoration: BoxDecoration(color: i <= step ? Brand.orange : const Color(0xFFE1E7ED), borderRadius: BorderRadius.circular(3)),
            ),
          ),
        ),
      );
}

/// A job booked for someone without a smartphone: who it is for, a call button, and the safety code
/// the booker passes on so the person knows the provider at the door.
class ForOtherCard extends StatelessWidget {
  const ForOtherCard({super.key, required this.job, required this.other, required this.onCall});
  final Job job;
  final OnBehalf other;
  final VoidCallback onCall;

  @override
  Widget build(BuildContext context) {
    final first = other.firstName;
    final provider = job.provider?.name;
    final ended = !['offered', 'unmatched', 'onway', 'arrived'].contains(job.status);
    final String tell;
    final texted = switch (other.sms) {
      'sent' => 'We texted $first ${provider ?? 'the provider'}\'s name, number and this code.',
      'sending' => 'We are texting $first ${provider ?? 'the provider'}\'s name, number and this code.',
      'failed' || 'off' => 'We could not text $first. Call them with the code.',
      _ => other.canText ? '' : 'Landlines cannot get texts. Call $first with the code.',
    };
    if (job.status == 'offered' || job.status == 'unmatched') {
      tell = other.canText
          ? 'When a provider accepts, we text $first their name and this code. They will say it at the door and call $first when close.'
          : 'Once a provider accepts, call $first and tell them this code. The provider will say it at the door and call $first when close.';
    } else if (job.status == 'onway') {
      tell = '${provider ?? 'The provider'} is on the way and will say ${other.code} at the door. Only open for the right code. $texted'.trim();
    } else if (job.status == 'arrived') {
      tell = '${provider ?? 'The provider'} is at $first\'s door and will say ${other.code}.';
    } else {
      tell = '';
    }
    return Outlined(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          const Icon(Icons.elderly_outlined, color: Brand.navy),
          const SizedBox(width: 8),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Booked for ${other.name ?? 'someone else'}', style: const TextStyle(fontWeight: FontWeight.w800)),
              Muted(other.phoneText, size: 13),
            ]),
          ),
        ]),
        if (!ended && other.code != null) ...[
          const SizedBox(height: 10),
          Row(children: [
            const Text('Safety code', style: TextStyle(color: Brand.mute, fontWeight: FontWeight.w700)),
            const SizedBox(width: 10),
            Text(other.code!, style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800, letterSpacing: 4, color: Brand.orange)),
          ]),
          const SizedBox(height: 4),
          Muted(tell, size: 13),
          if ((other.phone ?? '').isNotEmpty) ...[
            const SizedBox(height: 8),
            OutlinedButton.icon(onPressed: onCall, icon: const Icon(Icons.call), label: Text('Call $first')),
          ],
        ],
        if (ended) const Muted('You follow, rate and report this job here for them.', size: 13),
      ]),
    );
  }
}

