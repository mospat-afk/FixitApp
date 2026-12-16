import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models.dart';
import '../state/app_state.dart';
import 'theme.dart';
import 'widgets.dart';

const _adIcons = <String, IconData>{
  'paint': Icons.format_paint,
  'solar': Icons.solar_power,
  'garden': Icons.yard,
  'tools': Icons.hardware,
  'hire': Icons.construction,
  'shop': Icons.storefront,
};

/// A strip of sponsored ads from local businesses that turns every few seconds.
/// Shown on home screens and while a customer waits, never on offers, trips or reports.
/// Hidden when there are no ads. A view is counted only while the strip is on screen.
class AdBanner extends StatefulWidget {
  const AdBanner({super.key, this.trade});

  /// The service being booked or the provider's trade: ads for it come first.
  final String? trade;

  @override
  State<AdBanner> createState() => _AdBannerState();
}

class _AdBannerState extends State<AdBanner> {
  static const _turn = Duration(seconds: 6);
  final _pages = PageController();
  List<Ad> _ads = [];
  int _index = 0;
  Timer? _timer;
  final _counted = <String>{};

  @override
  void initState() {
    super.initState();
    _load();
    _timer = Timer.periodic(_turn, (_) => _advance());
  }

  Future<void> _load() async {
    try {
      final ads = await context.read<AppState>().ads(trade: widget.trade);
      if (mounted) setState(() => _ads = ads);
    } catch (_) {
      // no ads is fine
    }
  }

  bool get _onScreen => mounted && Visibility.of(context) && (ModalRoute.of(context)?.isCurrent ?? true);

  void _advance() {
    if (_ads.length < 2 || !_onScreen || !_pages.hasClients) return;
    final next = (_index + 1) % _ads.length;
    if (MediaQuery.of(context).disableAnimations) {
      _pages.jumpToPage(next);
    } else {
      _pages.animateToPage(next, duration: const Duration(milliseconds: 450), curve: Curves.easeInOut);
    }
  }

  void _countView() {
    if (_ads.isEmpty || !_onScreen) return;
    final ad = _ads[_index % _ads.length];
    if (_counted.add(ad.id)) context.read<AppState>().adEvent(ad.id, 'view');
  }

  Future<void> _open(Ad ad) async {
    final s = context.read<AppState>();
    s.adEvent(ad.id, 'tap');
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              _Badge(ad: ad, size: 44),
              const SizedBox(width: 12),
              Expanded(child: Text(ad.advertiser, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17))),
            ]),
            const SizedBox(height: 12),
            Text(ad.headline, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 20)),
            if (ad.body.isNotEmpty) ...[const SizedBox(height: 6), Text(ad.body, style: const TextStyle(fontSize: 15))],
            const SizedBox(height: 10),
            Muted(ad.sample ? 'Sponsored · sample ad for the demo: this business is made up.' : 'Sponsored. FixIt does not check offers from advertisers.', size: 12.5),
            const SizedBox(height: 14),
            if (ad.phone != null)
              FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: Color(ad.colorValue), minimumSize: const Size.fromHeight(48)),
                onPressed: ad.sample ? null : () => launchUrl(Uri(scheme: 'tel', path: ad.phone)),
                icon: const Icon(Icons.call),
                label: Text('Call ${ad.advertiser}'),
              ),
            if (ad.url != null) ...[
              const SizedBox(height: 8),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                onPressed: () => launchUrl(Uri.parse(ad.url!), mode: LaunchMode.externalApplication),
                icon: const Icon(Icons.open_in_new),
                label: Text(ad.cta),
              ),
            ],
            if (ad.phone == null && ad.url == null)
              FilledButton(
                style: FilledButton.styleFrom(backgroundColor: Color(ad.colorValue), minimumSize: const Size.fromHeight(48)),
                onPressed: () => Navigator.of(ctx).pop(),
                child: const Text('Got it'),
              ),
          ]),
        ),
      ),
    );
  }

  @override
  void dispose() {
    _timer?.cancel();
    _pages.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_ads.isEmpty) return const SizedBox.shrink();
    WidgetsBinding.instance.addPostFrameCallback((_) => _countView());
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      SizedBox(
        height: 92,
        child: PageView.builder(
          controller: _pages,
          itemCount: _ads.length,
          onPageChanged: (i) => setState(() => _index = i),
          itemBuilder: (_, i) => _AdCard(ad: _ads[i], onTap: () => _open(_ads[i])),
        ),
      ),
      if (_ads.length > 1)
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            for (var i = 0; i < _ads.length; i++)
              AnimatedContainer(
                duration: const Duration(milliseconds: 250),
                margin: const EdgeInsets.symmetric(horizontal: 3),
                width: i == _index ? 16 : 6,
                height: 6,
                decoration: BoxDecoration(color: i == _index ? Brand.mute : const Color(0xFFD5DCE3), borderRadius: BorderRadius.circular(3)),
              ),
          ]),
        ),
    ]);
  }
}

class _AdCard extends StatelessWidget {
  const _AdCard({required this.ad, required this.onTap});
  final Ad ad;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = Color(ad.colorValue);
    return Semantics(
      button: true,
      label: 'Sponsored: ${ad.advertiser}. ${ad.headline}',
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 1),
        child: Material(
          color: color.withValues(alpha: 0.08),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: BorderSide(color: color.withValues(alpha: 0.25))),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
              child: Row(children: [
                _Badge(ad: ad, size: 40),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(
                      ad.sample ? 'Sponsored · sample · ${ad.advertiser}' : 'Sponsored · ${ad.advertiser}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 11.5, color: Brand.mute, fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 2),
                    Text(ad.headline, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5, height: 1.2)),
                  ]),
                ),
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                  decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(10)),
                  child: Text(ad.cta, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 12.5)),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge({required this.ad, required this.size});
  final Ad ad;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(color: Color(ad.colorValue), borderRadius: BorderRadius.circular(size * 0.28)),
        child: Icon(_adIcons[ad.icon] ?? Icons.storefront, color: Colors.white, size: size * 0.55),
      );
}
