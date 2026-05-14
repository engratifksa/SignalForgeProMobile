import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tdlib/td_client.dart';
import 'package:tdlib/td_api.dart' as td_api;
import '../storage/secure_storage_service.dart';
import 'signal_pipeline.dart';
import 'logger_service.dart';

class TelegramService {
  static final TelegramService _instance = TelegramService._internal();
  factory TelegramService() => _instance;
  TelegramService._internal();

  int? _clientId;
  bool _isLoopRunning = false;
  final _eventController = StreamController<td_api.TdObject>.broadcast();
  Stream<td_api.TdObject> get events => _eventController.stream;

  final _signalProcessedController = StreamController<void>.broadcast();
  Stream<void> get onSignalProcessed => _signalProcessedController.stream;

  td_api.AuthorizationState? authState;
  bool get isReady => authState is td_api.AuthorizationStateReady;

  int _apiId = 0;
  String _apiHash = '';
  bool _isParametersSet = false;
  String? _pendingPhoneNumber;

  Set<String> _watchedUsernames = {};
  final Map<int, String> _chatIdToUsername = {};
  void Function(String rawText)? onSignalReceived;
  void Function(String status)? onStatusUpdate;

  Future<void> initClient(int apiId, String apiHash) async {
    _apiId = apiId;
    _apiHash = apiHash;
    
    if (_clientId != null) {
      if (authState is td_api.AuthorizationStateReady) {
        LoggerService().log('System: 🔄 Telegram already Ready.');
        return;
      }
      if (authState is td_api.AuthorizationStateClosed) {
        _clientId = null; // Clean up dead client
      } else {
        LoggerService().log('System: ⏳ Initialization already in progress (${authState.runtimeType}).');
        return;
      }
    }

    LoggerService().log('System: 📡 Initializing MTProto Engine...');
    await TdPlugin.initialize('libtdjson.so');
    
    // Give native side a moment to release old locks if we just closed
    await Future.delayed(const Duration(milliseconds: 500));

    _clientId = tdCreate();
    _isParametersSet = false;

    // Start loop BEFORE sending the first command
    _startListenLoop();

    tdSend(_clientId!, const td_api.GetAuthorizationState());
  }

  void _startListenLoop() {
    if (_isLoopRunning) return;
    _isLoopRunning = true;
    LoggerService().log('System: 🛡️ High-Priority Watcher Active');
    
    Future.doWhile(() async {
      // Loop continues as long as a client ID exists.
      // Setting _clientId to null is the ONLY way to stop the loop.
      if (_clientId == null) {
        LoggerService().log('System: 🛑 Listener Loop Terminated (Clean).');
        _isLoopRunning = false;
        return false;
      }

      try {
        final String? res = TdPlugin.instance.tdReceive(0.1);
        
        if (res != null && res.isNotEmpty && res != "null") {
          final Map<String, dynamic> rawJson = jsonDecode(res);
          final String? type = rawJson['@type'];

          if (type == 'updateNewMessage') {
             await _handleRawMessage(rawJson);
          } else if (type == 'updateNewChat') {
             await _handleRawChat(rawJson);
          } else {
             try {
                final event = td_api.convertToObject(res);
                if (event != null) _handleEvent(event);
             } catch (_) {}
          }
        }
      } catch (e) {
        print('FORGE_RECOVERY: Loop error: $e');
      }

      await Future.delayed(const Duration(milliseconds: 50));
      return true;
    });
  }

  Future<void> _handleRawMessage(Map<String, dynamic> rawJson) async {
    try {
      final message = rawJson['message'];
      if (message == null) return;

      final int? date = message['date'];
      final int now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
      if (date != null && date < (now - 120)) return; 

      final content = message['content'];
      if (content != null && content['@type'] == 'messageText') {
        final text = content['text']['text'] as String?;
        if (text != null) {
          LoggerService().log('💬 MSG: ${text.length > 50 ? text.substring(0, 50) + "..." : text}');
          if (text.contains('Asset:') && text.contains('Entry:')) {
            LoggerService().log('🔥 SIGNAL DETECTED!');
            await SignalPipeline.processRawSignal(text, null);
          }
        }
      }
    } catch (_) {}
  }

  Future<void> _handleRawChat(Map<String, dynamic> rawJson) async {
    try {
      final chat = rawJson['chat'];
      if (chat == null) return;
      final int id = chat['id'];
      final String title = (chat['title'] ?? '').toString().toLowerCase();

      for (final username in _watchedUsernames) {
        if (title.contains(username.toLowerCase())) {
          _chatIdToUsername[id] = username;
          LoggerService().log('✅ LINKED: $title (ID: $id)');
          tdSend(_clientId!, td_api.OpenChat(chatId: id));
        }
      }
    } catch (_) {}
  }

