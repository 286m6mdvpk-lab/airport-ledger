import 'dart:io';

import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

class ReminderService {
  ReminderService({
    FlutterLocalNotificationsPlugin? notifications,
    this.onDidReceiveNotificationResponse,
  }) : _notifications = notifications ?? FlutterLocalNotificationsPlugin();

  static const int _arrivalReminderId = 2005;
  static const String _channelId = 'arrival_reminder';
  static const String _channelName = '到岗检查提醒';
  static const String _channelDescription = '到岗 2 分钟后提醒记录开始检查时间';

  final FlutterLocalNotificationsPlugin _notifications;
  final void Function(NotificationResponse response)? onDidReceiveNotificationResponse;
  bool _initialized = false;
  bool _permissionRequested = false;

  /// Native builds use system notifications and do not need an in-page timer.
  bool get usesInPageFallback => false;

  Future<bool> initialize() async {
    try {
      tz_data.initializeTimeZones();
      try {
        final TimezoneInfo timezoneInfo = await FlutterTimezone.getLocalTimezone();
        tz.setLocalLocation(tz.getLocation(timezoneInfo.identifier));
      } catch (_) {
        tz.setLocalLocation(tz.getLocation('Asia/Shanghai'));
      }

      const InitializationSettings settings = InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
        ),
      );
      await _notifications.initialize(
        settings: settings,
        onDidReceiveNotificationResponse: onDidReceiveNotificationResponse,
      );
      _initialized = true;
      return true;
    } catch (_) {
      _initialized = false;
      return false;
    }
  }

  Future<void> scheduleArrivalReminder(int arrivedAtMillis) async {
    if (!_initialized) {
      await initialize();
    }
    if (!_initialized) {
      throw StateError('本地通知初始化失败');
    }

    await _ensurePermission();
    final DateTime target = DateTime.fromMillisecondsSinceEpoch(
      arrivedAtMillis,
    ).add(const Duration(minutes: 2));
    if (!target.isAfter(DateTime.now())) {
      return;
    }

    AndroidScheduleMode scheduleMode = AndroidScheduleMode.inexactAllowWhileIdle;
    if (Platform.isAndroid) {
      final AndroidFlutterLocalNotificationsPlugin? android = _notifications
          .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
      final bool exactAllowed = await android?.canScheduleExactNotifications() ?? false;
      if (exactAllowed) {
        scheduleMode = AndroidScheduleMode.exactAllowWhileIdle;
      }
    }

    await _notifications.zonedSchedule(
      id: _arrivalReminderId,
      title: '到岗 2 分钟提醒',
      body: '请核对是否已开始检查，并记录开始检查时间。',
      scheduledDate: tz.TZDateTime.from(target, tz.local),
      notificationDetails: const NotificationDetails(
        android: AndroidNotificationDetails(
          _channelId,
          _channelName,
          channelDescription: _channelDescription,
          importance: Importance.high,
          priority: Priority.high,
        ),
        iOS: DarwinNotificationDetails(
          presentAlert: true,
          presentBadge: true,
          presentSound: true,
        ),
      ),
      androidScheduleMode: scheduleMode,
      payload: 'arrival_reminder',
    );
  }

  Future<void> cancelArrivalReminder() async {
    if (!_initialized) {
      return;
    }
    await _notifications.cancel(id: _arrivalReminderId);
  }

  Future<void> _ensurePermission() async {
    if (_permissionRequested) {
      return;
    }
    _permissionRequested = true;
    if (Platform.isAndroid) {
      final AndroidFlutterLocalNotificationsPlugin? android = _notifications
          .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
      await android?.requestNotificationsPermission();
      await android?.requestExactAlarmsPermission();
    } else if (Platform.isIOS) {
      await _notifications
          .resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>()
          ?.requestPermissions(alert: true, badge: true, sound: true);
    }
  }
}
