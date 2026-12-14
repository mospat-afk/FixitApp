import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../config.dart';
import 'theme.dart';
import 'widgets.dart';

/// A map that frames [frame] whenever [frameKey] changes, so live updates
/// don't fight the person's own panning and zooming.
class FixMap extends StatefulWidget {
  const FixMap({
    super.key,
    required this.frame,
    required this.frameKey,
    this.markers = const [],
    this.lines = const [],
    this.circles = const [],
    this.onTap,
    this.height = 220,
    this.caption,
    this.maxZoom = 16,
  });

  final List<LatLng> frame;
  final String frameKey;
  final List<Marker> markers;
  final List<Polyline> lines;
  final List<CircleMarker> circles;
  final void Function(LatLng point)? onTap;
  final double height;
  final String? caption;
  final double maxZoom;

  @override
  State<FixMap> createState() => _FixMapState();
}

class _FixMapState extends State<FixMap> {
  final _controller = MapController();
  bool _ready = false;

  CameraFit? _fit() {
    if (widget.frame.length < 2) return null;
    return CameraFit.coordinates(coordinates: widget.frame, padding: const EdgeInsets.all(48), maxZoom: widget.maxZoom);
  }

  void _reframe() {
    if (!_ready || widget.frame.isEmpty) return;
    final fit = _fit();
    if (fit != null) {
      _controller.fitCamera(fit);
    } else {
      _controller.move(widget.frame.first, 14);
    }
  }

  @override
  void didUpdateWidget(covariant FixMap old) {
    super.didUpdateWidget(old);
    if (old.frameKey != widget.frameKey) WidgetsBinding.instance.addPostFrameCallback((_) => _reframe());
  }

  @override
  Widget build(BuildContext context) {
    final center = widget.frame.isNotEmpty ? widget.frame.first : AppConfig.defaultCenter;
    return ClipRRect(
      borderRadius: BorderRadius.circular(18),
      child: SizedBox(
        height: widget.height,
        child: Stack(children: [
          FlutterMap(
            mapController: _controller,
            options: MapOptions(
              initialCenter: center,
              initialZoom: 14,
              initialCameraFit: _fit(),
              minZoom: 9,
              maxZoom: 18,
              onMapReady: () => _ready = true,
              onTap: widget.onTap == null ? null : (_, p) => widget.onTap!(p),
              interactionOptions: const InteractionOptions(flags: InteractiveFlag.all & ~InteractiveFlag.rotate),
            ),
            children: [
              TileLayer(urlTemplate: AppConfig.tileUrl, userAgentPackageName: AppConfig.userAgentPackage),
              if (widget.circles.isNotEmpty) CircleLayer(circles: widget.circles),
              if (widget.lines.isNotEmpty) PolylineLayer(polylines: widget.lines),
              if (widget.markers.isNotEmpty) MarkerLayer(markers: widget.markers),
              const RichAttributionWidget(attributions: [TextSourceAttribution('OpenStreetMap contributors')]),
            ],
          ),
          if (widget.caption != null)
            Positioned(
              left: 10,
              bottom: 10,
              right: 60,
              child: Align(
                alignment: Alignment.centerLeft,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.92), borderRadius: BorderRadius.circular(8)),
                  child: Text(widget.caption!, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: Color(0xFF3B4652))),
                ),
              ),
            ),
          Positioned(
            right: 10,
            top: 10,
            child: Material(
              color: Colors.white,
              shape: const CircleBorder(),
              elevation: 2,
              child: IconButton(icon: const Icon(Icons.center_focus_strong, size: 20), tooltip: 'Recenter', onPressed: _reframe),
            ),
          ),
        ]),
      ),
    );
  }
}

// ---------------------------------------------------------------- markers

Marker meMarker(LatLng p) => Marker(
      point: p,
      width: 26,
      height: 26,
      child: Container(
        decoration: BoxDecoration(
          color: Brand.blue,
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white, width: 3),
          boxShadow: [BoxShadow(color: Brand.blue.withValues(alpha: 0.35), blurRadius: 10, spreadRadius: 4)],
        ),
      ),
    );

Marker pinMarker(LatLng p) => Marker(
      point: p,
      width: 40,
      height: 40,
      alignment: Alignment.topCenter,
      child: const Icon(Icons.location_on, color: Brand.red, size: 40),
    );

Marker providerMarker(LatLng p, String name, Color color) => Marker(
      point: p,
      width: 40,
      height: 40,
      child: Container(
        alignment: Alignment.center,
        decoration: BoxDecoration(color: color, shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 3), boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 6)]),
        child: Text(initials(name), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 13)),
      ),
    );

/// A provider shown before booking: a dot inside a 500 m haze, because the server rounds it.
List<CircleMarker> fuzzyProvider(LatLng p, Color color) => [
      CircleMarker(point: p, radius: 300, useRadiusInMeter: true, color: color.withValues(alpha: 0.14)),
      CircleMarker(point: p, radius: 5, color: color, borderColor: Colors.white, borderStrokeWidth: 2),
    ];

Polyline trailLine(List<LatLng> pts) => Polyline(points: pts, color: Brand.orange, strokeWidth: 5);

/// A straight guide line; a routing API draws the real road route in production.
Polyline guideLine(LatLng a, LatLng b) =>
    Polyline(points: [a, b], color: Brand.navy, strokeWidth: 3, pattern: StrokePattern.dashed(segments: const [8, 8]));
