import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';

import '../config.dart';
import '../models.dart';
import '../services/location_service.dart';
import '../state/app_state.dart';
import '../ui/map_view.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart';

/// A photo picked for the application, kept as bytes for the preview and as a data URL for the server.
class PickedPhoto {
  PickedPhoto(this.bytes, this.dataUrl);
  final Uint8List bytes;
  final String dataUrl;
}

const _languages = ['English', 'Setswana', 'Kalanga', 'Sekgalagadi', 'Afrikaans', 'Shona', 'Ndebele'];

/// Provider registration in 3 steps: about you, your work, check and send.
/// Opened from "Join as a service provider" on the login screen ([fromLogin]), from the customer
/// Account tab, or from "Apply again" after an application was declined.
class ProviderApplicationScreen extends StatefulWidget {
  const ProviderApplicationScreen({super.key, this.fromLogin = false});
  final bool fromLogin;

  @override
  State<ProviderApplicationScreen> createState() => _ProviderApplicationScreenState();
}

class _ProviderApplicationScreenState extends State<ProviderApplicationScreen> {
  static const _titles = ['About you', 'Your trade', 'Check and send'];
  final _forms = [GlobalKey<FormState>(), GlobalKey<FormState>()];
  final _scroll = ScrollController();
  late final TextEditingController _name, _licence, _fee, _bio;
  final _id = TextEditingController();
  int _step = 0;
  /// Every trade the provider offers, in the order chosen: the first is their main trade.
  final List<String> _trades = [];
  static const _maxTrades = 5;
  int _years = 0;
  late Set<String> _langs;
  late LatLng _base;
  bool _baseSet = false;
  bool _locating = false;
  PickedPhoto? _idPhoto, _selfie, _licencePhoto;
  bool _agree = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    final s = context.read<AppState>();
    final prev = s.me?.provider; // set when re-applying after a decline
    _name = TextEditingController(text: prev?.name ?? s.me?.name ?? '');
    _licence = TextEditingController(text: prev?.licenceNo ?? '');
    _fee = TextEditingController(text: prev?.fee?.toString() ?? '');
    _bio = TextEditingController(text: prev?.bio ?? '');
    _trades.addAll(prev == null ? const <String>[] : (prev.trades.isNotEmpty ? prev.trades : [prev.trade]).where((t) => t.isNotEmpty));
    _years = prev?.years ?? 0;
    _langs = {...(prev?.languages.isNotEmpty == true ? prev!.languages : const ['English', 'Setswana'])};
    _base = prev?.location ?? s.myLocation;
    _baseSet = prev?.location != null || s.hasLocation;
  }

  @override
  void dispose() {
    for (final c in [_name, _id, _licence, _fee, _bio]) {
      c.dispose();
    }
    _scroll.dispose();
    super.dispose();
  }

  List<String> get _licensed => _trades.where(AppConfig.licensedTrades.contains).toList();
  bool get _needsLicence => _licensed.isNotEmpty;

  void _toggleTrade(String t, FormFieldState<void> field) {
    setState(() {
      if (_trades.contains(t)) {
        _trades.remove(t);
      } else if (_trades.length >= _maxTrades) {
        _say('You can choose up to $_maxTrades trades.');
      } else {
        _trades.add(t);
      }
    });
    if (field.hasError) field.validate();
  }

  void _go(int step) {
    setState(() => _step = step);
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  void _next() {
    if (_step < 2 && !_forms[_step].currentState!.validate()) return;
    if (_step == 1 && !_baseSet) {
      _say('Set your base on the map: tap where you usually start work.');
      return;
    }
    _go(_step + 1);
  }

  void _say(String text) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));

  Future<PickedPhoto?> _pick(ImageSource source) async {
    try {
      final f = await ImagePicker().pickImage(source: source, maxWidth: 900, maxHeight: 900, imageQuality: 55);
      if (f == null) return null;
      final bytes = await f.readAsBytes();
      if (bytes.length > 600000) {
        _say('That photo is too large. Try another one.');
        return null;
      }
      final mime = (f.mimeType ?? f.name).toLowerCase().contains('png') ? 'image/png' : 'image/jpeg';
      return PickedPhoto(bytes, 'data:$mime;base64,${base64Encode(bytes)}');
    } catch (_) {
      _say('Could not open the camera or gallery.');
      return null;
    }
  }

  Future<void> _useMyLocation() async {
    final s = context.read<AppState>();
    setState(() => _locating = true);
    final access = await s.location.request();
    final pos = access == LocationAccess.granted ? await s.location.current() : null;
    if (!mounted) return;
    setState(() {
      _locating = false;
      if (pos != null) {
        _base = LatLng(pos.latitude, pos.longitude);
        _baseSet = true;
      }
    });
    if (pos == null) _say('Could not get your location. Tap the map to set your base instead.');
  }

  Future<void> _submit() async {
    setState(() => _busy = true);
    final ok = await attempt(
      context,
      () => context.read<AppState>().registerAsProvider(
            name: _name.text.trim(),
            trades: List.of(_trades),
            idNumber: _id.text.trim(),
            licenceNo: _needsLicence ? _licence.text.trim() : '',
            fee: int.tryParse(_fee.text.trim()),
            bio: _bio.text.trim(),
            years: _years,
            languages: _languages.where(_langs.contains).toList(),
            base: _base,
            idPhoto: _idPhoto?.dataUrl,
            selfie: _selfie?.dataUrl,
            licencePhoto: _needsLicence ? _licencePhoto?.dataUrl : null,
          ),
    );
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok && !widget.fromLogin) Navigator.of(context).popUntil((r) => r.isFirst);
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    return PopScope(
      canPop: _step == 0 && !widget.fromLogin,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _step > 0) _go(_step - 1);
      },
      child: Scaffold(
        appBar: AppBar(
          automaticallyImplyLeading: false,
          leading: _step > 0
              ? IconButton(tooltip: 'Back', icon: const Icon(Icons.arrow_back), onPressed: () => _go(_step - 1))
              : widget.fromLogin
                  ? null
                  : IconButton(tooltip: 'Close', icon: const Icon(Icons.close), onPressed: () => Navigator.of(context).maybePop()),
          title: const Text('Become a FixIt provider'),
          actions: [
            if (widget.fromLogin && _step == 0) TextButton(onPressed: s.skipProviderApplication, child: const Text('Not now')),
          ],
        ),
        body: Column(children: [
          _StepHeader(step: _step, titles: _titles),
          Expanded(
            child: ListView(controller: _scroll, padding: const EdgeInsets.fromLTRB(16, 8, 16, 24), children: [
              if (_step == 0) _aboutYou(),
              if (_step == 1) _yourWork(s),
              if (_step == 2) _review(s),
            ]),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              child: _step < 2
                  ? FilledButton(onPressed: _next, child: const Text('Next'))
                  : FilledButton(onPressed: _busy || !_agree ? null : _submit, child: Text(_busy ? 'Sending…' : 'Send my application')),
            ),
          ),
        ]),
      ),
    );
  }

  // ---------------------------------------------------------------- step 1

  Widget _aboutYou() => Form(
        key: _forms[0],
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Muted('Customers see your first name, your photo checks and your ratings. Your Omang is only for our verification team.'),
          const SizedBox(height: 16),
          TextFormField(
            controller: _name,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(labelText: 'Full name, as on your Omang'),
            validator: (v) => (v ?? '').trim().length < 3 ? 'Enter your full name' : null,
          ),
          const SizedBox(height: 14),
          TextFormField(
            controller: _id,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(9)],
            decoration: const InputDecoration(labelText: 'Omang number', helperText: 'Only the last 4 digits are kept on your profile.'),
            validator: (v) => (v ?? '').length != 9 ? 'Omang number has 9 digits' : null,
          ),
          const SectionTitle('Photos for the verification team'),
          const Muted('Optional, but they make the check faster. They are deleted as soon as we decide.', size: 13),
          const SizedBox(height: 10),
          PhotoSlot(
            label: 'Front of your Omang',
            icon: Icons.badge_outlined,
            photo: _idPhoto,
            onPick: (src) async {
              final p = await _pick(src);
              if (p != null) setState(() => _idPhoto = p);
            },
            onClear: () => setState(() => _idPhoto = null),
          ),
          const SizedBox(height: 10),
          PhotoSlot(
            label: 'A selfie, face clearly visible',
            icon: Icons.face_outlined,
            photo: _selfie,
            camera: true,
            onPick: (src) async {
              final p = await _pick(src);
              if (p != null) setState(() => _selfie = p);
            },
            onClear: () => setState(() => _selfie = null),
          ),
        ]),
      );

  // ---------------------------------------------------------------- step 2

  Widget _yourWork(AppState s) => Form(
        key: _forms[1],
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          FormField<void>(
            validator: (_) => _trades.isEmpty ? 'Choose at least one trade' : null,
            builder: (field) => TradePicker(
              services: s.services,
              chosen: _trades,
              max: _maxTrades,
              error: field.errorText,
              onToggle: (t) => _toggleTrade(t, field),
            ),
          ),
          if (_needsLicence) ...[
            const SizedBox(height: 14),
            TextFormField(
              controller: _licence,
              textCapitalization: TextCapitalization.characters,
              decoration: InputDecoration(
                labelText: 'Trade licence number',
                helperText: '${joinTrades(_licensed)} work needs a licence. Bring the original when we meet.',
                helperMaxLines: 2,
              ),
              validator: (v) => (v ?? '').trim().length < 3 ? 'Enter your licence number' : null,
            ),
            const SizedBox(height: 10),
            PhotoSlot(
              label: 'Photo of your licence (optional)',
              icon: Icons.workspace_premium_outlined,
              photo: _licencePhoto,
              onPick: (src) async {
                final p = await _pick(src);
                if (p != null) setState(() => _licencePhoto = p);
              },
              onClear: () => setState(() => _licencePhoto = null),
            ),
          ],
          const SizedBox(height: 14),
          DropdownButtonFormField<int>(
            initialValue: _years,
            decoration: const InputDecoration(labelText: 'Years of experience'),
            items: [
              for (final y in const [0, 1, 2, 3, 5, 8, 10, 15, 20])
                DropdownMenuItem(value: y, child: Text(y == 0 ? 'Less than a year' : y >= 20 ? '20 years or more' : '$y+ years')),
            ],
            onChanged: (v) => setState(() => _years = v ?? 0),
          ),
          const SectionTitle('Languages you speak', top: 16),
          Wrap(spacing: 8, runSpacing: 4, children: [
            for (final l in _languages)
              FilterChip(
                label: Text(l),
                selected: _langs.contains(l),
                onSelected: (on) => setState(() {
                  if (on) {
                    _langs.add(l);
                  } else if (_langs.length > 1) {
                    _langs.remove(l);
                  }
                }),
              ),
          ]),
          const SizedBox(height: 16),
          TextFormField(
            controller: _fee,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(5)],
            decoration: InputDecoration(
              labelText: _priceLabel(s),
              prefixText: 'P ',
              helperText: 'Customers see this before they book. You can change it later.',
            ),
          ),
          const SizedBox(height: 14),
          TextFormField(
            controller: _bio,
            maxLength: 300,
            minLines: 2,
            maxLines: 4,
            decoration: const InputDecoration(labelText: 'About you', hintText: 'Experience, tools, what you specialise in'),
          ),
          const SectionTitle('Your base', top: 8),
          const Muted('Where you usually start work. While you are online, jobs come from near your live position.', size: 13),
          const SizedBox(height: 10),
          FixMap(
            height: 200,
            frame: [_base],
            frameKey: 'base-${_base.latitude.toStringAsFixed(4)},${_base.longitude.toStringAsFixed(4)}',
            markers: [if (_baseSet) pinMarker(_base)],
            onTap: (p) => setState(() {
              _base = p;
              _baseSet = true;
            }),
            caption: _baseSet ? 'Your base · tap the map to move it' : 'Tap the map to set your base',
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: _locating ? null : _useMyLocation,
            icon: const Icon(Icons.my_location),
            label: Text(_locating ? 'Finding you…' : 'Use my current location'),
          ),
        ]),
      );

  String _priceLabel(AppState s) {
    final sv = s.services.where((x) => _trades.isNotEmpty && x.name == _trades.first).firstOrNull;
    return sv?.price == 'from' ? 'Starting price' : 'Call-out fee';
  }

  // ---------------------------------------------------------------- step 3

  Widget _review(AppState s) {
    final docs = [
      if (_idPhoto != null) 'Omang photo',
      if (_selfie != null) 'selfie',
      if (_needsLicence && _licencePhoto != null) 'licence photo',
    ];
    Widget row(String label, String value, int step) => InkWell(
          onTap: () => _go(step),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 9),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              SizedBox(width: 120, child: Text(label, style: const TextStyle(color: Brand.mute))),
              Expanded(child: Text(value, style: const TextStyle(fontWeight: FontWeight.w600))),
              const Icon(Icons.edit_outlined, size: 18, color: Brand.mute),
            ]),
          ),
        );
    final id = _id.text.trim();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const Muted('Check your details. Tap a line to change it.'),
      const SizedBox(height: 8),
      Outlined(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
        child: Column(children: [
          row('Name', _name.text.trim(), 0),
          row('Omang', '*****${id.length >= 4 ? id.substring(id.length - 4) : id}', 0),
          row(_trades.length > 1 ? 'Trades' : 'Trade', _trades.isEmpty ? '-' : joinTrades(_trades), 1),
          if (_needsLicence) row('Licence', _licence.text.trim(), 1),
          row('Experience', _years == 0 ? 'Less than a year' : '$_years+ years', 1),
          row('Languages', _languages.where(_langs.contains).join(', '), 1),
          row('Fee', _fee.text.trim().isEmpty ? 'Not set yet' : 'P ${_fee.text.trim()}', 1),
          row('Photos', docs.isEmpty ? 'None: we check the originals in person' : docs.join(', '), 0),
        ]),
      ),
      const SectionTitle('What happens next'),
      const _NextSteps(),
      const SizedBox(height: 8),
      CheckboxListTile(
        value: _agree,
        onChanged: (v) => setState(() => _agree = v ?? false),
        contentPadding: EdgeInsets.zero,
        controlAffinity: ListTileControlAffinity.leading,
        title: const Text('I agree to the Provider agreement and confirm these details are true', style: TextStyle(fontSize: 14)),
        subtitle: const Text(
          'While I am online, FixIt uses my location to send me nearby jobs. During a job, the customer sees my live position. '
          'Three ratings of 2 stars or less put my account under review.',
          style: TextStyle(fontSize: 12.5),
        ),
      ),
      if (!widget.fromLogin && !(s.me?.isProvider ?? false))
        const Muted('This turns this account into a provider account. Use another number to keep booking as a customer.', size: 12.5),
    ]);
  }
}

