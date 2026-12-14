import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../config.dart';

class ApiException implements Exception {
  ApiException(this.message, [this.status = 0]);
  final String message;
  final int status;
  @override
  String toString() => message;
}

/// Thin JSON client for the FixIt backend.
class Api {
  Api({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;
  String? token;

  Uri uri(String path, [Map<String, Object?>? query]) {
    final base = Uri.parse('${AppConfig.apiBase}$path');
    if (query == null) return base;
    final q = <String, String>{};
    query.forEach((k, v) {
      if (v != null) q[k] = '$v';
    });
    return base.replace(queryParameters: q);
  }

  Map<String, String> get _headers => {
        'Content-Type': 'application/json',
        'Accept': 'application/json',
        if (token != null) 'Authorization': 'Bearer $token',
      };

  Future<dynamic> get(String path, [Map<String, Object?>? query]) =>
      _send(() => _client.get(uri(path, query), headers: _headers));

  Future<dynamic> post(String path, [Object? body]) =>
      _send(() => _client.post(uri(path), headers: _headers, body: jsonEncode(body ?? const {})));

  Future<dynamic> put(String path, [Object? body]) =>
      _send(() => _client.put(uri(path), headers: _headers, body: jsonEncode(body ?? const {})));

  Future<dynamic> delete(String path) => _send(() => _client.delete(uri(path), headers: _headers));

  Future<dynamic> _send(Future<http.Response> Function() call) async {
    final http.Response r;
    try {
      r = await call().timeout(const Duration(seconds: 15));
    } on TimeoutException {
      throw ApiException('FixIt took too long to answer. Check your connection and try again.');
    } catch (_) {
      throw ApiException('Cannot reach FixIt. Check your internet connection.');
    }
    dynamic data;
    if (r.bodyBytes.isNotEmpty) {
      try {
        data = jsonDecode(utf8.decode(r.bodyBytes));
      } on FormatException {
        data = null;
      }
    }
    if (r.statusCode >= 400) {
      final msg = data is Map && data['error'] is String ? data['error'] as String : 'Something went wrong (${r.statusCode}).';
      throw ApiException(msg, r.statusCode);
    }
    return data;
  }
}

class ServerEvent {
  ServerEvent(this.name, this.data);
  final String name;
  final dynamic data;
}

/// Live updates from GET /api/stream (Server-Sent Events), reconnecting on its own.
class EventStream {
  EventStream(this._api);

  final Api _api;
  final _controller = StreamController<ServerEvent>.broadcast();
  http.Client? _client;
  StreamSubscription<String>? _sub;
  Timer? _retry;
  bool _running = false;

  Stream<ServerEvent> get events => _controller.stream;
  bool get running => _running;

  void start() {
    if (_running) return;
    _running = true;
    _connect();
  }

  void stop() {
    _running = false;
    _retry?.cancel();
    _closeConnection();
  }

  void _closeConnection() {
    _sub?.cancel();
    _sub = null;
    _client?.close();
    _client = null;
  }

  Future<void> _connect() async {
    if (!_running || _api.token == null) return;
    _closeConnection();
    final client = http.Client();
    _client = client;
    try {
      final req = http.Request('GET', _api.uri('/api/stream', {'token': _api.token}))
        ..headers['Accept'] = 'text/event-stream';
      final resp = await client.send(req);
      if (resp.statusCode != 200) {
        _scheduleRetry(resp.statusCode == 401 ? const Duration(seconds: 30) : const Duration(seconds: 3));
        return;
      }
      var event = 'message';
      final data = StringBuffer();
      _sub = resp.stream.transform(utf8.decoder).transform(const LineSplitter()).listen(
        (line) {
          if (line.isEmpty) {
            if (data.isNotEmpty) _emit(event, data.toString());
            event = 'message';
            data.clear();
          } else if (line.startsWith(':')) {
            // keep-alive comment
          } else if (line.startsWith('event:')) {
            event = line.substring(6).trim();
          } else if (line.startsWith('data:')) {
            if (data.isNotEmpty) data.write('\n');
            data.write(line.substring(5).trimLeft());
          }
        },
        onDone: () => _scheduleRetry(const Duration(seconds: 2)),
        onError: (Object _) => _scheduleRetry(const Duration(seconds: 3)),
        cancelOnError: true,
      );
    } catch (_) {
      _scheduleRetry(const Duration(seconds: 3));
    }
  }

  void _emit(String name, String raw) {
    try {
      _controller.add(ServerEvent(name, jsonDecode(raw)));
    } on FormatException {
      // ignore a malformed event
    }
  }

  void _scheduleRetry(Duration after) {
    _closeConnection();
    _retry?.cancel();
    if (_running) _retry = Timer(after, _connect);
  }
}
