import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../models.dart';
import '../services/location_service.dart';
import '../state/app_state.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart';
import 'job_screen.dart';
import 'report_screen.dart';
import 'provider.dart';
import 'provider_apply.dart';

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
          if (s.isProvider && j.query != null) ...[const SizedBox(height: 6), QueryCard(query: j.query!, forProvider: true)],
          if (!s.isProvider && j.query != null && j.query!.open) ...[const SizedBox(height: 4), const Muted('Problem reported: our team is looking into it.', size: 13)],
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
  final isProvider = context.read<AppState>().me?.provider != null;
  final yes = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: const Text('Delete your account?'),
      content: Text(isProvider
          ? 'Your profile, Omang and licence details, ratings, reviews and position are removed, and customers can no longer find you. Past jobs show "Former provider". If a customer report is still open, our team keeps your name and number until it is settled. This cannot be undone.'
          : 'Your name, number and saved pins are removed. Past jobs keep only an area accurate to 500 m, so providers keep their ratings. This cannot be undone.'),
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
        onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ProviderApplicationScreen())),
        child: const Row(children: [
          Icon(Icons.handyman, color: Brand.orange),
          SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Become a provider', style: TextStyle(fontWeight: FontWeight.w700)),
              Text('Apply in 3 steps. We meet every provider in person.', style: TextStyle(color: Brand.mute, fontSize: 13)),
            ]),
          ),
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

