import 'dart:async';

import 'package:flutter/material.dart';
import 'package:geocoding/geocoding.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

import '../../../../core/widgets/rider_map.dart';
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
  final _mapController = RiderMapController();

  LatLng? _currentSelectedPoint;
  int _geocodeRequestId = 0;
  bool _isConfirming = false;
  bool _userMovedMap = false;
  bool _isMovingToGps = false;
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
    if (_isLoadingCurrentLocation && _currentSelectedPoint != null) return;
    if (!mounted) return;
    _userMovedMap = false;
    setState(() => _isLoadingCurrentLocation = true);

    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        if (mounted)
          _showLocationHint('فعّلي خدمة الموقع أو حركي الخريطة لاختيار مكانك.');
        return;
      }
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        if (mounted)
          _showLocationHint('اسمحي بالوصول للموقع أو اختاري مكانك من الخريطة.');
        return;
      }

      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
        ),
      );
      if (!mounted || _userMovedMap) return;
      final point = LatLng(position.latitude, position.longitude);
      _isMovingToGps = true;
      _mapController.move(point, 16);
      _isMovingToGps = false;
      _selectPoint(point);
    } catch (_) {
      if (mounted)
        _showLocationHint('تعذر تحديد GPS. حركي الخريطة لاختيار موقعك يدويًا.');
    } finally {
      if (mounted) setState(() => _isLoadingCurrentLocation = false);
    }
  }

  void _showLocationHint(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
    if (_currentSelectedPoint == null) {
      setState(() => _locationAddress = 'حركي الخريطة لتحديد موقع الاستلام');
    }
  }

  void _selectPoint(LatLng point) {
    _geocodeDebounce?.cancel();
    final requestId = ++_geocodeRequestId;
    setState(() {
      _currentSelectedPoint = point;
      _isGeocoding = true;
      _locationAddress =
          '${point.latitude.toStringAsFixed(6)}, ${point.longitude.toStringAsFixed(6)}';
    });
    _geocodeDebounce = Timer(const Duration(milliseconds: 500), () {
      _reverseGeocode(point, requestId);
    });
  }

  Future<void> _reverseGeocode(LatLng point, int requestId) async {
    try {
      final placemarks = await placemarkFromCoordinates(
        point.latitude,
        point.longitude,
      );
      if (!mounted || requestId != _geocodeRequestId) return;
      if (placemarks.isNotEmpty) {
        final place = placemarks.first;
        final parts = <String>[
          if ((place.street ?? '').trim().isNotEmpty) place.street!.trim(),
          if ((place.subLocality ?? '').trim().isNotEmpty)
            place.subLocality!.trim(),
          if ((place.locality ?? '').trim().isNotEmpty) place.locality!.trim(),
        ];
        if (parts.isNotEmpty)
          setState(() => _locationAddress = parts.join('، '));
      }
    } catch (_) {
      // Keep exact coordinates as the label if geocoding is unavailable.
    } finally {
      if (mounted && requestId == _geocodeRequestId) {
        setState(() => _isGeocoding = false);
      }
    }
  }

  void _onCenterChanged(LatLng point) {
    if (_isMovingToGps ||
        (_isLoadingCurrentLocation && _currentSelectedPoint == null))
      return;
    if (_currentSelectedPoint != null &&
        (point.latitude - _currentSelectedPoint!.latitude).abs() < 0.0000001 &&
        (point.longitude - _currentSelectedPoint!.longitude).abs() <
            0.0000001) {
      return;
    }
    if (!_isMovingToGps) _userMovedMap = true;
    _selectPoint(point);
  }

  Future<void> _confirmLocation() async {
    final point = _currentSelectedPoint;
    if (_isConfirming) return;
    if (point == null ||
        !point.latitude.isFinite ||
        !point.longitude.isFinite ||
        point.latitude.abs() > 90 ||
        point.longitude.abs() > 180) {
      _showLocationHint('اختاري مكان الاستلام على الخريطة أولًا.');
      return;
    }
    setState(() => _isConfirming = true);
    final label = _locationAddress.trim().isNotEmpty
        ? _locationAddress
        : '${point.latitude.toStringAsFixed(6)}, ${point.longitude.toStringAsFixed(6)}';
    try {
      await RiderSessionStore.savePickupLocation(
        label: label,
        lat: point.latitude,
        lng: point.longitude,
      );
      if (!mounted) return;
      Navigator.pushReplacementNamed(
        context,
        AppRouter.riderHome,
        arguments: {
          'pickupLabel': label,
          'pickupLat': point.latitude,
          'pickupLng': point.longitude,
        },
      );
    } catch (_) {
      if (mounted) _showLocationHint('تعذر حفظ الموقع، حاولي مرة أخرى.');
    } finally {
      if (mounted) setState(() => _isConfirming = false);
    }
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
        body: Column(
          children: [
            Expanded(
              child: Stack(
                children: [
                  RiderMap(
                    controller: _mapController,
                    center: _defaultCenter,
                    zoom: 15,
                    onCenterChanged: _onCenterChanged,
                  ),
                  IgnorePointer(
                    child: Center(
                      child: FractionalTranslation(
                        translation: const Offset(0, -0.5),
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
                  ),
                  Positioned(
                    left: 16,
                    bottom: 42,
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
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 30),
              decoration: const BoxDecoration(
                color: AppTheme.surface,
                borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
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
                    label: _isConfirming
                        ? 'جارٍ الحفظ...'
                        : 'تأكيد الموقع والمتابعة',
                    icon: Icons.arrow_back_ios,
                    onPressed: _confirmLocation,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
