import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:geocoding/geocoding.dart';
import 'package:geolocator/geolocator.dart';

import '../../core/models/driver_offer.dart';
import '../../core/models/place.dart';
import '../../core/models/ride_summary.dart';
import '../../core/network/api_client.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/primary_action_button.dart';
import '../auth/data/rider_session_store.dart';
import '../destination/destination_page.dart';
import '../destination/outside_city_destination_page.dart';
import '../notifications/notifications_page.dart';
import 'ride_request_flow_page.dart';

class RideRequestPage extends StatefulWidget {
  const RideRequestPage({
    super.key,
    this.pickupLabel,
    this.pickupLat,
    this.pickupLng,
  });

  final String? pickupLabel;
  final double? pickupLat;
  final double? pickupLng;

  @override
  State<RideRequestPage> createState() => _RideRequestPageState();
}

enum _TripTypeOption {
  oneWay('ذهاب فقط'),
  roundTrip('ذهاب وعودة'),
  multiStop('أكثر من جهة'),
  parcel('الطرود');

  const _TripTypeOption(this.label);

  final String label;
}

class _RideRequestPageState extends State<RideRequestPage> {
  final ApiClient _apiClient = ApiClient();
  final TextEditingController _tripDetailsController = TextEditingController();

  bool _insideCity = true;
  bool _payWithWallet = false;
  bool _isGettingCurrentLocation = false;
  bool _isSubmittingRide = false;
  bool _isCalculatingRouteDistance = false;
  int _vehicleType = 1;
  int _distanceRequestSerial = 0;
  _TripTypeOption _selectedTripType = _TripTypeOption.oneWay;
  List<Place> _selectedDestinations = const [];
  String? _currentLocationLabel;
  double? _pickupLat;
  double? _pickupLng;
  double? _distanceToDestinationKm;

  bool get _isMultiStopTrip => _selectedTripType == _TripTypeOption.multiStop;

  Place? get _primaryDestination =>
      _selectedDestinations.isEmpty ? null : _selectedDestinations.last;

  String get _routeDistanceLabel {
    if (_isCalculatingRouteDistance) return 'جارٍ حساب مسافة الطريق...';
    final distanceKm = _distanceToDestinationKm;
    if (distanceKm == null) return 'مسافة الطريق غير متاحة حالياً';
    final formattedDistance = distanceKm < 1
        ? '${(distanceKm * 1000).round()} م'
        : '${distanceKm.toStringAsFixed(1)} كم';
    return 'مسافة الطريق: $formattedDistance';
  }

  Future<void> _updateDistanceToDestination() async {
    final requestSerial = ++_distanceRequestSerial;
    if (_pickupLat == null ||
        _pickupLng == null ||
        _selectedDestinations.isEmpty) {
      if (mounted) {
        setState(() {
          _distanceToDestinationKm = null;
          _isCalculatingRouteDistance = false;
        });
      }
      return;
    }

    setState(() {
      _isCalculatingRouteDistance = true;
      _distanceToDestinationKm = null;
    });

    final points = [
      {'lat': _pickupLat, 'lng': _pickupLng},
      ..._selectedDestinations.map(
            (place) => {'lat': place.latitude, 'lng': place.longitude},
      ),
    ];

    if (kDebugMode) {
      debugPrint('========== ROUTE DEBUG ==========');
      debugPrint('Pickup: $_pickupLat, $_pickupLng');
      for (final place in _selectedDestinations) {
        debugPrint('Destination: ${place.latitude}, ${place.longitude}');
      }
      debugPrint('Route points: ${jsonEncode(points)}');
    }

    try {
      final response = await _apiClient.get(
        '/route-distance',
        query: {'points': jsonEncode(points)},
      );
      if (kDebugMode) {
        debugPrint('Distance response: $response');
        debugPrint('Provider: ${response['provider'] ?? 'not provided'}');
        debugPrint('Distance km: ${response['distance_km']}');
        debugPrint('=================================');
      }
      final value = response['distance_km'];
      final routeDistanceKm = value is num ? value.toDouble() : null;
      if (!mounted || requestSerial != _distanceRequestSerial) {
        return;
      }

      setState(() {
        _distanceToDestinationKm =
        routeDistanceKm != null &&
            routeDistanceKm.isFinite &&
            routeDistanceKm >= 0
            ? routeDistanceKm
            : null;
        _isCalculatingRouteDistance = false;
      });
    } on ApiException catch (error) {
      if (kDebugMode) {
        debugPrint('ROUTE DEBUG ERROR: ${error.message}');
        debugPrint('=================================');
      }
      if (!mounted || requestSerial != _distanceRequestSerial) {
        return;
      }

      setState(() => _isCalculatingRouteDistance = false);
    }
  }

