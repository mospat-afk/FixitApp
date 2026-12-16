import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:image_picker/image_picker.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';

import '../models.dart';
import '../state/app_state.dart';
import '../ui/ad_banner.dart';
import '../ui/map_view.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart';
import 'account.dart';
import 'job_screen.dart';
import 'profile_screen.dart';

class CustomerShell extends StatefulWidget {
  const CustomerShell({super.key});
  @override
  State<CustomerShell> createState() => _CustomerShellState();
}

class _CustomerShellState extends State<CustomerShell> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: IndexedStack(index: _tab, children: const [HomeTab(), JobsTab(), AccountTab()]),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() => _tab = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home), label: 'Home'),
          NavigationDestination(icon: Icon(Icons.work_outline), selectedIcon: Icon(Icons.work), label: 'Jobs'),
          NavigationDestination(icon: Icon(Icons.person_outline), selectedIcon: Icon(Icons.person), label: 'Account'),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------- home

class HomeTab extends StatefulWidget {
  const HomeTab({super.key});
  @override
  State<HomeTab> createState() => _HomeTabState();
}

class _HomeTabState extends State<HomeTab> {
  List<NearbyDot> _dots = [];
  String _loadedFor = '';

  Future<void> _load(String key) async {
    _loadedFor = key;
    try {
      final dots = await context.read<AppState>().nearby();
      if (mounted) setState(() => _dots = dots.where((d) => d.km <= 8).toList());
    } catch (_) {
      // the map still works without the dots
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final key = '${s.myLocation.latitude.toStringAsFixed(3)},${s.myLocation.longitude.toStringAsFixed(3)}';
    if (key != _loadedFor) WidgetsBinding.instance.addPostFrameCallback((_) => _load(key));
    final live = s.activeJobs;
    final circles = <CircleMarker>[];
    final catOf = {for (final sv in s.services) sv.name: sv.category};
    for (final d in _dots) {
      circles.addAll(fuzzyProvider(d.point, Brand.forCategory(catOf[d.trade])));
    }

    return RefreshIndicator(
      onRefresh: () async {
        await s.refreshJobs();
        await _load(key);
      },
      child: ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 24), children: [
        Text('Dumela, ${s.me?.firstName ?? 'there'}', style: const TextStyle(color: Brand.mute, fontSize: 15)),
        const SizedBox(height: 2),
        Row(children: [
          Icon(s.usingGps ? Icons.my_location : Icons.push_pin, size: 16, color: Brand.blue),
          const SizedBox(width: 6),
          Expanded(child: Text(s.usingGps ? 'Using your live location' : 'Using the pin you set', style: const TextStyle(fontWeight: FontWeight.w700))),
          if (!s.usingGps)
            TextButton(
              onPressed: () => attempt(context, () async {
                await s.useGpsAgain();
              }),
              child: const Text('Use GPS'),
            ),
        ]),
        const SizedBox(height: 8),
        FixMap(
          height: 210,
          frame: [s.myLocation],
          frameKey: key,
          circles: circles,
          markers: [meMarker(s.myLocation)],
          onTap: (p) => attempt(context, () => s.setPin(p)),
          caption: '${_dots.length} pros online within 8 km · shown to ±500 m',
        ),
        const SizedBox(height: 6),
        const Muted('Tap the map to move your pin.', size: 12.5),
        for (final j in live) ...[const SizedBox(height: 10), ActiveJobCard(job: j)],
        const SizedBox(height: 14),
        const AdBanner(),
        const SizedBox(height: 14),
        const Text('What do you need?', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
        for (final cat in s.categories) ...[
          SectionTitle(cat, top: 14),
          GridView.count(
            crossAxisCount: 3,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 8,
            crossAxisSpacing: 8,
            childAspectRatio: 1.05,
            children: [for (final sv in s.services.where((x) => x.category == cat)) ServiceTile(service: sv)],
          ),
        ],
      ]),
    );
  }
}

class ServiceTile extends StatelessWidget {
  const ServiceTile({super.key, required this.service});
  final Service service;

  @override
  Widget build(BuildContext context) {
    final c = Brand.forCategory(service.category);
    return Material(
      color: c.withValues(alpha: 0.08),
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => RequestScreen(service: service))),
        child: Padding(
          padding: const EdgeInsets.all(6),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            Icon(iconFor(service.name), color: c, size: 28),
            const SizedBox(height: 6),
            Text(service.name, textAlign: TextAlign.center, maxLines: 2, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, height: 1.15)),
          ]),
        ),
      ),
    );
  }
}

class ActiveJobCard extends StatelessWidget {
  const ActiveJobCard({super.key, required this.job});
  final Job job;

