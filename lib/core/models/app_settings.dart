class AppSettings {
  const AppSettings({
    required this.driverKmRate,
    required this.baseFare,
    required this.adminCommissionPercent,
    required this.vodafoneCashNumber,
    required this.instapayNumber,
    required this.supportPhone,
    required this.supportEmail,
    required this.aboutApp,
  });

  final double driverKmRate;
  final double baseFare;
  final double adminCommissionPercent;
  final String vodafoneCashNumber;
  final String instapayNumber;
  final String supportPhone;
  final String supportEmail;
  final String aboutApp;

  factory AppSettings.fromJson(Map<String, dynamic> json) {
    return AppSettings(
      driverKmRate: (json['driver_km_rate'] as num).toDouble(),
      baseFare: (json['base_fare'] as num).toDouble(),
      adminCommissionPercent: (json['admin_commission_percent'] as num).toDouble(),
      vodafoneCashNumber: json['vodafone_cash_number']?.toString() ?? '',
      instapayNumber: json['instapay_number']?.toString() ?? '',
      supportPhone: json['support_phone']?.toString() ?? '',
      supportEmail: json['support_email']?.toString() ?? '',
      aboutApp: json['about_app']?.toString() ?? '',
    );
  }
}
