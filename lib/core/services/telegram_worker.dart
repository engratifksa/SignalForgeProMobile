import 'dart:async';
import 'dart:isolate';
import 'package:tdlib/td_client.dart';
import 'package:tdlib/td_api.dart' as td_api;

class WorkerCommand {
  final String type;
  final dynamic payload;
  WorkerCommand(this.type, this.payload);
}

class WorkerMessage {
  final String type;
  final dynamic payload;
  WorkerMessage(this.type, this.payload);
}

@pragma('vm:entry-point')
void startTelegramWorker(SendPort mainSendPort) async {
  final workerReceivePort = ReceivePort();
  mainSendPort.send(workerReceivePort.sendPort);

  int? clientId;
  bool isListening = false;

  workerReceivePort.listen((message) async {
    if (message is WorkerCommand) {
      if (message.type == 'INIT') {
        try {
          await TdPlugin.initialize('libtdjson.so');
          clientId = tdCreate();
          isListening = true;
          mainSendPort.send(WorkerMessage('CLIENT_CREATED', clientId));
          _listenLoop(clientId!, mainSendPort, () => isListening);
        } catch (e) {
          mainSendPort.send(WorkerMessage('ERROR', e.toString()));
        }
      } else if (message.type == 'SEND') {
        if (clientId != null) {
          tdSend(clientId!, message.payload as dynamic);
        }
      } else if (message.type == 'STOP') {
        isListening = false;
      }
    }
  });
}

void _listenLoop(int clientId, SendPort mainSendPort, bool Function() isListening) async {
  while (isListening()) {
    try {
      // Small timeout (0.1s) to keep the isolate loop responsive
      final res = TdPlugin.instance.tdReceive(0.1);
      
      if (res == null || res.isEmpty) {
        continue;
      }

      // Performance Fix: Skip old messages, but ALWAYS allow auth/system updates
      if (res.contains('"updateNewMessage"')) {
        final dateMatch = RegExp(r'"date"\s*:\s*(\d+)').firstMatch(res);
        if (dateMatch != null) {
          final date = int.tryParse(dateMatch.group(1)!);
          final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
          if (date != null && date < now - 300) {
            continue; // Ignore sync/historical message
          }
        }
      }

      final event = td_api.convertToObject(res);
      if (event != null) {
        mainSendPort.send(WorkerMessage('EVENT', event));
      }
    } catch (e) {
      await Future.delayed(const Duration(milliseconds: 100));
    }
  }
}
