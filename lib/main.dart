import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'app.dart';
import 'core/services/background_service.dart';

import 'core/services/notification_service.dart';
import 'core/services/alarm_service.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  
  // Initialize services here (storage, background tasks, etc.)
  await NotificationService.initialize();
  await NotificationService.requestPermissions();
  
  // Start the background engine
  await initializeBackgroundService();
  
  // Initialize and schedule the Maximize/Minimize loop
  await AlarmService.initialize();
  await AlarmService.scheduleBackgroundLoop();
  
  runApp(
    const ProviderScope(
      child: SignalForgeApp(),
    ),
  );
}
