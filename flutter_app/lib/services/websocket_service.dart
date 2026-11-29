import 'dart:async';
import 'dart:convert';
import 'package:web_socket_channel/web_socket_channel.dart';
import '../models/telemetry.dart';
import 'crypto_service.dart';

enum ConnectionStatus {
  disconnected,
  connecting,
  connected,
}

class BoatWebSocketService {
  final BoatCryptoService _crypto;
  WebSocketChannel? _channel;
  Timer? _heartbeatTimer;
  Timer? _reconnectTimer;

  String _host = '192.168.4.1';
  int _port = 81;
  bool _autoReconnect = true;
  int _latencyMs = 24;
  DateTime? _lastPingSent;

  ConnectionStatus _status = ConnectionStatus.disconnected;
  final _statusController = StreamController<ConnectionStatus>.broadcast();
  final _telemetryController = StreamController<TelemetryData>.broadcast();

  BoatWebSocketService(this._crypto);

  ConnectionStatus get status => _status;
  Stream<ConnectionStatus> get statusStream => _statusController.stream;
  Stream<TelemetryData> get telemetryStream => _telemetryController.stream;
  String get host => _host;
  int get port => _port;
  int get latencyMs => _latencyMs;

  void configure({required String host, required int port}) {
    _host = host;
    _port = port;
  }

  void connect() {
    if (_status == ConnectionStatus.connected || _status == ConnectionStatus.connecting) {
      return;
    }

    _setStatus(ConnectionStatus.connecting);
    _reconnectTimer?.cancel();

    final wsUrl = Uri.parse('ws://$_host:$_port');
    try {
      _channel = WebSocketChannel.connect(wsUrl);

      _channel!.stream.listen(
        (message) {
          if (_status != ConnectionStatus.connected) {
            _setStatus(ConnectionStatus.connected);
            _startHeartbeat();
          }
          _handleIncomingMessage(message.toString());
        },
        onError: (error) {
          print('[WS] Error: $error');
          _handleDisconnect();
        },
        onDone: () {
          print('[WS] Connection closed');
          _handleDisconnect();
        },
        cancelOnError: true,
      );
    } catch (e) {
      print('[WS] Connect exception: $e');
      _handleDisconnect();
    }
  }

  void disconnect() {
    _autoReconnect = false;
    _stopHeartbeat();
    _reconnectTimer?.cancel();
    _channel?.sink.close();
    _channel = null;
    _setStatus(ConnectionStatus.disconnected);
  }

  void _handleDisconnect() {
    _stopHeartbeat();
    _channel = null;
    _setStatus(ConnectionStatus.disconnected);

    if (_autoReconnect) {
      _reconnectTimer?.cancel();
      _reconnectTimer = Timer(const Duration(seconds: 3), () {
        if (_status == ConnectionStatus.disconnected) {
          connect();
        }
      });
    }
  }

  void _setStatus(ConnectionStatus newStatus) {
    if (_status != newStatus) {
      _status = newStatus;
      _statusController.add(_status);
    }
  }

  void _startHeartbeat() {
    _heartbeatTimer?.cancel();
    _heartbeatTimer = Timer.periodic(const Duration(seconds: 2), (timer) {
      if (_status == ConnectionStatus.connected) {
        _lastPingSent = DateTime.now();
        sendCommand({'cmd': 'ping'});
      }
    });
  }

  void _stopHeartbeat() {
    _heartbeatTimer?.cancel();
    _heartbeatTimer = null;
  }

  void _handleIncomingMessage(String rawFrame) {
    if (_lastPingSent != null) {
      _latencyMs = DateTime.now().difference(_lastPingSent!).inMilliseconds.clamp(4, 999);
      _lastPingSent = null;
    }
    try {
      final decryptedStr = _crypto.decrypt(rawFrame);
      if (decryptedStr.isEmpty) return;

      final dynamic decoded = json.decode(decryptedStr);
      if (decoded is Map<String, dynamic>) {
        if (decoded.containsKey('lat') && decoded.containsKey('yaw')) {
          final telemetry = TelemetryData.fromJson(decoded);
          _telemetryController.add(telemetry);
        }
      }
    } catch (e) {
      print('[WS] Incoming parse error: $e');
    }
  }

  // Sends JSON command packet encrypted matching the security contract
  bool sendCommand(Map<String, dynamic> commandMap) {
    if (_status != ConnectionStatus.connected || _channel == null) {
      return false;
    }

    try {
      final jsonStr = json.encode(commandMap);
      final payload = _crypto.encrypt(jsonStr);
      _channel!.sink.add(payload);
      return true;
    } catch (e) {
      print('[WS] Send error: $e');
      return false;
    }
  }

  void dispose() {
    disconnect();
    _statusController.close();
    _telemetryController.close();
  }
}
