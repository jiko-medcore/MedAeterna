import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;
import 'package:timezone/data/latest.dart' as tz;

class NotificationService {
  static final NotificationService _instance = NotificationService._internal();

  factory NotificationService() {
    return _instance;
  }

  NotificationService._internal();

  final FlutterLocalNotificationsPlugin flutterLocalNotificationsPlugin =
      FlutterLocalNotificationsPlugin();

  Future<void> init() async {
    tz.initializeTimeZones();
    _configureLocalTimezone();

    const AndroidInitializationSettings initializationSettingsAndroid =
        AndroidInitializationSettings('@mipmap/ic_launcher');

    const InitializationSettings initializationSettings =
        InitializationSettings(android: initializationSettingsAndroid);

    await flutterLocalNotificationsPlugin.initialize(
      initializationSettings,
      onDidReceiveNotificationResponse:
          (NotificationResponse notificationResponse) async {
            // Handle notification tap
          },
    );

    final androidPlugin = flutterLocalNotificationsPlugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    try {
      await androidPlugin?.requestNotificationsPermission();
    } catch (_) {
      // Ignore permission prompt failures on unsupported platforms/tests.
    }
  }

  void _configureLocalTimezone() {
    final targetOffsetMs = DateTime.now().timeZoneOffset.inMilliseconds;
    tz.Location? fallbackMatch;
    for (final location in tz.timeZoneDatabase.locations.values) {
      if (location.currentTimeZone.offset == targetOffsetMs) {
        if (!location.name.startsWith('Etc/')) {
          tz.setLocalLocation(location);
          return;
        }
        fallbackMatch ??= location;
      }
    }
    if (fallbackMatch != null) {
      tz.setLocalLocation(fallbackMatch);
    }
  }

  Future<void> scheduleNotification({
    required int id,
    required String title,
    required String body,
    required DateTime scheduledTime,
    required String frequency,
  }) async {
    final androidPlugin = flutterLocalNotificationsPlugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();

    var scheduleMode = AndroidScheduleMode.exactAllowWhileIdle;
    try {
      final canExact = await androidPlugin?.canScheduleExactNotifications();
      if (canExact == false) {
        scheduleMode = AndroidScheduleMode.inexactAllowWhileIdle;
      }
    } catch (_) {
      scheduleMode = AndroidScheduleMode.inexactAllowWhileIdle;
    }

    const notificationDetails = NotificationDetails(
      android: AndroidNotificationDetails(
        'medcore_reminders',
        'MedCore Reminders',
        channelDescription: 'Reminders for medications and appointments',
        importance: Importance.max,
        priority: Priority.high,
        ticker: 'ticker',
      ),
    );

    final scheduledTzTime = tz.TZDateTime.from(scheduledTime, tz.local);
    final matchComponents = _getMatchDateTimeComponents(frequency);

    try {
      await flutterLocalNotificationsPlugin.zonedSchedule(
        id,
        title,
        body,
        scheduledTzTime,
        notificationDetails,
        androidScheduleMode: scheduleMode,
        uiLocalNotificationDateInterpretation:
            UILocalNotificationDateInterpretation.absoluteTime,
        matchDateTimeComponents: matchComponents,
      );
    } catch (_) {
      if (scheduleMode != AndroidScheduleMode.inexactAllowWhileIdle) {
        await flutterLocalNotificationsPlugin.zonedSchedule(
          id,
          title,
          body,
          scheduledTzTime,
          notificationDetails,
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          uiLocalNotificationDateInterpretation:
              UILocalNotificationDateInterpretation.absoluteTime,
          matchDateTimeComponents: matchComponents,
        );
      } else {
        rethrow;
      }
    }
  }

  DateTimeComponents? _getMatchDateTimeComponents(String frequency) {
    switch (frequency) {
      case 'Daily':
        return DateTimeComponents.time;
      case 'Weekly':
        return DateTimeComponents.dayOfWeekAndTime;
      case 'Monthly':
        return DateTimeComponents.dayOfMonthAndTime;
      case 'Twice':
        // For "Twice", we'd ideally schedule two separate notifications.
        // This simple implementation treats it as Daily for now, or needs caller to schedule multiple.
        // Let's assume Daily for the sake of simplicity in this function,
        // but the caller should handle multiple schedules if needed.
        return DateTimeComponents.time;
      case 'Once':
      default:
        return null;
    }
  }

  Future<void> cancelNotification(int id) async {
    await flutterLocalNotificationsPlugin.cancel(id);
  }
}
