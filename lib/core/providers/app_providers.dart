import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../storage/database_service.dart';
import '../storage/secure_storage_service.dart';
import '../../features/binance/binance_api_client.dart';

// Signals from local SQLite
final signalsProvider = FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) async {
  return await DatabaseService.getSignals();
});

// Trade History from local SQLite
final historyProvider = FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) async {
  return await DatabaseService.getTrades();
});

// Binance API Client construction
final apiClientProvider = FutureProvider.autoDispose<BinanceApiClient?>((ref) async {
  // SURGICAL FIX: Force fetch from SecureStorage to ensure UI isolate sees fresh keys
  final apiKey = await SecureStorageService.getBinanceApiKey();
  final apiSecret = await SecureStorageService.getBinanceSecret();

  if (apiKey == null || apiKey.isEmpty || apiSecret == null || apiSecret.isEmpty) {
    return null; // Not configured yet
  }

  return BinanceApiClient(apiKey: apiKey, apiSecret: apiSecret);
});

// Open Orders from Binance API
final openOrdersProvider = FutureProvider.autoDispose<List<dynamic>>((ref) async {
  // Watch the client provider - if keys are saved or updated, this will re-run
  final client = await ref.watch(apiClientProvider.future);
  
  if (client == null) {
    // Check one last time directly before throwing to be absolutely sure
    final apiKey = await SecureStorageService.getBinanceApiKey();
    final apiSecret = await SecureStorageService.getBinanceSecret();
    if (apiKey != null && apiSecret != null && apiKey.isNotEmpty) {
       final directClient = BinanceApiClient(apiKey: apiKey, apiSecret: apiSecret);
       return await _fetchOrders(directClient);
    }
    throw Exception('API Keys not configured in Settings.');
  }

  return await _fetchOrders(client);
});

Future<List<dynamic>> _fetchOrders(BinanceApiClient client) async {
  try {
    final response = await client.get('/fapi/v1/openOrders');
    return response as List<dynamic>;
  } catch (e) {
    throw Exception('Binance Link Error: $e');
  }
}