  @override
  Widget build(BuildContext context) {
    final p = job.provider;
    return Outlined(
      onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => JobScreen(jobId: job.id))),
      child: Row(children: [
        Icon(iconFor(job.trade), color: Brand.orange),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Flexible(child: Text(job.trade, style: const TextStyle(fontWeight: FontWeight.w800))),
              const SizedBox(width: 8),
              StatusChip(job),
            ]),
            const SizedBox(height: 2),
            Muted([
              if (job.forOther?.name != null) 'for ${job.forOther!.firstName}',
              if (p != null) p.name,
              job.area,
              if (job.status == 'onway' && job.track?.etaMin != null) '${job.track!.etaMin} min away',
            ].join(' · '), size: 13),
          ]),
        ),
        const Icon(Icons.chevron_right),
      ]),
    );
  }
}

// ---------------------------------------------------------------- request

class RequestScreen extends StatefulWidget {
  const RequestScreen({super.key, required this.service});
  final Service service;
  @override
  State<RequestScreen> createState() => _RequestScreenState();
}

class _RequestScreenState extends State<RequestScreen> {
  final _landmark = TextEditingController();
  final _note = TextEditingController();
  String _urgency = 'Now';
  Uint8List? _photoBytes;
  String? _photo; // data URL sent with the request
  bool _protect = true; // FixIt Protect, on unless the customer turns it off

  // Booking for someone without a smartphone: their name, a number that takes calls, and their address.
  bool _forOther = false;
  final _otherName = TextEditingController();
  final _otherPhone = TextEditingController();
  bool _otherAgreed = false;
  LatLng? _place;
  String? _otherError;

