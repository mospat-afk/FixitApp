import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config.dart';
import '../models.dart';
import '../services/location_service.dart';
import '../state/app_state.dart';
import '../ui/ad_banner.dart';
import '../ui/map_view.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart';
import 'account.dart';
import 'provider_apply.dart';
import 'auth.dart';

class ProviderShell extends StatefulWidget {
  const ProviderShell({super.key});
  @override
  State<ProviderShell> createState() => _ProviderShellState();
}

class _ProviderShellState extends State<ProviderShell> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: IndexedStack(index: _tab, children: [
          const WorkTab(),
          JobsTab(onOpen: (c, j) => setState(() => _tab = 0)),
          const ProviderProfileTab(),
        ]),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() => _tab = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.radar_outlined), selectedIcon: Icon(Icons.radar), label: 'Work'),
          NavigationDestination(icon: Icon(Icons.work_outline), selectedIcon: Icon(Icons.work), label: 'Jobs'),
          NavigationDestination(icon: Icon(Icons.badge_outlined), selectedIcon: Icon(Icons.badge), label: 'Profile'),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------- work tab

class WorkTab extends StatelessWidget {
  const WorkTab({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final p = s.me!.provider!;
    if (!p.verified) return _Pending(p: p);
    Job? trip;
    Job? offer;
    Job? waitingRating;
    for (final j in s.activeJobs) {
      if (j.isLive) trip ??= j;
      if (j.status == 'offered') offer ??= j;
      if (j.status == 'done') waitingRating ??= j;
    }
    if (trip != null) return TripView(job: trip);
    return Stack(children: [
      _Home(p: p, waitingRating: waitingRating),
      if (offer != null) Align(alignment: Alignment.bottomCenter, child: OfferSheet(key: ValueKey(offer.id), job: offer)),
    ]);
  }
}

class _Pending extends StatelessWidget {
  const _Pending({required this.p});
  final ProviderMe p;

  @override
  Widget build(BuildContext context) {
    final app = p.application;
    final first = p.name.split(' ').first;
    if (app.rejected) {
      return ListView(padding: const EdgeInsets.all(24), children: [
        const Logo(size: 18),
        const SizedBox(height: 32),
        const Icon(Icons.report_gmailerrorred_outlined, size: 56, color: Brand.red),
        const SizedBox(height: 16),
        const Text('Your application was not approved', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800)),
        const SizedBox(height: 12),
        Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Reason from our team', style: TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          Text(app.rejectReason ?? 'We could not verify your details.', style: const TextStyle(fontSize: 16, height: 1.4)),
        ])),
        const SizedBox(height: 16),
        Muted('$first, you can fix this and apply again. Your documents from the last application were deleted.'),
        const SizedBox(height: 20),
        FilledButton(
          onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ProviderApplicationScreen())),
          child: const Text('Apply again'),
        ),
        const SizedBox(height: 8),
        TextButton(onPressed: context.read<AppState>().logout, child: const Text('Log out')),
      ]);
    }
    final steps = app.steps.isNotEmpty
        ? app.steps
        : const [(label: 'Application received', done: true), (label: 'Documents checked', done: false), (label: 'Met in person', done: false), (label: 'Verified', done: false)];
    final current = steps.indexWhere((x) => !x.done);
    return ListView(padding: const EdgeInsets.all(24), children: [
      const Logo(size: 18),
      const SizedBox(height: 32),
      const Icon(Icons.verified_user_outlined, size: 56, color: Brand.orange),
      const SizedBox(height: 16),
      Text('Thanks, $first', style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800)),
      const SizedBox(height: 10),
      Text(
        'Your application for ${p.trade} work is in. Our team checks your Omang'
        '${AppConfig.licensedTrades.contains(p.trade) ? ' and trade licence' : ''}, then calls you to meet in person. '
        'You can go online and get jobs once you are verified.',
        style: const TextStyle(fontSize: 16, height: 1.45),
      ),
      const SectionTitle('Your application'),
      for (var i = 0; i < steps.length; i++)
        _TrackerRow(label: steps[i].label, done: steps[i].done, current: i == current, last: i == steps.length - 1),
      const SizedBox(height: 12),
      const Muted('We will notify you at each step. Meanwhile, complete your profile in the Profile tab: customers read it before they book.'),
    ]);
  }
}

