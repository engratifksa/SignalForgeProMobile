import 'dart:convert';
import '../signals/signal_parser.dart';
import '../binance/binance_api_client.dart';
import '../binance/precision_engine.dart';
import '../../core/storage/database_service.dart';

class TradePolicy {
  final int leverage;
  final String marginType;
  final double usdtRiskPerTrade;
  final String orderType;   // 'LIMIT' or 'MARKET'
  final String timeInForce; // GTC, IOC, FOK (only used for LIMIT)
  final bool postOnlyLimit;
  final bool reduceOnlyExits;
  final bool strictSignalEntry;
  final double? slippage;
  final double? rrRatio;

  TradePolicy({
    this.leverage = 10,
    this.marginType = 'ISOLATED',
    this.usdtRiskPerTrade = 10.0,
    this.orderType = 'LIMIT',
    this.timeInForce = 'GTC',
    this.postOnlyLimit = false,
    this.reduceOnlyExits = true,
    this.strictSignalEntry = false,
    this.slippage,
    this.rrRatio,
  });
}

class ExecutionEngine {
  final BinanceApiClient apiClient;
  final PrecisionEngine precisionEngine;
  final TradePolicy policy;

  ExecutionEngine({
    required this.apiClient,
    required this.precisionEngine,
    required this.policy,
  });

