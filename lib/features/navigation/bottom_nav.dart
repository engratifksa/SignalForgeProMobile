import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../dashboard/dashboard_screen.dart';
import '../signals/signals_screen.dart';
import '../orders/orders_screen.dart';
import '../history/history_screen.dart';
import '../settings/settings_screen.dart';
import '../console/console_screen.dart';
import '../../core/theme/app_theme.dart';
import '../../core/services/telegram_service.dart';
import '../../core/services/logger_service.dart';
import 'package:flutter_background_service/flutter_background_service.dart';
import 'dart:async';
import '../../core/providers/app_providers.dart';

class BottomNav extends ConsumerStatefulWidget {
  const BottomNav({Key? key}) : super(key: key);

  @override
  ConsumerState<BottomNav> createState() => _BottomNavState();
}

class _BottomNavState extends ConsumerState<BottomNav> {
  int _currentIndex = 0;

  final List<Widget> _screens = [
    const DashboardScreen(),
    const SignalsScreen(),
    const OrdersScreen(),
    const HistoryScreen(),
    const ConsoleScreen(),
    const SettingsScreen(),
  ];

  StreamSubscription<Map<String, dynamic>?>? _signalSub;

  @override
  void initState() {
    super.initState();
    // Initialize IPC in UI Isolate
    LoggerService().initIpcListener();

    // Wire TelegramService callback: auto-refresh Signals tab when a message arrives
    _signalSub = FlutterBackgroundService().on('signalProcessed').listen((_) {
      // Refresh the signals provider so the Signals tab updates in real-time
      if (mounted) {
        ref.refresh(signalsProvider);
        print('BottomNav: Signal received — refreshing signalsProvider');
      }
    });
  }

  @override
  void dispose() {
    _signalSub?.cancel();
    super.dispose();
  }



  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) async {
        if (didPop) return;
        
        final bool? shouldExit = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            backgroundColor: AppTheme.surfaceObsidian,
            title: const Text('BACKGROUND EXECUTION ACTIVE', style: TextStyle(color: AppTheme.electricCyan, fontWeight: FontWeight.bold, fontSize: 14)),
            content: const Text(
              'SignalForge Pro will continue to monitor Telegram channels and actively execute signals in the background according to your Trade Policy.\n\nIf you wish to stop automated trading while the app is closed, please turn off "Auto-Execute Signals" in Settings first.\n\nAre you sure you want to close the dashboard?',
              style: TextStyle(color: AppTheme.textMuted, fontSize: 13, height: 1.4),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(false),
                child: const Text('CANCEL', style: TextStyle(color: Colors.white54)),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(backgroundColor: AppTheme.electricCyan, foregroundColor: AppTheme.obsidian),
                onPressed: () => Navigator.of(context).pop(true),
                child: const Text('CLOSE APP', style: TextStyle(fontWeight: FontWeight.bold)),
              ),
            ],
          ),
        );

        if (shouldExit == true) {
          SystemNavigator.pop();
        }
      },
      child: Scaffold(
        body: IndexedStack(
          index: _currentIndex,
          children: _screens,
        ),
        bottomNavigationBar: Container(
          decoration: BoxDecoration(
            border: Border(top: BorderSide(color: AppTheme.electricCyan.withValues(alpha: 0.1))),
          ),
          child: BottomNavigationBar(
            currentIndex: _currentIndex,
            onTap: (index) => setState(() => _currentIndex = index),
            items: const [
              BottomNavigationBarItem(icon: Icon(Icons.dashboard_outlined), activeIcon: Icon(Icons.dashboard), label: 'Dash'),
              BottomNavigationBarItem(icon: Icon(Icons.bolt_outlined), activeIcon: Icon(Icons.bolt), label: 'Signals'),
              BottomNavigationBarItem(icon: Icon(Icons.swap_horiz_outlined), activeIcon: Icon(Icons.swap_horiz), label: 'Orders'),
              BottomNavigationBarItem(icon: Icon(Icons.history_outlined), activeIcon: Icon(Icons.history), label: 'History'),
              BottomNavigationBarItem(icon: Icon(Icons.terminal_outlined), activeIcon: Icon(Icons.terminal), label: 'Console'),
              BottomNavigationBarItem(icon: Icon(Icons.settings_outlined), activeIcon: Icon(Icons.settings), label: 'Settings'),
            ],
          ),
        ),
      ),
    );
  }
}
