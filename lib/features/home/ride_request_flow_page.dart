import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../app/router/app_router.dart';
import '../../core/models/driver_offer.dart';
import '../../core/models/ride_summary.dart';
import '../../core/network/api_client.dart';
import '../../core/services/notification_service.dart';
import '../auth/data/rider_session_store.dart';
import '../profile/profile_state.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

class RideRequestData {
  const RideRequestData({
    required this.ride,
    required this.pickup,
    required this.destination,
    required this.tripDetails,
    required this.insideCity,
    required this.oneWay,
    required this.tripTypeLabel,
    required this.vehicleLabel,
    required this.paymentLabel,
    required this.driverOffers,
    this.isDelivery = false,
  });

  final RideSummary ride;
  final String pickup;
  final String destination;
  final String tripDetails;
  final bool insideCity;
  final bool oneWay;
  final String tripTypeLabel;
  final String vehicleLabel;
  final String paymentLabel;
  final List<DriverOffer> driverOffers;
  final bool isDelivery;
}

class RideRequestFlowPage extends StatefulWidget {
  const RideRequestFlowPage({super.key, required this.requestData});

  final RideRequestData requestData;

  @override
  State<RideRequestFlowPage> createState() => _RideRequestFlowPageState();
}

enum _TripStage {
  searching,
  offerFound,
  driverRequested, // driver self-accepted, waiting for rider to confirm
  driverAssigned,
  arrived,
  onTrip,
  completed,
  noDrivers,
}

class _RideRequestFlowPageState extends State<RideRequestFlowPage> {
  final ApiClient _apiClient = ApiClient();
  final AudioPlayer _buttonSoundPlayer = AudioPlayer();

  Timer? _searchTimer;
  Timer? _ridePollingTimer;
  late RideSummary _ride;
  late List<DriverOffer> _offers;

  DriverOffer? _selectedDriver;
  int _currentOfferIndex = 0;
  _TripStage _tripStage = _TripStage.searching;
  bool _isBusy = false;
  bool _isSyncing = false;
  bool _ratingPromptShown = false;
  bool _driverAcceptedShown = false;
  bool _driverRequestedShown = false;
  bool _cancellationHandled = false;
  bool _tripStartedAfterArrivalShown = false;
  bool _onTripNotified = false;
  bool _walletCreditShown = false;
  double _pendingWalletCreditAmount = 0;

  String get _resourceBasePath =>
      widget.requestData.isDelivery ? '/deliveries' : '/rides';
  String get _payloadKey => widget.requestData.isDelivery ? 'delivery' : 'ride';
  String get _tripLabel =>
      widget.requestData.isDelivery ? 'طلب التوصيل' : 'الرحلة';

  DriverOffer? get _currentOffer {
    if (_currentOfferIndex < 0 || _currentOfferIndex >= _offers.length) {
      return null;
    }
    return _offers[_currentOfferIndex];
  }

  @override
  void initState() {
    super.initState();
    _ride = widget.requestData.ride;
    _offers = List<DriverOffer>.from(widget.requestData.driverOffers);
    // Always start with searching — wait for a driver to self-accept.
    // The driverRequested card is shown once the API returns status = 'accepted'.
    _tripStage = _TripStage.searching;
    _startRidePolling();
  }

  @override
  void dispose() {
    _searchTimer?.cancel();
    _ridePollingTimer?.cancel();
    _buttonSoundPlayer.dispose();
    super.dispose();
  }

  Future<void> _playButtonSound() async {
    try {
      await _buttonSoundPlayer.stop();
      await _buttonSoundPlayer.play(
        AssetSource('sounds/ride_step_bell.wav'),
        volume: 1,
      );
    } catch (_) {}
  }

  Future<void> _playSoundThen(FutureOr<void> Function() action) async {
    await _playButtonSound();
    await action();
  }

  void _startRidePolling() {
    _ridePollingTimer?.cancel();
    _syncRideState();
    _ridePollingTimer = Timer.periodic(
      const Duration(milliseconds: 1500),
          (_) => _syncRideState(),
    );
  }

  void _resetSearchingState() {
    if (!mounted) {
      return;
    }
    setState(() => _tripStage = _TripStage.searching);
  }

