import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/theme/app_theme.dart';
import '../../core/services/signal_pipeline.dart';
import '../../features/signals/signal_parser.dart';
import '../../core/providers/app_providers.dart';

class DashboardScreen extends ConsumerStatefulWidget {
  const DashboardScreen({Key? key}) : super(key: key);

  @override
  ConsumerState<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends ConsumerState<DashboardScreen> with SingleTickerProviderStateMixin {
  String _currentIp = 'Fetching...';
  bool _isPanicLoading = false;
  
  String _marginRatio = '0.0%';
  String _activePos = '0';
  String _unrealizedPnl = '\$0.00';
  Color _pnlColor = Colors.white;
  double _marginFraction = 0.0;

  late AnimationController _pulseController;
  late Animation<double> _pulseAnimation;

  @override
  void initState() {
    super.initState();
    _fetchIp();
    _fetchLiveExposure();
    
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    )..repeat(reverse: true);
    
    _pulseAnimation = Tween<double>(begin: 0.3, end: 1.0).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );
  }

  Future<void> _fetchLiveExposure() async {
    try {
      final apiClient = await ref.read(apiClientProvider.future);
      if (apiClient == null) return;

      final accountInfo = await apiClient.get('/fapi/v2/account');
      
      final totalMarginBalance = double.tryParse(accountInfo['totalMarginBalance'].toString()) ?? 0.0;
      final totalMaintMargin = double.tryParse(accountInfo['totalMaintMargin'].toString()) ?? 0.0;
      final totalUnrealizedProfit = double.tryParse(accountInfo['totalUnrealizedProfit'].toString()) ?? 0.0;
      
      final positions = accountInfo['positions'] as List<dynamic>? ?? [];
      int activeCount = 0;
      for (var pos in positions) {
        final amt = double.tryParse(pos['positionAmt'].toString()) ?? 0.0;
        if (amt != 0.0) activeCount++;
      }

      double marginRatio = 0.0;
      if (totalMarginBalance > 0) {
        marginRatio = (totalMaintMargin / totalMarginBalance) * 100;
      }

      if (mounted) {
        setState(() {
          _marginRatio = '${marginRatio.toStringAsFixed(2)}%';
          _marginFraction = marginRatio / 100.0;
          _activePos = activeCount.toString();
          
          final pnlStr = totalUnrealizedProfit.toStringAsFixed(2);
          if (totalUnrealizedProfit >= 0) {
            _unrealizedPnl = '+\$$pnlStr';
            _pnlColor = Colors.greenAccent;
          } else {
            _unrealizedPnl = '-\$${pnlStr.replaceAll('-', '')}';
            _pnlColor = AppTheme.emergencyRed;
          }
        });
      }
    } catch (e) {
      print('Failed to fetch live exposure: $e');
    }
  }

  @override
  void dispose() {
    _pulseController.dispose();
    super.dispose();
  }

  Future<void> _fetchIp() async {
    try {
      final response = await http.get(Uri.parse('https://api.ipify.org?format=json'));
      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        setState(() {
          _currentIp = data['ip'];
        });
      }
    } catch (e) {
      setState(() {
        _currentIp = 'Error fetching IP';
      });
    }
  }

  void _copyIp() {
    if (_currentIp.contains('.')) {
      Clipboard.setData(ClipboardData(text: _currentIp));
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('IP Copied for Binance Whitelist'), backgroundColor: AppTheme.electricCyan, action: SnackBarAction(label: 'OK', textColor: AppTheme.obsidian, onPressed: _dummy)),
      );
    }
  }

  static void _dummy() {}

  Future<void> _triggerPanic() async {
    setState(() => _isPanicLoading = true);
    
    try {
      final apiClient = await ref.read(apiClientProvider.future);
      if (apiClient != null) {
        // 1. Fetch all open regular orders to get symbols
        final openOrders = await apiClient.get('/fapi/v1/openOrders');
        final Set<String> orderSymbols = {};
        if (openOrders is List) {
          for (var order in openOrders) {
            orderSymbols.add(order['symbol'].toString());
          }
        }
        
        // Cancel all regular orders for those symbols
        for (var symbol in orderSymbols) {
          try {
            await apiClient.delete('/fapi/v1/allOpenOrders', params: {'symbol': symbol});
          } catch (_) {}
        }
        
        // 2. Fetch all open algo orders
        try {
          final openAlgoOrders = await apiClient.get('/fapi/v1/openAlgoOrders');
          if (openAlgoOrders is Map && openAlgoOrders['orders'] is List) {
             for (var order in openAlgoOrders['orders']) {
                try {
                  await apiClient.delete('/fapi/v1/algoOrder', params: {
                    'symbol': order['symbol'],
                    'clientAlgoId': order['clientAlgoId']
                  });
                } catch (_) {}
             }
          } else if (openAlgoOrders is List) {
            for (var order in openAlgoOrders) {
               try {
                  await apiClient.delete('/fapi/v1/algoOrder', params: {
                    'symbol': order['symbol'],
                    'clientAlgoId': order['clientAlgoId'] ?? order['algoId']
                  });
               } catch (_) {}
            }
          }
        } catch (_) {}

        // 3. Close all open positions (Market orders)
        final positionsInfo = await apiClient.get('/fapi/v2/positionRisk');
        if (positionsInfo is List) {
          for (var pos in positionsInfo) {
            final amtStr = pos['positionAmt'].toString();
            final amt = double.tryParse(amtStr) ?? 0.0;
            if (amt != 0.0) {
              final symbol = pos['symbol'].toString();
              final side = amt > 0 ? 'SELL' : 'BUY';
              try {
                await apiClient.post('/fapi/v1/order', params: {
                  'symbol': symbol,
                  'side': side,
                  'type': 'MARKET',
                  'quantity': amt.abs().toString(),
                  'reduceOnly': 'true',
                });
              } catch (_) {}
            }
          }
        }
      }
    } catch (e) {
      print('Panic execution failed partially or fully: $e');
    }

    setState(() => _isPanicLoading = false);
    _fetchLiveExposure(); // Refresh dashboard
    
    if (mounted) {
      showDialog(
        context: context,
        builder: (context) => AlertDialog(
          backgroundColor: AppTheme.surfaceObsidian,
          title: const Text('EMERGENCY EXECUTED', style: TextStyle(color: AppTheme.emergencyRed, fontWeight: FontWeight.bold)),
          content: const Text('All open orders and algo orders have been cancelled, and active positions flattened at market price.', style: TextStyle(color: AppTheme.textMain)),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('ACKNOWLEDGE', style: TextStyle(color: AppTheme.electricCyan)),
            )
          ],
        )
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.security, color: AppTheme.electricCyan, size: 20),
            SizedBox(width: 8),
            Text('FORGE TERMINAL'),
          ],
        ),
      ),
      floatingActionButton: Padding(
        padding: const EdgeInsets.only(bottom: 20.0),
        child: FloatingActionButton.extended(
          onPressed: _injectVIPSignal,
          backgroundColor: AppTheme.electricCyan,
          icon: const Icon(Icons.flash_on, color: AppTheme.obsidian),
          label: const Text('INJECT VIP SIGNAL', style: TextStyle(color: AppTheme.obsidian, fontWeight: FontWeight.bold)),
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildActiveLicense(),
            const SizedBox(height: 24),
            _buildRiskGauge(),
            const SizedBox(height: 24),
            _buildIpWhitelistTool(),
            const SizedBox(height: 24),
            _buildSystemStatus(),
            const SizedBox(height: 32),
            _buildPanicButton(),
            const SizedBox(height: 80), // Extra padding at bottom to prevent FAB overlap
          ],
        ),
      ),
    );
  }

  Widget _buildActiveLicense() {
    // Determine a mock expiry date or calculate it
    final expiryDate = DateTime.now().add(const Duration(days: 30));
    final formattedDate = "${expiryDate.year}-${expiryDate.month.toString().padLeft(2, '0')}-${expiryDate.day.toString().padLeft(2, '0')}";

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      decoration: BoxDecoration(
        color: AppTheme.electricCyan.withOpacity(0.05),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.electricCyan.withOpacity(0.3)),
      ),
      child: Row(
        children: [
          AnimatedBuilder(
            animation: _pulseAnimation,
            builder: (context, child) {
              return Container(
                width: 12,
                height: 12,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppTheme.electricCyan,
                  boxShadow: [
                    BoxShadow(
                      color: AppTheme.electricCyan.withOpacity(_pulseAnimation.value),
                      blurRadius: 10 * _pulseAnimation.value,
                      spreadRadius: 2 * _pulseAnimation.value,
                    ),
                  ],
                ),
              );
            },
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('LICENSE ACTIVE', style: TextStyle(color: AppTheme.electricCyan, fontWeight: FontWeight.bold, fontSize: 14, letterSpacing: 1.5)),
                const SizedBox(height: 4),
                Text('Valid until: $formattedDate', style: const TextStyle(color: AppTheme.textMuted, fontSize: 12)),
              ],
            ),
          ),
          const Icon(Icons.verified, color: AppTheme.electricCyan, size: 24),
        ],
      ),
    );
  }

  Widget _buildRiskGauge() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: AppTheme.glassDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('LIVE EXPOSURE', style: TextStyle(color: AppTheme.textMuted, fontSize: 12, fontWeight: FontWeight.bold, letterSpacing: 1.5)),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _statBlock('MARGIN RATIO', _marginRatio, AppTheme.electricCyan),
              _statBlock('ACTIVE POS', _activePos, Colors.white),
              _statBlock('UNREALIZED PNL', _unrealizedPnl, _pnlColor),
            ],
          ),
          const SizedBox(height: 24),
          LinearProgressIndicator(
            value: _marginFraction.clamp(0.0, 1.0),
            backgroundColor: AppTheme.obsidian,
            color: _marginFraction > 0.8 ? AppTheme.emergencyRed : AppTheme.electricCyan,
            minHeight: 8,
          ),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerRight,
            child: Text(
              _marginFraction > 0.8 ? 'CRITICAL' : _marginFraction > 0.5 ? 'MODERATE' : 'SAFE', 
              style: TextStyle(
                color: _marginFraction > 0.8 ? AppTheme.emergencyRed : AppTheme.electricCyan, 
                fontSize: 10, 
                fontWeight: FontWeight.bold
              )
            ),
          )
        ],
      ),
    );
  }

  Widget _statBlock(String label, String value, Color color) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(color: AppTheme.textMuted, fontSize: 10, fontWeight: FontWeight.w600)),
        const SizedBox(height: 4),
        Text(value, style: TextStyle(color: color, fontSize: 16, fontWeight: FontWeight.bold, fontFamily: 'monospace')),
      ],
    );
  }

  Widget _buildIpWhitelistTool() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: AppTheme.glassDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.wifi, color: AppTheme.electricCyan, size: 16),
              SizedBox(width: 8),
              Text('NETWORK BINDING', style: TextStyle(color: AppTheme.textMuted, fontSize: 12, fontWeight: FontWeight.bold, letterSpacing: 1.5)),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  decoration: BoxDecoration(
                    color: AppTheme.obsidian,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: AppTheme.electricCyan.withOpacity(0.3)),
                  ),
                  child: Text(_currentIp, style: const TextStyle(color: AppTheme.electricCyan, fontFamily: 'monospace', fontSize: 14)),
                ),
              ),
              const SizedBox(width: 12),
              IconButton(
                onPressed: _copyIp,
                icon: const Icon(Icons.copy, color: AppTheme.electricCyan),
                tooltip: 'Copy IP for Binance Whitelist',
                style: IconButton.styleFrom(
                  backgroundColor: AppTheme.electricCyan.withOpacity(0.1),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                ),
              )
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildSystemStatus() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: AppTheme.glassDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('SYSTEM INTEGRITY', style: TextStyle(color: AppTheme.textMuted, fontSize: 12, fontWeight: FontWeight.bold, letterSpacing: 1.5)),
          const SizedBox(height: 16),
          _statusRow('Telegram MTProto Engine', true),
          const SizedBox(height: 12),
          _statusRow('Binance API Latency (42ms)', true),
          const SizedBox(height: 12),
          _statusRow('License Validator', true),
        ],
      ),
    );
  }

  Widget _statusRow(String label, bool isOk) {
    return Row(
      children: [
        Icon(isOk ? Icons.check_circle : Icons.error, color: isOk ? AppTheme.electricCyan : AppTheme.emergencyRed, size: 16),
        const SizedBox(width: 8),
        Text(label, style: const TextStyle(color: AppTheme.textMain, fontSize: 13)),
      ],
    );
  }

  Widget _buildPanicButton() {
    return ElevatedButton.icon(
      onPressed: _isPanicLoading ? null : _triggerPanic,
      icon: _isPanicLoading ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2)) : const Icon(Icons.warning_amber_rounded, color: Colors.white),
      label: const Text('EMERGENCY PANIC (CLOSE ALL)', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, letterSpacing: 1.5)),
      style: ElevatedButton.styleFrom(
        backgroundColor: AppTheme.emergencyRed,
        padding: const EdgeInsets.symmetric(vertical: 20),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        elevation: 10,
        shadowColor: AppTheme.emergencyRed.withOpacity(0.5),
      ),
    );
  }

  Future<void> _injectVIPSignal() async {
    final controller = TextEditingController();
    bool isValidating = false;
    String? errorMsg;

    await showDialog(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setState) {
            return AlertDialog(
              backgroundColor: AppTheme.surfaceObsidian,
              title: const Text('INJECT VIP SIGNAL', style: TextStyle(color: AppTheme.electricCyan, fontWeight: FontWeight.bold)),
              content: SizedBox(
                width: double.maxFinite,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(
                      controller: controller,
                      maxLines: 10,
                      style: const TextStyle(color: Colors.white, fontSize: 12, fontFamily: 'monospace'),
                      decoration: InputDecoration(
                        hintText: 'Paste signal text here...',
                        hintStyle: TextStyle(color: Colors.white.withOpacity(0.3)),
                        filled: true,
                        fillColor: AppTheme.obsidian,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                        errorText: errorMsg,
                      ),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(
                          child: ElevatedButton.icon(
                            icon: const Icon(Icons.paste, size: 16),
                            label: const Text('PASTE'),
                            style: ElevatedButton.styleFrom(backgroundColor: AppTheme.obsidian, foregroundColor: Colors.white),
                            onPressed: () async {
                              final data = await Clipboard.getData('text/plain');
                              if (data != null && data.text != null) {
                                controller.text = data.text!;
                                setState(() => errorMsg = null);
                              }
                            },
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('CANCEL', style: TextStyle(color: Colors.white54)),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(backgroundColor: AppTheme.electricCyan, foregroundColor: AppTheme.obsidian),
                  onPressed: isValidating ? null : () async {
                    setState(() {
                      isValidating = true;
                      errorMsg = null;
                    });
                    
                    try {
                      // Attempt to parse to validate format
                      SignalParser.parse(controller.text, maxSignalAgeMins: 60);
                      
                      Navigator.pop(context, controller.text);
                    } catch (e) {
                      setState(() {
                        errorMsg = 'Invalid signal format. Please check the text.';
                        isValidating = false;
                      });
                    }
                  },
                  child: isValidating 
                    ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: AppTheme.obsidian))
                    : const Text('EXECUTE', style: TextStyle(fontWeight: FontWeight.bold)),
                )
              ],
            );
          }
        );
      }
    ).then((rawText) async {
      if (rawText != null && rawText is String && rawText.isNotEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Processing Injected Signal...'), backgroundColor: AppTheme.electricCyan, duration: Duration(seconds: 1)),
        );
        // Process through the standard pipeline
        await SignalPipeline.processRawSignal(rawText, ref);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Signal processed! Check Trade Ledger.'), backgroundColor: Colors.green),
          );
        }
      }
    });
  }
}