class _TrackerRow extends StatelessWidget {
  const _TrackerRow({required this.label, required this.done, required this.current, required this.last});
  final String label;
  final bool done, current, last;

  @override
  Widget build(BuildContext context) {
    final color = done ? Brand.green : current ? Brand.orange : const Color(0xFFC5CED7);
    return Semantics(
      label: '$label: ${done ? 'done' : current ? 'in progress' : 'to do'}',
      excludeSemantics: true,
      child: IntrinsicHeight(
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Column(children: [
            Icon(done ? Icons.check_circle : current ? Icons.radio_button_checked : Icons.radio_button_unchecked, color: color, size: 24),
            if (!last) Expanded(child: Container(width: 2, color: done ? Brand.green : const Color(0xFFE1E7ED))),
          ]),
          const SizedBox(width: 12),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(top: 2, bottom: 18),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(label, style: TextStyle(fontWeight: done || current ? FontWeight.w700 : FontWeight.w500, color: done || current ? Brand.navy : Brand.mute)),
                if (current) const Text('In progress', style: TextStyle(color: Brand.orange, fontSize: 13)),
              ]),
            ),
          ),
        ]),
      ),
    );
  }
}

class _Home extends StatelessWidget {
  const _Home({required this.p, this.waitingRating});
  final ProviderMe p;
  final Job? waitingRating;

  Future<void> _toggle(BuildContext context, bool on) async {
    final s = context.read<AppState>();
    LocationAccess? r;
    final ok = await attempt(context, () async => r = await s.setOnline(on));
    if (ok && r != null && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: const Text('FixIt needs your location to send you nearby jobs.'),
        action: SnackBarAction(label: 'Settings', onPressed: s.location.openSettings),
      ));
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final color = Brand.forCategory(s.service(p.trade)?.category);
    return ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 220), children: [
      const Logo(size: 16),
      const SizedBox(height: 14),
      Outlined(
        child: Row(children: [
          Avatar(name: p.name, color: color),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(p.name, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
              Text(p.trade, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Brand.mute, fontSize: 13)),
              const SizedBox(height: 2),
              Pill(p.online ? 'Online' : 'Offline', color: p.online ? Brand.green : Brand.mute),
            ]),
          ),
          Switch(value: p.online, onChanged: (v) => _toggle(context, v)),
        ]),
      ),
      const SizedBox(height: 12),
      Opacity(
        opacity: p.online ? 1 : 0.5,
        child: FixMap(
          height: 250,
          frame: [s.myLocation],
          frameKey: '${p.online}${s.hasLocation}',
          markers: [meMarker(s.myLocation)],
          caption: p.online ? 'Waiting for nearby jobs' : 'Location sharing is off',
        ),
      ),
      if (waitingRating != null) ...[
        const SizedBox(height: 12),
        Panel(child: Text('Job #${waitingRating!.id} is done. Live location sharing has stopped; waiting for ${waitingRating!.customerName ?? 'the customer'} to rate you.')),
        if (waitingRating!.customerRating == null) ...[const SizedBox(height: 8), RateCustomer(job: waitingRating!)],
      ],
      const SizedBox(height: 12),
      Row(children: [
        Expanded(child: _Stat(p.ratingCount == 0 ? 'New' : '${p.rating.toStringAsFixed(1)}★', '${p.ratingCount} ratings')),
        const SizedBox(width: 8),
        Expanded(child: _Stat(priceLabel(p.fee, p.price), 'your price')),
      ]),
      const SizedBox(height: 14),
      AdBanner(trade: p.trade),
      const SizedBox(height: 12),
      const Muted(
        "While you're online, FixIt sees your location so it can send you the nearest jobs. Customers see only a rough area until you accept. Going offline stops sharing.",
        size: 13,
      ),
    ]);
  }
}

class _Stat extends StatelessWidget {
  const _Stat(this.value, this.label);
  final String value, label;

  @override
  Widget build(BuildContext context) => Panel(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(value, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
          Muted(label, size: 12.5),
        ]),
      );
}

/// An incoming request: area and distance only, with 5 minutes to answer (the server's OFFER_MINUTES).
class OfferSheet extends StatefulWidget {
  const OfferSheet({super.key, required this.job});
  final Job job;
  @override
  State<OfferSheet> createState() => _OfferSheetState();
}