  Future<void> _syncRideState() async {
    if (_isSyncing) return;
    _isSyncing = true;

    RideSummary? ride;
    DriverOffer? driver;
    String? pendingNotification;

    try {
      final token = await RiderSessionStore.token();
      if (token == null || token.isEmpty || !mounted) return;

      final response = await _apiClient.get(
        '$_resourceBasePath/${_ride.id}',
        token: token,
      );
      ride = RideSummary.fromJson(
        response[_payloadKey] as Map<String, dynamic>,
      );
      final driverJson = response['driver'] as Map<String, dynamic>?;
      driver = driverJson == null ? null : _driverFromApiSafe(driverJson);

      // Check if rider wallet balance increased (driver transferred change).
      final riderJson = response['rider'] as Map<String, dynamic>?;
      final freshBalance = (riderJson?['wallet_balance'] as num?)?.toDouble();
      final cachedBalance = ProfileState.instance.walletBalance;
      if (freshBalance != null &&
          freshBalance > cachedBalance &&
          !_walletCreditShown) {
        _walletCreditShown = true;
        final addedAmount = freshBalance - cachedBalance;
        ProfileState.instance.updateFromApi(riderJson!);
        final savedUser = await RiderSessionStore.user();
        if (savedUser != null) {
          final updated = Map<String, dynamic>.from(savedUser)
            ..['wallet_balance'] = freshBalance;
          final savedToken = await RiderSessionStore.token();
          if (savedToken != null) {
            await RiderSessionStore.save(token: savedToken, user: updated);
          }
        }
        pendingNotification = 'wallet_credited';
        // Store the added amount for the notification message.
        _pendingWalletCreditAmount = addedAmount;
      }

      if (!mounted) return;

      setState(() {
        _ride = ride!;
        if (driver != null) {
          _selectedDriver = driver;
        }
        _tripStage = _stageFromStatus(ride.status);
      });

      // Decide which notification to fire — done AFTER releasing the sync lock.
      if (ride.status == 'accepted' && !_driverRequestedShown) {
        _driverRequestedShown = true;
        pendingNotification = 'accepted';
      } else if (driver != null &&
          ride.status == 'driver_assigned' &&
          !_driverAcceptedShown) {
        _driverAcceptedShown = true;
        pendingNotification = 'driver_assigned';
      } else if (ride.status == 'arrived' && !_tripStartedAfterArrivalShown) {
        _tripStartedAfterArrivalShown = true;
        pendingNotification = 'arrived';
      } else if (ride.status == 'on_trip' && !_onTripNotified) {
        _onTripNotified = true;
        pendingNotification = 'on_trip';
      } else if (ride.status == 'completed' && !_ratingPromptShown) {
        _ratingPromptShown = true;
        pendingNotification = 'completed';
      }

      if (ride.status == 'cancelled' && !_cancellationHandled) {
        _cancellationHandled = true;
        pendingNotification ??= 'cancelled';
      }

      if (ride.status == 'cancelled' || ride.status == 'completed') {
        _ridePollingTimer?.cancel();
      }
    } on ApiException {
      // Keep the current UI state when polling fails.
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('خطأ غير متوقع: $e')));
      }
    } finally {
      // Always release the lock before doing any async notifications.
      _isSyncing = false;
    }

    // Fire notifications outside the sync lock so polls aren't blocked.
    if (pendingNotification == null || ride == null || !mounted) return;

    switch (pendingNotification) {
      case 'accepted':
        unawaited(
          NotificationService.instance.showDriverAccepted(driver?.name ?? ''),
        );
        await _playButtonSound();
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'سائق قبل $_tripLabel — السعر: ${_ride.estimatedFare.toStringAsFixed(0)} جنيه${driver != null ? ' الكابتن: ${driver.name}' : ''}',
              ),
              duration: const Duration(seconds: 4),
            ),
          );
        }
      case 'driver_assigned':
        unawaited(
          NotificationService.instance.showRideConfirmed(driver?.name ?? ''),
        );
        await _showDriverAcceptedMessage(driver!);
      case 'arrived':
        unawaited(NotificationService.instance.showDriverArrived());
        await _showTripStartedMessage();
      case 'on_trip':
        unawaited(NotificationService.instance.showTripStarted());
        await _playButtonSound();
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('الرحلة بدأت — استمتع برحلتك!'),
              duration: Duration(seconds: 3),
            ),
          );
        }
      case 'completed':
        unawaited(NotificationService.instance.showTripCompleted());
        await _showTripCompletedWithFareMessage();
    // Wait for rider payment confirmation from the completed card.
      case 'wallet_credited':
        await _playButtonSound();
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'تم إضافة ${_pendingWalletCreditAmount.toStringAsFixed(2)} جنيه إلى محفظتك كباقي المبلغ',
              ),
              backgroundColor: const Color(0xFFE3F3E9),
              duration: const Duration(seconds: 5),
            ),
          );
        }
      case 'cancelled':
        unawaited(NotificationService.instance.showRideCancelled());
        _handleRideCancelled();
    }
  }

  Future<void> _showTripCompletedWithFareMessage() async {
    if (!mounted) {
      return;
    }

    await _playButtonSound();
    if (!mounted) {
      return;
    }

    final fareText = '${_ride.estimatedFare.toStringAsFixed(0)} جنيه';
    final message = widget.requestData.isDelivery
        ? 'تم توصيل الطلب بنجاح — المبلغ: $fareText'
        : 'تم إنهاء الرحلة بنجاح — المبلغ: $fareText';

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), duration: const Duration(seconds: 4)),
    );
  }

  /// Safe wrapper around [_driverFromApi] that returns null instead of throwing.
  DriverOffer? _driverFromApiSafe(Map<String, dynamic> json) {
    try {
      return _driverFromApi(json);
    } catch (_) {
      return null;
    }
  }

  DriverOffer _driverFromApi(Map<String, dynamic> json) {
    final id = json['id'];
    return DriverOffer(
      id: id is int ? id : int.parse(id.toString()),
      name: (json['name'] as String?) ?? 'الكابتن',
      phone: (json['phone'] as String?) ?? '',
      rating: (json['rating'] as num?)?.toDouble() ?? 0.0,
      vehicleType: json['vehicle_type'] as String?,
      vehicleModel: json['vehicle_model'] as String?,
      plateNumber: json['plate_number'] as String?,
      etaMinutes: (json['eta_minutes'] as num?)?.toInt() ?? 0,
      distanceKm:
      (json['distance_km'] as num?)?.toDouble() ??
          _selectedDriver?.distanceKm ??
          0,
      fare: _ride.estimatedFare,
    );
  }

  _TripStage _stageFromStatus(String status) {
    switch (status) {
      case 'accepted':
      // Driver self-accepted; rider needs to confirm.
        return _TripStage.driverRequested;
      case 'driver_assigned':
        return _TripStage.driverAssigned;
      case 'arrived':
        return _TripStage.arrived;
      case 'on_trip':
        return _TripStage.onTrip;
      case 'completed':
        return _TripStage.completed;
      default:
      // If status is still pending but we already have a selected driver,
      // keep driverAssigned so the UI doesn't regress.
        if (_selectedDriver != null) {
          return _TripStage.driverAssigned;
        }
        return _tripStage;
    }
  }

  Future<void> _showDriverAcceptedMessage(DriverOffer driver) async {
    if (!mounted) {
      return;
    }

    await _playButtonSound();
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('في سائق قبل رحلتك: ${driver.name}')),
    );
  }

  Future<void> _showTripStartedMessage() async {
    if (!mounted) {
      return;
    }

    await _playButtonSound();
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('السائق وصل وبدأت الرحلة')));
  }

  void _handleRideCancelled() {
    if (!mounted) {
      return;
    }

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('تم إلغاء الرحلة من الطرف الآخر')),
    );
    Navigator.of(context).pop();
  }

  Future<void> _showRatingDialog() async {
    final token = await RiderSessionStore.token();
    if (token == null || token.isEmpty || !mounted) {
      return;
    }

    int selectedScore = 5;
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              insetPadding: const EdgeInsets.symmetric(
                horizontal: 34,
                vertical: 40,
              ),
              title: const Text('قيّم السائق', textAlign: TextAlign.center),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text(
                      'اختار تقييمك للكابتن بعد انتهاء الرحلة',
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 16),
                    Wrap(
                      alignment: WrapAlignment.center,
                      spacing: 0,
                      runSpacing: 0,
                      children: List.generate(5, (index) {
                        final star = index + 1;
                        return IconButton(
                          constraints: const BoxConstraints(
                            minWidth: 38,
                            minHeight: 38,
                          ),
                          padding: const EdgeInsets.all(2),
                          onPressed: () =>
                              setDialogState(() => selectedScore = star),
                          icon: Icon(
                            star <= selectedScore
                                ? Icons.star_rounded
                                : Icons.star_border_rounded,
                            color: Colors.amber,
                          ),
                        );
                      }),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('تخطي'),
                ),
                FilledButton(
                  onPressed: () async {
                    try {
                      await _apiClient.post(
                        '/rides/${_ride.id}/rate',
                        token: token,
                        body: {'score': selectedScore},
                      );
                    } on ApiException catch (error) {
                      if (context.mounted) {
                        ScaffoldMessenger.of(
                          context,
                        ).showSnackBar(SnackBar(content: Text(error.message)));
                      }
                    } finally {
                      if (context.mounted) {
                        Navigator.of(context).pop();
                      }
                    }
                  },
                  child: const Text('إرسال التقييم'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Future<void> _assignDriver(DriverOffer offer) async {
    final token = await RiderSessionStore.token();
    if (token == null) {
      return;
    }

    setState(() => _isBusy = true);

    try {
      final response = await _apiClient.post(
        '$_resourceBasePath/${_ride.id}/assign-driver',
        token: token,
        body: {'driver_id': offer.id},
      );

      _ride = RideSummary.fromJson(
        response[_payloadKey] as Map<String, dynamic>,
      );
      _selectedDriver = offer;
      setState(() => _tripStage = _TripStage.driverAssigned);
    } on ApiException catch (error) {
      if (!mounted) {
        return;
      }

      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(error.message)));
    } finally {
      if (mounted) {
        setState(() => _isBusy = false);
      }
    }
  }

  Future<void> _skipCurrentDriver() async {
    if (_isBusy) {
      return;
    }

    setState(() {
      _currentOfferIndex += 1;
    });
    _resetSearchingState();
  }

  Future<void> _cancelRide() async {
    if (_isBusy) {
      return;
    }

    final shouldChargeFee =
        !widget.requestData.isDelivery &&
            const {
              'accepted',
              'driver_assigned',
              'arrived',
              'on_trip',
            }.contains(_ride.status);

    if (mounted) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) {
          return AlertDialog(
            title: const Text('تأكيد إلغاء الرحلة'),
            content: Text(
              shouldChargeFee
                  ? 'لو ألغيت الرحلة الآن بعد قبول السائق، سيتم خصم 5 جنيه من محفظتك وتحويلها إلى محفظة السائق. يمكن أن تصبح محفظتك بالسالب إذا لم يكن فيها رصيد كافٍ.'
                  : 'هل تريد إلغاء الرحلة؟',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(false),
                child: const Text('رجوع'),
              ),
              ElevatedButton(
                onPressed: () => Navigator.of(context).pop(true),
                child: const Text('تأكيد الإلغاء'),
              ),
            ],
          );
        },
      );

      if (confirmed != true) {
        return;
      }
    }

    final token = await RiderSessionStore.token();
    if (token == null) {
      if (mounted) {
        Navigator.of(context).pop();
      }
      return;
    }

    setState(() => _isBusy = true);
    try {
      final response = await _apiClient.post(
        '$_resourceBasePath/${_ride.id}/status',
        token: token,
        body: {'status': 'cancelled'},
      );
      final riderJson = response['rider'] as Map<String, dynamic>?;
      final feeApplied = response['cancellation_fee_applied'] == true;
      final feeAmount = (response['cancellation_fee'] as num?)?.toDouble() ?? 0;

      if (riderJson != null) {
        ProfileState.instance.updateFromApi(riderJson);
        final savedUser = await RiderSessionStore.user();
        final savedToken = await RiderSessionStore.token();
        if (savedUser != null && savedToken != null) {
          final updatedUser = Map<String, dynamic>.from(savedUser)
            ..addAll(riderJson);
          await RiderSessionStore.save(token: savedToken, user: updatedUser);
        }
      }

      _cancellationHandled = true;
      if (mounted) {
        final message = feeApplied
            ? 'تم إلغاء الرحلة وخصم ${feeAmount.toStringAsFixed(0)} جنيه من محفظتك.'
            : 'تم إلغاء الرحلة بنجاح.';
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(message)));
      }
    } on ApiException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(error.message)));
      }
    } finally {
      if (mounted) {
        Navigator.of(context).pop();
      }
    }
  }

  Future<void> _handlePaymentConfirmed() async {
    if (_isBusy || !mounted) {
      return;
    }

    setState(() => _isBusy = true);
    try {
      if (!widget.requestData.isDelivery) {
        await _showRatingDialog();
      }
      if (!mounted) {
        return;
      }
      Navigator.of(
        context,
      ).pushNamedAndRemoveUntil(AppRouter.riderHome, (route) => false);
    } finally {
      if (mounted) {
        setState(() => _isBusy = false);
      }
    }
  }

  String get _pageTitle {
    switch (_tripStage) {
      case _TripStage.searching:
        return 'البحث عن سائق';
      case _TripStage.offerFound:
      case _TripStage.noDrivers:
        return 'البحث عن سائق';
      case _TripStage.driverRequested:
        return widget.requestData.isDelivery
            ? 'سائق متاح لطلبك'
            : 'سائق متاح لرحلتك';
      case _TripStage.driverAssigned:
      case _TripStage.arrived:
      case _TripStage.onTrip:
      case _TripStage.completed:
        return widget.requestData.isDelivery
            ? 'متابعة طلب التوصيل'
            : 'متابعة الرحلة';
    }
  }

  String get _heroMessage {
    switch (_tripStage) {
      case _TripStage.searching:
        return widget.requestData.isDelivery
            ? 'انتظر من فضلك...\nجارٍ إرسال طلب التوصيل إلى السائقين المتاحين'
            : 'انتظر من فضلك...\nجارٍ إرسال طلبك إلى السائقين المتاحين';
      case _TripStage.offerFound:
        return widget.requestData.isDelivery
            ? 'تم العثور على سائق مناسب لطلبك'
            : 'تم العثور على سائق مناسب لرحلتك';
      case _TripStage.driverRequested:
        return widget.requestData.isDelivery
            ? 'سائق قبل طلبك — هل تؤكد؟'
            : 'سائق قبل رحلتك — هل تؤكد؟';
      case _TripStage.driverAssigned:
        return widget.requestData.isDelivery
            ? 'الكابتن في طريقه لاستلام الطرد'
            : 'الكابتن في الطريق';
      case _TripStage.arrived:
        return widget.requestData.isDelivery
            ? 'الكابتن وصل لاستلام الطرد'
            : 'الكابتن وصل لمكانك';
      case _TripStage.onTrip:
        return widget.requestData.isDelivery
            ? 'طلب التوصيل قيد التنفيذ الآن'
            : 'الرحلة بدأت بالفعل';
      case _TripStage.completed:
        return widget.requestData.isDelivery
            ? 'تم توصيل الطرد بنجاح'
            : 'تم الوصول بنجاح';
      case _TripStage.noDrivers:
        return 'لا يوجد سائق متاح حاليا';
    }
  }

  @override
  Widget build(BuildContext context) {
    final driver = _selectedDriver ?? _currentOffer;

    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        backgroundColor: AppTheme.background,
        surfaceTintColor: Colors.transparent,
        title: Text(_pageTitle),
        centerTitle: true,
        automaticallyImplyLeading: false,
      ),
      body: Stack(
        children: [
          Positioned.fill(
            child: _FullScreenMapBackground(
              destinationLat: _ride.destinationLat,
              destinationLng: _ride.destinationLng,
            ),
          ),
          Positioned.fill(
            child: Container(
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Color(0x26FFFFFF),
                    Color(0x99F6F8FC),
                    AppTheme.background,
                  ],
                ),
              ),
            ),
          ),
          SafeArea(
            top: false,
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 20),
              child: Column(
                children: [
                  _HeroStatusCard(message: _heroMessage),
                  const SizedBox(height: 12),
                  _TripSummaryBar(
                    fare: _ride.estimatedFare,
                    tripTypeLabel: widget.requestData.tripTypeLabel,
                    vehicleLabel: widget.requestData.vehicleLabel,
                    paymentLabel: widget.requestData.paymentLabel,
                  ),
                  const SizedBox(height: 12),
                  _EtaOverviewCard(
                    driverEtaMinutes: _tripStage == _TripStage.searching ||
                        _tripStage == _TripStage.noDrivers
                        ? null
                        : _ride.driverEtaMinutes,
                    tripEtaMinutes: _ride.tripEtaMinutes,
                    tripDistanceKm: _ride.distanceKm,
                    tripComplete: _tripStage == _TripStage.completed,
                    driverArrived:
                    _tripStage == _TripStage.arrived ||
                        _tripStage == _TripStage.onTrip,
                  ),
                  const SizedBox(height: 14),
                  _buildStageCard(driver),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStageCard(DriverOffer? driver) {
    switch (_tripStage) {
      case _TripStage.searching:
        return _SearchingCard(
          ride: _ride,
          onCancelRide: () => _playSoundThen(_cancelRide),
        );
      case _TripStage.offerFound:
        return _OfferFoundCard(
          offer: driver!,
          isBusy: _isBusy,
          onConfirm: () => _playSoundThen(() => _assignDriver(driver)),
          onReject: () => _playSoundThen(_skipCurrentDriver),
          onButtonTap: _playButtonSound,
        );
      case _TripStage.driverRequested:
      // Use _selectedDriver if available, otherwise fall back to current offer.
      // Never show SearchingCard here — the driver has already accepted.
        final confirmedOffer = driver;
        if (confirmedOffer == null) {
          // Driver data not yet loaded — show a holding card.
          return _DriverFoundWaitingCard(
            onCancel: () => _playSoundThen(_cancelRide),
          );
        }
        return _DriverRequestedCard(
          offer: confirmedOffer,
          isBusy: _isBusy,
          onConfirm: () => _playSoundThen(_confirmRide),
          onReject: () => _playSoundThen(_cancelRide),
          onButtonTap: _playButtonSound,
        );
      case _TripStage.driverAssigned:
      case _TripStage.arrived:
      case _TripStage.onTrip:
      case _TripStage.completed:
        return _TripTrackingCard(
          stage: _tripStage,
          offer: driver,
          ride: _ride,
          isBusy: _isBusy,
          onCancelRide: () => _playSoundThen(_cancelRide),
          onDone: () => _playSoundThen(_handlePaymentConfirmed),
          onButtonTap: _playButtonSound,
        );
      case _TripStage.noDrivers:
        return _NoDriversCard(
          onRetry: () {
            _playSoundThen(() {
              setState(() => _currentOfferIndex = 0);
              _resetSearchingState();
            });
          },
          onCancel: () => _playSoundThen(_cancelRide),
        );
    }
  }

  Future<void> _confirmRide() async {
    final token = await RiderSessionStore.token();
    if (token == null) {
      return;
    }

    setState(() => _isBusy = true);
    try {
      final response = await _apiClient.post(
        '$_resourceBasePath/${_ride.id}/rider-confirm',
        token: token,
      );
      _ride = RideSummary.fromJson(
        response[_payloadKey] as Map<String, dynamic>,
      );
      if (!mounted) {
        return;
      }
      setState(() => _tripStage = _TripStage.driverAssigned);
    } on ApiException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(error.message)));
      }
    } finally {
      if (mounted) {
        setState(() => _isBusy = false);
      }
    }
  }
}