  String get _destinationSummary {
    if (_selectedDestinations.isEmpty) {
      return 'وجهتك؟';
    }
    if (_selectedDestinations.length == 1) {
      return _selectedDestinations.first.name;
    }
    return _selectedDestinations.map((place) => place.name).join(' ← ');
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (widget.pickupLat != null && widget.pickupLng != null) {
        setState(() {
          _pickupLat = widget.pickupLat;
          _pickupLng = widget.pickupLng;
          _currentLocationLabel = widget.pickupLabel;
        });
        unawaited(_updateDistanceToDestination());
        return;
      }

      final savedPickup = await RiderSessionStore.getPickupLocation();
      if (savedPickup != null && mounted) {
        setState(() {
          _pickupLat = (savedPickup['lat'] as num).toDouble();
          _pickupLng = (savedPickup['lng'] as num).toDouble();
          _currentLocationLabel = savedPickup['label']?.toString();
        });
        unawaited(_updateDistanceToDestination());
        return;
      }

      _refreshCurrentLocation(showErrors: false);
    });
  }

  @override
  void dispose() {
    _tripDetailsController.dispose();
    super.dispose();
  }

  Future<void> _pickDestination() async {
    final result = await Navigator.of(context).push<dynamic>(
      MaterialPageRoute<dynamic>(
        builder: (_) => _insideCity
            ? DestinationPage(
          multiSelect: _isMultiStopTrip,
          initialSelectedPlaces: _selectedDestinations,
        )
            : OutsideCityDestinationPage(
          multiSelect: _isMultiStopTrip,
          initialSelectedPlaces: _selectedDestinations,
        ),
      ),
    );

    if (!mounted || result == null) {
      return;
    }

    if (result is List<Place>) {
      setState(() => _selectedDestinations = List<Place>.from(result));
      unawaited(_updateDistanceToDestination());
      return;
    }

    if (result is Place) {
      setState(() => _selectedDestinations = [result]);
      unawaited(_updateDistanceToDestination());
    }
  }

  void _setTripType(_TripTypeOption option) {
    setState(() {
      _selectedTripType = option;
      if (option == _TripTypeOption.multiStop) {
        return;
      }
      if (_selectedDestinations.length > 1) {
        _selectedDestinations = [_selectedDestinations.last];
      }
    });
    unawaited(_updateDistanceToDestination());
  }

  void _removeDestinationAt(int index) {
    setState(() {
      final updated = List<Place>.from(_selectedDestinations)..removeAt(index);
      _selectedDestinations = updated;
    });
    unawaited(_updateDistanceToDestination());
  }

  Future<void> _handleCurrentLocationTap() async {
    await _refreshCurrentLocation(showErrors: true);
  }

  Future<bool> _refreshCurrentLocation({required bool showErrors}) async {
    if (_isGettingCurrentLocation) {
      return false;
    }

    setState(() => _isGettingCurrentLocation = true);

    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        if (showErrors) {
          _showMessage('فعّلي خدمة الموقع من الجهاز أولًا');
        }
        return false;
      }

      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }

      if (permission == LocationPermission.denied) {
        if (showErrors) {
          _showMessage('تم رفض صلاحية الموقع');
        }
        return false;
      }

      if (permission == LocationPermission.deniedForever) {
        if (showErrors) {
          _showMessage('صلاحية الموقع مرفوضة نهائيًا من إعدادات الجهاز');
        }
        return false;
      }

      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
        ),
      );

      final latitude = position.latitude;
      final longitude = position.longitude;
      if (!latitude.isFinite || !longitude.isFinite ||
          latitude < -90 || latitude > 90 ||
          longitude < -180 || longitude > 180) {
        if (showErrors) _showMessage('إحداثيات الموقع غير صالحة');
        return false;
      }

      String label =
          '${position.latitude.toStringAsFixed(5)}, ${position.longitude.toStringAsFixed(5)}';

      try {
        final placemarks = await placemarkFromCoordinates(
          position.latitude,
          position.longitude,
        );

        if (placemarks.isNotEmpty) {
          final place = placemarks.first;
          final parts = <String>[
            if ((place.street ?? '').trim().isNotEmpty) place.street!.trim(),
            if ((place.subLocality ?? '').trim().isNotEmpty)
              place.subLocality!.trim(),
            if ((place.locality ?? '').trim().isNotEmpty)
              place.locality!.trim(),
          ];

          if (parts.isNotEmpty) {
            label = parts.join('، ');
          }
        }
      } catch (_) {}

      if (!mounted) {
        return false;
      }

      await RiderSessionStore.savePickupLocation(
        label: label,
        lat: latitude,
        lng: longitude,
      );
      if (!mounted) return false;

      setState(() {
        _pickupLat = latitude;
        _pickupLng = longitude;
        _currentLocationLabel = label;
      });
      unawaited(_updateDistanceToDestination());
      return true;
    } catch (_) {
      if (showErrors) {
        _showMessage('ماقدرناش نحدد موقعك الحالي دلوقتي');
      }
      return false;
    } finally {
      if (mounted) {
        setState(() => _isGettingCurrentLocation = false);
      }
    }
  }

  void _showMessage(String message) {
    if (!mounted) {
      return;
    }

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  Future<void> _searchForRide() async {
    if (_isSubmittingRide || _isGettingCurrentLocation) return;

    final pickup = _currentLocationLabel?.trim();
    final token = await RiderSessionStore.token();

    if (token == null || token.isEmpty) {
      _showMessage('سجل الدخول أولًا');
      return;
    }
    if (pickup == null || pickup.isEmpty || _pickupLat == null || _pickupLng == null) {
      _showMessage('حدد موقعك الحالي الأول');
      return;
    }
    if (_primaryDestination == null) {
      _showMessage('حدد وجهتك أولًا');
      return;
    }

    setState(() => _isSubmittingRide = true);

    try {
      if (_selectedTripType == _TripTypeOption.parcel) {
        final response = await _apiClient.post(
          '/deliveries',
          token: token,
          body: {
            'pickup_name': pickup,
            'pickup_lat': _pickupLat,
            'pickup_lng': _pickupLng,
            'dropoff_name': _primaryDestination!.name,
            'dropoff_lat': _primaryDestination!.latitude,
            'dropoff_lng': _primaryDestination!.longitude,
            'title': 'طلب توصيل طرد',
            'parcel_description': _tripDetailsController.text.trim(),
            'payment_method': _payWithWallet ? 'المحفظة' : 'كاش',
          },
        );

        if (!mounted) {
          return;
        }

        final requestData = RideRequestData(
          ride: RideSummary.fromJson(response['delivery'] as Map<String, dynamic>),
          pickup: pickup,
          destination: _primaryDestination!.name,
          tripDetails: _tripDetailsController.text.trim(),
          insideCity: true,
          oneWay: true,
          tripTypeLabel: 'طرود',
          vehicleLabel: 'توصيل',
          paymentLabel: _payWithWallet ? 'المحفظة' : 'كاش',
          driverOffers: const [],
          isDelivery: true,
        );

        await Navigator.of(context).push<void>(
          MaterialPageRoute<void>(
            builder: (_) => RideRequestFlowPage(requestData: requestData),
          ),
        );
        return;
      }

      final response = await _apiClient.post(
        '/rides',
        token: token,
        body: {
          'pickup_name': pickup,
          'pickup_lat': _pickupLat,
          'pickup_lng': _pickupLng,
          'destination_name': _primaryDestination!.name,
          'destination_lat': _primaryDestination!.latitude,
          'destination_lng': _primaryDestination!.longitude,
          if (!_isMultiStopTrip && _selectedDestinations.length == 1)
            'place_id': _primaryDestination!.id,
          if (_selectedDestinations.isNotEmpty)
            'route_stops': _selectedDestinations
                .map(
                  (place) => {
                'id': place.id,
                'name': place.name,
                'category': place.category,
                'scope': place.scope,
                'latitude': place.latitude,
                'longitude': place.longitude,
                'price': place.price,
              },
            )
                .toList(),
          'inside_city': _insideCity,
          'trip_type': _selectedTripType.label,
          'vehicle_type': _vehicleType == 1 ? 'ملاكي' : 'سكوتر',
          'payment_method': _payWithWallet ? 'المحفظة' : 'كاش',
          'trip_details': _tripDetailsController.text.trim(),
        },
      );

      final requestData = RideRequestData(
        ride: RideSummary.fromJson(response['ride'] as Map<String, dynamic>),
        pickup: pickup,
        destination: _destinationSummary,
        tripDetails: _tripDetailsController.text.trim(),
        insideCity: _insideCity,
        oneWay: _selectedTripType == _TripTypeOption.oneWay,
        tripTypeLabel: _selectedTripType.label,
        vehicleLabel: _vehicleType == 1 ? 'ملاكي' : 'سكوتر',
        paymentLabel: _payWithWallet ? 'المحفظة' : 'كاش',
        driverOffers: (response['driver_offers'] as List<dynamic>)
            .map((item) => DriverOffer.fromJson(item as Map<String, dynamic>))
            .toList(),
        isDelivery: false,
      );

      if (!mounted) {
        return;
      }

      await Navigator.of(context).push<void>(
        MaterialPageRoute<void>(
          builder: (_) => RideRequestFlowPage(requestData: requestData),
        ),
      );
    } on ApiException catch (error) {
      if (error.message == 'Invalid token.' || error.message == 'Unauthorized.') {
        await RiderSessionStore.clear();
        if (mounted) {
          Navigator.of(context).pushNamedAndRemoveUntil(
            '/login',
                (route) => false,
          );
        }
        return;
      }
      _showMessage(error.message);
    } finally {
      if (mounted) {
        setState(() => _isSubmittingRide = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.background,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(10, 12, 10, 20),
          children: [
            AppBar(
              backgroundColor: Colors.transparent,
              surfaceTintColor: Colors.transparent,
              elevation: 0,
              automaticallyImplyLeading: false,
              centerTitle: true,
              title: const Text(
                'مواصلة',
                style: TextStyle(
                  color: AppTheme.primary,
                  fontSize: 26,
                  fontWeight: FontWeight.w800,
                ),
              ),
              leading: Padding(
                padding: const EdgeInsetsDirectional.only(start: 4),
                child: GestureDetector(
                  onTap: () => Navigator.of(context).maybePop(),
                  child: _circleIcon(Icons.arrow_back_ios),
                ),
              ),
              actions: [
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: 4),
                  child: GestureDetector(
                    onTap: () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const NotificationsPage(),
                        ),
                      );
                    },
                    child: _circleIcon(Icons.notifications_rounded),
                  ),
                ),
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: 4),
                  child: _circleIcon(Icons.menu_rounded),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: AppTheme.surface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppTheme.primary),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: _toggleButton(
                      label: 'خارج المدينة',
                      selected: !_insideCity,
                      onTap: () {
                        setState(() {
                          _insideCity = false;
                          _selectedDestinations = const [];
                        });
                        unawaited(_updateDistanceToDestination());
                      },
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: _toggleButton(
                      label: 'داخل المدينة',
                      selected: _insideCity,
                      onTap: () {
                        setState(() {
                          _insideCity = true;
                          _selectedDestinations = const [];
                        });
                        unawaited(_updateDistanceToDestination());
                      },
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            const Align(
              alignment: Alignment.centerRight,
              child: Text(
                'نوع المركبة',
                style: TextStyle(
                  color: AppTheme.primary,
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: _vehicleCard(
                    label: 'سكوتر',
                    icon: Icons.two_wheeler_rounded,
                    selected: _vehicleType == 0,
                    onTap: () => setState(() => _vehicleType = 0),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _vehicleCard(
                    label: 'ملاكي',
                    icon: Icons.directions_car_filled_rounded,
                    selected: _vehicleType == 1,
                    onTap: () => setState(() => _vehicleType = 1),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            const Align(
              alignment: Alignment.centerRight,
              child: Text(
                'طريقة الدفع',
                style: TextStyle(
                  color: AppTheme.primary,
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: _vehicleCard(
                    label: 'الدفع كاش',
                    icon: Icons.payments_rounded,
                    selected: !_payWithWallet,
                    onTap: () => setState(() => _payWithWallet = false),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _vehicleCard(
                    label: 'الدفع من المحفظة',
                    icon: Icons.account_balance_wallet_rounded,
                    selected: _payWithWallet,
                    onTap: () => setState(() => _payWithWallet = true),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Directionality(
              textDirection: TextDirection.rtl,
              child: Wrap(
                spacing: 16,
                runSpacing: 10,
                children: [
                  _tripType(
                    label: 'ذهاب فقط',
                    selected: _selectedTripType == _TripTypeOption.oneWay,
                    onTap: () => _setTripType(_TripTypeOption.oneWay),
                  ),
                  const SizedBox(width: 16),
                  _tripType(
                    label: 'ذهاب وعودة',
                    selected: _selectedTripType == _TripTypeOption.roundTrip,
                    onTap: () => _setTripType(_TripTypeOption.roundTrip),
                  ),
                  _tripType(
                    label: 'أكثر من وجهه',
                    selected: _selectedTripType == _TripTypeOption.multiStop,
                    onTap: () => _setTripType(_TripTypeOption.multiStop),
                  ),
                  _tripType(
                    label: 'الطرود',
                    selected: _selectedTripType == _TripTypeOption.parcel,
                    onTap: () => _setTripType(_TripTypeOption.parcel),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            _LocationInput(
              icon: Icons.my_location_rounded,
              hint: _currentLocationLabel ?? 'موقعك الحالي',
              isLoading: _isGettingCurrentLocation,
              onTap: _handleCurrentLocationTap,
            ),
            const SizedBox(height: 12),
            _LocationInput(
              icon: Icons.location_on_rounded,
              hint: _destinationSummary,
              onTap: _pickDestination,
            ),
            if (_primaryDestination != null &&
                _pickupLat != null &&
                _pickupLng != null) ...[
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  Icon(
                    _isCalculatingRouteDistance
                        ? Icons.sync_rounded
                        : Icons.route_rounded,
                    color: AppTheme.primary,
                    size: 16,
                  ),
                  const SizedBox(width: 5),
                  Text(
                    _routeDistanceLabel,
                    style: const TextStyle(
                      color: AppTheme.primary,
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ],
            if (_isMultiStopTrip && _selectedDestinations.isNotEmpty) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppTheme.surface,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppTheme.outline),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      'المحطات المختارة (${_selectedDestinations.length})',
                      style: const TextStyle(
                        color: AppTheme.error,
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 10),
                    ..._selectedDestinations.asMap().entries.map((entry) {
                      final index = entry.key;
                      final place = entry.value;
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Row(
                          children: [
                            GestureDetector(
                              onTap: () => _removeDestinationAt(index),
                              child: const Icon(
                                Icons.close_rounded,
                                color: AppTheme.mutedText,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                '${index + 1}. ${place.name}',
                                textAlign: TextAlign.right,
                                style: const TextStyle(
                                  color: AppTheme.text,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      );
                    }),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 12),
            _EditableLocationInput(
              icon: Icons.segment_rounded,
              hint: _selectedTripType == _TripTypeOption.parcel
                  ? 'وصف الطرد أو محتوى الطلب (اختياري)'
                  : 'إضافة تفاصيل الرحلة (اختياري)',
              controller: _tripDetailsController,
            ),
            const SizedBox(height: 22),
            PrimaryActionButton(
              label: _isSubmittingRide
                  ? 'جارٍ إنشاء الطلب...'
                  : (_selectedTripType == _TripTypeOption.parcel
                  ? 'أرسل طلب الطرد'
                  : 'ابحث عن مواصلة'),
              icon: _selectedTripType == _TripTypeOption.parcel
                  ? Icons.inventory_2_rounded
                  : Icons.search_rounded,
              expanded: true,
              onPressed: _isSubmittingRide ? () {} : () => _searchForRide(),
            ),
          ],
        ),
      ),
    );
  }

  Widget _toggleButton({
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        padding: const EdgeInsets.symmetric(vertical: 14),
        decoration: BoxDecoration(
          color: selected ? AppTheme.primary : Colors.transparent,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Text(
          label,
          textAlign: TextAlign.center,
          style: TextStyle(
            color: selected ? Colors.white : AppTheme.mutedText,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }

  Widget _vehicleCard({
    required String label,
    required IconData icon,
    required bool selected,
    required VoidCallback onTap,
  }) {
    final foregroundColor = selected ? Colors.white : AppTheme.mutedText;

    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        padding: const EdgeInsets.symmetric(vertical: 22),
        decoration: BoxDecoration(
          color: selected ? AppTheme.primary : AppTheme.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: selected ? AppTheme.primary : AppTheme.outline,
          ),
        ),
        child: Column(
          children: [
            Icon(
              icon,
              size: 30,
              color: foregroundColor,
            ),
            const SizedBox(height: 10),
            Text(
              label,
              style: TextStyle(
                color: foregroundColor,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _tripType({
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 18,
            height: 18,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: selected
                  ? AppTheme.primary
                  : AppTheme.subtleSurface,
              border: Border.all(
                color: selected
                    ? AppTheme.primary
                    : const Color(0xFF4B4B4B),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            label,
            style: TextStyle(
              color: selected ? AppTheme.primary : AppTheme.mutedText,
            ),
          ),
        ],
      ),
    );
  }

  Widget _circleIcon(IconData icon) {
    return Container(
      width: 42,
      height: 42,
      decoration: BoxDecoration(
        color: const Color(0xFDE9E8FF),
        shape: BoxShape.circle,
        border: Border.all(color: const Color(0xFF314CFD)),
      ),
      child: Icon(icon, color: Color(0xFF314CFD), size: 22),
    );
  }
}

class _LocationInput extends StatelessWidget {
  const _LocationInput({
    required this.icon,
    required this.hint,
    this.onTap,
    this.isLoading = false,
  });

  final IconData icon;
  final String hint;
  final VoidCallback? onTap;
  final bool isLoading;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 18),
          decoration: BoxDecoration(
            color: AppTheme.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppTheme.outline),
          ),
          child: Row(
            children: [
              Icon(icon, color: AppTheme.primary),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  hint,
                  textAlign: TextAlign.right,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppTheme.mutedText,
                    fontSize: 16,
                  ),
                ),
              ),
              if (isLoading) ...[
                const SizedBox(width: 10),
                const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    valueColor: AlwaysStoppedAnimation<Color>(
                      AppTheme.primary,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _EditableLocationInput extends StatelessWidget {
  const _EditableLocationInput({
    required this.icon,
    required this.hint,
    required this.controller,
  });

  final IconData icon;
  final String hint;
  final TextEditingController controller;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppTheme.outline),
      ),
      child: Row(
        children: [
          Icon(icon, color: AppTheme.primary),
          const SizedBox(width: 10),
          Expanded(
            child: TextField(
              controller: controller,
              textAlign: TextAlign.right,
              style: const TextStyle(color: AppTheme.error, fontSize: 16),
              decoration: InputDecoration(
                hintText: hint,
                hintStyle: const TextStyle(
                  color: AppTheme.mutedText,
                  fontSize: 16,
                ),
                border: InputBorder.none,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
