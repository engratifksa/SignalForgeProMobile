import 'dart:math';
import 'binance_api_client.dart';

class SymbolFilters {
  final double tickSize;
  final double stepSize;

  SymbolFilters({required this.tickSize, required this.stepSize});
}

class PrecisionEngine {
  final BinanceApiClient apiClient;
  final Map<String, SymbolFilters> _cache = {};

  PrecisionEngine(this.apiClient);

  Future<void> loadExchangeInfo() async {
    try {
      final response = await apiClient.get('/fapi/v1/exchangeInfo');
      final symbols = response['symbols'] as List;

      for (var symbolData in symbols) {
        final symbol = symbolData['symbol'] as String;
        final filters = symbolData['filters'] as List;

        double tSize = 0.0;
        double sSize = 0.0;

        for (var f in filters) {
          if (f['filterType'] == 'PRICE_FILTER') {
            tSize = double.parse(f['tickSize']);
          }
          if (f['filterType'] == 'LOT_SIZE') {
            sSize = double.parse(f['stepSize']);
          }
        }

        if (tSize > 0 && sSize > 0) {
          _cache[symbol] = SymbolFilters(tickSize: tSize, stepSize: sSize);
        }
      }
    } catch (e) {
      print('Failed to load exchange info: $e');
    }
  }

  /// Format quantity to exact stepSize string
  String formatQuantity(String symbol, double quantity) {
    if (!_cache.containsKey(symbol)) return quantity.toStringAsFixed(8).replaceAll(RegExp(r'0+$'), '').replaceAll(RegExp(r'\.$'), '');
    
    final stepSize = _cache[symbol]!.stepSize;
    // Floor to nearest stepSize
    final steps = (quantity / stepSize).floor();
    final roundedQty = steps * stepSize;
    
    int decimals = 0;
    String sSizeStr = stepSize.toString();
    if (sSizeStr.contains('e')) {
      decimals = -int.parse(sSizeStr.split('e')[1]);
    } else if (sSizeStr.contains('.')) {
      String fractional = sSizeStr.split('.')[1];
      fractional = fractional.replaceAll(RegExp(r'0*$'), '');
      decimals = fractional.length;
    }
    
    return roundedQty.toStringAsFixed(decimals);
  }

  /// Format price to exact tickSize string
  String formatPrice(String symbol, double price) {
    if (!_cache.containsKey(symbol)) return price.toStringAsFixed(8).replaceAll(RegExp(r'0+$'), '').replaceAll(RegExp(r'\.$'), '');

    final tickSize = _cache[symbol]!.tickSize;
    // Round to nearest tickSize
    final ticks = (price / tickSize).round();
    final roundedPrice = ticks * tickSize;
    
    int decimals = 0;
    String tSizeStr = tickSize.toString();
    if (tSizeStr.contains('e')) {
      decimals = -int.parse(tSizeStr.split('e')[1]);
    } else if (tSizeStr.contains('.')) {
      String fractional = tSizeStr.split('.')[1];
      fractional = fractional.replaceAll(RegExp(r'0*$'), '');
      decimals = fractional.length;
    }
    
    return roundedPrice.toStringAsFixed(decimals);
  }
}