int? _estimatedTripMinutes(double distanceKm) {
  if (!distanceKm.isFinite || distanceKm <= 0) return null;

  const double averageCitySpeedKmH = 25.0;

  return (distanceKm / averageCitySpeedKmH * 60)
      .ceil()
      .clamp(1, 1440);
}

String _tripEtaLabel(double distanceKm) {
  final minutes = _estimatedTripMinutes(distanceKm);
  if (minutes == null) return 'غير متاح';
  if (minutes < 60) return '$minutes دقيقة';
  final hours = minutes ~/ 60;
  final remaining = minutes % 60;
  return remaining == 0 ? '$hours ساعة' : '$hours ساعة و$remaining دقيقة';
}

String _driverEtaLabel(int? minutes) {
  if (minutes == null) return 'بانتظار الموقع';
  if (minutes <= 0) return 'وصل السائق';
  return '$minutes دقيقة';
}

String _serverEtaLabel(int? minutes) {
  if (minutes == null) return 'غير متاح حالياً';
  if (minutes <= 0) return 'تم الوصول';
  if (minutes < 60) return '$minutes دقيقة';
  final hours = minutes ~/ 60;
  final rest = minutes % 60;
  return rest == 0 ? '$hours ساعة' : '$hours ساعة و$rest دقيقة';
}

