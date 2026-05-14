import 'package:flutter/material.dart';
import '../../core/theme/app_theme.dart';
import '../../core/services/logger_service.dart';
import 'package:flutter_background_service/flutter_background_service.dart';
import 'dart:async';

class ConsoleScreen extends StatefulWidget {
  const ConsoleScreen({Key? key}) : super(key: key);

  @override
  State<ConsoleScreen> createState() => _ConsoleScreenState();
}

class _ConsoleScreenState extends State<ConsoleScreen> {
  final ScrollController _scrollController = ScrollController();
  late StreamSubscription _sub;
  final List<String> _logs = [];

  @override
  void initState() {
    super.initState();
    _logs.addAll(LoggerService().history);
    
    // Listen to local logs (this handles both UI logs and synced Background logs)
    _sub = LoggerService().logs.listen((msg) {
      if (mounted) {
        setState(() => _logs.add(msg));
        _scrollToBottom();
      }
    });
  }

  @override
  void dispose() {
    _sub.cancel();
    _scrollController.dispose();
    super.dispose();
  }

  void _scrollToBottom() {
    Future.delayed(const Duration(milliseconds: 100), () {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOut,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('SYSTEM TERMINAL', style: TextStyle(fontSize: 14, letterSpacing: 2, fontWeight: FontWeight.bold)),
        actions: [
          IconButton(
            icon: const Icon(Icons.delete_outline, size: 20),
            onPressed: () => setState(() => _logs.clear()),
          )
        ],
      ),
      body: Container(
        margin: const EdgeInsets.all(12),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.black,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: AppTheme.electricCyan.withValues(alpha: 0.2)),
        ),
        child: ListView.builder(
          controller: _scrollController,
          itemCount: _logs.length,
          itemBuilder: (context, index) {
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Text(
                _logs[index],
                style: const TextStyle(
                  color: AppTheme.electricCyan,
                  fontFamily: 'monospace',
                  fontSize: 10,
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
