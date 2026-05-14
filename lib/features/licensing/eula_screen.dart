import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/theme/app_theme.dart';
import '../../app.dart';

class EulaScreen extends StatelessWidget {
  const EulaScreen({Key? key}) : super(key: key);

  void _acceptEula(BuildContext context) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('eulaAccepted', true);
    if (context.mounted) {
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(builder: (context) => const SplashLoader()),
      );
    }
  }

  void _declineEula(BuildContext context) {
    SystemNavigator.pop();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.obsidian,
      appBar: AppBar(
        title: const Text('END USER LICENSE AGREEMENT', style: TextStyle(fontSize: 14)),
        centerTitle: true,
      ),
      body: Column(
        children: [
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('END USER LICENSE AGREEMENT AND RISK DISCLOSURE', style: TextStyle(color: AppTheme.electricCyan, fontSize: 16, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 16),
                  const Text('PLEASE READ THIS AGREEMENT CAREFULLY BEFORE INSTALLING OR USING SIGNALFORGE PRO.', style: TextStyle(color: AppTheme.emergencyRed, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 16),
                  const Text('This End User License Agreement ("Agreement") is a binding legal agreement between you ("User" or "You") and SignalForge Pro ("Company," "We," or "Us"). By installing, accessing, or using the SignalForge Pro mobile application (the "Software"), you explicitly agree to be bound by the terms and conditions set forth herein.', style: TextStyle(color: Colors.white70)),
                  const SizedBox(height: 24),
                  
                  _buildSection('1. NATURE OF THE SOFTWARE', 
                    'SignalForge Pro is strictly a signal automation and routing utility. The Software is designed solely to parse incoming communications from third-party channels and automatically route them to third-party cryptocurrency exchanges via API integrations.\n\nSignalForge Pro is NOT a financial institution, broker, investment advisor, or trading platform. The Software does not generate trading signals, analyze market conditions, or provide financial advice of any kind.'
                  ),
                  _buildSection('2. ACKNOWLEDGMENT OF FINANCIAL RISK', 
                    'Trading cryptocurrencies, futures, and leveraged financial instruments involves a SUBSTANTIAL RISK OF LOSS and is not suitable for every investor. The valuation of cryptocurrencies is highly volatile and unpredictable.\n- You acknowledge that you may lose all or more than your initial investment.\n- You agree that you are solely responsible for all trading decisions and actions taken in your account, whether executed manually or automated through the Software.\n- You are solely responsible for configuring your risk parameters within the Software.'
                  ),
                  _buildSection('3. DISCLAIMER OF LIABILITY', 
                    'To the maximum extent permitted by applicable law, SignalForge Pro, its developers, affiliates, and assigns shall NOT BE HELD LIABLE for any direct, indirect, incidental, consequential, special, or exemplary damages, including but not limited to:\n- Financial losses incurred through trades executed or missed by the Software.\n- Losses caused by API rate limits, latency, execution delays, or third-party exchange outages.\n- Losses caused by misparsed signals, inaccurate data, or malicious content originating from third-party signal providers.\n- Software bugs, glitches, or technical failures that result in unintended trading behavior.'
                  ),
                  _buildSection('4. NO WARRANTIES', 
                    'The Software is provided strictly on an "AS IS" and "AS AVAILABLE" basis. We expressly disclaim all warranties of any kind, whether express or implied. We do not guarantee that the Software will be error-free, uninterrupted, or secure.'
                  ),
                  _buildSection('5. USER RESPONSIBILITY & API SECURITY', 
                    'You are entirely responsible for the safekeeping of your API keys and Exchange credentials. You agree that the Company is not responsible for any unauthorized access to your exchange accounts resulting from the compromise of your local device.'
                  ),
                  _buildSection('6. ACCEPTANCE OF TERMS', 
                    'By clicking "I ACCEPT," "AGREE," or by installing the Software, you affirm that you are of legal age to enter into this Agreement, that you fully understand the substantial risks of automated cryptocurrency trading, and that you completely release SignalForge Pro from any and all liability related to your trading activities.\n\nIF YOU DO NOT AGREE TO THESE TERMS, DO NOT INSTALL OR USE THE SOFTWARE.'
                  ),
                ],
              ),
            ),
          ),
          Container(
            padding: const EdgeInsets.all(24.0),
            decoration: BoxDecoration(
              color: AppTheme.surfaceObsidian,
              border: const Border(top: BorderSide(color: Colors.white12)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => _declineEula(context),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppTheme.textMuted,
                      side: const BorderSide(color: Colors.white24),
                      padding: const EdgeInsets.symmetric(vertical: 16),
                    ),
                    child: const Text('DECLINE'),
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: ElevatedButton(
                    onPressed: () => _acceptEula(context),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppTheme.electricCyan,
                      foregroundColor: AppTheme.obsidian,
                      padding: const EdgeInsets.symmetric(vertical: 16),
                    ),
                    child: const Text('I ACCEPT', style: TextStyle(fontWeight: FontWeight.bold)),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSection(String title, String content) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 24.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(color: AppTheme.textMain, fontSize: 14, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          Text(content, style: const TextStyle(color: Colors.white70, fontSize: 12, height: 1.5)),
        ],
      ),
    );
  }
}
