import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/licensing/hardware_fingerprint_service.dart';
import '../../core/licensing/license_validator.dart';
import '../../core/storage/secure_storage_service.dart';
import '../navigation/bottom_nav.dart';

class LicenseActivationScreen extends StatefulWidget {
  const LicenseActivationScreen({Key? key}) : super(key: key);

  @override
  State<LicenseActivationScreen> createState() => _LicenseActivationScreenState();
}

class _LicenseActivationScreenState extends State<LicenseActivationScreen> {
  String _fingerprint = 'Generating...';
  final TextEditingController _licenseController = TextEditingController();
  bool _isLoading = false;
  String _errorMessage = '';

  @override
  void initState() {
    super.initState();
    _loadFingerprint();
  }

  Future<void> _loadFingerprint() async {
    final id = await HardwareFingerprintService.getFingerprint();
    setState(() {
      _fingerprint = id;
    });
  }

  Future<void> _pasteLicense() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    if (data != null && data.text != null) {
      _licenseController.text = data.text!.trim();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('License pasted from clipboard'), backgroundColor: Color(0xFF00E5FF)),
      );
    }
  }

  void _copyToClipboard() {
    Clipboard.setData(ClipboardData(text: _fingerprint));
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Fingerprint copied to clipboard', style: TextStyle(color: Color(0xFF0A0A0B))), backgroundColor: Color(0xFF00E5FF)),
    );
  }

  Future<void> _emailAdmin() async {
    final Uri emailLaunchUri = Uri(
      scheme: 'mailto',
      path: 'signalbotpro@gmail.com',
      query: 'subject=License Request&body=My Hardware Fingerprint is: $_fingerprint\n\nPlease generate a license bundle for me.',
    );
    if (!await launchUrl(emailLaunchUri)) {
      setState(() => _errorMessage = 'Could not launch email client.');
    }
  }

  Future<void> _verifyLicense() async {
    setState(() {
      _isLoading = true;
      _errorMessage = '';
    });

    final result = await LicenseValidator.validateLicense(_licenseController.text.trim());

    setState(() {
      _isLoading = false;
    });

    if (result.isValid) {
      await SecureStorageService.saveLicenseBundle(_licenseController.text.trim());

      if (mounted) {
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(builder: (context) => const BottomNav()),
        );
      }
    } else {
      setState(() {
        _errorMessage = result.message;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24.0),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Icon(Icons.security, size: 64, color: Color(0xFF00E5FF)),
              const SizedBox(height: 24),
              const Text(
                'THE FORGE',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 2,
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'DEVICE AUTHORIZATION REQUIRED',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Color(0xFFFF2A2A),
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 2,
                ),
              ),
              const SizedBox(height: 48),
              
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: const Color(0xFF161618),
                  border: Border.all(color: const Color(0xFF00E5FF).withOpacity(0.3)),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  children: [
                    const Text(
                      'HARDWARE FINGERPRINT',
                      style: TextStyle(color: Colors.grey, fontSize: 10, letterSpacing: 1),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      _fingerprint,
                      style: const TextStyle(
                        color: Color(0xFF00E5FF),
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        fontFamily: 'monospace'
                      ),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        OutlinedButton.icon(
                          onPressed: _copyToClipboard,
                          icon: const Icon(Icons.copy, size: 16, color: Color(0xFF00E5FF)),
                          label: const Text('COPY', style: TextStyle(color: Color(0xFF00E5FF))),
                          style: OutlinedButton.styleFrom(
                            side: const BorderSide(color: Color(0xFF00E5FF)),
                          ),
                        ),
                        const SizedBox(width: 16),
                        OutlinedButton.icon(
                          onPressed: _emailAdmin,
                          icon: const Icon(Icons.email, size: 16, color: Colors.white),
                          label: const Text('EMAIL ADMIN', style: TextStyle(color: Colors.white)),
                          style: OutlinedButton.styleFrom(
                            side: const BorderSide(color: Colors.white),
                          ),
                        ),
                      ],
                    )
                  ],
                ),
              ),
              
              const SizedBox(height: 32),
              
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _licenseController,
                      decoration: InputDecoration(
                        labelText: 'ENTER LICENSE BUNDLE',
                        labelStyle: const TextStyle(color: Colors.grey),
                        enabledBorder: OutlineInputBorder(
                          borderSide: BorderSide(color: Colors.white.withOpacity(0.1)),
                        ),
                        focusedBorder: const OutlineInputBorder(
                          borderSide: BorderSide(color: Color(0xFF00E5FF)),
                        ),
                        fillColor: const Color(0xFF161618),
                        filled: true,
                      ),
                      maxLines: 1,
                      style: const TextStyle(color: Color(0xFF00E5FF), fontFamily: 'monospace', fontSize: 12),
                    ),
                  ),
                  const SizedBox(width: 12),
                  SizedBox(
                    height: 56,
                    child: ElevatedButton(
                      onPressed: _pasteLicense,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF161618),
                        foregroundColor: const Color(0xFF00E5FF),
                        side: const BorderSide(color: Color(0xFF00E5FF), width: 1),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                      child: const Text('PASTE', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 10)),
                    ),
                  ),
                ],
              ),
              
              if (_errorMessage.isNotEmpty) ...[
                const SizedBox(height: 16),
                Text(
                  _errorMessage,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Color(0xFFFF2A2A), fontWeight: FontWeight.bold),
                ),
              ],
              
              const SizedBox(height: 32),
              
              ElevatedButton(
                onPressed: _isLoading ? null : _verifyLicense,
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF00E5FF),
                  foregroundColor: const Color(0xFF0A0A0B),
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                ),
                child: _isLoading 
                  ? const CircularProgressIndicator(color: Color(0xFF0A0A0B))
                  : const Text(
                      'VERIFY & UNLOCK',
                      style: TextStyle(fontWeight: FontWeight.bold, letterSpacing: 2),
                    ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
}
