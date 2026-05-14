import 'dart:convert';
import 'dart:math';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../features/signals/signal_parser.dart';
import '../../features/execution/execution_engine.dart';
import '../../features/binance/binance_api_client.dart';
import '../../features/binance/precision_engine.dart';
import '../storage/database_service.dart';
import '../storage/secure_storage_service.dart';
import '../providers/app_providers.dart';
import 'notification_service.dart';
import 'logger_service.dart';

class SignalPipeline {
  static Future<void> processRawSignal(String rawText, WidgetRef? ref) async {
    LoggerService().log('Pipeline: Processing raw signal text...');

    final prefs = await SharedPreferences.getInstance();
    await prefs.reload(); // CRITICAL: Reload from disk to sync with UI isolate
    final maxSignalAge = prefs.getDouble('maxSignalAge') ?? 45.0;
    final autoExecute = prefs.getBool('autoExecute') ?? true;
    LoggerService().log('Pipeline: Policy (AutoExecute: $autoExecute, MaxAge: $maxSignalAge)');

    // 1. Parse the text
    ParsedSignal parsedSignal;
    try {
      parsedSignal = SignalParser.parse(rawText, maxSignalAgeMins: maxSignalAge);
      LoggerService().log('Pipeline: Parsed -> ${parsedSignal.asset} ${parsedSignal.direction} @ ${parsedSignal.entry}');
      NotificationService.showNotification(
        title: 'New VIP Signal Detected',
        body: '${parsedSignal.asset} ${parsedSignal.direction} @ ${parsedSignal.entry}',
      );
    } catch (e) {
      LoggerService().log('Pipeline: ❌ Parse failed: $e');
      return; // Cannot proceed without a valid signal
    }

    // 1.5 Scale Price using Live Ticker
    try {
      final tickerUrl = 'https://fapi.binance.com/fapi/v1/ticker/price?symbol=${parsedSignal.asset}';
      LoggerService().log('Pipeline: Fetching live price for ${parsedSignal.asset}...');
      final response = await http.get(Uri.parse(tickerUrl)).timeout(const Duration(seconds: 10));
      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        final livePrice = double.parse(data['price']);
        LoggerService().log('Pipeline: Live price is $livePrice');
        
        final signalPrice = parsedSignal.entry;
        if (signalPrice > 0 && livePrice > 0) {
          double ratio = livePrice / signalPrice;
          double logRatio = log(ratio) / ln10;
          int exponent = logRatio.round();
          if (exponent != 0) {
            double multiplier = pow(10, exponent).toDouble();
            LoggerService().log('Pipeline: Scaling prices by multiplier $multiplier');
            parsedSignal = ParsedSignal(
              asset: parsedSignal.asset,
              marketType: parsedSignal.marketType,
              direction: parsedSignal.direction,
              entry: parsedSignal.entry * multiplier,
              takeProfits: parsedSignal.takeProfits.map((tp) => tp * multiplier).toList(),
              stopLoss: parsedSignal.stopLoss * multiplier,
              timestamp: parsedSignal.timestamp,
              isFresh: parsedSignal.isFresh,
            );
          }
        }
      } else {
        LoggerService().log('Pipeline: ⚠ Ticker API returned ${response.statusCode}');
      }
    } catch (e) {
      LoggerService().log('Pipeline: ⚠ Live price scaling skipped: $e');
    }

    // 2. Insert into Signals DB
    final signalId = await DatabaseService.insertSignal({
      'asset': parsedSignal.asset,
      'direction': parsedSignal.direction,
      'entryPrice': parsedSignal.entry,
      'tp1': parsedSignal.takeProfits.isNotEmpty ? parsedSignal.takeProfits[0] : 0.0,
      'tp2': parsedSignal.takeProfits.length > 1 ? parsedSignal.takeProfits[1] : 0.0,
      'tp3': parsedSignal.takeProfits.length > 2 ? parsedSignal.takeProfits[2] : 0.0,
      'tp4': parsedSignal.takeProfits.length > 3 ? parsedSignal.takeProfits[3] : 0.0,
      'stopLoss': parsedSignal.stopLoss,
      'timestamp': parsedSignal.timestamp.millisecondsSinceEpoch,
      'status': 'RECEIVED',
    });
    LoggerService().log('Pipeline: Signal stored in DB (ID: $signalId)');