class _EtaOverviewCard extends StatelessWidget {
  const _EtaOverviewCard({
    required this.driverEtaMinutes,
    required this.tripDistanceKm,
    required this.tripEtaMinutes,
    required this.tripComplete,
    required this.driverArrived,
  });

  final int? driverEtaMinutes;
  final double tripDistanceKm;
  final int? tripEtaMinutes;
  final bool tripComplete;
  final bool driverArrived;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppTheme.outline),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: _RideInfoBox(
                  label: 'وصول السائق للعميل',
                  value: tripComplete
                      ? 'وصل'
                      : driverArrived
                      ? 'وصل السائق'
                      : _driverEtaLabel(driverEtaMinutes),
                  valueFontSize: 16,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _RideInfoBox(
                  label: 'مدة الرحلة للوجهة',
                  value: tripComplete
                      ? 'اكتملت'
                      : _serverEtaLabel(tripEtaMinutes),
                  valueFontSize: 16,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          const Text(
            'الأوقات تقديرية من السيرفر، وتتحدث حسب موقع السائق المتاح، وليست مبنية على الزحام المباشر.',
            textAlign: TextAlign.center,
            style: TextStyle(color: AppTheme.mutedText, fontSize: 11),
          ),
        ],
      ),
    );
  }
}

String _formatDist(double km) {
  if (km <= 0) return '-';
  if (km < 1.0) return '${(km * 1000).round()} م';
  return '${km.toStringAsFixed(1)} كم';
}

