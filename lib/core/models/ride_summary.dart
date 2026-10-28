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

  factory RideSummary.fromJson(Map<String, dynamic> json) {
    return RideSummary(
      id: json['id'] as int,
      pickupName: json['pickup_name'] as String,
      pickupLat: (json['pickup_lat'] as num).toDouble(),
      pickupLng: (json['pickup_lng'] as num).toDouble(),
      destinationName: json['destination_name'] as String,
      destinationLat: (json['destination_lat'] as num).toDouble(),
      destinationLng: (json['destination_lng'] as num).toDouble(),
      insideCity: json['inside_city'] == true || json['inside_city'] == 1,
      tripType: json['trip_type'] as String,
      vehicleType: json['vehicle_type'] as String,
      paymentMethod: json['payment_method'] as String,
      tripDetails: json['trip_details'] as String? ?? '',
      estimatedFare: (json['estimated_fare'] as num).toDouble(),
      distanceKm: (json['distance_km'] as num).toDouble(),
      status: json['status'] as String,
    );
  }
}
