import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';

class ObdTransportException implements Exception {
  ObdTransportException(this.message, {this.code});

  final String message;
  final String? code;

  @override
  String toString() =>
      code == null ? 'ObdTransportException: $message' : 'ObdTransportException($code): $message';
}

/// Abstract TCP transport for communicating with an ELM327 Wi-Fi adapter.
abstract class ObdTcpTransport {
  bool get isConnected;

  Future<void> connect(
    String host,
    int port, {
    Duration timeout = const Duration(seconds: 5),
  });

  Future<String> sendCommand(
    String command, {
    Duration timeout = const Duration(milliseconds: 2000),
  });

  Future<void> disconnect();
}

/// Android Dual-Network transport that explicitly binds TCP sockets to Wi-Fi via MethodChannel.
class AndroidWifiBoundTransport implements ObdTcpTransport {
  AndroidWifiBoundTransport({MethodChannel? channel})
      : _channel = channel ?? const MethodChannel(channelName);

  static const String channelName = 'com.auto.obd/wifi_socket';

  final MethodChannel _channel;
  bool _connected = false;

  @override
  bool get isConnected => _connected;

  @override
  Future<void> connect(
    String host,
    int port, {
    Duration timeout = const Duration(seconds: 5),
  }) async {
    try {
      await _channel.invokeMethod<bool>('connect', {
        'host': host,
        'port': port,
        'timeoutMs': timeout.inMilliseconds,
      });
      _connected = true;
    } on PlatformException catch (e) {
      _connected = false;
      throw ObdTransportException(
        e.message ?? 'Gagal terhubung ke adapter OBD-II melalui Wi-Fi Android',
        code: e.code,
      );
    } on MissingPluginException catch (e) {
      _connected = false;
      throw ObdTransportException(
        'Channel Wi-Fi socket Android tidak tersedia di platform ini: ${e.message}',
        code: 'MISSING_PLUGIN',
      );
    }
  }

  @override
  Future<String> sendCommand(
    String command, {
    Duration timeout = const Duration(milliseconds: 2000),
  }) async {
    if (!_connected) {
      throw ObdTransportException('Socket Wi-Fi OBD belum terhubung', code: 'NOT_CONNECTED');
    }

    try {
      final response = await _channel.invokeMethod<String>('sendCommand', {
        'command': command,
        'timeoutMs': timeout.inMilliseconds,
      });
      return response ?? '';
    } on PlatformException catch (e) {
      if (e.code == 'DISCONNECTED' || e.code == 'IO_ERROR' || e.code == 'NOT_CONNECTED') {
        _connected = false;
      }
      throw ObdTransportException(
        e.message ?? 'Gagal mengirim perintah $command ke OBD-II',
        code: e.code,
      );
    }
  }

  @override
  Future<void> disconnect() async {
    _connected = false;
    try {
      await _channel.invokeMethod<bool>('disconnect');
    } catch (_) {
      // Ignore disconnect errors during cleanup
    }
  }
}

/// Standard dart:io Socket transport used as fallback or for dry-run on regular Wi-Fi/LAN.
class DartSocketTransport implements ObdTcpTransport {
  Socket? _socket;
  StreamSubscription<List<int>>? _subscription;
  final StringBuffer _readBuffer = StringBuffer();
  Completer<String>? _pendingResponse;
  bool _connected = false;

  @override
  bool get isConnected => _connected && _socket != null;

  @override
  Future<void> connect(
    String host,
    int port, {
    Duration timeout = const Duration(seconds: 5),
  }) async {
    await disconnect();

    try {
      final socket = await Socket.connect(host, port, timeout: timeout);
      socket.setOption(SocketOption.tcpNoDelay, true);
      _socket = socket;
      _connected = true;

      _subscription = socket.listen(
        _onData,
        onError: (Object error) {
          _connected = false;
          final pending = _pendingResponse;
          if (pending != null && !pending.isCompleted) {
            pending.completeError(
              ObdTransportException('Koneksi socket OBD error: $error', code: 'IO_ERROR'),
            );
          }
        },
        onDone: () {
          _connected = false;
          final pending = _pendingResponse;
          if (pending != null && !pending.isCompleted) {
            pending.completeError(
              ObdTransportException('Koneksi TCP ke adapter OBD terputus', code: 'DISCONNECTED'),
            );
          }
        },
        cancelOnError: true,
      );
    } on SocketException catch (e) {
      await disconnect();
      throw ObdTransportException(
        'Gagal membuka socket ke $host:$port (${e.message})',
        code: 'CONNECT_FAILED',
      );
    } on TimeoutException {
      await disconnect();
      throw ObdTransportException(
        'Timeout menghubungkan ke $host:$port',
        code: 'CONNECT_TIMEOUT',
      );
    }
  }

  void _onData(List<int> chunk) {
    final text = ascii.decode(chunk, allowInvalid: true);
    _readBuffer.write(text);

    final pending = _pendingResponse;
    if (pending != null && !pending.isCompleted) {
      final buffered = _readBuffer.toString();
      final promptIndex = buffered.indexOf('>');
      if (promptIndex != -1) {
        final response = buffered.substring(0, promptIndex + 1);
        final remainder = buffered.substring(promptIndex + 1);
        _readBuffer
          ..clear()
          ..write(remainder);
        pending.complete(response);
      }
    }
  }

  @override
  Future<String> sendCommand(
    String command, {
    Duration timeout = const Duration(milliseconds: 2000),
  }) async {
    final socket = _socket;
    if (!isConnected || socket == null) {
      throw ObdTransportException('Socket OBD belum terhubung', code: 'NOT_CONNECTED');
    }

    // Clear stale unread data before sending a new half-duplex request
    _readBuffer.clear();
    final completer = Completer<String>();
    _pendingResponse = completer;

    try {
      final normalized = '${command.replaceAll(RegExp(r'[\r\n]+$'), '')}\r';
      socket.add(ascii.encode(normalized));
      await socket.flush();

      return await completer.future.timeout(
        timeout,
        onTimeout: () => throw ObdTransportException(
          'Timeout menunggu respon ELM327 untuk perintah $command',
          code: 'TIMEOUT',
        ),
      );
    } finally {
      if (identical(_pendingResponse, completer)) {
        _pendingResponse = null;
      }
    }
  }

  @override
  Future<void> disconnect() async {
    _connected = false;
    final pending = _pendingResponse;
    if (pending != null && !pending.isCompleted) {
      pending.completeError(
        ObdTransportException('Koneksi OBD diputus', code: 'DISCONNECTED'),
      );
    }
    _pendingResponse = null;
    _readBuffer.clear();

    await _subscription?.cancel();
    _subscription = null;

    try {
      await _socket?.close();
    } catch (_) {
      _socket?.destroy();
    }
    _socket = null;
  }
}