  Future<void> _pickPhoto(ImageSource source) async {
    try {
      final f = await ImagePicker().pickImage(source: source, maxWidth: 1024, maxHeight: 1024, imageQuality: 60);
      if (f == null) return;
      final bytes = await f.readAsBytes();
      if (bytes.length > 650000) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('That photo is too large. Try another one.')));
        return;
      }
      final mime = (f.mimeType ?? '').contains('png') ? 'image/png' : 'image/jpeg';
      setState(() {
        _photoBytes = bytes;
        _photo = 'data:$mime;base64,${base64Encode(bytes)}';
      });
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Could not open the camera or gallery.')));
    }
  }

  static const _hints = {
    'Home repairs': 'e.g. Geyser leaking in the bathroom',
    'Cleaning and garden': 'e.g. 3-bedroom house, deep clean',
    'Appliances and cars': 'e.g. Fridge not cooling since yesterday',
    'Beauty and grooming': 'e.g. Braids for 2 people, at home',
  };

  @override
  void dispose() {
    _landmark.dispose();
    _note.dispose();
    _otherName.dispose();
    _otherPhone.dispose();
    super.dispose();
  }

  /// Checks the other person's details; returns null and shows why when something is missing.
  Map<String, Object?>? _otherDetails() {
    final name = _otherName.text.trim();
    final digits = _otherPhone.text.replaceAll(RegExp(r'\D'), '');
    final local = digits.startsWith('267') && digits.length > 8 ? digits.substring(3) : digits;
    String? why;
    if (name.length < 2) {
      why = 'Enter the name of the person you are booking for.';
    } else if (!RegExp(r'^(7\d{7}|[2-6]\d{6})$').hasMatch(local)) {
      why = 'Enter their phone number: 8 digits for a mobile, or 7 for a landline.';
    } else if (_place == null) {
      why = 'Tap the map where the job is: their home or where they will be.';
    } else if (!_otherAgreed) {
      why = 'Confirm they agreed to a call and a text about this job.';
    }
    setState(() => _otherError = why);
    return why == null ? {'name': name, 'phone': local, 'consent': true} : null;
  }

  void _find() {
    final sv = widget.service;
    Map<String, Object?>? other;
    if (_forOther) {
      other = _otherDetails();
      if (other == null) return;
    }
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => ResultsScreen(
        service: sv,
        landmark: _landmark.text.trim(),
        urgency: _urgency,
        note: _note.text.trim(),
        photo: _photo,
        protect: _protect,
        at: _forOther ? _place : null,
        forOther: other,
      ),
    ));
  }

  Widget _whoFor(AppState s) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const Text('Who is it for?', style: TextStyle(fontWeight: FontWeight.w700)),
        const SizedBox(height: 6),
        SegmentedButton<bool>(
          segments: const [
            ButtonSegment(value: false, label: Text('Me'), icon: Icon(Icons.person_outline)),
            ButtonSegment(value: true, label: Text('Someone else'), icon: Icon(Icons.elderly_outlined)),
          ],
          selected: {_forOther},
          showSelectedIcon: false,
          onSelectionChanged: (v) => setState(() {
            _forOther = v.first;
            _otherError = null;
          }),
        ),
        if (_forOther) ...[
          const SizedBox(height: 8),
          const Muted('For someone without a smartphone, like a parent or neighbour. You follow the job here. When a provider accepts, '
              'we text them the provider\'s name and a safety code (mobiles only), and the provider calls them.', size: 13),
          const SizedBox(height: 10),
          TextField(
            controller: _otherName,
            maxLength: 60,
            onChanged: (_) => setState(() {}),
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(labelText: 'Their name', hintText: 'e.g. Mma Dineo Kgari'),
          ),
          TextField(
            controller: _otherPhone,
            keyboardType: TextInputType.phone,
            maxLength: 12,
            decoration: const InputDecoration(
              labelText: 'Their phone number',
              prefixText: '+267 ',
              helperText: 'Any phone that takes calls: a basic mobile or a landline',
              helperMaxLines: 2,
              counterText: '',
            ),
          ),
          CheckboxListTile(
            value: _otherAgreed,
            onChanged: (v) => setState(() => _otherAgreed = v ?? false),
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            title: const Text('They agreed to a call and a text about this job', style: TextStyle(fontSize: 14)),
          ),
        ],
        const SizedBox(height: 12),
      ]);

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final sv = widget.service;
    final beauty = sv.category == 'Beauty and grooming';
    return Scaffold(
      appBar: AppBar(title: Text(sv.name)),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 24), children: [
        _whoFor(s),
        if (_forOther)
          FixMap(
            height: 200,
            frame: [_place ?? s.myLocation],
            frameKey: 'other',
            markers: [if (_place != null) pinMarker(_place!) else meMarker(s.myLocation)],
            onTap: (p) => setState(() {
              _place = p;
              if (_otherError != null && _otherError!.startsWith('Tap the map')) _otherError = null;
            }),
            caption: _place == null ? 'Where is the job? Move the map and tap their home' : 'Their address · tap the map to move the pin',
          )
        else
          FixMap(
            height: 160,
            frame: [s.myLocation],
            frameKey: '${s.myLocation.latitude},${s.myLocation.longitude}',
            markers: [pinMarker(s.myLocation)],
            onTap: (p) => attempt(context, () => s.setPin(p)),
            caption: 'Your pin · tap the map to adjust',
          ),
        const SizedBox(height: 16),
        TextField(controller: _landmark, maxLength: 120, decoration: const InputDecoration(labelText: 'Landmark for the provider', hintText: 'e.g. Plot 1234, blue gate')),
        const SizedBox(height: 6),
        const Text('When', style: TextStyle(fontWeight: FontWeight.w700)),
        const SizedBox(height: 6),
        SegmentedButton<String>(
          segments: const [
            ButtonSegment(value: 'Now', label: Text('Now')),
            ButtonSegment(value: 'Today', label: Text('Today')),
            ButtonSegment(value: 'This week', label: Text('This week')),
          ],
          selected: {_urgency},
          showSelectedIcon: false,
          onSelectionChanged: (v) => setState(() => _urgency = v.first),
        ),
        const SizedBox(height: 16),
        TextField(
          controller: _note,
          maxLength: 280,
          minLines: 3,
          maxLines: 5,
          decoration: InputDecoration(labelText: beauty ? 'What would you like?' : 'Describe the job', hintText: _hints[sv.category]),
        ),
        const SizedBox(height: 4),
        Row(children: [
          if (_photoBytes != null) ...[
            ClipRRect(borderRadius: BorderRadius.circular(10), child: Image.memory(_photoBytes!, width: 64, height: 64, fit: BoxFit.cover)),
            const SizedBox(width: 10),
            TextButton(onPressed: () => setState(() => _photoBytes = _photo = null), child: const Text('Remove photo')),
          ] else ...[
            Expanded(child: OutlinedButton.icon(onPressed: () => _pickPhoto(ImageSource.camera), icon: const Icon(Icons.photo_camera_outlined), label: const Text('Take photo'))),
            const SizedBox(width: 8),
            Expanded(child: OutlinedButton.icon(onPressed: () => _pickPhoto(ImageSource.gallery), icon: const Icon(Icons.photo_outlined), label: const Text('Gallery'))),
          ],
        ]),
        const SizedBox(height: 8),
        Muted(_forOther
            ? 'Their pin, name, number, landmark and photo go only to the provider who accepts.'
            : 'Your exact pin, landmark and photo go only to the provider who accepts.', size: 13),
        if (context.read<AppState>().cover case final cover?) ...[
          const SizedBox(height: 14),
          ProtectCard(cover: cover, value: _protect, onChanged: (v) => setState(() => _protect = v)),
        ],
        if (_otherError != null) ...[
          const SizedBox(height: 10),
          Text(_otherError!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
        ],
        const SizedBox(height: 16),
        FilledButton(
          onPressed: _find,
          child: Text(_forOther && _otherName.text.trim().isNotEmpty
              ? 'Find ${sv.plural} near ${shortName(_otherName.text)}'
              : 'Find nearest ${sv.plural}'),
        ),
      ]),
    );
  }
}