class _OfferSheetState extends State<OfferSheet> {
  Timer? _t;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _t = Timer.periodic(const Duration(milliseconds: 500), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  Future<void> _answer(bool yes) async {
    setState(() => _busy = true);
    final s = context.read<AppState>();
    await attempt(context, () => yes ? s.accept(widget.job.id) : s.decline(widget.job.id));
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final j = widget.job;
    final total = Duration(minutes: context.read<AppState>().offerMinutes).inMilliseconds;
    final leftMs = j.offerExpires == null ? 0 : j.offerExpires!.difference(DateTime.now()).inMilliseconds.clamp(0, total);
    return Material(
      elevation: 16,
      color: Colors.white,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 14),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              const Pill('New request', color: Brand.orange),
              const Spacer(),
              Text('${countdown(Duration(milliseconds: leftMs))} to answer', style: const TextStyle(fontWeight: FontWeight.w700)),
            ]),
            const SizedBox(height: 8),
            Text('${j.trade} · ${j.distKm?.toStringAsFixed(1) ?? '?'} km', style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
            Muted('${j.area} · ${j.urgency}${j.etaMin != null ? ' · about ${j.etaMin} min drive' : ''}'),
            if (j.note.isNotEmpty) ...[const SizedBox(height: 4), Text('“${j.note}”', style: const TextStyle(fontStyle: FontStyle.italic))],
            if (j.forOther != null) ...[
              const SizedBox(height: 6),
              const Row(children: [
                Icon(Icons.elderly_outlined, size: 18, color: Brand.navy),
                SizedBox(width: 6),
                Expanded(child: Text('Booked for someone without the app: you call them', style: TextStyle(fontWeight: FontWeight.w700, color: Brand.navy))),
              ]),
            ],
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(value: leftMs / total, minHeight: 6, color: Brand.orange, backgroundColor: const Color(0xFFEEF2F5)),
            ),
            const SizedBox(height: 6),
            const Muted('Exact address shown after you accept.', size: 12.5),
            const SizedBox(height: 12),
            Row(children: [
              Expanded(child: OutlinedButton(onPressed: _busy ? null : () => _answer(false), child: const Text('Decline'))),
              const SizedBox(width: 10),
              Expanded(child: FilledButton(style: FilledButton.styleFrom(backgroundColor: Brand.green), onPressed: _busy ? null : () => _answer(true), child: const Text('Accept'))),
            ]),
          ]),
        ),
      ),
    );
  }
}

/// After accepting: the customer's exact pin, navigation, and arrival.
class TripView extends StatefulWidget {
  const TripView({super.key, required this.job});
  final Job job;
  @override
  State<TripView> createState() => _TripViewState();
}

class _TripViewState extends State<TripView> {
  bool _busy = false;

