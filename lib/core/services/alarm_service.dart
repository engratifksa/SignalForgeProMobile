import 'dart:async';
import 'package:flutter_background_service/flutter_background_service.dart';
import 'package:android_alarm_manager_plus/android_alarm_manager_plus.dart';
import 'background_service.dart';

class AlarmService {
  static Future<void> initialize() async {
    await AndroidAlarmManager.initialize();
  }

  /// Schedules a periodic watchdog that ensures the background service is running.
  static Future<void> scheduleBackgroundLoop() async {
    // Schedule the watchdog to run every 10 minutes
    await AndroidAlarmManager.periodic(
      const Duration(minutes: 10),
      999, // ID
      watchdogCallback,
      exact: true,
      wakeup: true,
      allowWhileIdle: true,
      rescheduleOnReboot: true,
    );
    print('[AlarmService] Silent Watchdog scheduled.');
  }

  @pragma('vm:entry-point')
  static Future<void> watchdogCallback() async {
    print('[AlarmService] Watchdog firing...');
    final service = FlutterBackgroundService();
    final isRunning = await service.isRunning();

    if (!isRunning) {
      print('[AlarmService] ⚠️ Background service NOT running. Restarting...');
      // Re-initialize and start the service
      await initializeBackgroundService();
      await service.startService();
    } else {
      print('[AlarmService] ✅ Background service is healthy.');
    }
  }
}
