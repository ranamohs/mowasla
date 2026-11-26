import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart' as tiles;
import 'package:google_maps_flutter/google_maps_flutter.dart' as google;
import 'package:latlong2/latlong.dart';

class RiderMapController {
  void Function(LatLng, double)? _moveCamera;
  (LatLng, double)? _pendingMove;

  void move(LatLng target, double zoom) {
    final moveCamera = _moveCamera;
    if (moveCamera == null) {
      _pendingMove = (target, zoom);
    } else {
      moveCamera(target, zoom);
    }
  }

  void _attach(void Function(LatLng, double) moveCamera) {
    _moveCamera = moveCamera;
    final pendingMove = _pendingMove;
    _pendingMove = null;
    if (pendingMove != null) {
      moveCamera(pendingMove.$1, pendingMove.$2);
    }
  }
}

class RiderMapPin {
  const RiderMapPin(this.id, this.point, {this.isStop = false});

  final String id;
  final LatLng point;
  final bool isStop;
}

class RiderMap extends StatefulWidget {
  const RiderMap({
    super.key,
    required this.center,
    required this.zoom,
    this.controller,
    this.onTap,
    this.onCenterChanged,
    this.pins = const [],
  });

  final LatLng center;
  final double zoom;
  final RiderMapController? controller;
  final ValueChanged<LatLng>? onTap;
  final ValueChanged<LatLng>? onCenterChanged;
  final List<RiderMapPin> pins;

  @override
  State<RiderMap> createState() => _RiderMapState();
}

class _RiderMapState extends State<RiderMap> {
  tiles.MapController? _tileController;

  @override
  void dispose() {
    widget.controller?._moveCamera = null;
    _tileController?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final googleMapsSupported =
        !kIsWeb &&
            (defaultTargetPlatform == TargetPlatform.android ||
                defaultTargetPlatform == TargetPlatform.iOS);
    if (googleMapsSupported) {
      return google.GoogleMap(
        initialCameraPosition: google.CameraPosition(
          target: _toGoogle(widget.center),
          zoom: widget.zoom,
        ),
        mapToolbarEnabled: false,
        zoomControlsEnabled: false,
        rotateGesturesEnabled: false,
        tiltGesturesEnabled: false,
        onMapCreated: (controller) {
          if (!mounted) return;
          widget.controller?._attach((point, zoom) {
            controller.moveCamera(
              google.CameraUpdate.newLatLngZoom(_toGoogle(point), zoom),
            );
          });
        },
        onTap: widget.onTap == null
            ? null
            : (point) => widget.onTap!(_fromGoogle(point)),
        onCameraMove: widget.onCenterChanged == null
            ? null
            : (position) =>
            widget.onCenterChanged!(_fromGoogle(position.target)),
        markers: {
          for (final pin in widget.pins)
            google.Marker(
              markerId: google.MarkerId(pin.id),
              position: _toGoogle(pin.point),
              consumeTapEvents: true,
              icon: pin.isStop
                  ? google.BitmapDescriptor.defaultMarkerWithHue(
                google.BitmapDescriptor.hueGreen,
              )
                  : google.BitmapDescriptor.defaultMarker,
            ),
        },
      );
    }

    final tileController = _tileController ??= tiles.MapController();
    return tiles.FlutterMap(
      mapController: tileController,
      options: tiles.MapOptions(
        initialCenter: widget.center,
        initialZoom: widget.zoom,
        interactionOptions: const tiles.InteractionOptions(
          flags: tiles.InteractiveFlag.all & ~tiles.InteractiveFlag.rotate,
        ),
        onMapReady: () => widget.controller?._attach(tileController.move),
        onTap: (_, point) => widget.onTap?.call(point),
        onPositionChanged: (camera, hasGesture) {
          if (hasGesture) widget.onCenterChanged?.call(camera.center);
        },
      ),
      children: [
        tiles.TileLayer(
          urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
          userAgentPackageName: 'com.example.mowsla',
        ),
        tiles.MarkerLayer(
          markers: [
            for (final pin in widget.pins)
              tiles.Marker(
                point: pin.point,
                width: 44,
                height: 44,
                alignment: Alignment.topCenter,
                child: Icon(
                  Icons.location_on_rounded,
                  color: pin.isStop ? const Color(0xFF187548) : Colors.red,
                  size: 38,
                ),
              ),
          ],
        ),
        const tiles.SimpleAttributionWidget(
          source: Text('© OpenStreetMap contributors'),
        ),
      ],
    );
  }

  static google.LatLng _toGoogle(LatLng point) =>
      google.LatLng(point.latitude, point.longitude);

  static LatLng _fromGoogle(google.LatLng point) =>
      LatLng(point.latitude, point.longitude);
}
