import 'package:flutter_local_notifications/flutter_local_notifications.dart';

/// Singleton that wraps [FlutterLocalNotificationsPlugin].
///
/// Call [init] once in [main] before [runApp].
/// Then call the named helpers (e.g. [showDriverAccepted]) from anywhere.
class NotificationService {
  NotificationService._();
  static final NotificationService instance = NotificationService._();

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();

  static const _channelId = 'mowasla_rider';
  static const _channelName = 'مواصلة - الراكب';

  static const AndroidNotificationDetails _androidDetails =
      AndroidNotificationDetails(
    _channelId,
    _channelName,
    channelDescription: 'إشعارات الرحلات للراكب',
    importance: Importance.max,
    priority: Priority.high,
    playSound: true,
    enableVibration: true,
    // Uses the default system sound — override with a custom sound asset if needed.
  );

  static const NotificationDetails _details =
      NotificationDetails(android: _androidDetails);

  Future<void> init() async {
    const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
    const iosInit = DarwinInitializationSettings(
      requestAlertPermission: true,
      requestBadgePermission: true,
      requestSoundPermission: true,
    );
    await _plugin.initialize(
      const InitializationSettings(android: androidInit, iOS: iosInit),
    );

    // Request permission on Android 13+.
    await _plugin
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>()
        ?.requestNotificationsPermission();
  }

  Future<void> _show(int id, String title, String body) async {
    await _plugin.show(id, title, body, _details);
  }

  // ── ride events ──────────────────────────────────────────────────────────

  Future<void> showDriverAccepted(String driverName) => _show(
        1,
        'سائق قبل رحلتك! 🚕',
        driverName.isNotEmpty
            ? 'الكابتن $driverName في انتظار تأكيدك'
            : 'سائق قبل رحلتك — افتح التطبيق لتأكيد الكابتن',
      );

  Future<void> showRideConfirmed(String driverName) => _show(
        2,
        'تم تأكيد الرحلة ✅',
        driverName.isNotEmpty
            ? 'الكابتن $driverName في الطريق إليك'
            : 'السائق في الطريق إليك',
      );

  Future<void> showDriverArrived() => _show(
        3,
        'السائق وصل! 📍',
        'الكابتن وصل لمكانك — تفضل',
      );

  Future<void> showTripStarted() => _show(
        4,
        'الرحلة بدأت 🚗',
        'استمتع برحلتك!',
      );

  Future<void> showTripCompleted() => _show(
        5,
        'وصلت بسلامة ✅',
        'شكراً لاستخدام مواصلة — قيّم الكابتن',
      );

  Future<void> showRideCancelled() => _show(
        6,
        'تم إلغاء الرحلة ❌',
        'ألغى السائق الرحلة. ابحث عن كابتن آخر.',
      );

  Future<void> dismiss(int id) => _plugin.cancel(id);
}
