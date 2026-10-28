class DriverOffer {
  const DriverOffer({
    required this.id,
    required this.name,
    required this.phone,
    required this.rating,
    required this.vehicleType,
    required this.vehicleModel,
    required this.plateNumber,
    required this.etaMinutes,
    required this.distanceKm,
    required this.fare,
  });

  final int id;
  final String name;
  final String phone;
  final double rating;
  final String? vehicleType;
  final String? vehicleModel;
  final String? plateNumber;
  final int etaMinutes;
  final double distanceKm;
  final double fare;

  factory DriverOffer.fromJson(Map<String, dynamic> json) {
    return DriverOffer(
      id: json['id'] as int,
      name: json['name'] as String,
      phone: json['phone'] as String? ?? '',
      rating: (json['rating'] as num).toDouble(),
      vehicleType: json['vehicle_type'] as String?,
      vehicleModel: json['vehicle_model'] as String?,
      plateNumber: json['plate_number'] as String?,
      etaMinutes: json['eta_minutes'] as int,
      distanceKm: (json['distance_km'] as num).toDouble(),
      fare: (json['fare'] as num).toDouble(),
    );
  }
}