  Future<void> _act(Future<void> Function() f) async {
    setState(() => _busy = true);
    await attempt(context, f);
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _navigate(LatLng to) async {
    final uri = Uri.parse('https://www.google.com/maps/dir/?api=1&destination=${to.latitude},${to.longitude}&travelmode=driving');
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final j = widget.job;
    final dest = j.track?.customer ?? j.loc;
    final me = s.myLocation;
    final km = dest == null ? null : const Distance().as(LengthUnit.Meter, me, dest) / 1000;
    final eta = km == null ? null : (km * 1.3 / 28 * 60).ceil().clamp(1, 999);
    return ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 24), children: [
      FixMap(
        height: 300,
        frame: [me, if (dest != null) dest],
        frameKey: '${j.id}${j.status}',
        markers: [if (dest != null) pinMarker(dest), meMarker(me)],
        lines: [if (dest != null) guideLine(me, dest)],
        caption: "Customer's exact pin, shared after you accepted",
      ),
      const SizedBox(height: 10),
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(color: const Color(0xFFE8F0FE), borderRadius: BorderRadius.circular(12)),
        child: Row(children: [
          const Icon(Icons.share_location, color: Color(0xFF174EA6), size: 18),
          const SizedBox(width: 8),
          Expanded(child: Text('Sharing live location with ${j.customerName ?? 'the customer'} for this trip', style: const TextStyle(color: Color(0xFF174EA6), fontWeight: FontWeight.w600, fontSize: 13))),
        ]),
      ),
      const SizedBox(height: 12),
      Muted('${j.trade} · #${j.id}'),
      Text(
        j.status == 'arrived' ? 'You have arrived' : (km == null ? 'On the way' : '$eta min · ${km.toStringAsFixed(1)} km'),
        style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800),
      ),
      Muted([j.area, if ((j.track?.landmark ?? j.landmark ?? '').isNotEmpty) (j.track?.landmark ?? j.landmark)!].join(' · ')),
      if (j.note.isNotEmpty) ...[const SizedBox(height: 4), Text('“${j.note}”', style: const TextStyle(fontStyle: FontStyle.italic))],
      if (j.hasPhoto) ...[const SizedBox(height: 10), JobPhoto(jobId: j.id)],
      if (j.forOther case final o? when o.name != null) ...[
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: const Color(0xFFFFF3E8), borderRadius: BorderRadius.circular(12)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('For ${o.name} · no smartphone', style: const TextStyle(fontWeight: FontWeight.w800)),
            const SizedBox(height: 2),
            Text('${j.customerName ?? 'The customer'} booked for them. Call ${o.firstName} on ${o.phoneText} when you are close.', style: const TextStyle(fontSize: 13.5)),
            const SizedBox(height: 8),
            Row(children: [
              const Text('At the door, say', style: TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(width: 10),
              Text(o.code ?? '', style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800, letterSpacing: 4, color: Brand.orange)),
            ]),
            const Muted('They got this code by text or from the person who booked, so they know you are the right provider.', size: 12.5),
          ]),
        ),
      ],
      const SizedBox(height: 14),
      Row(children: [
        if (dest != null)
          Expanded(child: OutlinedButton.icon(onPressed: () => _navigate(dest), icon: const Icon(Icons.navigation), label: const Text('Navigate'))),
        if (j.forOther?.phone case final ph?) ...[
          const SizedBox(width: 8),
          Expanded(child: FilledButton.icon(style: FilledButton.styleFrom(backgroundColor: Brand.navy), onPressed: () => launchUrl(Uri(scheme: 'tel', path: ph)), icon: const Icon(Icons.call), label: const Text('Call'))),
        ] else if (j.customerPhone != null) ...[
          if (dest != null) const SizedBox(width: 8),
          Expanded(child: OutlinedButton.icon(onPressed: () => launchUrl(Uri(scheme: 'tel', path: j.customerPhone)), icon: const Icon(Icons.call), label: const Text('Call'))),
        ],
      ]),
      if (j.forOther?.phone != null && j.customerPhone != null)
        TextButton.icon(
          onPressed: () => launchUrl(Uri(scheme: 'tel', path: j.customerPhone)),
          icon: const Icon(Icons.call_outlined, size: 18),
          label: Text('Call ${j.customerName ?? 'the customer'}, who booked'),
        ),
      const SizedBox(height: 10),
      if (j.status == 'onway')
        FilledButton(style: FilledButton.styleFrom(backgroundColor: Brand.navy), onPressed: _busy ? null : () => _act(() => s.arrived(j.id)), child: const Text("I've arrived"))
      else
        FilledButton(style: FilledButton.styleFrom(backgroundColor: Brand.green), onPressed: _busy ? null : () => _act(() => s.done(j.id)), child: const Text('Job done')),
      const SizedBox(height: 8),
      const Muted('Arrival is also detected automatically within 80 m of the pin.', size: 12.5),
    ]);
  }
}

/// The customer's problem photo, shown to the provider only after accepting.
class JobPhoto extends StatefulWidget {
  const JobPhoto({super.key, required this.jobId});
  final int jobId;
  @override
  State<JobPhoto> createState() => _JobPhotoState();
}

class _JobPhotoState extends State<JobPhoto> {
  late final Future<String?> _photo = context.read<AppState>().jobPhoto(widget.jobId);

  @override
  Widget build(BuildContext context) => FutureBuilder<String?>(
        future: _photo,
        builder: (context, snap) {
          final d = snap.data;
          if (d == null) return const SizedBox.shrink();
          final bytes = base64Decode(d.substring(d.indexOf(',') + 1));
          return ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Image.memory(bytes, height: 180, width: double.infinity, fit: BoxFit.cover, semanticLabel: 'Photo of the problem'),
          );
        },
      );
}

