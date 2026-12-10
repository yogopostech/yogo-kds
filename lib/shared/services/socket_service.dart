import 'package:flutter/foundation.dart';
import 'package:socket_io_client/socket_io_client.dart' as io;
import 'package:yogo_kds/core/constants/urls.dart';
import 'package:yogo_kds/core/storage/preferences.dart';

/// KDS realtime socket — connection, register, and the 5 KDS events.
/// This class only forwards frames; orders logic lives in KdsRealtime.
class SocketService {
  SocketService._();
  static final SocketService instance = SocketService._();

  io.Socket? _socket;
  bool _handlersBound = false;

  final ValueNotifier<bool> connected = ValueNotifier<bool>(false);
  bool get isConnected => _socket?.connected ?? false;

  // ── Callbacks (set once from KdsRealtime) ───────────────────
  void Function(Map<String, dynamic> order)? onOrderCreated;
  void Function(Map<String, dynamic> order)? onOrderUpdated;
  void Function(Map<String, dynamic> data)? onOrderRemoved;
  void Function(Map<String, dynamic> data)? onOrdersCleared;
  void Function(Map<String, dynamic> data)? onDeviceUnpaired;

  /// Fires on every (re)connect — do a full REST resync here.
  void Function()? onResync;
  /// Won't connect unless paired (userId / deviceId empty).
  bool get _hasPairedIds =>
      Preferences.userId.isNotEmpty && Preferences.deviceDbId.isNotEmpty;

  void connect() {
    if (!_hasPairedIds) {
      _log('⏸ not paired (userId/deviceId empty) → connect skip');
      return;
    }

    if (_socket != null) {
      _socket!.connect();
      return;
    }

    _log('connecting to ${Urls.socketServer} ...');

    _socket = io.io(
      Urls.socketServer,
      io.OptionBuilder()
          .setTransports(['websocket']) // s1 real server — direct websocket
          .enableForceNew() // fresh manager when connecting again after a disconnect
          .disableAutoConnect()
          .enableReconnection()
          .setReconnectionAttempts(1 << 30)
          .setReconnectionDelay(2000)
          .setReconnectionDelayMax(10000)
          .setTimeout(15000) // errors out if there's no response within 15s (no hang)
          .build(),
    );

    _socket!.onConnect((_) {
      connected.value = true;
      _log('✅ CONNECTED (id: ${_socket?.id})');
      _register();
      onResync?.call();
    });

    _socket!.onReconnect((_) => _log('🔁 reconnected'));
    _socket!.onDisconnect((r) {
      connected.value = false;
      _log('❌ DISCONNECTED: $r');
    });
    _socket!.onConnectError((e) => _log('⚠️ CONNECT ERROR: $e'));
    _socket!.onError((e) => _log('⚠️ ERROR: $e'));

    _bindEventHandlers();
    _socket!.connect();
  }

  void _bindEventHandlers() {
    if (_handlersBound) return;
    _handlersBound = true;
    final s = _socket!;

    s.on('order:created', (d) {
      _log('event order:created → $d');
      final m = _asMap(d);
      if (m.isEmpty) return;
      // _log('order:created → ${m['id'] ?? m['orderId']}');
      onOrderCreated?.call(m);
    });

    s.on('order:updated', (d) {
      _log('event order:updated → $d');
      final m = _asMap(d);
      if (m.isEmpty) return;
      // _log('order:updated → ${m['id'] ?? m['orderId']}');
      onOrderUpdated?.call(m);
    });

    s.on('order:removed', (d) {
      _log('event order:removed → $d');
      final m = _asMap(d);
      if (m.isEmpty) return;
      // _log('order:removed → ${m['id'] ?? m['orderId']}');
      onOrderRemoved?.call(m);
    });

    s.on('orders:cleared', (d) {
      _log('event orders:cleared → $d');
      final m = _asMap(d);
      // _log('orders:cleared → ${m['clearedAt']}');
      onOrdersCleared?.call(m);
    });

    s.on('device:unpaired', (d) {
      _log('event device:unpaired → $d');
      final m = _asMap(d);
      // _log('device:unpaired → ${m['id']}');
      onDeviceUnpaired?.call(m);
    });
  }

  // ── Register this tablet (restaurant/station scope) ──────────
  void _register() {
    if (!_hasPairedIds) {
      _log('⏸ register skip — userId/deviceId empty');
      return;
    }
    final payload = {
      'userId': Preferences.userId,
      'stationId': Preferences.stationId,
      'deviceId': Preferences.deviceDbId,
    };
    _socket?.emit('register', payload);
    _log('📤 register → $payload');
  }

  /// Call after a successful (re)pair so the server re-scopes this socket.
  void reRegister() {
    if (_socket?.connected == true) _register();
  }

  Map<String, dynamic> _asMap(dynamic d) =>
      d is Map ? Map<String, dynamic>.from(d) : const {};

  void disconnect() {
    if (_socket == null) return; // already off
    try {
      _socket!.dispose(); // disconnect + reconnect off + listeners clear
      _socket = null;
      _handlersBound = false;
      connected.value = false;
      _log('🛑 disconnected (manual)');
    } catch (e) {
      _log('❌ disconnect error: $e');
    }
  }

  void _log(String msg) => debugPrint('[SOCKET] $msg');
}
