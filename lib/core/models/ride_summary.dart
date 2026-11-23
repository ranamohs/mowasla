class RideSummary {
  const RideSummary({
    required this.id,
    required this.pickupName,
    required this.pickupLat,
    required this.pickupLng,
    required this.destinationName,
    required this.destinationLat,
    required this.destinationLng,
    required this.insideCity,
    required this.tripType,
    required this.vehicleType,
    required this.paymentMethod,
    required this.tripDetails,
    required this.estimatedFare,
    required this.distanceKm,
    required this.status,
    this.driverEtaMinutes,
    this.tripEtaMinutes,
  });

  final int id;
  final String pickupName;
  final double pickupLat;
  final double pickupLng;
  final String destinationName;
  final double destinationLat;
  final double destinationLng;
  final bool insideCity;
  final String tripType;
  final String vehicleType;
  final String paymentMethod;
  final String tripDetails;
  final double estimatedFare;
  final double distanceKm;
  final String status;
  final int? driverEtaMinutes;
  final int? tripEtaMinutes;

  static double _doubleValue(dynamic value) {
    if (value is num) return value.toDouble();
    return double.tryParse(value?.toString() ?? '') ?? 0;
  }

  static int? _minutes(dynamic value) {
    if (value == null) return null;
    final parsed = value is num ? value.toInt() : int.tryParse(value.toString());
    if (parsed == null || parsed < 0) return null;
    return parsed;
  }

  factory RideSummary.fromJson(Map<String, dynamic> json) {
    return RideSummary(
      id: (json['id'] as num).toInt(),
      pickupName: (json['pickup_name'] ?? '').toString(),
      pickupLat: _doubleValue(json['pickup_lat']),
      pickupLng: _doubleValue(json['pickup_lng']),
      destinationName: (json['destination_name'] ?? json['dropoff_name'] ?? '').toString(),
      destinationLat: _doubleValue(json['destination_lat'] ?? json['dropoff_lat']),
      destinationLng: _doubleValue(json['destination_lng'] ?? json['dropoff_lng']),
      insideCity: json['inside_city'] == true || json['inside_city'] == 1 || json['inside_city'] == '1',
      tripType: (json['trip_type'] ?? '').toString(),
      vehicleType: (json['vehicle_type'] ?? '').toString(),
      paymentMethod: (json['payment_method'] ?? '').toString(),
      tripDetails: (json['trip_details'] ?? '').toString(),
      estimatedFare: _doubleValue(json['estimated_fare'] ?? json['price']),
      distanceKm: _doubleValue(json['distance_km']),
      status: (json['status'] ?? 'pending').toString(),
      driverEtaMinutes: _minutes(json['driver_eta_minutes']),
      tripEtaMinutes: _minutes(json['trip_eta_minutes']),
    );
  }
}
