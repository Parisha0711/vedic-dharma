import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as timezone_data;
import 'package:timezone/timezone.dart' as timezone;

// Handles real device notifications for reminders.
class NotificationService {
  NotificationService._();

  // One shared notification plugin instance for the whole app.
  static final FlutterLocalNotificationsPlugin _notifications =
      FlutterLocalNotificationsPlugin();

  // Prevents initializing notifications more than once.
  static bool _isInitialized = false;

  // Basic notification styling used when reminders appear.
  static const NotificationDetails _notificationDetails = NotificationDetails(
    android: AndroidNotificationDetails(
      'vedic_dharma_reminders',
      'Vedic Dharma Reminders',
      channelDescription: 'Reminders for mantras, festivals, and prayer sets.',
      importance: Importance.high,
      priority: Priority.high,
    ),
    iOS: DarwinNotificationDetails(),
    macOS: DarwinNotificationDetails(),
  );

  // Must run once when the app starts before scheduling notifications.
  static Future<void> initialize() async {
    if (_isInitialized) {
      return;
    }

    timezone_data.initializeTimeZones();

    const AndroidInitializationSettings androidSettings =
        AndroidInitializationSettings('@mipmap/ic_launcher');

    const DarwinInitializationSettings iosSettings =
        DarwinInitializationSettings();

    const InitializationSettings settings = InitializationSettings(
      android: androidSettings,
      iOS: iosSettings,
      macOS: iosSettings,
    );

    await _notifications.initialize(settings: settings);

    _isInitialized = true;
  }

  // Asks the phone/computer for notification permission.
  static Future<void> requestPermissions() async {
    await initialize();

    await _notifications
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >()
        ?.requestNotificationsPermission();

    await _notifications
        .resolvePlatformSpecificImplementation<
          IOSFlutterLocalNotificationsPlugin
        >()
        ?.requestPermissions(alert: true, badge: true, sound: true);

    await _notifications
        .resolvePlatformSpecificImplementation<
          MacOSFlutterLocalNotificationsPlugin
        >()
        ?.requestPermissions(alert: true, badge: true, sound: true);
  }

  // Shows a notification immediately. Useful for testing.
  static Future<void> showNow({
    required int id,
    required String title,
    required String body,
    String? payload,
  }) async {
    await requestPermissions();

    await _notifications.show(
      id: id,
      title: title,
      body: body,
      notificationDetails: _notificationDetails,
      payload: payload,
    );
  }

  // Schedules one notification for a future date and time.
  static Future<void> scheduleReminder({
    required int id,
    required String title,
    required String body,
    required DateTime scheduledDate,
    String? payload,
  }) async {
    await requestPermissions();

    final DateTime now = DateTime.now();

    if (scheduledDate.isBefore(now)) {
      return;
    }

    final timezone.TZDateTime zonedDate = timezone.TZDateTime.from(
      scheduledDate,
      timezone.local,
    );

    await _notifications.zonedSchedule(
      id: id,
      title: title,
      body: body,
      scheduledDate: zonedDate,
      notificationDetails: _notificationDetails,
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      payload: payload,
    );
  }

  // Reports scheduling outcomes without changing existing reminder callers.
  static Future<NotificationScheduleOutcome> tryScheduleReminder({
    required int id,
    required String title,
    required String body,
    required DateTime scheduledDate,
    String? payload,
  }) {
    return ReminderNotificationScheduler(
      requestPermission: () async {
        await initialize();
        if (kIsWeb) return false;
        switch (defaultTargetPlatform) {
          case TargetPlatform.android:
            return await _notifications
                    .resolvePlatformSpecificImplementation<
                      AndroidFlutterLocalNotificationsPlugin
                    >()
                    ?.requestNotificationsPermission() ??
                false;
          case TargetPlatform.iOS:
            return await _notifications
                    .resolvePlatformSpecificImplementation<
                      IOSFlutterLocalNotificationsPlugin
                    >()
                    ?.requestPermissions(
                      alert: true,
                      badge: true,
                      sound: true,
                    ) ??
                false;
          case TargetPlatform.macOS:
            return await _notifications
                    .resolvePlatformSpecificImplementation<
                      MacOSFlutterLocalNotificationsPlugin
                    >()
                    ?.requestPermissions(
                      alert: true,
                      badge: true,
                      sound: true,
                    ) ??
                false;
          default:
            return false;
        }
      },
      scheduleNotification: (date) => _notifications.zonedSchedule(
        id: id,
        title: title,
        body: body,
        scheduledDate: timezone.TZDateTime.from(date, timezone.local),
        notificationDetails: _notificationDetails,
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        payload: payload,
      ),
    ).schedule(scheduledDate);
  }

  // Cancels one scheduled notification by id.
  static Future<void> cancelReminder(int id) async {
    await initialize();
    await _notifications.cancel(id: id);
  }

  // Cancels every notification created by this app.
  static Future<void> cancelAll() async {
    await initialize();
    await _notifications.cancelAll();
  }
}

enum NotificationScheduleOutcome {
  scheduled,
  permissionDenied,
  expired,
  failed,
}

// Checks time and permission before handing the reminder to the operating system.
class ReminderNotificationScheduler {
  ReminderNotificationScheduler({
    required this.requestPermission,
    required this.scheduleNotification,
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now;

  final Future<bool> Function() requestPermission;
  final Future<void> Function(DateTime) scheduleNotification;
  final DateTime Function() _now;

  Future<NotificationScheduleOutcome> schedule(DateTime date) async {
    if (!date.isAfter(_now())) return NotificationScheduleOutcome.expired;
    try {
      final granted = await requestPermission();
      if (!date.isAfter(_now())) return NotificationScheduleOutcome.expired;
      if (!granted) return NotificationScheduleOutcome.permissionDenied;
      await scheduleNotification(date);
      return NotificationScheduleOutcome.scheduled;
    } catch (_) {
      return NotificationScheduleOutcome.failed;
    }
  }
}