    NotificationService.scheduleExpiryNotification(
      signalId: signalId,
      asset: parsedSignal.asset,
      maxSignalAgeMins: maxSignalAge,
    );

    ref?.refresh(signalsProvider);

    // 3. Check Policy & Signal Age
    if (!autoExecute) {
      LoggerService().log('Pipeline: Auto-Execute OFF -> Parking signal');
      await _parkTrade(signalId, parsedSignal, 'PARKED', ref);
      return;
    }

    if (!parsedSignal.isFresh) {
      LoggerService().log('Pipeline: Signal Expired -> Parking');
      await _parkTrade(signalId, parsedSignal, 'PARKED - EXPIRED AGE', ref);
      return;
    }

    LoggerService().log('Pipeline: ✅ Fresh Signal -> Proceeding to Binance');

    // 4. Get API keys
    final apiKey = await SecureStorageService.getBinanceApiKey();
    final apiSecret = await SecureStorageService.getBinanceSecret();

    if (apiKey == null || apiKey.isEmpty || apiSecret == null || apiSecret.isEmpty) {
      LoggerService().log('Pipeline: ❌ No Binance Keys -> Parking');
      await _parkTrade(signalId, parsedSignal, 'PARKED - NO API KEYS CONFIGURED', ref);
      return;
    }

    // 5. Build execution context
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

    LoggerService().log('Pipeline: Loading Exchange Constraints...');
    await precisionEngine.loadExchangeInfo();

    final executionEngine = ExecutionEngine(
      apiClient: apiClient,
      precisionEngine: precisionEngine,
      policy: policy,
    );

    // 6. Execute
    try {
      LoggerService().log('Pipeline: 🚀 Executing Order on Binance...');
      await executionEngine.executeSignal(parsedSignal, signalId);
      await DatabaseService.updateSignalStatus(signalId, 'PLACED');
      LoggerService().log('Pipeline: ✅ SUCCESS! Signal $signalId placed on Binance.');
      NotificationService.showNotification(
        id: signalId,
        title: 'Signal Executed',
        body: '${parsedSignal.asset} ${parsedSignal.direction} successfully placed on Binance.',
      );
    } catch (e) {
      LoggerService().log('Pipeline: ❌ EXECUTION FAILED: $e');

      String rawError = e.toString();
      String errorMsg = rawError;
      try {
        final match = RegExp(r'"msg"\s*:\s*"([^"]+)"').firstMatch(rawError);
        if (match != null) {
          errorMsg = match.group(1) ?? rawError;
        }
      } catch (_) {}

      final failStatus = 'FAILED - ${errorMsg.toUpperCase()}';
      await _parkTrade(signalId, parsedSignal, failStatus, ref);
      NotificationService.showNotification(
        id: signalId + 5000,
        title: 'Signal Failed',
        body: '${parsedSignal.asset} execution failed: $errorMsg',
      );
    }

    ref?.refresh(signalsProvider);
    ref?.refresh(historyProvider);
  }

  static Future<void> _parkTrade(
    int signalId, 
    ParsedSignal signal, 
    String status, 
    WidgetRef? ref,
  ) async {
    await DatabaseService.insertTrade({
      'signalId': signalId,
      'binanceOrderId': 'PARKED',
      'asset': signal.asset,
      'executedPrice': signal.entry,
      'quantity': 0.0,
      'timestamp': DateTime.now().millisecondsSinceEpoch,
      'status': status,
    });
    await DatabaseService.updateSignalStatus(signalId, status);
    ref?.refresh(historyProvider);
    LoggerService().log('Pipeline: Trade recorded as $status');
  }
}
