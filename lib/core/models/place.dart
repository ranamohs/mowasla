class Place {
  const Place({
    required this.id,
    required this.category,
    required this.name,
    required this.scope,
    required this.latitude,
    required this.longitude,
    this.price = 0.0,
  });

  final int id;
  final String category;
  final String name;
  final String scope;
  final double latitude;
  final double longitude;
  /// Fixed price stored in the dashboard for this place (0 = not set / use distance fare).
  final double price;

  factory Place.fromJson(Map<String, dynamic> json) {
    return Place(
      id: json['id'] as int,
      category: json['category'] as String,
      name: json['name'] as String,
      scope: json['scope'] as String,
      latitude: (json['latitude'] as num).toDouble(),
      longitude: (json['longitude'] as num).toDouble(),
      price: (json['price'] as num? ?? 0).toDouble(),
    );
  }

  factory Place.fromMapSearchResult(
    Map<String, dynamic> json, {
    required String scope,
  }) {
    final name = json['name']?.toString() ?? '';
    final type = json['type']?.toString() ?? 'place';
    final lat = double.tryParse(json['lat']?.toString() ?? '') ?? 0;
    final lon = double.tryParse(json['lon']?.toString() ?? '') ?? 0;

    return Place(
      id: Object.hash(name, type, lat, lon),
      category: type,
      name: name,
      scope: scope,
      latitude: lat,
      longitude: lon,
    );
  }
}
