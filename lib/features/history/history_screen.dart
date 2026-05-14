import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_background_service/flutter_background_service.dart';
import '../../core/storage/database_service.dart';
import '../../features/execution/execution_engine.dart';
import '../../features/binance/precision_engine.dart';
import '../../features/signals/signal_parser.dart';
import '../../core/theme/app_theme.dart';
import '../../core/providers/app_providers.dart';
import '../../core/storage/secure_storage_service.dart';
import '../../features/binance/binance_api_client.dart';

class HistoryScreen extends ConsumerStatefulWidget {
  const HistoryScreen({Key? key}) : super(key: key);

  @override
  ConsumerState<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends ConsumerState<HistoryScreen> {
  Timer? _autoRefreshTimer;
  StreamSubscription? _signalSub;

  @override
  void initState() {
    super.initState();
    // 1. Listen for immediate background events
    _signalSub = FlutterBackgroundService().on('signalProcessed').listen((_) {
      if (mounted) {
        ref.refresh(historyProvider);
      }
    });

    // 2. SURGICAL ENFORCEMENT: Auto-refresh every 5 seconds
    _autoRefreshTimer = Timer.periodic(const Duration(seconds: 5), (_) {
      if (mounted && ModalRoute.of(context)?.isCurrent == true) {
        ref.refresh(historyProvider);
      }
    });
  }

  @override
  void dispose() {
    _autoRefreshTimer?.cancel();
    _signalSub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final historyAsyncValue = ref.watch(historyProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('TRADE LEDGER'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh, color: AppTheme.electricCyan),
            onPressed: () => ref.refresh(historyProvider),
          ),
          historyAsyncValue.maybeWhen(
            data: (trades) => trades.isNotEmpty
                ? IconButton(
                    icon: const Icon(Icons.delete_sweep_outlined, color: AppTheme.emergencyRed),
                    tooltip: 'Clear All Trades',
                    onPressed: () async {
                      final confirm = await showDialog<bool>(
                        context: context,
                        builder: (ctx) => AlertDialog(
                          backgroundColor: AppTheme.surfaceObsidian,
                          title: const Text('Clear Trade Ledger', style: TextStyle(color: AppTheme.textMain)),
                          content: const Text(
                            'This will permanently delete all trade history records. Continue?',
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
                        await DatabaseService.deleteAllTrades();
                        ref.refresh(historyProvider);
                      }
                    },
                  )
                : const SizedBox.shrink(),
            orElse: () => const SizedBox.shrink(),
          ),
        ],
      ),
      body: historyAsyncValue.when(
        loading: () => const Center(child: CircularProgressIndicator(color: AppTheme.electricCyan)),
        error: (err, stack) => Center(child: Text('Error: $err', style: const TextStyle(color: AppTheme.emergencyRed))),
        data: (trades) {
          if (trades.isEmpty) {
            return _buildEmptyState();
          }

          return ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: trades.length,
            itemBuilder: (context, index) {
              return _buildTradeCard(trades[index], ref, context);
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
          Icon(Icons.history, size: 80, color: AppTheme.electricCyan.withOpacity(0.3)),
          const SizedBox(height: 24),
          const Text(
            'NO TRADE HISTORY',
            style: TextStyle(
              color: AppTheme.textMuted,
              fontSize: 16,
              fontWeight: FontWeight.bold,
              letterSpacing: 2,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTradeCard(Map<String, dynamic> trade, WidgetRef ref, BuildContext context) {
    final date = DateTime.fromMillisecondsSinceEpoch(trade['timestamp']);
    final dateStr = "${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')} ${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}";
    
    final status = trade['status']?.toString() ?? 'UNKNOWN';
    final isParked = status.startsWith('PARKED') || status.startsWith('FAILED');
    final isPlaced = status == 'PLACED' || status.startsWith('EXECUTED');
    
    Color statusColor;
    Color statusBg;
    if (isPlaced) {
      statusColor = Colors.greenAccent;
      statusBg = Colors.green.withOpacity(0.15);
    } else if (isParked) {
      statusColor = Colors.orangeAccent;
      statusBg = Colors.orange.withOpacity(0.12);
    } else {
      statusColor = AppTheme.emergencyRed;
      statusBg = AppTheme.emergencyRed.withOpacity(0.1);
    }

    // Determine short label and detailed reason
    String statusLabel;
    String? statusReason;
    if (status == 'PARKED') {
      statusLabel = 'PARKED';
      statusReason = 'Awaiting manual execution (Auto-Execute is OFF)';
    } else if (status == 'PARKED - EXPIRED AGE') {
      statusLabel = 'EXPIRED';
      statusReason = 'Signal age exceeded the configured maximum. Park for manual review.';
    } else if (status.startsWith('PARKED - ')) {
      statusLabel = 'PARKED';
      statusReason = status.replaceFirst('PARKED - ', '');
    } else if (status == 'FAILED - NO API KEYS') {
      statusLabel = 'NO KEYS';
      statusReason = 'Binance API keys are not configured in Settings.';
    } else if (status == 'SKIPPED') {
      statusLabel = 'SKIPPED';
      statusReason = null;
    } else {
      statusLabel = status.length > 14 ? '${status.substring(0, 14)}…' : status;
      statusReason = null;
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.surfaceObsidian,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: isParked ? Colors.orange.withOpacity(0.25) : Colors.white.withOpacity(0.05)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(trade['asset'] ?? '-', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: statusBg,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: statusColor.withOpacity(0.4)),
                ),
                child: Text(
                  statusLabel,
                  style: TextStyle(color: statusColor, fontSize: 10, fontWeight: FontWeight.bold, letterSpacing: 1),
                ),
              ),
            ],
          ),
          if (statusReason != null) ...[
            const SizedBox(height: 6),
            Row(
              children: [
                Icon(Icons.info_outline, size: 11, color: statusColor.withOpacity(0.7)),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    statusReason,
                    style: TextStyle(color: statusColor.withOpacity(0.8), fontSize: 10, fontStyle: FontStyle.italic),
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _statText('EXEC PRICE', trade['executedPrice'].toString()),
              _statText('QTY', trade['quantity'].toString()),
              _statText('TIME', dateStr),
            ],
          ),
          if (isParked && status != 'SKIPPED') ...[
            const SizedBox(height: 16),
            const Divider(color: Colors.white10, height: 1),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () async {
                      await DatabaseService.updateTradeStatus(trade['id'], 'SKIPPED');
                      await DatabaseService.updateSignalStatus(trade['signalId'], 'SKIPPED');
                      ref.refresh(historyProvider);
                    },
                    icon: const Icon(Icons.block, size: 14),
                    label: const Text('SKIP'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppTheme.textMuted,
                      side: const BorderSide(color: Colors.white24),
                      padding: const EdgeInsets.symmetric(vertical: 10),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: () async {
                      await _executeParkedSignal(trade, ref, context);
                    },
                    icon: const Icon(Icons.flash_on, size: 14),
                    label: const Text('EXECUTE', style: TextStyle(fontWeight: FontWeight.bold)),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppTheme.electricCyan,
                      foregroundColor: AppTheme.surfaceObsidian,
                      padding: const EdgeInsets.symmetric(vertical: 10),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _executeParkedSignal(Map<String, dynamic> trade, WidgetRef ref, BuildContext context) async {
    final signalId = trade['signalId'];
    if (signalId == null || signalId == 0) return;

    final signalData = await DatabaseService.getSignalById(signalId);
    if (signalData == null) return;

    final parsedSignal = ParsedSignal(
      asset: signalData['asset'],
      marketType: 'Futures',
      direction: signalData['direction'],
      entry: signalData['entryPrice'],
      takeProfits: [
        signalData['tp1'], signalData['tp2'], signalData['tp3'], signalData['tp4']
      ],
      stopLoss: signalData['stopLoss'],
      timestamp: DateTime.fromMillisecondsSinceEpoch(signalData['timestamp']),
      isFresh: true, // Force execution since user explicitly clicked
    );

    final apiKey = await SecureStorageService.getBinanceApiKey();
    final apiSecret = await SecureStorageService.getBinanceSecret();
    if (apiKey == null || apiKey.isEmpty || apiSecret == null || apiSecret.isEmpty) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('API Keys not configured.')));
      }
      return;
    }

    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    
    final policy = TradePolicy(
      leverage: (prefs.getDouble('leverage') ?? 10.0).toInt(),
      marginType: prefs.getString('marginType') ?? 'ISOLATED',
      usdtRiskPerTrade: prefs.getDouble('riskValue') ?? 10.0,
      orderType: prefs.getString('orderType') ?? 'LIMIT',
      timeInForce: prefs.getString('timeInForce') ?? 'GTC',
      postOnlyLimit: prefs.getBool('postOnlyLimit') ?? false,
      reduceOnlyExits: prefs.getBool('reduceOnlyExits') ?? true,
      strictSignalEntry: prefs.getBool('strictSignalEntry') ?? false,
      slippage: (prefs.getBool('enforceSlippage') ?? false) ? prefs.getDouble('slippage') : null,
      rrRatio: (prefs.getBool('enforceRR') ?? false) ? prefs.getDouble('rrRatio') : null,
    );

    final apiClient = BinanceApiClient(apiKey: apiKey, apiSecret: apiSecret);
    final precisionEngine = PrecisionEngine(apiClient);
    await precisionEngine.loadExchangeInfo();

    final executionEngine = ExecutionEngine(
      apiClient: apiClient,
      precisionEngine: precisionEngine,
      policy: policy,
    );

    try {
      await executionEngine.executeSignal(parsedSignal, signalId);
      await DatabaseService.updateTradeStatus(trade['id'], 'EXECUTED (MANUAL)');
    } catch (e) {
      await DatabaseService.updateTradeStatus(trade['id'], 'FAILED - API EXCEPTION');
    }

    ref.refresh(historyProvider);
  }

  Widget _statText(String label, String val) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(color: AppTheme.textMuted, fontSize: 10)),
        const SizedBox(height: 2),
        Text(val, style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold, fontFamily: 'monospace')),
      ],
    );
  }
}
