import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/theme/app_theme.dart';
import '../../core/storage/secure_storage_service.dart';
import '../../features/binance/binance_api_client.dart';
import 'package:flutter_background_service/flutter_background_service.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({Key? key}) : super(key: key);

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  // Binance
  final _apiKeyController = TextEditingController();
  final _apiSecretController = TextEditingController();
  
  // Telegram
  final _tgApiIdController = TextEditingController();
  final _tgApiHashController = TextEditingController();
  final _tgPhoneController = TextEditingController();
  final _tgListenChannelsController = TextEditingController();
  final _tgAlertChannelsController = TextEditingController();
  
  String _alertFrequency = 'REALTIME'; // REALTIME, HOURLY_SUMMARY, NONE
  bool _isTelegramConnected = false;

  // Trade Policy
  double _leverage = 20;
  String _marginType = 'ISOLATED';
  
  String _positionSizeType = 'FIXED_USDT'; // or PERCENT_EQUITY
  final _riskValueController = TextEditingController(text: '50');
  
  bool _autoExecute = true;
  double _maxSignalAge = 10; // minutes
  String _orderType = 'LIMIT'; // LIMIT or MARKET
  String _timeInForce = 'GTC'; // GTC, IOC, FOK
  
  final _slippageController = TextEditingController(text: '0.5'); // %
  final _rrController = TextEditingController(text: '1.5');
  
  bool _enforceSlippage = false;
  bool _enforceRR = false;
  
  bool _postOnlyLimit = false;
  bool _reduceOnlyExits = true;
  bool _strictSignalEntry = false;

  double _keepAliveInterval = 5.0; // Background engine heartbeat

  bool _isSaving = false;
  bool _isTestingBinance = false;
  bool _isBinanceConnected = false;
  bool _isIgnoringBatteryOptimizations = false;

  static const MethodChannel _windowChannel = MethodChannel('com.example.signal_forge_pro/window');

  @override
  void initState() {
    super.initState();
    _loadSettings();
    _checkBatteryOptimizations();
    _setupBackgroundListeners();
  }

  void _setupBackgroundListeners() {
    FlutterBackgroundService().on('authStatus').listen((event) {
      final status = event?['status'];
      if (status == 'connected') {
        setState(() => _isTelegramConnected = true);
      } else if (status == 'disconnected') {
        setState(() => _isTelegramConnected = false);
      }
    });
  }

  Future<void> _checkBatteryOptimizations() async {
    final bool isIgnoring = await _windowChannel.invokeMethod('isIgnoringBatteryOptimizations') ?? false;
    setState(() {
      _isIgnoringBatteryOptimizations = isIgnoring;
    });
  }

  Future<void> _requestBatteryOptimizationExemption() async {
    await _windowChannel.invokeMethod('requestIgnoreBatteryOptimizations');
    // Periodically check if user granted it
    Timer.periodic(const Duration(seconds: 2), (timer) async {
      final bool isIgnoring = await _windowChannel.invokeMethod('isIgnoringBatteryOptimizations') ?? false;
      if (isIgnoring) {
        setState(() => _isIgnoringBatteryOptimizations = true);
        timer.cancel();
      }
      if (timer.tick > 30) timer.cancel(); // Stop checking after 1 min
    });
  }

  Future<void> _loadSettings() async {
    // Load Secure
    _apiKeyController.text = await SecureStorageService.getBinanceApiKey() ?? '';
    _apiSecretController.text = await SecureStorageService.getBinanceSecret() ?? '';
    _tgApiIdController.text = await SecureStorageService.getTelegramApiId() ?? '';
    _tgApiHashController.text = await SecureStorageService.getTelegramApiHash() ?? '';
    _tgPhoneController.text = await SecureStorageService.getTelegramPhone() ?? '';
    final tgSession = await SecureStorageService.getTelegramSession();
    _isTelegramConnected = tgSession != null && tgSession.isNotEmpty;
    
    // Restore Binance connection state from prefs
    final prefs = await SharedPreferences.getInstance();
    final binanceConnected = prefs.getBool('binanceConnected') ?? false;
    final savedKey = await SecureStorageService.getBinanceApiKey();
    _isBinanceConnected = binanceConnected && (savedKey?.isNotEmpty ?? false);

    setState(() {
      _leverage = prefs.getDouble('leverage') ?? 20.0;
      _marginType = prefs.getString('marginType') ?? 'ISOLATED';
      _positionSizeType = prefs.getString('positionSizeType') ?? 'FIXED_USDT';
      _riskValueController.text = (prefs.getDouble('riskValue') ?? 50.0).toString();
      _autoExecute = prefs.getBool('autoExecute') ?? true;
      _maxSignalAge = prefs.getDouble('maxSignalAge') ?? 10.0;
      _timeInForce = prefs.getString('timeInForce') ?? 'GTC';
      _orderType = prefs.getString('orderType') ?? 'LIMIT';
      _slippageController.text = (prefs.getDouble('slippage') ?? 0.5).toString();
      _rrController.text = (prefs.getDouble('rrRatio') ?? 1.5).toString();
      _enforceSlippage = prefs.getBool('enforceSlippage') ?? false;
      _enforceRR = prefs.getBool('enforceRR') ?? false;
      _tgListenChannelsController.text = prefs.getString('tgListenChannels') ?? '';
      _tgAlertChannelsController.text = prefs.getString('tgAlertChannels') ?? '';
      _alertFrequency = prefs.getString('alertFrequency') ?? 'REALTIME';
      _postOnlyLimit = prefs.getBool('postOnlyLimit') ?? false;
      _reduceOnlyExits = prefs.getBool('reduceOnlyExits') ?? true;
      _strictSignalEntry = prefs.getBool('strictSignalEntry') ?? false;
      _keepAliveInterval = prefs.getDouble('keepAliveInterval') ?? 5.0;
    });
  }

  Future<void> _saveSettings() async {
    setState(() => _isSaving = true);
    
    // Save Secure
    await SecureStorageService.saveBinanceApiKey(_apiKeyController.text.trim());
    await SecureStorageService.saveBinanceSecret(_apiSecretController.text.trim());
    await SecureStorageService.saveTelegramApiId(_tgApiIdController.text.trim());
    await SecureStorageService.saveTelegramApiHash(_tgApiHashController.text.trim());
    await SecureStorageService.saveTelegramPhone(_tgPhoneController.text.trim());
    
    // Save Prefs
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble('leverage', _leverage);
    await prefs.setString('marginType', _marginType);
    await prefs.setString('positionSizeType', _positionSizeType);
    await prefs.setDouble('riskValue', double.tryParse(_riskValueController.text) ?? 50.0);
    await prefs.setBool('autoExecute', _autoExecute);
    await prefs.setDouble('maxSignalAge', _maxSignalAge);
    await prefs.setString('timeInForce', _timeInForce);
    await prefs.setString('orderType', _orderType);
    await prefs.setDouble('slippage', double.tryParse(_slippageController.text) ?? 0.5);
    await prefs.setDouble('rrRatio', double.tryParse(_rrController.text) ?? 1.5);
    await prefs.setBool('enforceSlippage', _enforceSlippage);
    await prefs.setBool('enforceRR', _enforceRR);
    await prefs.setString('tgListenChannels', _tgListenChannelsController.text.trim());
    await prefs.setString('tgAlertChannels', _tgAlertChannelsController.text.trim());
    await prefs.setString('alertFrequency', _alertFrequency);
    await prefs.setBool('postOnlyLimit', _postOnlyLimit);
    await prefs.setBool('reduceOnlyExits', _reduceOnlyExits);
    await prefs.setBool('strictSignalEntry', _strictSignalEntry);
    await prefs.setDouble('keepAliveInterval', _keepAliveInterval);
    
    // Notify Background Service seamlessly
    FlutterBackgroundService().invoke('updateKeepAliveInterval', {'minutes': _keepAliveInterval.toInt()});

    setState(() => _isSaving = false);

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Settings Saved Successfully'), backgroundColor: AppTheme.electricCyan),
      );
    }
  }

  Future<void> _testBinance() async {
    // If already connected, disconnect
    if (_isBinanceConnected) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('binanceConnected', false);
      setState(() => _isBinanceConnected = false);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Binance Disconnected'),
          backgroundColor: AppTheme.emergencyRed,
        ));
      }
      return;
    }

    final apiKey = _apiKeyController.text.trim();
    final apiSecret = _apiSecretController.text.trim();

    if (apiKey.isEmpty || apiSecret.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Enter Binance API Key and Secret first!'),
        backgroundColor: AppTheme.emergencyRed,
      ));
      return;
    }

    setState(() => _isTestingBinance = true);
    try {
      final client = BinanceApiClient(apiKey: apiKey, apiSecret: apiSecret);
      await client.get('/fapi/v1/ping');
      final account = await client.get('/fapi/v2/account', params: {});
      final balance = (account['totalWalletBalance'] ?? '0.00').toString();

      // Save connected state
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('binanceConnected', true);
      // Also save the keys now that they are confirmed valid
      await SecureStorageService.saveBinanceApiKey(apiKey);
      await SecureStorageService.saveBinanceSecret(apiSecret);

      if (mounted) {
        setState(() => _isBinanceConnected = true);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('✅ Binance Connected! Wallet: $balance USDT'),
          backgroundColor: Colors.green,
          duration: const Duration(seconds: 4),
        ));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('❌ Binance Error: ${e.toString().substring(0, e.toString().length.clamp(0, 120))}'),
          backgroundColor: AppTheme.emergencyRed,
          duration: const Duration(seconds: 5),
        ));
      }
    } finally {
      if (mounted) setState(() => _isTestingBinance = false);
    }
  }

  Future<void> _resetTelegramSession() async {
    final bool? confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppTheme.surfaceObsidian,
        title: const Text('RESET TELEGRAM SESSION?', style: TextStyle(color: AppTheme.emergencyRed, fontSize: 14, fontWeight: FontWeight.bold)),
        content: const Text('This will wipe the local Telegram database to fix any connection issues. Your API ID and Hash will be preserved.', style: TextStyle(color: Colors.white70, fontSize: 12)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('CANCEL', style: TextStyle(color: Colors.white54))),
          TextButton(
            onPressed: () => Navigator.pop(context, true), 
            child: const Text('RESET', style: TextStyle(color: AppTheme.emergencyRed, fontWeight: FontWeight.bold))
          ),
        ],
      ),
    );

    if (confirm == true) {
      FlutterBackgroundService().invoke('resetTelegramSession');
      setState(() => _isTelegramConnected = false);
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Telegram Session Resetting... Please wait a moment before re-signing.'),
        backgroundColor: AppTheme.electricCyan,
      ));
    }
  }

  Future<void> _signInTelegram() async {
    if (_isTelegramConnected) {
      // CLEAR SESSION IN SECURE STORAGE FIRST
      await SecureStorageService.saveTelegramSession('');
      
      // TRIGGER FULL LOGOUT/DESTROY IN BACKGROUND
      FlutterBackgroundService().invoke('destroyTelegram');
      
      setState(() {
        _isTelegramConnected = false;
      });
      
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Telegram Disconnected'), 
          backgroundColor: AppTheme.emergencyRed
        ));
      }
      return;
    }

    if (_tgApiIdController.text.isEmpty || _tgApiHashController.text.isEmpty || _tgPhoneController.text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Please enter API ID, Hash, and Phone first.'), backgroundColor: AppTheme.emergencyRed));
      return;
    }

    // Save them first
    await SecureStorageService.saveTelegramApiId(_tgApiIdController.text.trim());
    await SecureStorageService.saveTelegramApiHash(_tgApiHashController.text.trim());
    await SecureStorageService.saveTelegramPhone(_tgPhoneController.text.trim());

    // Initialize real TDLib Client
    final apiIdStr = _tgApiIdController.text.trim();
    final apiHash = _tgApiHashController.text.trim();
    final phone = _tgPhoneController.text.trim();
    
    // Attempt initialization
    FlutterBackgroundService().invoke('initTelegram', {'apiId': int.tryParse(apiIdStr) ?? 0, 'apiHash': apiHash});
    
    // After initialization, TDLib will request parameters, then request phone. 
    // We send phone number blindly right away or let the state machine handle it.
    // For simplicity, we just trigger it immediately (if already in wait phone state, it works).
    FlutterBackgroundService().invoke('sendPhone', {'phone': phone});

    final otpController = TextEditingController();
    bool isVerifying = false;

    if (!mounted) return;
    
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            // Listen for success within the modal as well to close it automatically
            final sub = FlutterBackgroundService().on('authStatus').listen((event) {
               if (event?['status'] == 'connected' && Navigator.canPop(context)) {
                 Navigator.of(context).pop();
               }
            });

            return AlertDialog(
              backgroundColor: AppTheme.surfaceObsidian,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: BorderSide(color: AppTheme.electricCyan.withOpacity(0.5))),
              title: const Text('TELEGRAM AUTHENTICATION', style: TextStyle(color: AppTheme.electricCyan, fontSize: 14, fontWeight: FontWeight.bold, letterSpacing: 1)),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('An OTP has been sent to $phone via Telegram.', style: const TextStyle(color: Colors.white70, fontSize: 12)),
                    const SizedBox(height: 16),
                    Material(
                      color: Colors.transparent,
                      child: TextField(
                        controller: otpController,
                        autofocus: true,
                        keyboardType: TextInputType.number,
                        autofillHints: const [AutofillHints.oneTimeCode],
                        style: const TextStyle(color: Colors.white, fontSize: 18, letterSpacing: 4, fontWeight: FontWeight.bold),
                        textAlign: TextAlign.center,
                        decoration: InputDecoration(
                          hintText: '00000',
                          hintStyle: TextStyle(color: Colors.white.withOpacity(0.2)),
                          filled: true,
                          fillColor: AppTheme.obsidian,
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: isVerifying ? null : () {
                    FlutterBackgroundService().invoke('destroyTelegram');
                    Navigator.of(context).pop();
                  },
                  child: const Text('CANCEL', style: TextStyle(color: Colors.white54)),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(backgroundColor: AppTheme.electricCyan, foregroundColor: AppTheme.obsidian),
                  onPressed: isVerifying ? null : () async {
                    if (otpController.text.length < 4) return;
                    setModalState(() => isVerifying = true);
                    
                    // Send to real TDLib via Background Service
                    FlutterBackgroundService().invoke('sendAuth', {'code': otpController.text});
                    
                    // Wait for background service to update status instead of blind delay
                    await Future.delayed(const Duration(seconds: 10));
                    
                    if (mounted && isVerifying) {
                       setModalState(() => isVerifying = false);
                       // If still here after 10s, likely failed
                       ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Verification Timeout or Invalid Code'), backgroundColor: AppTheme.emergencyRed));
                    }
                  },
                  child: isVerifying 
                    ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: AppTheme.obsidian))
                    : const Text('VERIFY', style: TextStyle(fontWeight: FontWeight.bold)),
                )
              ],
            );
          }
        );
      }
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('SYSTEM CONFIG')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            
            // --- CONNECTION TESTERS ---
            Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: _isTestingBinance ? null : _testBinance,
                    icon: _isTestingBinance
                        ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                        : Icon(
                            _isBinanceConnected ? Icons.link_off : Icons.currency_bitcoin,
                            color: _isBinanceConnected ? AppTheme.emergencyRed : Colors.white,
                            size: 16,
                          ),
                    label: Text(
                      _isBinanceConnected ? 'Disconnect Binance' : 'Test Binance',
                      style: const TextStyle(color: Colors.white, fontSize: 12),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppTheme.obsidian,
                      side: BorderSide(color: _isBinanceConnected ? AppTheme.emergencyRed : Colors.white.withValues(alpha: 0.2)),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: _signInTelegram,
                    icon: Icon(_isTelegramConnected ? Icons.logout : Icons.telegram, color: _isTelegramConnected ? AppTheme.emergencyRed : Colors.white, size: 16),
                    label: Text(_isTelegramConnected ? 'Disconnect Telegram' : 'Sign In Telegram', style: const TextStyle(color: Colors.white, fontSize: 12)),
                    style: ElevatedButton.styleFrom(backgroundColor: AppTheme.obsidian, side: BorderSide(color: _isTelegramConnected ? AppTheme.emergencyRed : Colors.white.withOpacity(0.2))),
                  ),
                ),
              ],
            ),
            if (!_isTelegramConnected) ...[
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: _resetTelegramSession,
                icon: const Icon(Icons.refresh, color: AppTheme.electricCyan, size: 14),
                label: const Text('RESET TELEGRAM ENGINE', style: TextStyle(color: AppTheme.electricCyan, fontSize: 10, fontWeight: FontWeight.bold, letterSpacing: 1)),
                style: OutlinedButton.styleFrom(
                  side: BorderSide(color: AppTheme.electricCyan.withOpacity(0.3)),
                  padding: const EdgeInsets.symmetric(vertical: 12),
                ),
              ),
            ],
            const SizedBox(height: 24),

            // --- BINANCE CONFIG ---
            _buildSectionHeader('BINANCE CONFIGURATION'),
            _buildTextField('Binance API Key', _apiKeyController, obscure: true),
            const SizedBox(height: 12),
            _buildTextField('Binance Secret Key', _apiSecretController, obscure: true),
            
            const SizedBox(height: 32),

            // --- TELEGRAM CONFIG ---
            _buildSectionHeader('TELEGRAM MTPROTO (TDLIB)'),
            _buildTextField('API ID', _tgApiIdController, obscure: true),
            const SizedBox(height: 12),
            _buildTextField('API Hash', _tgApiHashController, obscure: true),
            const SizedBox(height: 12),
            _buildTextField('Phone Number (ex: +1234567890)', _tgPhoneController),
            const SizedBox(height: 24),
            const Text('CHANNEL ROUTING', style: TextStyle(color: AppTheme.electricCyan, fontSize: 10, fontWeight: FontWeight.bold, letterSpacing: 1)),
            const SizedBox(height: 8),
            _buildTextField('Listening Channels (comma separated)', _tgListenChannelsController),
            const SizedBox(height: 12),
            _buildTextField('Alert Broadcast Channels (comma separated)', _tgAlertChannelsController),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              value: _alertFrequency,
              dropdownColor: AppTheme.obsidian,
              decoration: InputDecoration(
                labelText: 'Alert Frequency',
                labelStyle: const TextStyle(color: AppTheme.textMuted, fontSize: 12),
                filled: true, fillColor: AppTheme.surfaceObsidian,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
              ),
              items: const [
                DropdownMenuItem(value: 'REALTIME', child: Text('Real-time upon execution', style: TextStyle(fontSize: 12))),
                DropdownMenuItem(value: 'HOURLY_SUMMARY', child: Text('Hourly Summary', style: TextStyle(fontSize: 12))),
                DropdownMenuItem(value: 'NONE', child: Text('Muted', style: TextStyle(fontSize: 12))),
              ],
              onChanged: (val) => setState(() => _alertFrequency = val!),
            ),

            const SizedBox(height: 32),

            // --- BACKGROUND ENGINE ---
            _buildSectionHeader('BACKGROUND ENGINE'),
            _buildGlassCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('PERSISTENCE & BATTERY', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                  const SizedBox(height: 8),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Ignore Battery Optimizations', style: TextStyle(fontSize: 12, color: Colors.white)),
                    subtitle: const Text('Prevents Android from killing the bot to save power.', style: TextStyle(fontSize: 10, color: AppTheme.textMuted)),
                    trailing: _isIgnoringBatteryOptimizations 
                      ? const Icon(Icons.check_circle, color: AppTheme.electricCyan)
                      : ElevatedButton(
                          onPressed: _requestBatteryOptimizationExemption,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppTheme.obsidian,
                            side: const BorderSide(color: AppTheme.electricCyan),
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                          ),
                          child: const Text('ENABLE', style: TextStyle(fontSize: 10, color: AppTheme.electricCyan)),
                        ),
                  ),
                  const Divider(color: Colors.white10),
                  const SizedBox(height: 8),
                  Text("KEEP-ALIVE INTERVAL: ${_keepAliveInterval.toInt()} Mins", style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                  const SizedBox(height: 4),
                  const Text(
                    'Frequent updates prevent Android from killing the app when minimized. Lower is more reliable but uses more battery.',
                    style: TextStyle(fontSize: 9, color: AppTheme.textMuted),
                  ),
                  Slider(
                    value: _keepAliveInterval,
                    min: 1, max: 60, divisions: 59,
                    activeColor: AppTheme.electricCyan, inactiveColor: AppTheme.obsidian,
                    onChanged: (val) => setState(() => _keepAliveInterval = val),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 32),

            // --- TRADE POLICY ---
            _buildSectionHeader('EXECUTION & TRADE POLICY'),
            _buildGlassCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  
                  // Auto Execution Toggle
                  SwitchListTile(
                    title: const Text('Auto-Execute Signals', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                    subtitle: const Text('If off, signals are parked for manual review.', style: TextStyle(fontSize: 10, color: AppTheme.textMuted)),
                    value: _autoExecute,
                    activeColor: AppTheme.electricCyan,
                    contentPadding: EdgeInsets.zero,
                    onChanged: (val) => setState(() => _autoExecute = val),
                  ),
                  const Divider(color: Colors.white10),
                  const SizedBox(height: 8),

                  // Signal Age
                  Text("MAX SIGNAL AGE: ${_maxSignalAge.toInt()} Mins", style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                  Slider(
                    value: _maxSignalAge,
                    min: 1, max: 60, divisions: 59,
                    activeColor: AppTheme.electricCyan, inactiveColor: AppTheme.obsidian,
                    onChanged: (val) => setState(() => _maxSignalAge = val),
                  ),
                  const Divider(color: Colors.white10),
                  const SizedBox(height: 8),

                  // Position Sizing
                  const Text('POSITION SIZING', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          value: _positionSizeType,
                          dropdownColor: AppTheme.obsidian,
                          decoration: InputDecoration(
                            filled: true, fillColor: AppTheme.obsidian,
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                            contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8)
                          ),
                          items: const [
                            DropdownMenuItem(value: 'FIXED_USDT', child: Text('Fixed USDT', style: TextStyle(fontSize: 12))),
                            DropdownMenuItem(value: 'PERCENT_EQUITY', child: Text('% of Equity', style: TextStyle(fontSize: 12))),
                          ],
                          onChanged: (val) => setState(() => _positionSizeType = val!),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _buildTextField(_positionSizeType == 'FIXED_USDT' ? 'USDT Amount' : '% Value', _riskValueController, isNum: true),
                      )
                    ],
                  ),
                  const SizedBox(height: 16),
                  
                  // Leverage
                  Text("LEVERAGE: ${_leverage.toInt()}x", style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                  Slider(
                    value: _leverage,
                    min: 1, max: 125, divisions: 124,
                    activeColor: AppTheme.electricCyan, inactiveColor: AppTheme.obsidian,
                    onChanged: (val) => setState(() => _leverage = val),
                  ),
                  const SizedBox(height: 8),

                  // Margin Mode
                  const Text('MARGIN MODE', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                  Row(
                    children: [
                      Expanded(
                        child: RadioListTile<String>(
                          title: const Text('ISOLATED', style: TextStyle(fontSize: 10)),
                          value: 'ISOLATED', groupValue: _marginType,
                          activeColor: AppTheme.electricCyan, contentPadding: EdgeInsets.zero,
                          onChanged: (val) => setState(() => _marginType = val!),
                        ),
                      ),
                      Expanded(
                        child: RadioListTile<String>(
                          title: const Text('CROSSED', style: TextStyle(fontSize: 10)),
                          value: 'CROSSED', groupValue: _marginType,
                          activeColor: AppTheme.electricCyan, contentPadding: EdgeInsets.zero,
                          onChanged: (val) => setState(() => _marginType = val!),
                        ),
                      ),
                    ],
                  ),
                  const Divider(color: Colors.white10),
                  const SizedBox(height: 8),

                  // ORDER TYPE
                  const Text('ORDER TYPE', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                  const SizedBox(height: 4),
                  const Text(
                    'LIMIT places at a specific price. MARKET executes instantly at current price.',
                    style: TextStyle(fontSize: 9, color: AppTheme.textMuted),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Expanded(
                        child: RadioListTile<String>(
                          title: const Text('LIMIT', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                          value: 'LIMIT', groupValue: _orderType,
                          activeColor: AppTheme.electricCyan, contentPadding: EdgeInsets.zero,
                          onChanged: (val) => setState(() => _orderType = val!),
                        ),
                      ),
                      Expanded(
                        child: RadioListTile<String>(
                          title: const Text('MARKET', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                          value: 'MARKET', groupValue: _orderType,
                          activeColor: AppTheme.electricCyan, contentPadding: EdgeInsets.zero,
                          onChanged: (val) => setState(() => _orderType = val!),
                        ),
                      ),
                    ],
                  ),
                  
                  if (_orderType == 'LIMIT') ...[
                    const SizedBox(height: 8),
                    const Text('TIME IN FORCE', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 10)),
                    const SizedBox(height: 8),
                    DropdownButtonFormField<String>(
                      value: _timeInForce,
                      dropdownColor: AppTheme.obsidian,
                      decoration: InputDecoration(
                        filled: true, fillColor: AppTheme.obsidian,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8)
                      ),
                      items: const [
                        DropdownMenuItem(value: 'GTC', child: Text('GTC (Good-Til-Cancel)', style: TextStyle(fontSize: 10))),
                        DropdownMenuItem(value: 'IOC', child: Text('IOC (Immediate-Or-Cancel)', style: TextStyle(fontSize: 10))),
                        DropdownMenuItem(value: 'FOK', child: Text('FOK (Fill-Or-Kill)', style: TextStyle(fontSize: 10))),
                      ],
                      onChanged: (val) => setState(() => _timeInForce = val!),
                    ),
                  ],
                  const SizedBox(height: 16),
                  
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Transform.scale(
                                  scale: 0.7,
                                  child: Switch(
                                    value: _enforceSlippage,
                                    activeColor: AppTheme.electricCyan,
                                    onChanged: (val) => setState(() => _enforceSlippage = val),
                                  ),
                                ),
                                const Text('Enforce', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: AppTheme.electricCyan)),
                              ],
                            ),
                            _buildTextField('Slippage Tol. %', _slippageController, isNum: true, enabled: _enforceSlippage),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Transform.scale(
                                  scale: 0.7,
                                  child: Switch(
                                    value: _enforceRR,
                                    activeColor: AppTheme.electricCyan,
                                    onChanged: (val) => setState(() => _enforceRR = val),
                                  ),
                                ),
                                const Text('Enforce', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: AppTheme.electricCyan)),
                              ],
                            ),
                            _buildTextField('R/R Ratio', _rrController, isNum: true, enabled: _enforceRR),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  const Divider(color: Colors.white10),
                  const SizedBox(height: 8),

                  // ADVANCED GUARDS
                  const Text('ADVANCED GUARDS', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                  const SizedBox(height: 8),
                  SwitchListTile(
                    title: const Text('Strict Signal Entry', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11)),
                    subtitle: const Text('Wait for exact signal price. If disabled (default), the bot takes the best available price if it is better than the signal.', style: TextStyle(fontSize: 9, color: AppTheme.textMuted)),
                    value: _strictSignalEntry,
                    activeColor: AppTheme.electricCyan,
                    contentPadding: EdgeInsets.zero,
                    onChanged: (val) => setState(() => _strictSignalEntry = val),
                  ),
                  const Divider(color: Colors.white10),
                  CheckboxListTile(
                    title: const Text('Post-only on limit entry (GTX)', style: TextStyle(fontSize: 11)),
                    value: _postOnlyLimit,
                    activeColor: AppTheme.electricCyan,
                    contentPadding: EdgeInsets.zero,
                    controlAffinity: ListTileControlAffinity.leading,
                    onChanged: (val) => setState(() => _postOnlyLimit = val ?? false),
                  ),
                  CheckboxListTile(
                    title: const Text('Reduce-only on TP / SL exits', style: TextStyle(fontSize: 11)),
                    value: _reduceOnlyExits,
                    activeColor: AppTheme.electricCyan,
                    contentPadding: EdgeInsets.zero,
                    controlAffinity: ListTileControlAffinity.leading,
                    onChanged: (val) => setState(() => _reduceOnlyExits = val ?? true),
                  ),
                ],
              ),
            ),
            
            const SizedBox(height: 32),
            ElevatedButton(
              onPressed: _isSaving ? null : _saveSettings,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.electricCyan,
                foregroundColor: AppTheme.obsidian,
                padding: const EdgeInsets.symmetric(vertical: 20),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              child: _isSaving 
                ? const CircularProgressIndicator(color: AppTheme.obsidian)
                : const Text('SAVE CONFIGURATION', style: TextStyle(fontWeight: FontWeight.bold, letterSpacing: 2)),
            ),
            const SizedBox(height: 32),
          ],
        ),
      ),
    );
  }

  Widget _buildSectionHeader(String title) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12.0),
      child: Text(
        title,
        style: const TextStyle(color: AppTheme.textMuted, fontSize: 12, fontWeight: FontWeight.bold, letterSpacing: 2),
      ),
    );
  }

  Widget _buildTextField(String label, TextEditingController controller, {bool obscure = false, bool isNum = false, bool enabled = true}) {
    return TextField(
      controller: controller,
      obscureText: obscure,
      enabled: enabled,
      keyboardType: isNum ? const TextInputType.numberWithOptions(decimal: true) : TextInputType.text,
      style: TextStyle(fontSize: 14, color: enabled ? Colors.white : Colors.white30),
      decoration: InputDecoration(
        labelText: label,
        labelStyle: TextStyle(color: enabled ? AppTheme.textMuted : Colors.white24, fontSize: 12),
        filled: true,
        fillColor: enabled ? AppTheme.surfaceObsidian : AppTheme.obsidian.withOpacity(0.5),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: BorderSide(color: Colors.white.withOpacity(0.1)),
        ),
        disabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(color: Colors.transparent),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(color: AppTheme.electricCyan),
        ),
      ),
    );
  }

  Widget _buildGlassCard({required Widget child}) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: AppTheme.glassDecoration(),
      child: child,
    );
  }
}
