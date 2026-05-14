import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:crypto/crypto.dart';

class BinanceApiClient {
  final String apiKey;
  final String apiSecret;
  final String baseUrl;

  BinanceApiClient({
    required this.apiKey,
    required this.apiSecret,
    this.baseUrl = 'https://fapi.binance.com', // Default to futures
  });

  String _generateSignature(String queryString) {
    final key = utf8.encode(apiSecret);
    final bytes = utf8.encode(queryString);
    final hmac = Hmac(sha256, key);
    final digest = hmac.convert(bytes);
    return digest.toString();
  }

  Future<dynamic> get(String endpoint, {Map<String, String>? params}) async {
    final queryParams = params ?? {};
    if (apiKey.isNotEmpty && apiSecret.isNotEmpty) {
      queryParams['timestamp'] = DateTime.now().millisecondsSinceEpoch.toString();
    }

    final queryString = Uri(queryParameters: queryParams).query;
    final signature = apiKey.isNotEmpty ? _generateSignature(queryString) : '';
    
    final finalQueryString = signature.isNotEmpty ? '$queryString&signature=$signature' : queryString;
    final uri = Uri.parse('$baseUrl$endpoint?$finalQueryString');

    final response = await http.get(
      uri,
      headers: {
        'X-MBX-APIKEY': apiKey,
      },
    );

    if (response.statusCode == 200) {
      return json.decode(response.body);
    } else {
      throw Exception('Binance API GET Error: ${response.statusCode} - ${response.body}');
    }
  }

  Future<dynamic> post(String endpoint, {required Map<String, dynamic> params}) async {
    // Convert all values to strings (Binance requires string params)
    final stringParams = params.map((k, v) => MapEntry(k, v.toString()));
    stringParams['timestamp'] = DateTime.now().millisecondsSinceEpoch.toString();
    
    final queryString = Uri(queryParameters: stringParams).query;
    final signature = _generateSignature(queryString);
    final finalQueryString = '$queryString&signature=$signature';
    
    final uri = Uri.parse('$baseUrl$endpoint?$finalQueryString');

    final response = await http.post(
      uri,
      headers: {
        'X-MBX-APIKEY': apiKey,
      },
    );

    if (response.statusCode == 200) {
      return json.decode(response.body);
    } else {
      throw Exception('Binance API POST Error: ${response.statusCode} - ${response.body}');
    }
  }

  Future<dynamic> delete(String endpoint, {required Map<String, dynamic> params}) async {
    final stringParams = params.map((k, v) => MapEntry(k, v.toString()));
    stringParams['timestamp'] = DateTime.now().millisecondsSinceEpoch.toString();
    
    final queryString = Uri(queryParameters: stringParams).query;
    final signature = _generateSignature(queryString);
    final finalQueryString = '$queryString&signature=$signature';
    
    final uri = Uri.parse('$baseUrl$endpoint?$finalQueryString');

    final response = await http.delete(
      uri,
      headers: {
        'X-MBX-APIKEY': apiKey,
      },
    );

    if (response.statusCode == 200) {
      return json.decode(response.body);
    } else {
      throw Exception('Binance API DELETE Error: ${response.statusCode} - ${response.body}');
    }
  }
}
