import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config.dart';
import '../models.dart';
import '../state/app_state.dart';
import '../ui/widgets.dart';
import 'provider_apply.dart';

/// A provider changes the trades they offer. Once verified, a trade that needs a licence
/// is added only after the team checks the licence; other trades are added at once.
class EditTradesScreen extends StatefulWidget {
  const EditTradesScreen({super.key});

  @override
  State<EditTradesScreen> createState() => _EditTradesScreenState();
}

class _EditTradesScreenState extends State<EditTradesScreen> {
  static const _max = 5;
  late final List<String> _chosen;
  late final TextEditingController _licence;
  String? _error;
  bool _busy = false;

  ProviderMe get _p => context.read<AppState>().me!.provider!;

  @override
  void initState() {
    super.initState();
    final p = _p;
    _chosen = [...(p.trades.isEmpty ? [p.trade] : p.trades), ...p.pendingTrades.where((t) => !p.trades.contains(t))];
    _licence = TextEditingController(text: p.verified ? '' : (p.licenceNo ?? ''));
  }

  @override
  void dispose() {
    _licence.dispose();
    super.dispose();
  }

  /// Licensed trades in the new list that are not yet checked or asked for.
  List<String> get _newLicensed {
    final p = _p;
    return _chosen
        .where(AppConfig.licensedTrades.contains)
        .where((t) => !p.verified || (!p.trades.contains(t) && !p.pendingTrades.contains(t)))
        .toList();
  }

  void _toggle(String t) => setState(() {
        _error = null;
        if (_chosen.contains(t)) {
          _chosen.remove(t);
        } else if (_chosen.length >= _max) {
          _error = 'You can choose up to $_max trades.';
        } else {
          _chosen.add(t);
        }
      });

  Future<void> _save() async {
    if (_chosen.isEmpty) return setState(() => _error = 'Choose at least one trade');
    if (_newLicensed.isNotEmpty && _licence.text.trim().length < 3) {
      return setState(() => _error = 'Enter your licence number for ${joinTrades(_newLicensed)} work.');
    }
    setState(() => _busy = true);
    final s = context.read<AppState>();
    final messenger = ScaffoldMessenger.of(context);
    final nav = Navigator.of(context);
    ({List<String> added, List<String> waiting})? r;
    final ok = await attempt(context, () async => r = await s.updateTrades(List.of(_chosen), licenceNo: _licence.text.trim()));
    if (!mounted) return;
    setState(() => _busy = false);
    if (!ok || r == null) return;
    final waiting = r!.waiting;
    messenger.showSnackBar(SnackBar(
      content: Text(waiting.isEmpty
          ? 'Trades saved'
          : 'Saved. We will check your licence for ${joinTrades(waiting)} and let you know.'),
    ));
    nav.pop();
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final p = s.me!.provider!;
    final newLicensed = _newLicensed;
    return Scaffold(
      appBar: AppBar(title: const Text('Your trades')),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 24), children: [
        Muted(p.verified
            ? 'Add the trades you do, or remove ones you no longer offer. Trades that need a licence '
                '(electrician, plumber, pest control) are added once our team checks your licence. Others are added straight away.'
            : 'Your application is still being checked. Our team checks these trades with the rest of it.'),
        const SizedBox(height: 16),
        TradePicker(services: s.services, chosen: _chosen, max: _max, waiting: p.pendingTrades, error: _error, onToggle: _toggle),
        if (newLicensed.isNotEmpty) ...[
          const SizedBox(height: 16),
          TextField(
            controller: _licence,
            textCapitalization: TextCapitalization.characters,
            decoration: InputDecoration(
              labelText: 'Trade licence number',
              helperText: '${joinTrades(newLicensed)} work needs a licence.${p.verified ? ' We check it before you get these jobs.' : ''}',
              helperMaxLines: 2,
            ),
          ),
        ],
        if (p.pendingTrades.isNotEmpty) ...[
          const SizedBox(height: 16),
          Panel(child: Text('Waiting for a licence check: ${joinTrades(p.pendingTrades)}. You keep getting jobs for your other trades meanwhile.')),
        ],
        const SizedBox(height: 20),
        FilledButton(onPressed: _busy ? null : _save, child: Text(_busy ? 'Saving…' : 'Save trades')),
        const SizedBox(height: 8),
        const Muted('Removing a trade takes effect at once. Jobs you already accepted are not affected.', size: 13),
      ]),
    );
  }
}
