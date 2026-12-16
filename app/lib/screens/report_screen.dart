import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../models.dart';
import '../state/app_state.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart';
import 'provider_apply.dart' show PickedPhoto, PhotoSlot;

/// A customer reports a problem with a job: what went wrong, details, a photo, and with
/// FixIt Protect a claim for damage, poor work or a problem that is not fixed.
/// Once the provider has been, "None: no problem" lets the customer confirm the job went well instead.
class ReportProblemScreen extends StatefulWidget {
  const ReportProblemScreen({super.key, required this.jobId});
  final int jobId;

  @override
  State<ReportProblemScreen> createState() => _ReportProblemScreenState();
}

class _ReportProblemScreenState extends State<ReportProblemScreen> {
  static const _none = 'none';
  final _details = TextEditingController();
  final _amount = TextEditingController();
  String? _reason;
  PickedPhoto? _photo;
  bool _claim = false;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _details.dispose();
    _amount.dispose();
    super.dispose();
  }

  Future<void> _pick(ImageSource source) async {
    try {
      final f = await ImagePicker().pickImage(source: source, maxWidth: 1024, maxHeight: 1024, imageQuality: 60);
      if (f == null) return;
      final bytes = await f.readAsBytes();
      if (bytes.length > 650000) return setState(() => _error = 'That photo is too large. Try another one.');
      final mime = (f.mimeType ?? f.name).toLowerCase().contains('png') ? 'image/png' : 'image/jpeg';
      setState(() => _photo = PickedPhoto(bytes, 'data:$mime;base64,${base64Encode(bytes)}'));
    } catch (_) {
      setState(() => _error = 'Could not open the camera or gallery.');
    }
  }

  Future<void> _confirmNoProblem(Job job) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final s = context.read<AppState>();
    final nav = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final ok = await attempt(context, () => s.confirmNoProblem(job.id));
    if (!mounted) return;
    setState(() => _busy = false);
    if (!ok) return;
    final c = job.cover;
    messenger.showSnackBar(SnackBar(
      content: Text(c == null
          ? 'Thanks for confirming there was no problem.'
          : 'Thanks for confirming. ${c.name} still covers this job for ${c.days} days if something shows up later.'),
    ));
    nav.pop();
  }

  Future<void> _send(Job job, QueryReason reason) async {
    final details = _details.text.trim();
    final amount = int.tryParse(_amount.text.trim().replaceAll(',', ''));
    if (details.length < 10) return setState(() => _error = 'Tell us a little more about what happened.');
    if (_claim && (amount == null || amount <= 0)) return setState(() => _error = 'Enter the amount you are claiming, or turn the claim off.');
    setState(() {
      _busy = true;
      _error = null;
    });
    final s = context.read<AppState>();
    final nav = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final ok = await attempt(context, () => s.reportProblem(job.id, reason: reason.id, details: details, photo: _photo?.dataUrl, claimAmount: _claim ? amount : null));
    if (!mounted) return;
    setState(() => _busy = false);
    if (!ok) return;
    messenger.showSnackBar(const SnackBar(content: Text('Thanks. Our team will look into it and get back to you in the app.')));
    nav.pop();
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final job = s.jobById(widget.jobId);
    if (job == null) return Scaffold(appBar: AppBar(), body: const Center(child: Muted('This job is no longer available.')));
    final arrived = !['onway', 'cancelled'].contains(job.status);
    final reasons = s.queryReasons.where((r) => r.id != 'no_show' || !arrived).toList();
    final reason = reasons.where((r) => r.id == _reason).firstOrNull;
    final canClaim = job.cover != null && (reason?.claim ?? false);
    // "No problem" once the provider has been and nothing is under review
    final offerNone = ['arrived', 'done', 'rated'].contains(job.status) && !(job.query?.open ?? false);
    final none = offerNone && _reason == _none;
    return Scaffold(
      appBar: AppBar(title: const Text('Report a problem')),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 24), children: [
        Muted('Job #${job.id} · ${job.trade}${job.provider != null ? ' · ${job.provider!.name}' : ''}'),
        const SizedBox(height: 4),
        const Muted('Our team reads every report. The provider sees what you write and can reply; they do not see any claim amount.', size: 13),
        const SectionTitle('Was there a problem?'),
        for (final r in reasons)
          RadioListTile<String>(
            value: r.id,
            groupValue: _reason,
            contentPadding: EdgeInsets.zero,
            title: Text(r.label),
            subtitle: r.urgent ? const Text('Treated as urgent. In danger now? Call 999 first.') : null,
            onChanged: (v) => setState(() {
              _reason = v;
              _error = null;
              if (!(reasons.firstWhere((x) => x.id == v).claim)) _claim = false;
            }),
          ),
        if (offerNone)
          RadioListTile<String>(
            value: _none,
            groupValue: _reason,
            contentPadding: EdgeInsets.zero,
            title: const Text('None: no problem'),
            subtitle: Text(job.cover == null
                ? 'The job went well.'
                : 'The job went well. ${job.cover!.name} still covers it for ${job.cover!.days} days if something shows up later.'),
            onChanged: (v) => setState(() {
              _reason = v;
              _error = null;
              _claim = false;
            }),
          ),
        if (!none) ...[
        const SizedBox(height: 8),
        TextField(
          controller: _details,
          maxLength: 1000,
          minLines: 3,
          maxLines: 6,
          decoration: const InputDecoration(labelText: 'What happened?', hintText: 'What you expected, what was done, and anything the provider said'),
        ),
        PhotoSlot(
          label: 'A photo of the problem (optional)',
          icon: Icons.add_a_photo_outlined,
          photo: _photo,
          onPick: _pick,
          onClear: () => setState(() => _photo = null),
        ),
        ],
        if (canClaim) ...[
          const SizedBox(height: 14),
          Outlined(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: _claim,
                onChanged: (v) => setState(() => _claim = v),
                title: Text('Make a ${job.cover!.name} claim'),
                subtitle: Text('This job is covered up to ${job.cover!.limitText}.'),
              ),
              if (_claim)
                TextField(
                  controller: _amount,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Amount you are claiming', prefixText: 'P ', helperText: 'For repairs or replacing what was damaged. Keep receipts or quotes: our team may ask.', helperMaxLines: 2),
                ),
            ]),
          ),
        ] else if (job.cover == null && (reason?.claim ?? false)) ...[
          const SizedBox(height: 10),
          const Muted('This job was booked without FixIt Protect, so there is no claim to make. Our team will still look into it.', size: 13),
        ],
        if (_error != null) ...[
          const SizedBox(height: 10),
          Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
        ],
        const SizedBox(height: 16),
        if (none)
          FilledButton(onPressed: _busy ? null : () => _confirmNoProblem(job), child: Text(_busy ? 'Sending…' : 'Confirm no problem'))
        else
          FilledButton(onPressed: reason == null || _busy ? null : () => _send(job, reason), child: Text(_busy ? 'Sending…' : 'Send report')),
      ]),
    );
  }
}

