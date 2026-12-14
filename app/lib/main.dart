import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'screens/auth.dart';
import 'screens/customer_home.dart';
import 'screens/job_screen.dart';
import 'screens/provider.dart';
import 'screens/provider_apply.dart';
import 'state/app_state.dart';
import 'ui/theme.dart';
import 'ui/widgets.dart';

final messengerKey = GlobalKey<ScaffoldMessengerState>();
final navigatorKey = GlobalKey<NavigatorState>();

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(ChangeNotifierProvider(create: (_) => AppState()..init(), child: const FixItApp()));
}

class FixItApp extends StatelessWidget {
  const FixItApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'FixIt Connect',
        debugShowCheckedModeBanner: false,
        theme: buildTheme(),
        scaffoldMessengerKey: messengerKey,
        navigatorKey: navigatorKey,
        home: const RootGate(),
      );
}

/// Picks the right screen, pauses live updates in the background, and shows notifications.
class RootGate extends StatefulWidget {
  const RootGate({super.key});
  @override
  State<RootGate> createState() => _RootGateState();
}

class _RootGateState extends State<RootGate> with WidgetsBindingObserver {
  StreamSubscription<PushMessage>? _pushSub;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final s = context.read<AppState>();
    _pushSub = s.pushes.listen((m) {
      final customerJob = m.jobId != null && !s.isProvider;
      messengerKey.currentState
        ?..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(
          duration: const Duration(seconds: 5),
          content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(m.title, style: const TextStyle(fontWeight: FontWeight.w800)),
            if (m.body.isNotEmpty) Text(m.body),
          ]),
          action: customerJob
              ? SnackBarAction(
                  label: 'View',
                  onPressed: () => navigatorKey.currentState?.push(MaterialPageRoute(builder: (_) => JobScreen(jobId: m.jobId!))),
                )
              : null,
        ));
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final s = context.read<AppState>();
    if (state == AppLifecycleState.resumed) s.setForeground(true);
    if (state == AppLifecycleState.paused) s.setForeground(false);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _pushSub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    if (!s.ready) return const _Splash();
    if (s.startupError != null && !s.loggedIn) return _Offline(message: s.startupError!, onRetry: s.retryStartup);
    if (!s.loggedIn) return const LoginScreen();
    if (s.isProvider) return const ProviderShell();
    if (s.joinAsProvider) return const ProviderApplicationScreen(fromLogin: true);
    if (s.needsLocationChoice) return const LocationChoiceScreen();
    return const CustomerShell();
  }
}

class _Splash extends StatelessWidget {
  const _Splash();
  @override
  Widget build(BuildContext context) => const Scaffold(
        backgroundColor: Brand.sky,
        body: Center(child: Logo(size: 24)),
      );
}

class _Offline extends StatelessWidget {
  const _Offline({required this.message, required this.onRetry});
  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              const Icon(Icons.wifi_off, size: 48, color: Brand.mute),
              const SizedBox(height: 16),
              Muted(message, align: TextAlign.center, size: 16),
              const SizedBox(height: 20),
              FilledButton(onPressed: onRetry, child: const Text('Try again')),
            ]),
          ),
        ),
      );
}
