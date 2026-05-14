import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'core/theme/app_theme.dart';
import 'features/licensing/license_activation_screen.dart';
import 'features/licensing/eula_screen.dart';
import 'features/navigation/bottom_nav.dart';
import 'core/storage/secure_storage_service.dart';
import 'core/licensing/license_validator.dart';
import 'core/services/telegram_service.dart';

class SignalForgeApp extends StatefulWidget {
  const SignalForgeApp({Key? key}) : super(key: key);

  @override
  State<SignalForgeApp> createState() => _SignalForgeAppState();
}

class _SignalForgeAppState extends State<SignalForgeApp> with WidgetsBindingObserver {
  
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _updateForegroundState(true);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _updateForegroundState(true);
    } else if (state == AppLifecycleState.paused || state == AppLifecycleState.detached) {
      _updateForegroundState(false);
    }
  }

  Future<void> _updateForegroundState(bool isForeground) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('isAppForeground', isForeground);
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'SignalForge Pro',
      theme: AppTheme.darkTheme,
      home: const SplashLoader(),
    );
  }
}

class SplashLoader extends StatefulWidget {
  const SplashLoader({Key? key}) : super(key: key);

  @override
  State<SplashLoader> createState() => _SplashLoaderState();
}

class _SplashLoaderState extends State<SplashLoader> {
  @override
  void initState() {
    super.initState();
    _checkLicense();
  }

  Future<void> _checkLicense() async {
    // Artificial delay for splash effect
    await Future.delayed(const Duration(seconds: 1));
    
    final prefs = await SharedPreferences.getInstance();
    final eulaAccepted = prefs.getBool('eulaAccepted') ?? false;

    if (!mounted) return;

    if (!eulaAccepted) {
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(builder: (context) => const EulaScreen()),
      );
      return;
    }

    final bundle = await SecureStorageService.getLicenseBundle();
    bool isValid = false;
    
    if (bundle != null && bundle.isNotEmpty) {
      final result = await LicenseValidator.validateLicense(bundle);
      isValid = result.isValid;
    }

    if (!mounted) return;

    if (isValid) {
      // TDLib is now fully initialized and maintained by the Background Isolate.
      // We no longer initialize it here in the UI to prevent SQLite DB lock conflicts.

      Navigator.of(context).pushReplacement(
        MaterialPageRoute(builder: (context) => const BottomNav()),
      );
    } else {
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(builder: (context) => const LicenseActivationScreen()),
      );
    }
  }

  // _initTelegramIfNeeded removed: TDLib runs persistently in background service.

  Future<String> _getChannels() async {
    // Channels are stored in SharedPreferences, loaded here for channel resolution
    return '';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.obsidian,
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.security, size: 80, color: AppTheme.electricCyan),
            const SizedBox(height: 24),
            const Text(
              'THE FORGE',
              style: TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.w800,
                letterSpacing: 4,
              ),
            ),
            const SizedBox(height: 12),
            const SizedBox(
              width: 150,
              child: LinearProgressIndicator(color: AppTheme.electricCyan, backgroundColor: Colors.white10),
            )
          ],
        ),
      ),
    );
  }
}
