import 'dart:async';
import 'dart:convert';

import 'package:web_socket_channel/web_socket_channel.dart';

import 'api.dart';

/// Live order updates over WebSockets, with automatic reconnect.
/// room: "me" (all my orders), "riders" (new jobs) or "order:<id>".
class Live {
  Live(this.room);
  final String room;
  final _ctrl = StreamController<Order>.broadcast();
  WebSocketChannel? _ch;
  StreamSubscription? _sub;
  Timer? _retry;
  Timer? _ping;
  bool _closed = false;

  Stream<Order> get stream => _ctrl.stream;

  void connect() {
    if (_closed || Api.i.token == null) return;
    final base = apiBase().replaceFirst(RegExp(r'^http'), 'ws');
    final uri = Uri.parse('$base/api/ws?token=${Uri.encodeComponent(Api.i.token!)}&room=${Uri.encodeComponent(room)}');
    try {
      _ch = WebSocketChannel.connect(uri);
      _sub = _ch!.stream.listen((m) {
        if (m is! String || m == 'pong') return;
        try {
          final j = jsonDecode(m);
          if (j['type'] == 'order') _ctrl.add(Order.fromJson(j['order']));
        } catch (_) {}
      }, onDone: _reconnect, onError: (_) => _reconnect());
      _ping?.cancel();
      _ping = Timer.periodic(const Duration(seconds: 25), (_) {
        try {
          _ch?.sink.add('ping');
        } catch (_) {}
      });
    } catch (_) {
      _reconnect();
    }
  }

  void _reconnect() {
    _sub?.cancel();
    _ping?.cancel();
    if (_closed) return;
    _retry?.cancel();
    _retry = Timer(const Duration(seconds: 3), connect);
  }

  void close() {
    _closed = true;
    _retry?.cancel();
    _ping?.cancel();
    _sub?.cancel();
    _ch?.sink.close();
    _ctrl.close();
  }
}
