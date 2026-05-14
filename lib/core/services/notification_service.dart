import 'dart:async';
import 'dart:io';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

class NotificationService {
  static final FlutterLocalNotificationsPlugin _notificationsPlugin = FlutterLocalNotificationsPlugin();
  static bool _initialized = false;

  static Future<void> initialize() async {
    if (_initialized) return;

    const AndroidInitializationSettings androidSettings = AndroidInitializationSettings('@mipmap/ic_launcher');
    const DarwinInitializationSettings iosSettings = DarwinInitializationSettings(
      requestAlertPermission: true,
      requestBadgePermission: true,
      requestSoundPermission: true,
    );
    const InitializationSettings initSettings = InitializationSettings(
      android: androidSettings,
      iOS: iosSettings,
    );

    await _notificationsPlugin.initialize(settings: initSettings);
    _initialized = true;
  }

  static Future<bool> requestPermissions() async {
    if (Platform.isAndroid) {
      final result = await _notificationsPlugin
          .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
          ?.requestNotificationsPermission();
      return result ?? false;
    }
    return true;
  }

  static Future<void> showNotification({required String title, required String body, int id = 0}) async {
    await initialize();
    const AndroidNotificationDetails androidDetails = AndroidNotificationDetails(
      'signal_forge_alerts', 
      'Signal Forge Alerts',
      channelDescription: 'High importance alerts for signals and orders',
      importance: Importance.max,
      priority: Priority.high,
    );
    const NotificationDetails platformDetails = NotificationDetails(
      android: androidDetails,
      iOS: DarwinNotificationDetails(),
    );
    await _notificationsPlugin.show(id: id, title: title, body: body, notificationDetails: platformDetails);
  }

  static void scheduleExpiryNotification({
    required int signalId,
    required String asset,
    required double maxSignalAgeMins,
  }) {
    // Notify 60 minutes before the window expires
    final notifyDelayMins = maxSignalAgeMins - 60;
    if (notifyDelayMins > 0) {
      Timer(Duration(minutes: notifyDelayMins.toInt()), () {
        showNotification(
          id: signalId + 1000,
          title: 'Signal Expiring Soon',
          body: 'The $asset signal will expire in 60 minutes.',
        );
      });
    }
  }
}