class _StepHeader extends StatelessWidget {
  const _StepHeader({required this.step, required this.titles});
  final int step;
  final List<String> titles;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            for (var i = 0; i < titles.length; i++) ...[
              Expanded(
                child: Container(
                  height: 5,
                  decoration: BoxDecoration(color: i <= step ? Brand.orange : const Color(0xFFE1E7ED), borderRadius: BorderRadius.circular(3)),
                ),
              ),
              if (i < titles.length - 1) const SizedBox(width: 6),
            ],
          ]),
          const SizedBox(height: 10),
          Semantics(
            header: true,
            child: Text('Step ${step + 1} of ${titles.length}: ${titles[step]}', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
          ),
        ]),
      );
}

class PhotoSlot extends StatelessWidget {
  const PhotoSlot({super.key, required this.label, required this.icon, required this.photo, required this.onPick, required this.onClear, this.camera = false});
  final String label;
  final IconData icon;
  final PickedPhoto? photo;
  final void Function(ImageSource) onPick;
  final VoidCallback onClear;
  final bool camera; // a selfie is taken, not picked from the gallery

  @override
  Widget build(BuildContext context) => Outlined(
        child: Row(children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: SizedBox(
              width: 56,
              height: 56,
              child: photo == null
                  ? ColoredBox(color: Brand.card, child: Icon(icon, color: Brand.mute))
                  : Image.memory(photo!.bytes, fit: BoxFit.cover, semanticLabel: label),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(label, style: const TextStyle(fontWeight: FontWeight.w700)),
              if (photo != null) const Text('Added', style: TextStyle(color: Brand.green, fontSize: 13, fontWeight: FontWeight.w600)),
            ]),
          ),
          if (photo != null)
            IconButton(tooltip: 'Remove $label', onPressed: onClear, icon: const Icon(Icons.delete_outline))
          else ...[
            IconButton(tooltip: 'Take a photo: $label', onPressed: () => onPick(ImageSource.camera), icon: const Icon(Icons.photo_camera_outlined)),
            if (!camera) IconButton(tooltip: 'Choose from gallery: $label', onPressed: () => onPick(ImageSource.gallery), icon: const Icon(Icons.photo_outlined)),
          ],
        ]),
      );
}

