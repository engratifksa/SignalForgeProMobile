import 'dart:convert';
import 'package:encrypt/encrypt.dart' as encrypt;
import 'hardware_fingerprint_service.dart';

class ValidationResult {
  final bool isValid;
  final String message;

  ValidationResult(this.isValid, this.message);
}

class LicenseValidator {
  // Shared secret with Admin Panel. Must be 32 chars for AES-256
  static const String _masterKey = 'SIGNAL_FORGE_PRO_MASTER_KEY_2026';
  // Fixed IV for Javascript <-> Dart compatibility
  static const String _fixedIv = 'FORGE_IV_SYNC_26';

  /// Validates the license bundle.
  static Future<ValidationResult> validateLicense(String base64Bundle) async {
    try {
      if (base64Bundle.isEmpty) {
        return ValidationResult(false, 'EMPTY LICENSE BUNDLE');
      }

      final key = encrypt.Key.fromUtf8(_masterKey);
      final iv = encrypt.IV.fromUtf8(_fixedIv);
      
      final encrypter = encrypt.Encrypter(encrypt.AES(key, mode: encrypt.AESMode.cbc));
      
      String decrypted;
      try {
        // Javascript CryptoJS appends salt/header if not handled, 
        // but we are using explicit key/iv in the new admin panel.
        decrypted = encrypter.decrypt(encrypt.Encrypted.fromBase64(base64Bundle), iv: iv);
      } catch (e) {
        return ValidationResult(false, 'DECRYPTION FAILED (TAMPERED)');
      }

      // 2. Parse the JSON payload
      final Map<String, dynamic> data = json.decode(decrypted);
      final String? bundleHwid = data['hwid'];
      final int? bundleExpiry = data['expiry'];

      if (bundleHwid == null || bundleExpiry == null) {
        return ValidationResult(false, 'MALFORMED LICENSE DATA');
      }

      // 3. Verify Hardware Fingerprint
      final currentHwId = await HardwareFingerprintService.getFingerprint();
      if (bundleHwid != currentHwId) {
        return ValidationResult(false, 'LICENSE BOUND TO ANOTHER DEVICE');
      }

      // 4. Verify Expiry Date
      final now = DateTime.now().millisecondsSinceEpoch;
      if (now > bundleExpiry) {
        return ValidationResult(false, 'LICENSE EXPIRED');
      }

      return ValidationResult(true, 'LICENSE VALID');

    } catch (e) {
      return ValidationResult(false, 'VALIDATION ERROR: ${e.toString().toUpperCase()}');
    }
  }
}
