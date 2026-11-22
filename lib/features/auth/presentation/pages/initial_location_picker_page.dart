import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geocoding/geocoding.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../app/router/app_router.dart';
import '../../../../core/widgets/primary_action_button.dart';
import '../../data/rider_session_store.dart';

class InitialLocationPickerPage extends StatefulWidget {
  const InitialLocationPickerPage({super.key});

  @override
  State<InitialLocationPickerPage> createState() =>
      _InitialLocationPickerPageState();
}

class _InitialLocationPickerPageState extends State<InitialLocationPickerPage> {
  static const LatLng _defaultCenter = LatLng(29.3084, 30.8428);
  final MapController _mapController = MapController();

  LatLng _currentSelectedPoint = _defaultCenter;
  String _locationAddress = 'جاري تحديد موقعك...';
  bool _isLoadingCurrentLocation = true;
  bool _isGeocoding = false;
  Timer? _geocodeDebounce;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _fetchCurrentLocation();
    });
  }

  @override
  void dispose() {
    _geocodeDebounce?.cancel();
    super.dispose();
  }

  Future<void> _fetchCurrentLocation() async {
    setState(() => _isLoadingCurrentLocation = true);

    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        _onLocationResolved(_defaultCenter, fallbackAddress: 'الفيوم، مصر');
        return;
      }

      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }

      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        _onLocationResolved(_defaultCenter, fallbackAddress: 'الفيوم، مصر');
        return;
      }

      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
        ),
      );

      final point = LatLng(position.latitude, position.longitude);
      _mapController.move(point, 16.0);
      await _reverseGeocode(point);
    } catch (_) {
      _onLocationResolved(_defaultCenter, fallbackAddress: 'الفيوم، مصر');
    } finally {
      if (mounted) {
        setState(() => _isLoadingCurrentLocation = false);
      }
    }
  }

  void _onLocationResolved(LatLng point, {required String fallbackAddress}) {
    if (!mounted) return;
    setState(() {
      _currentSelectedPoint = point;
      _locationAddress = fallbackAddress;
      _isLoadingCurrentLocation = false;
    });
    _mapController.move(point, 15.0);
  }

  Future<void> _reverseGeocode(LatLng point) async {
    setState(() {
      _currentSelectedPoint = point;
      _isGeocoding = true;
    });

    try {
      final placemarks = await placemarkFromCoordinates(
        point.latitude,
        point.longitude,
      );

      if (!mounted) return;

      if (placemarks.isNotEmpty) {
        final place = placemarks.first;
        final parts = <String>[
          if ((place.street ?? '').trim().isNotEmpty) place.street!.trim(),
          if ((place.subLocality ?? '').trim().isNotEmpty)
            place.subLocality!.trim(),
          if ((place.locality ?? '').trim().isNotEmpty)
            place.locality!.trim(),
        ];

        setState(() {
          _locationAddress = parts.isNotEmpty
              ? parts.join('، ')
              : '${point.latitude.toStringAsFixed(4)}, ${point.longitude.toStringAsFixed(4)}';
        });
      } else {
        setState(() {
          _locationAddress =
          '${point.latitude.toStringAsFixed(4)}, ${point.longitude.toStringAsFixed(4)}';
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _locationAddress =
          '${point.latitude.toStringAsFixed(4)}, ${point.longitude.toStringAsFixed(4)}';
        });
      }
    } finally {
      if (mounted) {
        setState(() => _isGeocoding = false);
      }
    }
  }

  void _onPositionChanged(MapCamera camera, bool hasGesture) {
    if (hasGesture) {
      _currentSelectedPoint = camera.center;
      _geocodeDebounce?.cancel();
      _geocodeDebounce = Timer(const Duration(milliseconds: 500), () {
        _reverseGeocode(camera.center);
      });
    }
  }

  Future<void> _confirmLocation() async {
    await RiderSessionStore.savePickupLocation(
      label: _locationAddress,
      lat: _currentSelectedPoint.latitude,
      lng: _currentSelectedPoint.longitude,
    );

    if (!mounted) return;

    Navigator.pushReplacementNamed(
      context,
      AppRouter.riderHome,
      arguments: {
        'pickupLabel': _locationAddress,
        'pickupLat': _currentSelectedPoint.latitude,
        'pickupLng': _currentSelectedPoint.longitude,
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(
          surfaceTintColor: Colors.transparent,
          centerTitle: true,
          elevation: 0,
          title: const Text(
            'حدد موقعك الحالي',
            style: TextStyle(
              color: Colors.black,
              fontWeight: FontWeight.w700,
              fontSize: 18,
            ),
          ),
        ),
        body: Stack(
          children: [
            FlutterMap(
              mapController: _mapController,
              options: MapOptions(
                initialCenter: _currentSelectedPoint,
                initialZoom: 15.0,
                onPositionChanged: _onPositionChanged,
              ),
              children: [
                TileLayer(
                  urlTemplate:
                  'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                  userAgentPackageName: 'com.example.mowsla',
                ),
              ],
            ),
            Center(
              child: Padding(
                padding: const EdgeInsets.only(bottom: 36),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: AppTheme.accent,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: AppTheme.primary),
                      ),
                      child: const Text(
                        'حرك الخريطة لاختيار موقعك',
                        style: TextStyle(
                          color: AppTheme.text,
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    const Icon(
                      Icons.location_pin,
                      size: 48,
                      color: AppTheme.primary,
                    ),
                  ],
                ),
              ),
            ),
            Positioned(
              left: 16,
              bottom: 180,
              child: FloatingActionButton(
                mini: true,
                backgroundColor: AppTheme.surface,
                onPressed: _isLoadingCurrentLocation
                    ? null
                    : _fetchCurrentLocation,
                child: _isLoadingCurrentLocation
                    ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: AppTheme.primary,
                  ),
                )
                    : const Icon(
                  Icons.my_location_rounded,
                  color: AppTheme.primary,
                ),
              ),
            ),
            Positioned(
              right: 0,
              left: 0,
              bottom: 0,
              child: Container(
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 30),
                decoration: const BoxDecoration(
                  color: AppTheme.surface,
                  borderRadius: BorderRadius.vertical(
                    top: Radius.circular(24),
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black54,
                      blurRadius: 16,
                      offset: Offset(0, -4),
                    ),
                  ],
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        const Icon(
                          Icons.place_rounded,
                          color: AppTheme.primary,
                          size: 26,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _isGeocoding
                              ? const Row(
                            children: [
                              SizedBox(
                                width: 14,
                                height: 14,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: AppTheme.primary,
                                ),
                              ),
                              SizedBox(width: 8),
                              Text(
                                'جارٍ جلب العنوان...',
                                style: TextStyle(
                                  color: AppTheme.mutedText,
                                  fontSize: 14,
                                ),
                              ),
                            ],
                          )
                              : Text(
                            _locationAddress,
                            style: const TextStyle(
                              color: Colors.black54,
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                            ),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),
                    PrimaryActionButton(
                      label: 'تأكيد الموقع والمتابعة',
                      icon: Icons.arrow_back_ios,
                      onPressed: _confirmLocation,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