class _NextSteps extends StatelessWidget {
  const _NextSteps();

  @override
  Widget build(BuildContext context) {
    const items = [
      (Icons.mark_email_read_outlined, 'We check your Omang and, for regulated trades, your licence.'),
      (Icons.handshake_outlined, 'We call you to meet in person. Bring the originals.'),
      (Icons.verified_outlined, 'Once approved you go online and get jobs near you.'),
    ];
    return Column(children: [
      for (final (icon, text) in items)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(icon, color: Brand.orange, size: 22),
            const SizedBox(width: 12),
            Expanded(child: Text(text, style: const TextStyle(height: 1.35))),
          ]),
        ),
    ]);
  }
}

/// Choose every trade you do (step 2 of the application, and later from the profile), grouped by category. The first one chosen is the main trade.
class TradePicker extends StatelessWidget {
  const TradePicker({super.key, required this.services, required this.chosen, required this.max, required this.onToggle, this.error, this.waiting = const []});
  final List<Service> services;
  final List<String> chosen;

  /// Trades asked for but not added yet: their licence is being checked.
  final List<String> waiting;
  final int max;
  final ValueChanged<String> onToggle;
  final String? error;

  @override
  Widget build(BuildContext context) {
    final categories = <String>[];
    for (final sv in services) {
      if (!categories.contains(sv.category)) categories.add(sv.category);
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Text("What's your trade?", style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
      const SizedBox(height: 4),
      Muted('Choose every trade you do, up to $max. Customers looking for any of them can find you. '
          'The first one you choose is your main trade.'),
      if (chosen.isNotEmpty) ...[
        const SizedBox(height: 10),
        Text(
          chosen.length == 1 ? 'Main trade: ${chosen.first}' : 'Main trade: ${chosen.first} · also ${chosen.skip(1).join(', ')}',
          style: const TextStyle(fontWeight: FontWeight.w700, color: Brand.orange),
        ),
      ],
      for (final cat in categories) ...[
        const SizedBox(height: 12),
        Text(cat, style: const TextStyle(color: Brand.mute, fontSize: 13, fontWeight: FontWeight.w700)),
        const SizedBox(height: 6),
        Wrap(spacing: 8, runSpacing: 6, children: [
          for (final sv in services.where((x) => x.category == cat))
            FilterChip(
              avatar: chosen.contains(sv.name) ? null : Icon(iconFor(sv.name), size: 18),
              label: Text(waiting.contains(sv.name) ? '${sv.name} · checking' : sv.name),
              selected: chosen.contains(sv.name),
              onSelected: (_) => onToggle(sv.name),
            ),
        ]),
      ],
      if (error != null) ...[
        const SizedBox(height: 8),
        Text(error!, style: TextStyle(color: Theme.of(context).colorScheme.error, fontSize: 13)),
      ],
    ]);
  }
}