  void _handleEvent(td_api.TdObject event) async {
    if (event is td_api.UpdateAuthorizationState) {
      authState = event.authorizationState;
      LoggerService().log('System: Auth State -> ${authState.runtimeType}');

      if (authState is td_api.AuthorizationStateWaitTdlibParameters) {
        _setParameters();
      } else if (authState is td_api.AuthorizationStateWaitPhoneNumber) {
        if (_pendingPhoneNumber != null) {
          // 500ms stabilization delay for native engine parameters
          Future.delayed(const Duration(milliseconds: 500), () {
            if (_pendingPhoneNumber != null && authState is td_api.AuthorizationStateWaitPhoneNumber) {
              LoggerService().log('System: ⚡ Auto-sending queued phone: $_pendingPhoneNumber');
              _sendPhoneNumberInternal(_pendingPhoneNumber!);
            }
          });
        }
      } else if (authState is td_api.AuthorizationStateWaitCode) {
        LoggerService().log('System: 🔑 Waiting for OTP Code...');
      } else if (authState is td_api.AuthorizationStateReady) {
        LoggerService().log('✅ Telegram Connection Ready!');
        _subscribeToChats();
      } else if (authState is td_api.AuthorizationStateClosed) {
        LoggerService().log('System: 🔌 Native Client Closed.');
        _clientId = null; // This safely stops the loop
        _isParametersSet = false;
      }

      onStatusUpdate?.call(authState.runtimeType.toString());
    }
  }

  Future<void> _setParameters() async {
    if (_isParametersSet || _clientId == null) return;
    _isParametersSet = true;
    final appDocDir = await getApplicationDocumentsDirectory();
    final dbDir = Directory('${appDocDir.path}/tdlib');
    if (!dbDir.existsSync()) dbDir.createSync(recursive: true);

    tdSend(_clientId!, td_api.SetTdlibParameters(
      useTestDc: false,
      databaseDirectory: dbDir.path,
      filesDirectory: '${dbDir.path}/files',
      useFileDatabase: true,
      useChatInfoDatabase: true,
      useMessageDatabase: true,
      useSecretChats: false,
      apiId: _apiId,
      apiHash: _apiHash,
      systemLanguageCode: 'en',
      deviceModel: 'SignalForgePro',
      systemVersion: '1.0',
      applicationVersion: '1.0',
      enableStorageOptimizer: true,
      databaseEncryptionKey: '',
      ignoreFileNames: false,
    ));
  }

  void sendPhoneNumber(String phoneNumber) {
    LoggerService().log('System: 📱 Linking $phoneNumber');
    _pendingPhoneNumber = phoneNumber;
    if (authState is td_api.AuthorizationStateWaitPhoneNumber) {
      _sendPhoneNumberInternal(phoneNumber);
    }
  }

  void _sendPhoneNumberInternal(String phoneNumber) {
    if (_clientId == null) return;
    tdSend(_clientId!, td_api.SetAuthenticationPhoneNumber(
      phoneNumber: phoneNumber,
      settings: const td_api.PhoneNumberAuthenticationSettings(
        allowFlashCall: false,
        isCurrentPhoneNumber: false,
        allowSmsRetrieverApi: false,
        allowMissedCall: false,
        authenticationTokens: [],
      ),
    ));
  }

  void sendAuthCode(String code) {
    LoggerService().log('System: 🔑 Verifying Code...');
    if (_clientId != null) {
      tdSend(_clientId!, td_api.CheckAuthenticationCode(code: code));
    }
  }

  void _subscribeToChats() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    final channelStr = prefs.getString('tgListenChannels') ?? '';
    _watchedUsernames = channelStr.split(',').map((e) => e.trim().replaceFirst('@', '')).where((e) => e.isNotEmpty).toSet();
    
    LoggerService().log('System: Monitoring Watchlist: ${_watchedUsernames.join(', ')}');

    tdSend(_clientId!, const td_api.LoadChats(chatList: td_api.ChatListMain(), limit: 100));
    for (final username in _watchedUsernames) {
      tdSend(_clientId!, td_api.SearchPublicChat(username: username));
    }
  }

  void destroyClient() {
    LoggerService().log('System: 🛑 LogOut...');
    if (_clientId != null) {
      tdSend(_clientId!, const td_api.LogOut());
    }
  }

  Future<void> resetSession() async {
    LoggerService().log('System: 🧹 RESETTING SESSION...');
    
    if (_clientId != null) {
      try { tdSend(_clientId!, const td_api.Close()); } catch (_) {}
      _clientId = null;
    }
    
    try {
      final appDocDir = await getApplicationDocumentsDirectory();
      final dbDir = Directory('${appDocDir.path}/tdlib');
      if (dbDir.existsSync()) {
        await dbDir.delete(recursive: true);
      }
    } catch (e) {
      LoggerService().log('System: ⚠️ Wipe failed: $e');
    }

    authState = null;
    _isParametersSet = false;
    await SecureStorageService.saveTelegramSession('');
    LoggerService().log('System: ✨ Reset Complete.');
  }
}
