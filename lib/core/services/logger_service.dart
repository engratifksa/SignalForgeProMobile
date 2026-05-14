import 'dart:async';
import 'package:flutter_background_service/flutter_background_service.dart';

/// Professional Logger that works across all app isolates safely.
class LoggerService {
  static final LoggerService _instance = LoggerService._internal();
  factory LoggerService() => _instance;
  LoggerService._internal();

  final _logController = StreamController<String>.broadcast();
  Stream<String> get logs => _logController.stream;

  final List<String> _history = [];
  List<String> get history => List.unmodifiable(_history);

  ServiceInstance? _bgInstance;
  void setBgInstance(ServiceInstance instance) => _bgInstance = instance;

  void log(String message) {
    final timestamp = DateTime.now().toString().split('.').first.split(' ').last;
    final logLine = '[$timestamp] $message';
    
    _addToLocalHistory(logLine);
    
    // Safety check for IPC broadcast
    if (_bgInstance != null) {
      _bgInstance!.invoke('onLogMessage', {'message': logLine});
    } else {
      try {
        FlutterBackgroundService().invoke('onLogMessage', {'message': logLine});
      } catch (_) {}
    }
    
    print('FORGE_LOG: $logLine');
  }

  void _addToLocalHistory(String line) {
    // Avoid duplicates during isolate sync
    if (!_history.contains(line)) {
      _history.add(line);
      if (_history.length > 500) _history.removeAt(0);
      _logController.add(line);
    }
  }

  void initIpcListener() {
    FlutterBackgroundService().on('onLogMessage').listen((event) {
      final msg = event?['message'] as String?;
      if (msg != null) {
        _addToLocalHistory(msg);
      }
    });
  }
}