  Future<void> executeSignal(ParsedSignal signal, int signalId) async {
    try {
      // 1. Set Margin Type (ignore error if already set to same type)
      try {
        await apiClient.post('/fapi/v1/marginType', params: {
          'symbol': signal.asset,
          'marginType': policy.marginType,
        });
      } catch (_) {}

      // 2. Set Leverage
      await apiClient.post('/fapi/v1/leverage', params: {
        'symbol': signal.asset,
        'leverage': policy.leverage.toString(),
      });

      // 3. Calculate Quantity
      // positionValue = USDT amount (as set by user in settings) * leverage
      final totalPositionValue = policy.usdtRiskPerTrade * policy.leverage;
      double rawQuantity = totalPositionValue / signal.entry;
      final roundedQty = precisionEngine.formatQuantity(signal.asset, rawQuantity);
      print('[Engine] Qty calc: ${policy.usdtRiskPerTrade} USDT * ${policy.leverage}x = $totalPositionValue / ${signal.entry} = $rawQuantity → $roundedQty');

      final side = signal.direction;
      final oppositeSide = side == 'BUY' ? 'SELL' : 'BUY';
      final isMarket = policy.orderType == 'MARKET';

      // 4. Fetch live mark price for LIMIT price clamping
      double livePrice = signal.entry;
      try {
        final tickerResp = await apiClient.get('/fapi/v1/ticker/price', params: {'symbol': signal.asset});
        livePrice = double.parse(tickerResp['price'].toString());
        print('[Engine] Live mark price for ${signal.asset}: $livePrice');
      } catch (e) {
        print('[Engine] ⚠ Live price fetch failed, using signal entry: $e');
      }

      // 5. Apply slippage to entry
      double targetEntry = signal.entry;
      if (policy.slippage != null && policy.slippage! > 0) {
        targetEntry = side == 'BUY'
            ? signal.entry * (1 + (policy.slippage! / 100))
            : signal.entry * (1 - (policy.slippage! / 100));
      }

      // Signal values are sent to Binance exactly as received — no price manipulation.
      // If Binance rejects (e.g. price outside mark price range), the exception
      // bubbles up, the real Binance error is captured, and the trade is PARKED
      // with Execute / Skip buttons for manual review.

      // 7. SL / TP targets
      double targetSL = signal.stopLoss;
      double targetTP = signal.takeProfits.isNotEmpty && signal.takeProfits[0] > 0
          ? signal.takeProfits[0]
          : 0.0;
      if (policy.rrRatio != null && policy.rrRatio! > 0) {
        final risk = (signal.entry - signal.stopLoss).abs();
        final reward = risk * policy.rrRatio!;
        targetTP = side == 'BUY' ? signal.entry + reward : signal.entry - reward;
      }

      // 0. Payload Verification
      if (signal.takeProfits.isEmpty || signal.stopLoss <= 0) {
        throw Exception('VALIDATION FAILED: Signal is missing TPs or Stop Loss. Naked trades are not permitted.');
      }

      // We will bundle standard orders into batchOrders
      List<Map<String, dynamic>> allOrders = [];
      // And conditional orders (Entry if strict, SL, TPs) into Algo Order API
      List<Map<String, dynamic>> algoOrdersToPlace = [];

      // 8. Prepare Entry Order
      Map<String, dynamic> entryParams = {
        'symbol': signal.asset,
        'side': side,
        'quantity': roundedQty,
      };

      String loggedPrice;
      if (policy.strictSignalEntry) {
        final roundedEntry = precisionEngine.formatPrice(signal.asset, targetEntry);
        loggedPrice = roundedEntry;
        
        bool wouldCross = false;
        if (side == 'BUY' && livePrice <= targetEntry) wouldCross = true;
        if (side == 'SELL' && livePrice >= targetEntry) wouldCross = true;

        if (wouldCross) {
          // If it would cross, a LIMIT order would execute instantly.
          // To strictly wait for the price, we place a STOP limit order via Algo API.
          entryParams['algoType'] = 'CONDITIONAL';
          entryParams['type'] = 'STOP'; // STOP is a conditional limit order
          entryParams['price'] = roundedEntry; // limit price after trigger
          entryParams['triggerPrice'] = roundedEntry; // trigger price
          entryParams['workingType'] = 'MARK_PRICE';
          entryParams['timeInForce'] = 'GTC';
          algoOrdersToPlace.add(entryParams);
          print('[Engine] → Preparing STRICT MODE (Conditional) entry order @ $roundedEntry: $entryParams');
        } else {
          // If it won't cross, a regular LIMIT order naturally rests on the book.
          entryParams['type'] = 'LIMIT';
          entryParams['timeInForce'] = 'GTC';
          entryParams['price'] = roundedEntry;
          allOrders.add(entryParams);
          print('[Engine] → Preparing STRICT MODE (Resting Limit) entry order @ $roundedEntry: $entryParams');
        }
      } else if (isMarket) {
        entryParams['type'] = 'MARKET';
        loggedPrice = livePrice.toString();
        allOrders.add(entryParams);
        print('[Engine] → Preparing MARKET entry order: $entryParams');
      } else {
        final roundedEntry = precisionEngine.formatPrice(signal.asset, targetEntry);
        entryParams['type'] = 'LIMIT';
        entryParams['timeInForce'] = policy.postOnlyLimit ? 'GTX' : policy.timeInForce;
        entryParams['price'] = roundedEntry;
        loggedPrice = roundedEntry;
        allOrders.add(entryParams);
        print('[Engine] → Preparing LIMIT entry order @ $roundedEntry: $entryParams');
      }

      // 9. Prepare Stop Loss Order (STOP_MARKET via Algo API)
      final roundedSL = precisionEngine.formatPrice(signal.asset, targetSL);
      final slParams = <String, dynamic>{
        'symbol': signal.asset,
        'side': oppositeSide,
        'algoType': 'CONDITIONAL',
        'type': 'STOP_MARKET',
        'triggerPrice': roundedSL,
        'quantity': roundedQty,
        'reduceOnly': 'true',
        'workingType': 'MARK_PRICE',
      };
      // Notice: We do NOT add SL to allOrders because Binance batchOrders endpoint 
      // rejects conditional order types like STOP_MARKET. We must send it separately via Algo API.
      algoOrdersToPlace.add(slParams);

      // 10. Prepare Take Profit Orders (Algo orders)
      final List<double> validTPs = signal.takeProfits.where((tp) => tp > 0).toList();
      if (validTPs.isNotEmpty) {
        final totalQtyDouble = double.tryParse(roundedQty) ?? 0.0;
        
        double qtyPerTP = totalQtyDouble / validTPs.length;
        String testQty = precisionEngine.formatQuantity(signal.asset, qtyPerTP);
        if (double.tryParse(testQty) == 0.0) {
          qtyPerTP = totalQtyDouble;
          validTPs.removeRange(1, validTPs.length);
          print('[Engine] ⚠ Quantity too small to split across TPs. Using only TP1 with full qty.');
        }

        for (int i = 0; i < validTPs.length; i++) {
          final tpPrice = precisionEngine.formatPrice(signal.asset, validTPs[i]);
          
          final tpQty = (i == validTPs.length - 1) 
              ? precisionEngine.formatQuantity(signal.asset, totalQtyDouble - (qtyPerTP * i))
              : precisionEngine.formatQuantity(signal.asset, qtyPerTP);
              
          if (double.tryParse(tpQty) == 0.0) continue;

          final tpParams = <String, dynamic>{
            'symbol': signal.asset,
            'side': oppositeSide,
            'algoType': 'CONDITIONAL',
            'type': 'TAKE_PROFIT_MARKET',
            'triggerPrice': tpPrice,
            'quantity': tpQty,
            'workingType': 'MARK_PRICE',
          };
          
          if (policy.reduceOnlyExits) {
            tpParams['reduceOnly'] = 'true';
          }
          
          algoOrdersToPlace.add(tpParams);
        }
      }

      // 11. Dispatch Payload via batchOrders (Entry)
      print('DEBUG: EXECUTING VIA BATCH ENGINE');
      String orderId = 'BATCH_PLACED';
      List<String> allPlacedOrderIds = [];
      List<Map<String, String>> allPlacedAlgoIds = [];

      try {
        if (allOrders.isNotEmpty) {
          for (int i = 0; i < allOrders.length; i += 5) {
            final end = (i + 5 < allOrders.length) ? i + 5 : allOrders.length;
            final chunk = allOrders.sublist(i, end);
            
            final chunkJson = jsonEncode(chunk);
            print('[Engine] 🚀 Sending batch payload (Standard): $chunkJson');
            
            final response = await apiClient.post('/fapi/v1/batchOrders', params: {
              'batchOrders': chunkJson,
            });
            
            if (response is List) {
              bool chunkHasError = false;
              String errorMsg = '';

              for (var res in response) {
                if (res['orderId'] != null) {
                  allPlacedOrderIds.add(res['orderId'].toString());
                  if (i == 0 && res == response.first) {
                    orderId = res['orderId'].toString();
                  }
                }
                if (res['code'] != null && res['code'] < 0) {
                  chunkHasError = true;
                  errorMsg = res['msg'];
                }
              }

              if (chunkHasError) {
                if (policy.strictSignalEntry && (errorMsg.toLowerCase().contains('match and take') || errorMsg.toLowerCase().contains('post only'))) {
                  print('[Engine] Strict Mode: Waiting for price to hit signal level');
                  throw Exception('PARKED - STRICT MODE WAITING FOR SIGNAL PRICE');
                }
                throw Exception('Binance Batch Error: $errorMsg');
              }
            } else if (response is Map && response['code'] != null && response['code'] < 0) {
              throw Exception('Binance Batch Error: ${response['msg']}');
            }
          }
        } else {
          print('[Engine] ⏭ No standard orders to batch, skipping batchOrders.');
        }

        // 12. Dispatch Conditional Orders (SL + TPs) individually via Algo Order API
        for (var algoOrder in algoOrdersToPlace) {
          print('[Engine] 🚀 Sending independent Algo Order payload: $algoOrder');
          final algoResponse = await apiClient.post('/fapi/v1/algoOrder', params: algoOrder);
          if (algoResponse is Map && algoResponse['code'] != null && algoResponse['code'] < 0) {
            throw Exception('Binance Algo Order Error: ${algoResponse['msg']}');
          } else if (algoResponse is Map) {
            String? placedId;
            if (algoResponse['algoId'] != null) {
              placedId = algoResponse['algoId'].toString();
              allPlacedAlgoIds.add({'algoId': placedId});
            } else if (algoResponse['clientAlgoId'] != null) {
              placedId = algoResponse['clientAlgoId'].toString();
              allPlacedAlgoIds.add({'clientAlgoId': placedId});
            }
            print('[Engine] ✅ Algo Order ${algoOrder['type']} placed successfully with ID: $placedId');
            
            // If there were no standard orders, and this is the first Algo order placed (the Entry),
            // assign its ID as the primary orderId for our DB tracking.
            if (allOrders.isEmpty && orderId == 'BATCH_PLACED' && placedId != null) {
              orderId = placedId;
            }
          }
        }

      } catch (e) {
        // Rollback all placed standard orders
        if (allPlacedOrderIds.isNotEmpty) {
          print('[Engine] ⚠ Execution failed. Rolling back ${allPlacedOrderIds.length} standard ghost orders...');
          for (var id in allPlacedOrderIds) {
            try {
              await apiClient.delete('/fapi/v1/order', params: {
                'symbol': signal.asset,
                'orderId': id
              });
              print('[Engine] ✅ Standard ghost order $id successfully cancelled.');
            } catch (rollbackErr) {
              print('[Engine] ⚠ Standard rollback failed for $id: $rollbackErr');
            }
          }
        }
        // Rollback all placed algo orders
        if (allPlacedAlgoIds.isNotEmpty) {
          print('[Engine] ⚠ Execution failed. Rolling back ${allPlacedAlgoIds.length} algo ghost orders...');
          for (var idMap in allPlacedAlgoIds) {
            try {
              final params = <String, dynamic>{'symbol': signal.asset};
              params.addAll(idMap);
              await apiClient.delete('/fapi/v1/algoOrder', params: params);
              print('[Engine] ✅ Algo ghost order $idMap successfully cancelled.');
            } catch (rollbackErr) {
              print('[Engine] ⚠ Algo rollback failed for $idMap: $rollbackErr');
            }
          }
        }
        rethrow;
      }

      // 11. Log successful trade to DB
      final execPrice = isMarket ? livePrice : (double.tryParse(loggedPrice) ?? signal.entry);
      await DatabaseService.insertTrade({
        'signalId': signalId,
        'binanceOrderId': orderId,
        'asset': signal.asset,
        'executedPrice': execPrice,
        'quantity': double.tryParse(roundedQty) ?? 0.0,
        'timestamp': DateTime.now().millisecondsSinceEpoch,
        'status': 'PLACED',
      });

      print('[Engine] ✅ Trade logged to DB. Done.');

    } catch (e) {
      print('[Engine] ❌ executeSignal failed: $e');
      rethrow;
    }
  }
}
