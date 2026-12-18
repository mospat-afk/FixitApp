import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../config.dart';
import '../services/location_service.dart';
import '../state/app_state.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart';

class Logo extends StatelessWidget {
  const Logo({super.key, this.size = 20});
  final double size;

  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        Container(
          width: size * 1.8,
          height: size * 1.8,
          padding: EdgeInsets.all(size * 0.2),
          decoration: BoxDecoration(color: const Color(0xFF0F1B29), borderRadius: BorderRadius.circular(size * 0.45)),
          child: Image.asset('assets/brand/mark.png', fit: BoxFit.contain, semanticLabel: 'FixIt Connect logo'),
        ),
        const SizedBox(width: 10),
        Text('FixIt Connect', style: TextStyle(fontSize: size, fontWeight: FontWeight.w800)),
      ]);
}

/// Phone number and name, then the one-time code and the terms.
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _code = TextEditingController();
  bool _codeSent = false;
  bool _terms = false;
  bool _busy = false;
  bool _asProvider = AppConfig.openAsProvider; // "Join as a provider": the application follows the login
  String? _devCode;
  int _resendIn = 0; // seconds until another code may be asked for
  Timer? _resendTimer;

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _code.dispose();
    _resendTimer?.cancel();
    super.dispose();
  }

  Future<void> _send() async {
    final digits = _phone.text.replaceAll(RegExp(r'\D'), '');
    if (digits.length != 8) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('Enter your 8-digit mobile number.')));
      return;
    }
    setState(() => _busy = true);
    final ok = await attempt(context, () async {
      _devCode = await context.read<AppState>().requestCode(digits);
    });
    if (!mounted) return;
    final again = _codeSent;
    setState(() {
      _busy = false;
      if (ok) _codeSent = true;
    });
    if (!ok) return;
    _startResendWait();
    if (again) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('We sent you a new code.')));
    }
  }

  /// A text message can be slow or go missing: after a minute, offer a new one (the server allows one a minute).
  void _startResendWait() {
    _resendTimer?.cancel();
    setState(() => _resendIn = 60);
    _resendTimer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return t.cancel();
      setState(() => _resendIn = _resendIn > 0 ? _resendIn - 1 : 0);
      if (_resendIn == 0) t.cancel();
    });
  }

  Future<void> _verify() async {
    setState(() => _busy = true);
    final digits = _phone.text.replaceAll(RegExp(r'\D'), '');
    await attempt(context, () => context.read<AppState>().verifyCode(phone: digits, code: _code.text.trim(), name: _name.text.trim(), asProvider: _asProvider));
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.fromLTRB(24, 28, 24, 24), children: [
          const Logo(),
          const SizedBox(height: 36),
          Text(
              _codeSent
                  ? 'Enter your code'
                  : _asProvider
                      ? 'Get nearby jobs on your phone'
                      : 'Trusted pros near you, tracked to your door',
              style: const TextStyle(fontSize: 28, height: 1.1, fontWeight: FontWeight.w800)),
          const SizedBox(height: 10),
          Muted(_codeSent
              ? 'We sent a 6-digit code to +267 ${_phone.text.trim()}.'
              : _asProvider
                  ? 'Sign up with your mobile number, then apply in 3 short steps. We check every provider in person before their first job.'
                  : 'Plumbers, cleaners, fridge technicians, hairdressers and more, all verified.'),
          const SizedBox(height: 24),
          if (!_codeSent) ...[
            TextField(controller: _name, textCapitalization: TextCapitalization.words, decoration: const InputDecoration(labelText: 'Your name'), autofillHints: const [AutofillHints.name]),
            const SizedBox(height: 14),
            TextField(
              controller: _phone,
              keyboardType: TextInputType.phone,
              inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9 ]')), LengthLimitingTextInputFormatter(10)],
              decoration: const InputDecoration(labelText: 'Mobile number', prefixText: '+267  '),
              autofillHints: const [AutofillHints.telephoneNumberNational],
            ),
            const SizedBox(height: 20),
            FilledButton(onPressed: _busy ? null : _send, child: Text(_busy ? 'Sending…' : 'Send me a login code')),
            const SizedBox(height: 22),
            const Divider(height: 1),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: _busy ? null : () => setState(() => _asProvider = !_asProvider),
              icon: Icon(_asProvider ? Icons.search : Icons.handyman_outlined),
              label: Text(_asProvider ? 'I need a service instead' : 'Join as a service provider'),
            ),
          ] else ...[
            TextField(
              controller: _code,
              keyboardType: TextInputType.number,
              autofillHints: const [AutofillHints.oneTimeCode],
              inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(6)],
              style: const TextStyle(fontSize: 24, letterSpacing: 8, fontWeight: FontWeight.w700),
              decoration: const InputDecoration(labelText: '6-digit code'),
              onChanged: (_) => setState(() {}),
            ),
            if (_devCode != null) ...[
              const SizedBox(height: 8),
              Muted('This server has no SMS yet: your code is $_devCode', size: 13),
            ],
            const SizedBox(height: 14),
            CheckboxListTile(
              value: _terms,
              onChanged: (v) => setState(() => _terms = v ?? false),
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              title: const Text('I agree to the Terms and the Privacy notice', style: TextStyle(fontSize: 14)),
              subtitle: const Text('FixIt uses your number and location only to match you with providers and keep jobs safe.', style: TextStyle(fontSize: 12.5)),
            ),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: _busy || !_terms || _code.text.trim().length != 6 ? null : _verify,
              child: Text(_busy ? 'Checking…' : 'Continue'),
            ),
            TextButton(
              onPressed: _busy || _resendIn > 0 ? null : _send,
              child: Text(_resendIn > 0 ? 'No code? You can ask for a new one in ${_resendIn}s' : 'Send me a new code'),
            ),
            TextButton(onPressed: _busy ? null : () => setState(() => _codeSent = false), child: const Text('Use a different number')),
          ],
        ]),
      ),
    );
  }
}

