import 'dart:io';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:crypto/crypto.dart';
import 'dart:convert';

class HardwareFingerprintService {
  static final DeviceInfoPlugin _deviceInfo = DeviceInfoPlugin();

  /// Generates a unique hardware fingerprint.
  /// Format: SF-[SHA256 of device details, truncated to 16 chars]
  static Future<String> getFingerprint() async {
    String rawId = '';
    try {
      if (Platform.isAndroid) {
        final androidInfo = await _deviceInfo.androidInfo;
        // Combining attributes since androidId might not be guaranteed unique on newer Androids
        rawId = '${androidInfo.id}-${androidInfo.model}-${androidInfo.manufacturer}';
      } else if (Platform.isIOS) {
        final iosInfo = await _deviceInfo.iosInfo;
        rawId = iosInfo.identifierForVendor ?? '${iosInfo.model}-${iosInfo.systemVersion}';
      } else {
        rawId = 'UNSUPPORTED_PLATFORM_${DateTime.now().millisecondsSinceEpoch}';
      }
    } catch (e) {
      // Fallback if permission issues or errors
      rawId = 'FALLBACK_${DateTime.now().millisecondsSinceEpoch}';
    }

    // Hash it for a clean, consistent look
    final bytes = utf8.encode(rawId);
    final digest = sha256.convert(bytes);
    
    // SF- + First 16 chars of hash, uppercase
    final hashStr = digest.toString().toUpperCase().substring(0, 16);
    return 'SF-$hashStr';
  }
}
