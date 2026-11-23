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
    num? number(dynamic value) => value is num ? value : num.tryParse(value?.toString() ?? '');
    return DriverOffer(
      id: (number(json['id']) ?? 0).toInt(),
      name: (json['name'] ?? 'الكابتن').toString(),
      phone: (json['phone'] ?? '').toString(),
      rating: (number(json['rating']) ?? 0).toDouble(),
      vehicleType: json['vehicle_type']?.toString(),
      vehicleModel: json['vehicle_model']?.toString(),
      plateNumber: json['plate_number']?.toString(),
      etaMinutes: (number(json['eta_minutes']) ?? 0).toInt(),
      distanceKm: (number(json['distance_km']) ?? 0).toDouble(),
      fare: (number(json['fare']) ?? 0).toDouble(),
    );
  }
}