/// Explains location use before the system prompt, with setting a pin by hand as an equal choice.
class LocationChoiceScreen extends StatefulWidget {
  const LocationChoiceScreen({super.key});
  @override
  State<LocationChoiceScreen> createState() => _LocationChoiceScreenState();
}

class _LocationChoiceScreenState extends State<LocationChoiceScreen> {
  bool _busy = false;

  Future<void> _choose(bool gps) async {
    setState(() => _busy = true);
    LocationAccess? r;
    await attempt(context, () async => r = await context.read<AppState>().chooseLocation(useGps: gps));
    if (!mounted) return;
    setState(() => _busy = false);
    if (gps && r != null && r != LocationAccess.granted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Location is off for FixIt. You can set your pin by tapping the map, or turn location on in Settings.'),
      ));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Spacer(),
            Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(color: Brand.blue.withValues(alpha: 0.1), shape: BoxShape.circle),
              child: const Icon(Icons.my_location, color: Brand.blue, size: 36),
            ),
            const SizedBox(height: 24),
            const Text('Find pros near you', style: TextStyle(fontSize: 28, fontWeight: FontWeight.w800)),
            const SizedBox(height: 12),
            const Text(
              'FixIt uses your location only while the app is open, to show providers near you and guide the one you book to your door.',
              style: TextStyle(fontSize: 16, height: 1.45),
            ),
            const SizedBox(height: 12),
            const Muted('It is never used for ads or sold. You can set your pin by hand instead, and change this any time in Account.'),
            const Spacer(flex: 2),
            FilledButton(onPressed: _busy ? null : () => _choose(true), child: const Text('Use my location')),
            const SizedBox(height: 10),
            OutlinedButton(onPressed: _busy ? null : () => _choose(false), child: const Text('Set my pin by hand')),
          ]),
        ),
      ),
    );
  }
}