class _FullScreenMapBackground extends StatelessWidget {
  const _FullScreenMapBackground({this.destinationLat, this.destinationLng});

  final double? destinationLat;
  final double? destinationLng;

  @override
  Widget build(BuildContext context) {
    final LatLng center = (destinationLat != null && destinationLng != null)
        ? LatLng(destinationLat!, destinationLng!)
        : const LatLng(29.3084, 30.8428); // مركز الفيوم الافتراضي

    return FlutterMap(
      options: MapOptions(
        initialCenter: center,
        initialZoom: 13.0,
        interactionOptions: const InteractionOptions(
          flags: InteractiveFlag.pinchZoom | InteractiveFlag.drag,
        ),
      ),
      children: [
        TileLayer(
          urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
          userAgentPackageName: 'com.example.mowasla',
        ),
        if (destinationLat != null && destinationLng != null)
          MarkerLayer(
            markers: [
              Marker(
                width: 60.0,
                height: 60.0,
                point: LatLng(destinationLat!, destinationLng!),
                child: const Icon(
                  Icons.location_on,
                  color: AppTheme.error,
                  size: 40,
                ),
              ),
            ],
          ),
      ],
    );
  }
}

class _HeroStatusCard extends StatelessWidget {
  const _HeroStatusCard({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 6),
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        color: AppTheme.accent,
        boxShadow: const [
          BoxShadow(
            color: Color(0x1A182235),
            blurRadius: 24,
            offset: Offset(0, 10),
          ),
        ],
      ),
      child: Text(
        message,
        textAlign: TextAlign.center,
        style: const TextStyle(
          color: AppTheme.text,
          fontSize: 17,
          fontWeight: FontWeight.w800,
          height: 1.45,
        ),
      ),
    );
  }
}

class _TripSummaryBar extends StatelessWidget {
  const _TripSummaryBar({
    required this.fare,
    required this.tripTypeLabel,
    required this.vehicleLabel,
    required this.paymentLabel,
  });

  final double fare;
  final String tripTypeLabel;
  final String vehicleLabel;
  final String paymentLabel;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AppTheme.outline),
      ),
      child: Row(
        children: [
          Expanded(
            child: _SummaryTile(
              label: 'المبلغ المقدر',
              value: '${fare.toStringAsFixed(0)} جنيه',
            ),
          ),
          Expanded(
            child: _SummaryTile(label: 'نوع الرحلة', value: tripTypeLabel),
          ),
          Expanded(
            child: _SummaryTile(label: 'المركبة', value: vehicleLabel),
          ),
          Expanded(
            child: _SummaryTile(label: 'الدفع', value: paymentLabel),
          ),
        ],
      ),
    );
  }
}

