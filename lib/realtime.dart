import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:web_socket_channel/web_socket_channel.dart';

typedef SocketConnector = WebSocketChannel Function(Uri url);

/// Keeps a live connection to the backend, reconnecting when it drops.
class Realtime {
  Realtime({
    required this.url,
    required this.onEvent,
    required this.onConnected,
    required this.onRefused,
    required this.connect,
  });

  /// Close codes that mean "do not try again".
  static const unauthorized = 4001;
  static const notMember = 4003;

  final Uri url;
  final void Function(Map<String, dynamic> event) onEvent;
  final void Function(bool connected) onConnected;
  final void Function(int code) onRefused;
  final SocketConnector connect;

  String? _token;
  WebSocketChannel? _channel;
  Timer? _retry;
  int _failures = 0;

  void start(String token) {
    stop();
    _token = token;
    _failures = 0;
    _open();
  }

  void stop() {
    _token = null;
    _retry?.cancel();
    _channel?.sink.close();
    _channel = null;
  }

  /// Skips the wait, for example when the app comes back to the foreground.
  void retryNow() {
    if (_token == null || _channel != null) return;
    _retry?.cancel();
    _open();
  }

  Future<void> _open() async {
    final channel = _channel = connect(url);
    // A replaced or stopped connection must not affect the current one.
    bool isCurrent() => identical(channel, _channel);
    try {
      await channel.ready;
      if (!isCurrent()) return;
      channel.sink.add(jsonEncode({'type': 'auth', 'token': _token}));
      await for (final data in channel.stream) {
        if (!isCurrent()) return;
        final event = jsonDecode(data as String) as Map<String, dynamic>;
        if (event['type'] == 'ready') {
          _failures = 0;
          onConnected(true);
        } else {
          onEvent(event);
        }
      }
    } catch (_) {
      // Falls through to the reconnect below.
    }
    if (!isCurrent()) return;
    _channel = null;
    onConnected(false);

    final code = channel.closeCode;
    if (code == unauthorized || code == notMember) {
      _token = null;
      onRefused(code!);
      return;
    }
    final seconds = min(30, 1 << min(_failures++, 5));
    // Spread out so that a backend restart is not hit by everyone at once.
    _retry = Timer(Duration(milliseconds: seconds * 1000 + Random().nextInt(1000)), _open);
  }
}
