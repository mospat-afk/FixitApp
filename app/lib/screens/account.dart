import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../config.dart';
import '../models.dart';
import '../services/location_service.dart';
import '../state/app_state.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart';
import 'job_screen.dart';
import 'provider.dart';

// ---------------------------------------------------------------- jobs list

class JobsTab extends StatelessWidget {
  const JobsTab({super.key, this.onOpen});

  /// Providers open jobs differently; customers get the live job screen.
  final void Function(BuildContext context, Job job)? onOpen;

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final jobs = s.history;
    return RefreshIndicator(
      onRefresh: s.refreshJobs,
      child: ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 24), children: [
        const Text('My jobs', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800)),
        const SizedBox(height: 12),
        if (jobs.isEmpty) const Panel(child: Text('No jobs yet.')),
        for (final j in jobs) ...[
          Outlined(
            onTap: () => onOpen != null ? onOpen!(context, j) : Navigator.of(context).push(MaterialPageRoute(builder: (_) => JobScreen(jobId: j.id))),
            child: Row(children: [
              Icon(iconFor(j.trade), color: Brand.forCategory(s.service(j.trade)?.category)),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [Flexible(child: Text(j.trade, style: const TextStyle(fontWeight: FontWeight.w800))), const SizedBox(width: 8), StatusChip(j)]),
                  const SizedBox(height: 2),
                  Muted([
                    '#${j.id}',
                    if (j.provider != null) j.provider!.name,
                    if (j.customerName != null) j.customerName!,
                    j.area,
                    _date(j.createdAt),
                  ].join(' · '), size: 13),
                ]),
              ),
            ]),
          ),
          if (s.isProvider && (j.status == 'done' || j.status == 'rated') && j.customerRating == null) ...[const SizedBox(height: 6), RateCustomer(job: j)],
          const SizedBox(height: 8),
        ],
      ]),
    );
  }

  static String _date(DateTime d) {
    const m = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    return '${d.day} ${m[d.month - 1]}';
  }
}

// ---------------------------------------------------------------- privacy tools shared by both apps

Future<void> showMyData(BuildContext context) async {
  final s = context.read<AppState>();
  Map<String, dynamic>? data;
  final ok = await attempt(context, () async => data = await s.exportData());
  if (!ok || !context.mounted) return;
  final text = const JsonEncoder.withIndent('  ').convert(data);
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (c) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.75,
      builder: (c, scroll) => ListView(controller: scroll, padding: const EdgeInsets.fromLTRB(16, 0, 16, 24), children: [
        const Text('Your data', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
        const Muted('Everything FixIt holds that is linked to your number.'),
        const SizedBox(height: 12),
        FilledButton.icon(
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: text));
            if (c.mounted) ScaffoldMessenger.of(c).showSnackBar(const SnackBar(content: Text('Copied')));
          },
          icon: const Icon(Icons.copy),
          label: const Text('Copy'),
        ),
        const SizedBox(height: 12),
        Panel(child: SelectableText(text, style: const TextStyle(fontFamily: 'monospace', fontSize: 12))),
      ]),
    ),
  );
}

Future<void> confirmDelete(BuildContext context) async {
  final yes = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: const Text('Delete your account?'),
      content: const Text(
          'Your name, number and saved pins are removed. Past jobs keep only an area accurate to 500 m, so providers keep their ratings. This cannot be undone.'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Keep my account')),
        TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Delete for good', style: TextStyle(color: Brand.red))),
      ],
    ),
  );
  if (yes == true && context.mounted) await attempt(context, () => context.read<AppState>().deleteAccount());
}

class AccountRow extends StatelessWidget {
  const AccountRow({super.key, required this.label, required this.value});
  final String label, value;

  @override
  Widget build(BuildContext context) => ListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(label),
        trailing: Text(value, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
      );
}

// ---------------------------------------------------------------- customer account

class AccountTab extends StatelessWidget {
  const AccountTab({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final me = s.me;
    return ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 24), children: [
      const Text('Account', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800)),
      const SizedBox(height: 8),
      AccountRow(label: 'Name', value: me?.name ?? '-'),
      AccountRow(label: 'Mobile', value: '+267 ${me?.localPhone ?? ''}'),
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: const Text('Use live GPS while the app is open'),
        subtitle: const Text('Off: you set your pin by tapping the map. FixIt never tracks you when the app is closed.'),
        value: s.usingGps,
        onChanged: (on) async {
          if (on) {
            final r = await s.useGpsAgain();
            if (r != LocationAccess.granted && context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                content: const Text('Location is turned off for FixIt.'),
                action: SnackBarAction(label: 'Settings', onPressed: s.location.openSettings),
              ));
            }
          } else {
            await attempt(context, () => s.setPin(s.myLocation));
          }
        },
      ),
      const SectionTitle('Earn with FixIt'),
      Outlined(
        onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const BecomeProviderScreen())),
        child: const Row(children: [
          Icon(Icons.handyman, color: Brand.orange),
          SizedBox(width: 12),
          Expanded(child: Text('Offer your services', style: TextStyle(fontWeight: FontWeight.w700))),
          Icon(Icons.chevron_right),
        ]),
      ),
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