// ---------------------------------------------------------------- results

class ResultsScreen extends StatefulWidget {
  const ResultsScreen({
    super.key,
    required this.service,
    required this.landmark,
    required this.urgency,
    required this.note,
    this.photo,
    this.protect = true,
    this.at,
    this.forOther,
  });
  final Service service;

  /// Set when booking for someone else: the job's pin and their {name, phone, consent}.
  final LatLng? at;
  final Map<String, Object?>? forOther;
  final bool protect;
  final String landmark, urgency, note;
  final String? photo;
  @override
  State<ResultsScreen> createState() => _ResultsScreenState();
}

class _ResultsScreenState extends State<ResultsScreen> {
  String _sort = 'near';
  late Future<List<MatchItem>> _future;
  bool _booking = false;

  @override
  void initState() {
    super.initState();
    _future = context.read<AppState>().match(widget.service.name, _sort, at: widget.at);
  }

  void _resort(String sort) {
    setState(() {
      _sort = sort;
      _future = context.read<AppState>().match(widget.service.name, sort, at: widget.at);
    });
  }

  Future<void> _book(String? providerId) async {
    if (_booking) return;
    setState(() => _booking = true);
    final s = context.read<AppState>();
    Job? job;
    await attempt(context, () async {
      job = await s.book(trade: widget.service.name, providerId: providerId, landmark: widget.landmark, urgency: widget.urgency, note: widget.note, photo: widget.photo, protect: widget.protect, at: widget.at, forOther: widget.forOther);
    });
    if (!mounted) return;
    setState(() => _booking = false);
    if (job != null) {
      Navigator.of(context).popUntil((r) => r.isFirst);
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => JobScreen(jobId: job!.id)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final sv = widget.service;
    final color = Brand.forCategory(sv.category);
    final title = sv.plural[0].toUpperCase() + sv.plural.substring(1);
    return Scaffold(
      appBar: AppBar(title: Text(widget.forOther == null ? '$title near you' : '$title near ${shortName('${widget.forOther!['name']}')}')),
      body: FutureBuilder<List<MatchItem>>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
          if (snap.hasError) {
            return Center(child: Padding(padding: const EdgeInsets.all(24), child: Muted('${snap.error}', align: TextAlign.center)));
          }
          final list = snap.data ?? [];
          if (list.isEmpty) {
            return ListView(padding: const EdgeInsets.all(16), children: [
              Panel(child: Text('Every ${sv.noun} within 15 km is busy or offline right now. Post your request and we will notify you when one comes online.')),
              const SizedBox(height: 14),
              FilledButton(onPressed: _booking ? null : () => _book(null), child: const Text('Post request')),
            ]);
          }
          return ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 24), children: [
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'near', label: Text('Nearest')),
                ButtonSegment(value: 'top', label: Text('Top rated')),
                ButtonSegment(value: 'price', label: Text('Lowest price')),
              ],
              selected: {_sort},
              showSelectedIcon: false,
              onSelectionChanged: (v) => _resort(v.first),
            ),
            const SizedBox(height: 12),
            for (final item in list) ...[
              ProviderCard(
                item: item,
                color: color,
                onProfile: () => Navigator.of(context).push(MaterialPageRoute(
                  builder: (_) => ProfileScreen(providerId: item.id, at: widget.at, onBook: () => _book(item.id)),
                )),
                onBook: _booking ? () {} : () => _book(item.id),
              ),
              const SizedBox(height: 10),
            ],
            const SizedBox(height: 4),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: Brand.navy),
              onPressed: _booking ? null : () => _book(null),
              child: Text('Just send the nearest (${list.map((e) => e.eta).reduce((a, b) => a < b ? a : b)} min away)'),
            ),
          ]);
        },
      ),
    );
  }
}

/// FixIt Protect on the booking form: what it covers, the limit and the fee, with a switch.
class ProtectCard extends StatelessWidget {
  const ProtectCard({super.key, required this.cover, required this.value, required this.onChanged});
  final Cover cover;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => Outlined(
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Padding(padding: EdgeInsets.only(top: 2), child: Icon(Icons.shield_outlined, color: Brand.green)),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${cover.name} · ${cover.feeText}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
              const SizedBox(height: 2),
              Muted('Covers damage to your property during the job, and work that fails within ${cover.days} days, '
                  'up to ${cover.limitText}. Report a problem from the job and our team handles it.', size: 13),
            ]),
          ),
          Switch(value: value, onChanged: onChanged),
        ]),
      );
}