/// Ratings both ways: the provider rates the customer once, after the job is done.
class RateCustomer extends StatefulWidget {
  const RateCustomer({super.key, required this.job});
  final Job job;
  @override
  State<RateCustomer> createState() => _RateCustomerState();
}

class _RateCustomerState extends State<RateCustomer> {
  bool _busy = false;

  @override
  Widget build(BuildContext context) {
    final j = widget.job;
    return Outlined(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('How was ${j.customerName ?? 'the customer'}?', style: const TextStyle(fontWeight: FontWeight.w800)),
        const Muted('Only the FixIt team sees this. Three low ratings lead to a review.', size: 12.5),
        Row(children: [
          for (var n = 1; n <= 5; n++)
            IconButton(
              tooltip: '$n stars',
              icon: const Icon(Icons.star_rounded, color: Color(0xFFE0A100), size: 30),
              onPressed: _busy
                  ? null
                  : () async {
                      setState(() => _busy = true);
                      final ok = await attempt(context, () => context.read<AppState>().rateCustomer(j.id, n));
                      if (!context.mounted) return;
                      setState(() => _busy = false);
                      if (ok) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Thanks. You rated the customer $n out of 5.')));
                    },
            ),
        ]),
      ]),
    );
  }
}

// ---------------------------------------------------------------- profile tab

class ProviderProfileTab extends StatefulWidget {
  const ProviderProfileTab({super.key});
  @override
  State<ProviderProfileTab> createState() => _ProviderProfileTabState();
}

class _ProviderProfileTabState extends State<ProviderProfileTab> {
  late final TextEditingController _bio, _fee, _years, _langs;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    final p = context.read<AppState>().me!.provider!;
    _bio = TextEditingController(text: p.bio);
    _fee = TextEditingController(text: p.fee?.toString() ?? '');
    _years = TextEditingController(text: p.years == 0 ? '' : '${p.years}');
    _langs = TextEditingController(text: p.languages.join(', '));
  }

  @override
  void dispose() {
    _bio.dispose();
    _fee.dispose();
    _years.dispose();
    _langs.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() => _busy = true);
    final ok = await attempt(
      context,
      () => context.read<AppState>().updateProfile(
            bio: _bio.text.trim(),
            fee: int.tryParse(_fee.text.trim()),
            years: int.tryParse(_years.text.trim()),
            languages: _langs.text.split(',').map((e) => e.trim()).where((e) => e.isNotEmpty).toList(),
          ),
    );
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Profile saved')));
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final p = s.me!.provider!;
    return ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 24), children: [
      const Text('Your profile', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800)),
      const Muted('Customers see this before they book you.'),
      const SizedBox(height: 12),
      Wrap(spacing: 6, runSpacing: 6, children: [
        for (final c in p.checks) Pill(c, icon: Icons.check),
        if (!p.verified) const Pill('Waiting for verification', color: Color(0xFF8A5300)),
      ]),
      const SizedBox(height: 8),
      AccountRow(label: 'Trade', value: p.trade),
      AccountRow(label: 'Mobile', value: '+267 ${s.me!.localPhone}'),
      const SizedBox(height: 8),
      TextField(controller: _bio, maxLength: 300, minLines: 3, maxLines: 5, decoration: const InputDecoration(labelText: 'About you')),
      const SizedBox(height: 6),
      Row(children: [
        Expanded(child: TextField(controller: _fee, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Price', prefixText: 'P '))),
        const SizedBox(width: 10),
        Expanded(child: TextField(controller: _years, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Years of experience'))),
      ]),
      const SizedBox(height: 14),
      TextField(controller: _langs, decoration: const InputDecoration(labelText: 'Languages', hintText: 'English, Setswana')),
      const SizedBox(height: 14),
      FilledButton(onPressed: _busy ? null : _save, child: const Text('Save profile')),
      const SectionTitle('Your data'),
      OutlinedButton(onPressed: () => showMyData(context), child: const Text('Download my data')),
      const SizedBox(height: 10),
      OutlinedButton(
        style: OutlinedButton.styleFrom(foregroundColor: Brand.red, side: const BorderSide(color: Brand.red)),
        onPressed: () => confirmDelete(context),
        child: const Text('Delete my account'),
      ),
      const SizedBox(height: 10),
      TextButton(onPressed: s.logout, child: const Text('Log out')),
    ]);
  }
}