/// A report's progress, for the customer or the provider. Providers can reply while it is open.
class QueryCard extends StatefulWidget {
  const QueryCard({super.key, required this.query, required this.forProvider});
  final Query query;
  final bool forProvider;

  @override
  State<QueryCard> createState() => _QueryCardState();
}

class _QueryCardState extends State<QueryCard> {
  final _reply = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _reply.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final text = _reply.text.trim();
    if (text.length < 5) return;
    setState(() => _busy = true);
    final s = context.read<AppState>();
    final ok = await attempt(context, () => s.replyToQuery(widget.query.id, text));
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) _reply.clear();
  }

  String _who(String by) => by == 'team' ? 'FixIt team' : by == 'provider' ? (widget.forProvider ? 'You' : 'Provider') : (widget.forProvider ? 'Customer' : 'You');

  @override
  Widget build(BuildContext context) {
    final q = widget.query;
    final claim = q.claimStatus == null
        ? null
        : widget.forProvider
            ? 'The customer made a claim under FixIt Protect.'
            : 'Claim${q.claimAmount != null ? ' of P${q.claimAmount}' : ''}: ${q.claimStatus == 'paid' ? 'paid' : q.claimStatus == 'declined' ? 'not paid' : 'being checked'}';
    return Outlined(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(q.open ? Icons.support_agent : Icons.task_alt, color: q.open ? Brand.orange : Brand.green),
          const SizedBox(width: 8),
          Expanded(child: Text(q.open ? 'Problem reported · ${q.id}' : 'Report resolved · ${q.id}', style: const TextStyle(fontWeight: FontWeight.w800))),
        ]),
        const SizedBox(height: 6),
        Text(q.reasonLabel, style: const TextStyle(fontWeight: FontWeight.w700)),
        if (claim != null) Muted(claim, size: 13),
        if (!q.open && q.outcomeLabel != null) ...[
          const SizedBox(height: 6),
          Text('Decision: ${q.outcomeLabel}', style: const TextStyle(color: Brand.green, fontWeight: FontWeight.w700)),
          if (q.followUpJobId != null) Muted('Follow-up job #${q.followUpJobId} is in your jobs.', size: 13),
        ],
        const SizedBox(height: 8),
        for (final e in q.timeline)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Text.rich(TextSpan(children: [
              TextSpan(text: '${_who(e.by)}: ', style: const TextStyle(fontWeight: FontWeight.w700)),
              TextSpan(text: e.text),
            ]), style: const TextStyle(fontSize: 14)),
          ),
        if (q.open && !widget.forProvider)
          const Muted('Our team is looking into it. You will get a notification when there is a decision.', size: 13),
        if (q.open && widget.forProvider) ...[
          TextField(controller: _reply, maxLength: 1000, minLines: 2, maxLines: 4, decoration: const InputDecoration(labelText: 'Your side of what happened')),
          FilledButton(onPressed: _busy ? null : _send, child: Text(q.providerReplied ? 'Add to your reply' : 'Send reply')),
        ],
      ]),
    );
  }
}