class _SummaryTile extends StatelessWidget {
  const _SummaryTile({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 14),
      decoration: const BoxDecoration(
        border: Border(left: BorderSide(color: AppTheme.outline)),
      ),
      child: Column(
        children: [
          Text(
            label,
            textAlign: TextAlign.center,
            style: const TextStyle(color: AppTheme.mutedText, fontSize: 11),
          ),
          const SizedBox(height: 8),
          Text(
            value,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: AppTheme.text,
              fontSize: 18,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }
}

class _SearchingCard extends StatelessWidget {
  const _SearchingCard({required this.ride, required this.onCancelRide});

  final RideSummary ride;
  final VoidCallback onCancelRide;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(28),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          const SizedBox(height: 8),
          const Center(
            child: SizedBox(
              width: 46,
              height: 46,
              child: CircularProgressIndicator(
                strokeWidth: 3.5,
                valueColor: AlwaysStoppedAnimation<Color>(Color(0xFFFF9C2F)),
              ),
            ),
          ),
          const SizedBox(height: 18),
          const Text(
            'جاري البحث عن أقرب سائق مناسب لرحلتك',
            textAlign: TextAlign.right,
            style: TextStyle(
              color: AppTheme.text,
              fontSize: 20,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(
                child: _RideInfoBox(
                  label: 'المسافة الحالية',
                  value: _formatDist(ride.distanceKm),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _RideInfoBox(
                  label: 'مدة الرحلة التقريبية',
                  value: _serverEtaLabel(ride.tripEtaMinutes),
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton(
              onPressed: onCancelRide,
              style: OutlinedButton.styleFrom(
                side: const BorderSide(color: Color(0xFFB75D6A)),
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
              child: const Text(
                'إلغاء الطلب',
                style: TextStyle(
                  color: AppTheme.error,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _OfferFoundCard extends StatelessWidget {
  const _OfferFoundCard({
    required this.offer,
    required this.isBusy,
    required this.onConfirm,
    required this.onReject,
    required this.onButtonTap,
  });

  final DriverOffer offer;
  final bool isBusy;
  final VoidCallback onConfirm;
  final VoidCallback onReject;
  final Future<void> Function() onButtonTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(24),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          const Text(
            'أكد التوصيلة',
            style: TextStyle(
              color: AppTheme.text,
              fontSize: 22,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 14),
          _DriverHeader(offer: offer, compact: false, onButtonTap: onButtonTap),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: _RideInfoBox(
                  label: 'الوصول خلال',
                  value: _driverEtaLabel(offer.etaMinutes),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _RideInfoBox(
                  label: 'الكابتن يبعد',
                  value: _formatDist(offer.distanceKm),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: isBusy ? null : onReject,
                  style: OutlinedButton.styleFrom(
                    side: const BorderSide(color: Color(0xFFB75D6A)),
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                  child: const Text(
                    'إلغاء',
                    style: TextStyle(
                      color: AppTheme.error,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton(
                  onPressed: isBusy ? null : onConfirm,
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF64C6F2),
                    foregroundColor: AppTheme.text,
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                  child: Text(
                    isBusy ? 'جاري التأكيد...' : 'تأكيد',
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _TripTrackingCard extends StatefulWidget {
  const _TripTrackingCard({
    required this.stage,
    required this.offer,
    required this.ride,
    required this.isBusy,
    required this.onCancelRide,
    required this.onDone,
    required this.onButtonTap,
  });

  final _TripStage stage;
  final DriverOffer? offer;
  final RideSummary ride;
  final bool isBusy;
  final VoidCallback onCancelRide;
  final VoidCallback onDone;
  final Future<void> Function() onButtonTap;

  @override
  State<_TripTrackingCard> createState() => _TripTrackingCardState();
}

class _TripTrackingCardState extends State<_TripTrackingCard> {
  Timer? _countdownTimer;
  late int _remainingSeconds;

  @override
  void initState() {
    super.initState();
    _remainingSeconds = _initialSeconds();
    _configureCountdown();
  }

  @override
  void didUpdateWidget(covariant _TripTrackingCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    final nextSeconds = _initialSeconds();
    if (oldWidget.stage != widget.stage ||
        oldWidget.ride.driverEtaMinutes != widget.ride.driverEtaMinutes) {
      _remainingSeconds = nextSeconds;
      _configureCountdown();
    }
  }

  @override
  void dispose() {
    _countdownTimer?.cancel();
    super.dispose();
  }

  int _initialSeconds() {
    if (widget.stage != _TripStage.driverAssigned) {
      return 0;
    }
    return (widget.ride.driverEtaMinutes ?? 0) * 60;
  }

  void _configureCountdown() {
    _countdownTimer?.cancel();
    if (widget.stage != _TripStage.driverAssigned || _remainingSeconds <= 0) {
      return;
    }

    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted || _remainingSeconds <= 0) {
        timer.cancel();
        return;
      }
      setState(() {
        _remainingSeconds -= 1;
      });
      if (_remainingSeconds <= 0) {
        timer.cancel();
      }
    });
  }

  String get _etaDisplay {
    final minutes = _remainingSeconds ~/ 60;
    final seconds = _remainingSeconds % 60;
    return _remainingSeconds <= 0
        ? 'غير متاح'
        : '$minutes:${seconds.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(24),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          if (widget.offer != null) ...[
            _DriverHeader(
              offer: widget.offer!,
              compact: true,
              onButtonTap: widget.onButtonTap,
            ),
            const SizedBox(height: 14),
          ],
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: AppTheme.surface,
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: AppTheme.outline),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  _trackingTitle(widget.stage),
                  style: const TextStyle(
                    color: AppTheme.text,
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 14),
                if (widget.stage == _TripStage.completed)
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      _RideInfoBox(
                        label: 'سعر الرحلة',
                        value:
                        '${widget.ride.estimatedFare.toStringAsFixed(0)} جنيه',
                      ),
                      const SizedBox(height: 14),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton(
                          onPressed: widget.isBusy ? null : widget.onDone,
                          style: FilledButton.styleFrom(
                            backgroundColor: const Color(0xFFFFB425),
                            foregroundColor: Colors.black,
                            padding: const EdgeInsets.symmetric(vertical: 16),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                            ),
                          ),
                          child: Text(
                            widget.isBusy ? 'جارٍ التحديث...' : 'تم الدفع',
                            style: const TextStyle(fontWeight: FontWeight.w900),
                          ),
                        ),
                      ),
                    ],
                  )
                else ...[
                  Row(
                    children: [
                      Expanded(
                        child: _RideInfoBox(
                          label: 'رقم اللوحة',
                          value: widget.offer?.plateNumber ?? '-',
                          valueFontSize: 16,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _RideInfoBox(
                          label: widget.stage == _TripStage.driverAssigned
                              ? 'الوصول خلال'
                              : 'قيمة الرحلة',
                          value: widget.stage == _TripStage.driverAssigned
                              ? _etaDisplay
                              : '${widget.ride.estimatedFare.toStringAsFixed(0)} جنيه',
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: _RideInfoBox(
                          label: 'مسافة الرحلة',
                          value: _formatDist(widget.ride.distanceKm),
                        ),
                      ),
                      if (widget.stage == _TripStage.driverAssigned &&
                          widget.offer != null) ...[
                        const SizedBox(width: 12),
                        Expanded(
                          child: _RideInfoBox(
                            label: 'الكابتن يبعد',
                            value: _formatDist(widget.offer!.distanceKm),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 18),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: null,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppTheme.warning,
                        side: const BorderSide(color: Color(0xFF8A6B2A)),
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                      icon: const Icon(Icons.location_on_rounded),
                      label: Text(
                        _trackingActionLabel(widget.stage),
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton(
                    onPressed: widget.isBusy ? null : widget.onCancelRide,
                    style: OutlinedButton.styleFrom(
                      side: const BorderSide(color: Color(0xFFB75D6A)),
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                    child: const Text(
                      'إلغاء الرحلة',
                      style: TextStyle(
                        color: AppTheme.error,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (widget.stage != _TripStage.completed) ...[
            const SizedBox(height: 18),
            _ProgressActions(stage: widget.stage),
            const SizedBox(height: 16),
          ],
        ],
      ),
    );
  }

  static String _trackingTitle(_TripStage stage) {
    switch (stage) {
      case _TripStage.driverAssigned:
        return 'الكابتن في الطريق';
      case _TripStage.arrived:
        return 'تم الوصول';
      case _TripStage.onTrip:
        return 'بدأ الرحلة';
      case _TripStage.completed:
        return 'لقد انتهت الرحلة بنجاح';
      case _TripStage.searching:
      case _TripStage.offerFound:
      case _TripStage.driverRequested:
      case _TripStage.noDrivers:
        return '';
    }
  }

  static String _trackingActionLabel(_TripStage stage) {
    switch (stage) {
      case _TripStage.driverAssigned:
        return 'في انتظار وصول الكابتن';
      case _TripStage.arrived:
        return 'الكابتن وصل إليك';
      case _TripStage.onTrip:
        return 'الرحلة جارية الآن';
      case _TripStage.completed:
        return 'إنهاء الرحلة';
      case _TripStage.searching:
      case _TripStage.offerFound:
      case _TripStage.driverRequested:
      case _TripStage.noDrivers:
        return '';
    }
  }
}

class _DriverHeader extends StatelessWidget {
  const _DriverHeader({
    required this.offer,
    required this.compact,
    required this.onButtonTap,
  });

  final DriverOffer offer;
  final bool compact;
  final Future<void> Function() onButtonTap;

  @override
  Widget build(BuildContext context) {
    final vehicleText = offer.vehicleModel ?? offer.vehicleType ?? 'سيارة';
    final plateText = offer.plateNumber ?? '-';

    if (!compact) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _PhoneActionButton(
                      phone: offer.phone,
                      onButtonTap: onButtonTap,
                    ),
                    Expanded(
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                offer.name,
                                style: const TextStyle(
                                  color: AppTheme.text,
                                  fontSize: 18,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                '${offer.rating.toStringAsFixed(1)} ⭐',
                                style: const TextStyle(
                                  color: AppTheme.warning,
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(width: 12),
                          CircleAvatar(
                            radius: 25,
                            backgroundColor: const Color(0xFFD0E7D9),
                            child: Text(
                              offer.name.isNotEmpty
                                  ? offer.name.characters.first
                                  : 'R',
                              style: const TextStyle(
                                color: Color(0xFF32504A),
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(child: _MiniBadge(text: plateText, compact: true)),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _MiniBadge(text: vehicleText, compact: true),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      );
    }

    return Column(
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _PhoneActionButton(phone: offer.phone, onButtonTap: onButtonTap),
            const SizedBox(width: 12),
            Expanded(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          offer.name,
                          textAlign: TextAlign.right,
                          style: const TextStyle(
                            color: AppTheme.text,
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${offer.fare.toStringAsFixed(0)} جنيه',
                          textAlign: TextAlign.right,
                          style: const TextStyle(
                            color: AppTheme.mutedText,
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  CircleAvatar(
                    radius: 23,
                    backgroundColor: const Color(0xFFD0E7D9),
                    child: Text(
                      offer.name.isNotEmpty ? offer.name.characters.first : 'R',
                      style: const TextStyle(
                        color: Color(0xFF32504A),
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Text(
              '${offer.rating.toStringAsFixed(1)} ⭐',
              style: const TextStyle(
                color: AppTheme.warning,
                fontSize: 14,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                offer.vehicleModel ?? offer.vehicleType ?? 'سيارة',
                textAlign: TextAlign.right,
                style: const TextStyle(
                  color: AppTheme.mutedText,
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _PhoneActionButton extends StatelessWidget {
  const _PhoneActionButton({required this.phone, required this.onButtonTap});

  final String phone;
  final Future<void> Function() onButtonTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () async {
        await onButtonTap();
        if (!context.mounted) {
          return;
        }
        showDialog<void>(
          context: context,
          builder: (dialogContext) {
            return AlertDialog(
              backgroundColor: AppTheme.surface,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
                side: const BorderSide(color: AppTheme.outline),
              ),
              title: const Text(
                'رقم السائق',
                textAlign: TextAlign.right,
                style: TextStyle(
                  color: AppTheme.text,
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                ),
              ),
              content: Text(
                phone.isEmpty ? 'رقم السائق غير متوفر حاليا' : phone,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: AppTheme.text,
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () async {
                    await onButtonTap();
                    if (!dialogContext.mounted) {
                      return;
                    }
                    Navigator.of(dialogContext).pop();
                  },
                  child: const Text(
                    'إغلاق',
                    style: TextStyle(
                      color: AppTheme.warning,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            );
          },
        );
      },
      borderRadius: BorderRadius.circular(16),
      child: Container(
        width: 46,
        height: 46,
        decoration: BoxDecoration(
          color: const Color(0xFFFFB425),
          borderRadius: BorderRadius.circular(16),
        ),
        child: const Icon(Icons.call_rounded, color: Colors.black, size: 24),
      ),
    );
  }
}

class _MiniBadge extends StatelessWidget {
  const _MiniBadge({required this.text, this.compact = false});

  final String text;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 10 : 14,
        vertical: compact ? 9 : 10,
      ),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(compact ? 12 : 14),
      ),
      child: Text(
        text,
        style: TextStyle(
          color: AppTheme.mutedText,
          fontWeight: FontWeight.w700,
          fontSize: compact ? 13 : 14,
        ),
      ),
    );
  }
}

class _RideInfoBox extends StatelessWidget {
  const _RideInfoBox({
    required this.label,
    required this.value,
    this.valueFontSize = 22,
  });

  final String label;
  final String value;
  final double valueFontSize;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        children: [
          Text(
            label,
            textAlign: TextAlign.center,
            style: const TextStyle(color: AppTheme.mutedText, fontSize: 12),
          ),
          const SizedBox(height: 8),
          Text(
            value,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: AppTheme.text,
              fontSize: valueFontSize,
              fontWeight: FontWeight.w900,
            ),
          ),
        ],
      ),
    );
  }
}

class _ProgressActions extends StatelessWidget {
  const _ProgressActions({required this.stage});

  final _TripStage stage;

  @override
  Widget build(BuildContext context) {
    final items = [
      ('قبول', Icons.check_circle_rounded, _TripStage.driverAssigned),
      ('تم الوصول', Icons.location_on_rounded, _TripStage.arrived),
      ('بداية الرحلة', Icons.directions_car_filled_rounded, _TripStage.onTrip),
      ('إنهاء الرحلة', Icons.flag_circle_rounded, _TripStage.completed),
    ];

    final currentIndex = switch (stage) {
      _TripStage.driverAssigned => 0,
      _TripStage.arrived => 1,
      _TripStage.onTrip => 2,
      _TripStage.completed => 3,
      _ => -1,
    };

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Row(
        children: List.generate(items.length, (index) {
          final isActive = index == currentIndex;
          final isDone = index < currentIndex;
          final background = isActive
              ? const Color(0xFFFFB425)
              : isDone
              ? AppTheme.accent
              : AppTheme.subtleSurface;
          final foreground = isActive
              ? Colors.black
              : isDone
              ? AppTheme.primary
              : AppTheme.mutedText;

          return Expanded(
            child: Padding(
              padding: EdgeInsetsDirectional.only(
                start: index == items.length - 1 ? 0 : 8,
              ),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  vertical: 10,
                  horizontal: 6,
                ),
                decoration: BoxDecoration(
                  color: background,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(items[index].$2, color: foreground, size: 18),
                    const SizedBox(height: 6),
                    Text(
                      items[index].$1,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: foreground,
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        }),
      ),
    );
  }
}

class _NoDriversCard extends StatelessWidget {
  const _NoDriversCard({required this.onRetry, required this.onCancel});

  final VoidCallback onRetry;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(28),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          const Text(
            'لا يوجد سائق متاح الآن',
            style: TextStyle(
              color: AppTheme.text,
              fontSize: 22,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 10),
          const Text(
            'جرّبي البحث مرة أخرى أو ألغِ الطلب الحالي.',
            textAlign: TextAlign.right,
            style: TextStyle(color: AppTheme.mutedText, fontSize: 15),
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: onCancel,
                  style: OutlinedButton.styleFrom(
                    side: const BorderSide(color: Color(0xFFB75D6A)),
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                  child: const Text(
                    'إلغاء الطلب',
                    style: TextStyle(
                      color: AppTheme.error,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton(
                  onPressed: onRetry,
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFFFFB425),
                    foregroundColor: Colors.black,
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                  child: const Text(
                    'إعادة البحث',
                    style: TextStyle(fontWeight: FontWeight.w900),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Shown when status = accepted but driver data hasn't loaded yet.
class _DriverFoundWaitingCard extends StatelessWidget {
  const _DriverFoundWaitingCard({required this.onCancel});

  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: const Color(0xFFEBD498), width: 1.4),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xFFFFF4D6),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.directions_car_rounded,
              color: AppTheme.warning,
              size: 36,
            ),
          ),
          const SizedBox(height: 16),
          const Text(
            'سائق قبل رحلتك!',
            style: TextStyle(
              color: AppTheme.text,
              fontSize: 22,
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'جارٍ تحميل بيانات الكابتن...',
            style: TextStyle(color: AppTheme.mutedText, fontSize: 14),
          ),
          const SizedBox(height: 18),
          const SizedBox(
            width: 36,
            height: 36,
            child: CircularProgressIndicator(
              strokeWidth: 3,
              color: AppTheme.warning,
            ),
          ),
          const SizedBox(height: 20),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton(
              onPressed: onCancel,
              style: OutlinedButton.styleFrom(
                side: const BorderSide(color: Color(0xFFB75D6A)),
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
              child: const Text(
                'إلغاء الطلب',
                style: TextStyle(
                  color: AppTheme.error,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Shown when the driver self-accepted the ride and is waiting for the rider
/// to confirm or reject.
class _DriverRequestedCard extends StatelessWidget {
  const _DriverRequestedCard({
    required this.offer,
    required this.isBusy,
    required this.onConfirm,
    required this.onReject,
    required this.onButtonTap,
  });

  final DriverOffer offer;
  final bool isBusy;
  final VoidCallback onConfirm;
  final VoidCallback onReject;
  final Future<void> Function() onButtonTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: const Color(0xFFEBD498), width: 1.4),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          // Title row
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFB425),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.notifications_active_rounded,
                  color: Colors.black,
                  size: 18,
                ),
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Text(
                  'سائق قبل رحلتك!',
                  textAlign: TextAlign.right,
                  style: TextStyle(
                    color: AppTheme.text,
                    fontSize: 20,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          // Driver info
          _DriverHeader(offer: offer, compact: false, onButtonTap: onButtonTap),
          const SizedBox(height: 16),
          // Fare + ETA row
          Row(
            children: [
              Expanded(
                child: _RideInfoBox(
                  label: 'الأجرة المقدرة',
                  value: '${offer.fare.toStringAsFixed(0)} جنيه',
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _RideInfoBox(
                  label: 'وقت الوصول',
                  value: _driverEtaLabel(offer.etaMinutes),
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          const Text(
            'هل تقبل هذا الكابتن؟',
            textAlign: TextAlign.right,
            style: TextStyle(
              color: AppTheme.mutedText,
              fontSize: 15,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 12),
          // Action buttons
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: isBusy ? null : onReject,
                  style: OutlinedButton.styleFrom(
                    side: const BorderSide(color: Color(0xFFB75D6A)),
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                  child: const Text(
                    'رفض',
                    style: TextStyle(
                      color: AppTheme.error,
                      fontWeight: FontWeight.w800,
                      fontSize: 16,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton.icon(
                  onPressed: isBusy ? null : onConfirm,
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFFFFB425),
                    foregroundColor: Colors.black,
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                  icon: const Icon(Icons.check_circle_rounded),
                  label: Text(
                    isBusy ? 'جارٍ التأكيد...' : 'تأكيد الكابتن',
                    style: const TextStyle(
                      fontWeight: FontWeight.w900,
                      fontSize: 16,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

