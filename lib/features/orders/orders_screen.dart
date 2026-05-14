import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_background_service/flutter_background_service.dart';
import '../../core/theme/app_theme.dart';
import '../../core/providers/app_providers.dart';
import 'dart:async';

class OrdersScreen extends ConsumerStatefulWidget {
  const OrdersScreen({Key? key}) : super(key: key);

  @override
  ConsumerState<OrdersScreen> createState() => _OrdersScreenState();
}

class _OrdersScreenState extends ConsumerState<OrdersScreen> {
  Timer? _refreshTimer;
  StreamSubscription? _signalSub;

  @override
  void initState() {
    super.initState();
    // 1. Listen for immediate background events (signal placement)
    _signalSub = FlutterBackgroundService().on('signalProcessed').listen((_) {
      if (mounted) {
        ref.refresh(openOrdersProvider);
      }
    });

    // 2. Periodic poll every 5 seconds for order status updates
    _refreshTimer = Timer.periodic(const Duration(seconds: 5), (_) {
      if (mounted && ModalRoute.of(context)?.isCurrent == true) {
        ref.refresh(openOrdersProvider);
      }
    });
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    _signalSub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ordersAsyncValue = ref.watch(openOrdersProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('ACTIVE ORDERS'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh, color: AppTheme.electricCyan),
            onPressed: () => ref.refresh(openOrdersProvider),
          ),
          ordersAsyncValue.maybeWhen(
            data: (orders) => orders.isNotEmpty
                ? IconButton(
                    icon: const Icon(Icons.delete_sweep_outlined, color: AppTheme.emergencyRed),
                    tooltip: 'Cancel All Active Orders',
                    onPressed: () async {
                      final confirm = await showDialog<bool>(
                        context: context,
                        builder: (ctx) => AlertDialog(
                          backgroundColor: AppTheme.surfaceObsidian,
                          title: const Text('Cancel Active Orders', style: TextStyle(color: AppTheme.textMain)),
                          content: const Text(
                            'This will cancel ALL active open orders on Binance. Continue?',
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
                              child: const Text('CANCEL ALL', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                            ),
                          ],
                        ),
                      );
                      
                      if (confirm == true) {
                        try {
                          final apiClient = await ref.read(apiClientProvider.future);
                          if (apiClient != null) {
                            final symbols = orders.map((o) => o['symbol'].toString()).toSet();
                            for (var symbol in symbols) {
                              await apiClient.delete('/fapi/v1/allOpenOrders', params: {'symbol': symbol});
                            }
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('All open orders cancelled successfully.')),
                            );
                          }
                        } catch (e) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text('Failed to cancel orders: $e')),
                          );
                        }
                        ref.refresh(openOrdersProvider);
                      }
                    },
                  )
                : const SizedBox.shrink(),
            orElse: () => const SizedBox.shrink(),
          ),
        ],
      ),
      body: ordersAsyncValue.when(
        loading: () => const Center(child: CircularProgressIndicator(color: AppTheme.electricCyan)),
        error: (err, stack) => _buildErrorState(err.toString()),
        data: (orders) {
          if (orders.isEmpty) {
            return _buildEmptyState();
          }

          return ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: orders.length,
            itemBuilder: (context, index) {
              return _buildOrderCard(orders[index] as Map<String, dynamic>);
            },
          );
        },
      ),
    );
  }

  Widget _buildErrorState(String errorMsg) {
    bool isKeyError = errorMsg.contains('API Keys not configured');
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(isKeyError ? Icons.key_off : Icons.error_outline, size: 64, color: AppTheme.emergencyRed),
            const SizedBox(height: 24),
            Text(
              isKeyError ? 'API KEYS MISSING' : 'CONNECTION ERROR',
              style: const TextStyle(color: AppTheme.emergencyRed, fontWeight: FontWeight.bold, letterSpacing: 2),
            ),
            const SizedBox(height: 12),
            Text(
              isKeyError 
                ? 'Please configure your Binance API keys in the Settings tab.'
                : errorMsg,
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppTheme.textMuted, fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.swap_horiz, size: 80, color: AppTheme.electricCyan.withOpacity(0.3)),
          const SizedBox(height: 24),
          const Text(
            'NO OPEN ORDERS',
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

  Widget _buildOrderCard(Map<String, dynamic> order) {
    final isBuy = order['side'] == 'BUY';
    final color = isBuy ? AppTheme.electricCyan : AppTheme.emergencyRed;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.surfaceObsidian,
        borderRadius: BorderRadius.circular(8),
        border: Border(left: BorderSide(color: color, width: 4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(order['symbol'], style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
              Text(
                order['type'], // e.g., LIMIT, STOP_MARKET
                style: const TextStyle(color: AppTheme.textMuted, fontSize: 10, fontWeight: FontWeight.w600),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _statText('PRICE', order['price'].toString()),
              _statText('AMOUNT', order['origQty'].toString()),
              _statText('SIDE', order['side'], color: color),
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
        Text(label, style: const TextStyle(color: AppTheme.textMuted, fontSize: 10)),
        const SizedBox(height: 2),
        Text(val, style: TextStyle(color: color, fontSize: 13, fontWeight: FontWeight.bold, fontFamily: 'monospace')),
      ],
    );
  }
}
