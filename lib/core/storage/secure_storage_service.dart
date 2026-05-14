import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class SecureStorageService {
  static const _storage = FlutterSecureStorage();

  // Keys
  static const String _keyBinanceApiKey = 'BINANCE_API_KEY';
  static const String _keyBinanceSecret = 'BINANCE_SECRET_KEY';
  static const String _keyTelegramSession = 'TELEGRAM_SESSION_STRING';
  static const String _keyTelegramApiId = 'TELEGRAM_API_ID';
  static const String _keyTelegramApiHash = 'TELEGRAM_API_HASH';
  static const String _keyTelegramPhone = 'TELEGRAM_PHONE';
  static const String _keyLicenseBundle = 'LICENSE_BUNDLE';

  // Binance API Key
  static Future<void> saveBinanceApiKey(String key) async {
    await _storage.write(key: _keyBinanceApiKey, value: key);
  }

  static Future<String?> getBinanceApiKey() async {
    return await _storage.read(key: _keyBinanceApiKey);
  }

  // Binance Secret Key
  static Future<void> saveBinanceSecret(String secret) async {
    await _storage.write(key: _keyBinanceSecret, value: secret);
  }

  static Future<String?> getBinanceSecret() async {
    return await _storage.read(key: _keyBinanceSecret);
  }

  // Telegram Session
  static Future<void> saveTelegramSession(String session) async {
    await _storage.write(key: _keyTelegramSession, value: session);
  }

  static Future<String?> getTelegramSession() async {
    return await _storage.read(key: _keyTelegramSession);
  }

  // Telegram API ID
  static Future<void> saveTelegramApiId(String apiId) async {
    await _storage.write(key: _keyTelegramApiId, value: apiId);
  }

  static Future<String?> getTelegramApiId() async {
    return await _storage.read(key: _keyTelegramApiId);
  }

  // Telegram API Hash
  static Future<void> saveTelegramApiHash(String apiHash) async {
    await _storage.write(key: _keyTelegramApiHash, value: apiHash);
  }

  static Future<String?> getTelegramApiHash() async {
    return await _storage.read(key: _keyTelegramApiHash);
  }

  // Telegram Phone
  static Future<void> saveTelegramPhone(String phone) async {
    await _storage.write(key: _keyTelegramPhone, value: phone);
  }

  static Future<String?> getTelegramPhone() async {
    return await _storage.read(key: _keyTelegramPhone);
  }

  // License Bundle
  static Future<void> saveLicenseBundle(String bundle) async {
    await _storage.write(key: _keyLicenseBundle, value: bundle);
  }

  static Future<String?> getLicenseBundle() async {
    return await _storage.read(key: _keyLicenseBundle);
  }

  // Clear All (for Panic / Logout)
  static Future<void> clearAll() async {
    await _storage.deleteAll();
  }
}
