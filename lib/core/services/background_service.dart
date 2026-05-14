import 'dart:async';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_background_service/flutter_background_service.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
import 'package:tdlib/td_api.dart' as td_api;
import '../storage/secure_storage_service.dart';
import 'telegram_service.dart';
import '../licensing/license_validator.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'logger_service.dart';
import 'telegram_worker.dart';
import 'dart:isolate';

Future<void> initializeBackgroundService() async {
  final service = FlutterBackgroundService();

  const AndroidNotificationChannel channel = AndroidNotificationChannel(
    'forge_engine_bg', // id
    'Forge Pro Security', // name
    description: 'Secures your automated trading link 24/7.', // description
    importance: Importance.max,
  );

  final FlutterLocalNotificationsPlugin flutterLocalNotificationsPlugin =
      FlutterLocalNotificationsPlugin();

  await flutterLocalNotificationsPlugin
      .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>()
      ?.createNotificationChannel(channel);

  await service.configure(
    androidConfiguration: AndroidConfiguration(
      onStart: onStart,
      autoStart: false,
      isForegroundMode: true,
      notificationChannelId: 'forge_engine_bg',
      initialNotificationTitle: '🛡️ FORGE ENGINE',
      initialNotificationContent: 'Monitoring MTProto Channels (Protected)',
      foregroundServiceNotificationId: 888,
      foregroundServiceTypes: [AndroidForegroundType.dataSync],
    ),
    iosConfiguration: IosConfiguration(
      autoStart: true,
      onForeground: onStart,
      onBackground: onIosBackground,
    ),
  );
  
  // Explicitly start if not already running
  if (!(await service.isRunning())) {
    await service.startService();
  }
}

@pragma('vm:entry-point')
Future<bool> onIosBackground(ServiceInstance service) async {
  WidgetsFlutterBinding.ensureInitialized();
  DartPluginRegistrant.ensureInitialized();
  return true;
}

@pragma('vm:entry-point')
void onStart(ServiceInstance service) async {
  WidgetsFlutterBinding.ensureInitialized();
  DartPluginRegistrant.ensureInitialized();
  
  LoggerService().setBgInstance(service);
  LoggerService().log('Forge Engine Online (Foreground)');

  const windowChannel = MethodChannel('com.example.signal_forge_pro/window');
  try {
    await windowChannel.invokeMethod('acquirePartialWakeLock');
    LoggerService().log('System: 🛡️ CPU WakeLock Acquired');
  } catch (e) {
    LoggerService().log('System: ⚠️ WakeLock Failed: $e');
  }

  if (service is AndroidServiceInstance) {
    service.setAsForegroundService();
    WakelockPlus.enable();
  }

  // SPAWN THE HIGH-PRIORITY WATCHER ISOLATE
  final receivePort = ReceivePort();
  await Isolate.spawn(startTelegramWorker, receivePort.sendPort);

  receivePort.listen((message) {
    if (message is SendPort) {
      TelegramService().setWorkerSendPort(message);
    } else if (message is WorkerMessage) {
      TelegramService().handleWorkerMessage(message);
    }
  });

  service.on('stopService').listen((event) {
    service.stopSelf();
  });

  final session = await SecureStorageService.getTelegramSession();
  final apiIdStr = await SecureStorageService.getTelegramApiId();
  final apiHash = await SecureStorageService.getTelegramApiHash();
  
  if (session == 'active' && apiIdStr != null && apiHash != null && apiIdStr.isNotEmpty) {
    await TelegramService().initClient(int.tryParse(apiIdStr) ?? 0, apiHash);
  }

  TelegramService().onStatusUpdate = (status) async {
    if (service is AndroidServiceInstance) {
      service.setForegroundNotificationInfo(
        title: '🛡️ FORGE ENGINE ACTIVE',
        content: 'Status: $status',
      );
    }
    
    // Auth logic relay
    if (status.contains('AuthorizationStateReady')) {
      await SecureStorageService.saveTelegramSession('active');
      service.invoke('authStatus', {'status': 'connected'});
    } else if (status.contains('AuthorizationStateWaitPhoneNumber')) {
       service.invoke('authStatus', {'status': 'waiting_phone'});
    } else if (status.contains('AuthorizationStateWaitCode')) {
       service.invoke('authStatus', {'status': 'waiting_code'});
    } else if (status.contains('AuthorizationStateClosed')) {
       await SecureStorageService.saveTelegramSession('');
       service.invoke('authStatus', {'status': 'disconnected'});
    }

    LoggerService().log('Status Change: $status');
  };

  service.on('initTelegram').listen((event) async {
    print('[Background] 📥 Command: initTelegram');
    final aId = event?['apiId'];
    final aHash = event?['apiHash'];
    await TelegramService().initClient(aId ?? 0, aHash ?? '');
  });

  service.on('sendPhone').listen((event) {
    final phone = event?['phone'] ?? '';
    print('[Background] 📥 Command: sendPhone ($phone)');
    TelegramService().sendPhoneNumber(phone);
  });

  service.on('sendAuth').listen((event) {
    final code = event?['code'] ?? '';
    print('[Background] 📥 Command: sendAuth ($code)');
    TelegramService().sendAuthCode(code);
  });

  service.on('destroyTelegram').listen((event) {
    TelegramService().destroyClient();
  });

  service.on('resetTelegramSession').listen((event) async {
    await TelegramService().resetSession();
  });

  TelegramService().onSignalProcessed.listen((_) {
    service.invoke('signalProcessed');
  });

  Timer.periodic(const Duration(seconds: 30), (timer) async {
    // Background heartbeat.

    // CRITICAL: Background License Security Lockdown
    final bundle = await SecureStorageService.getLicenseBundle();
    if (bundle != null && bundle.isNotEmpty) {
      final licenseResult = await LicenseValidator.validateLicense(bundle);
      if (!licenseResult.isValid) {
        LoggerService().log('🚨 SECURITY: License Expired. Shutting down engine...');
        TelegramService().destroyClient();
        if (service is AndroidServiceInstance) {
          service.setForegroundNotificationInfo(
            title: '⚠️ LICENSE EXPIRED',
            content: 'Engine stopped. Please renew license.',
          );
        }
        return;
      }
    } else {
      LoggerService().log('🚨 SECURITY: No License Found. Shutting down engine...');
      TelegramService().destroyClient();
      return;
    }

    // Keep alive logic
    if (service is AndroidServiceInstance) {
       if (!(await service.isForegroundService())) {
         service.setAsForegroundService();
       }
    }
    try {
      await windowChannel.invokeMethod('acquirePartialWakeLock');
    } catch (_) {}

    service.invoke('update');
    LoggerService().log('Engine Heartbeat: Link Stable');
  });
}
