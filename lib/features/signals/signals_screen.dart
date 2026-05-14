import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/theme/app_theme.dart';
import '../../core/providers/app_providers.dart';
import '../../core/storage/database_service.dart';

import '../../core/services/telegram_service.dart';
import 'package:flutter_background_service/flutter_background_service.dart';
import 'dart:async';

class SignalsScreen extends ConsumerStatefulWidget {
  const SignalsScreen({Key? key}) : super(key: key);

  @override
  ConsumerState<SignalsScreen> createState() => _SignalsScreenState();
}

class _SignalsScreenState extends ConsumerState<SignalsScreen> {
  StreamSubscription<void>? _signalSub;
  Timer? _autoRefreshTimer;

  @override
  void initState() {
    super.initState();
    // 1. Listen for immediate background events
    _signalSub = FlutterBackgroundService().on('signalProcessed').listen((_) {
      if (mounted) {
        ref.refresh(signalsProvider);
      }
    });

    // 2. SURGICAL ENFORCEMENT: Auto-refresh every 5 seconds for UI state sync
    _autoRefreshTimer = Timer.periodic(const Duration(seconds: 5), (_) {
      if (mounted && ModalRoute.of(context)?.isCurrent == true) {
        ref.refresh(signalsProvider);
      }
    });
  }

  @override
  void dispose() {
    _signalSub?.cancel();
    _autoRefreshTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final signalsAsyncValue = ref.watch(signalsProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('SIGNAL INTELLIGENCE'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh, color: AppTheme.electricCyan),
            onPressed: () => ref.refresh(signalsProvider),
          ),
          signalsAsyncValue.maybeWhen(
            data: (signals) => signals.isNotEmpty
                ? IconButton(
                    icon: const Icon(Icons.delete_sweep_outlined, color: AppTheme.emergencyRed),
                    tooltip: 'Clear All Signals',
                    onPressed: () async {
                      final confirm = await showDialog<bool>(
                        context: context,
                        builder: (ctx) => AlertDialog(
                          backgroundColor: AppTheme.surfaceObsidian,
                          title: const Text('Clear All Signals', style: TextStyle(color: AppTheme.textMain)),
                          content: const Text(
                            'This will permanently delete all signals from history. Continue?',
                            style: TextStyle(color: AppTheme.textMuted),
                          ),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.of(ctx).pop(false),
                              child: const Text('CANCEL', style: TextStyle(color: Colors.white54)),
                            ),
                            ElevatedButton(
                              style: ElevatedButton.styleFrom(backgroundColor: AppTheme.emergencyRed),
                              onPressed: () => Navigator.of(ctx).pop(true),
                              child: const Text('CLEAR', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                            ),
                          ],
                        ),
                      );
                      if (confirm == true) {
                        await DatabaseService.deleteAllSignals();
                        ref.refresh(signalsProvider);
                      }
                    },
                  )
                : const SizedBox.shrink(),
            orElse: () => const SizedBox.shrink(),
          ),
        ],
      ),
      body: signalsAsyncValue.when(
        loading: () => const Center(child: CircularProgressIndicator(color: AppTheme.electricCyan)),
        error: (err, stack) => Center(child: Text('Error: $err', style: const TextStyle(color: AppTheme.emergencyRed))),
        data: (signals) {
          if (signals.isEmpty) {
            return _buildEmptyState();
          }

          return ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: signals.length,
            itemBuilder: (context, index) {
              final signal = signals[index];
              return _buildSignalCard(signal);
            },
          );
        },
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.satellite_alt, size: 80, color: AppTheme.electricCyan.withValues(alpha: 0.3)),
          const SizedBox(height: 24),
          const Text(
            'WAITING FOR SIGNALS',
            style: TextStyle(
              color: AppTheme.textMuted,
              fontSize: 16,
              fontWeight: FontWeight.bold,
              letterSpacing: 2,
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'MTProto engine is actively listening...',
            style: TextStyle(color: AppTheme.textMuted, fontSize: 12),
          ),
        ],
      ),
    );
  }

  Widget _buildSignalCard(Map<String, dynamic> signal) {
    final isBuy = signal['direction'] == 'BUY';
    final color = isBuy ? AppTheme.electricCyan : AppTheme.emergencyRed;

    final date = DateTime.fromMillisecondsSinceEpoch(signal['timestamp']);
    final timeStr = "${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}";

    final tp4 = (signal['tp4'] as num?)?.toDouble() ?? 0.0;
    final tp3 = (signal['tp3'] as num?)?.toDouble() ?? 0.0;
    final tp2 = (signal['tp2'] as num?)?.toDouble() ?? 0.0;
    final tp1 = (signal['tp1'] as num?)?.toDouble() ?? 0.0;

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(16),
      decoration: AppTheme.glassDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(color: color.withValues(alpha: 0.5)),
                    ),
                    child: Text(
                      signal['direction'],
                      style: TextStyle(color: color, fontWeight: FontWeight.bold, fontSize: 12),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Text(
                    signal['asset'],
                    style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(width: 8),
                  Builder(builder: (_) {
                    final s = (signal['status'] ?? 'RECEIVED').toString();
                    Color badgeColor;
                    String label;
                    if (s == 'PLACED' || s.startsWith('EXECUTED')) {
                      badgeColor = Colors.greenAccent;
                      label = s == 'PLACED' ? 'PLACED' : 'EXECUTED';
                    } else if (s.startsWith('PARKED') || s == 'SKIPPED') {
                      badgeColor = Colors.orangeAccent;
                      label = s == 'PARKED - EXPIRED AGE' ? 'EXPIRED' : s.startsWith('PARKED') ? 'PARKED' : 'SKIPPED';
                    } else if (s.startsWith('FAILED')) {
                      badgeColor = AppTheme.emergencyRed;
                      // Display the actual error reason stored in the database instead of a generic 'FAILED' mask
                      label = s.length > 25 ? '${s.substring(0, 25)}...' : s;
                    } else {
                      badgeColor = Colors.white38;
                      label = s;
                    }
                    return Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: badgeColor.withOpacity(0.15),
                        borderRadius: BorderRadius.circular(4),
                        border: Border.all(color: badgeColor.withOpacity(0.5)),
                      ),
                      child: Text(
                        label,
                        style: TextStyle(fontSize: 9, color: badgeColor, fontWeight: FontWeight.bold),
                      ),
                    );
                  }),
                ],
              ),
              Text(timeStr, style: const TextStyle(color: AppTheme.textMuted, fontSize: 12)),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _statText('ENTRY', signal['entryPrice'].toString()),
              Expanded(
                child: Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 12,
                  runSpacing: 8,
                  children: [
                    if (tp1 > 0) _statText('TP1', tp1.toString()),
                    if (tp2 > 0) _statText('TP2', tp2.toString()),
                    if (tp3 > 0) _statText('TP3', tp3.toString()),
                    if (tp4 > 0) _statText('TP4', tp4.toString()),
                  ],
                ),
              ),
              _statText('STOP LOSS', signal['stopLoss'].toString(), color: AppTheme.emergencyRed),
            ],
          ),
        ],
      ),
    );
  }

  Widget _statText(String label, String val, {Color color = AppTheme.textMain}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(color: AppTheme.textMuted, fontSize: 10, fontWeight: FontWeight.w600)),
        const SizedBox(height: 4),
        Text(val, style: TextStyle(color: color, fontSize: 14, fontWeight: FontWeight.bold, fontFamily: 'monospace')),
      ],
    );
  }
}