// ---------------------------------------------------------------- become a provider

class BecomeProviderScreen extends StatefulWidget {
  const BecomeProviderScreen({super.key});
  @override
  State<BecomeProviderScreen> createState() => _BecomeProviderScreenState();
}

class _BecomeProviderScreenState extends State<BecomeProviderScreen> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _name;
  final _id = TextEditingController();
  final _licence = TextEditingController();
  final _fee = TextEditingController();
  final _bio = TextEditingController();
  String? _trade;
  bool _agree = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _name = TextEditingController(text: context.read<AppState>().me?.name ?? '');
  }

  @override
  void dispose() {
    _name.dispose();
    _id.dispose();
    _licence.dispose();
    _fee.dispose();
    _bio.dispose();
    super.dispose();
  }

  bool get _needsLicence => AppConfig.licensedTrades.contains(_trade);

  Future<void> _submit() async {
    if (!_form.currentState!.validate() || !_agree) return;
    setState(() => _busy = true);
    final ok = await attempt(
      context,
      () => context.read<AppState>().registerAsProvider(
            name: _name.text.trim(),
            trade: _trade!,
            idNumber: _id.text.trim(),
            licenceNo: _needsLicence ? _licence.text.trim() : '',
            fee: int.tryParse(_fee.text.trim()),
            bio: _bio.text.trim(),
          ),
    );
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) Navigator.of(context).popUntil((r) => r.isFirst);
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    return Scaffold(
      appBar: AppBar(title: const Text('Offer your services')),
      body: Form(
        key: _form,
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 24), children: [
          const Muted('Get nearby jobs on your phone. We check every provider in person before their first job.'),
          const SizedBox(height: 16),
          TextFormField(
            controller: _name,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(labelText: 'Full name'),
            validator: (v) => (v ?? '').trim().length < 3 ? 'Enter your full name' : null,
          ),
          const SizedBox(height: 14),
          DropdownButtonFormField<String>(
            initialValue: _trade,
            decoration: const InputDecoration(labelText: 'Your service'),
            items: [for (final sv in s.services) DropdownMenuItem(value: sv.name, child: Text('${sv.name}  ·  ${sv.category}'))],
            onChanged: (v) => setState(() => _trade = v),
            validator: (v) => v == null ? 'Choose your service' : null,
          ),
          const SizedBox(height: 14),
          TextFormField(
            controller: _id,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(9)],
            decoration: const InputDecoration(labelText: 'Omang number', helperText: 'Used only to verify you. Stored encrypted.'),
            validator: (v) => (v ?? '').length != 9 ? 'Omang number has 9 digits' : null,
          ),
          if (_needsLicence) ...[
            const SizedBox(height: 14),
            TextFormField(
              controller: _licence,
              textCapitalization: TextCapitalization.characters,
              decoration: const InputDecoration(labelText: 'Trade licence number', helperText: 'Required for this trade. Bring the original when we meet you.'),
              validator: (v) => (v ?? '').trim().length < 3 ? 'Enter your licence number' : null,
            ),
          ],
          const SizedBox(height: 14),
          TextFormField(
            controller: _fee,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(5)],
            decoration: const InputDecoration(labelText: 'Call-out fee or starting price', prefixText: 'P '),
          ),
          const SizedBox(height: 14),
          TextFormField(controller: _bio, maxLength: 300, minLines: 2, maxLines: 4, decoration: const InputDecoration(labelText: 'About you', hintText: 'Experience, tools, what you specialise in')),
          CheckboxListTile(
            value: _agree,
            onChanged: (v) => setState(() => _agree = v ?? false),
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            title: const Text('I agree to the Provider agreement', style: TextStyle(fontSize: 14)),
            subtitle: const Text('While I am online, FixIt uses my location to send me nearby jobs. During a job, the customer sees my live position.', style: TextStyle(fontSize: 12.5)),
          ),
          const SizedBox(height: 10),
          FilledButton(onPressed: _busy || !_agree ? null : _submit, child: Text(_busy ? 'Sending…' : 'Apply')),
          const SizedBox(height: 8),
          const Muted('This turns this account into a provider account. Use another number to keep booking as a customer.', size: 12.5),
        ]),
      ),
    );
  }
}
