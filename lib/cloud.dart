import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:web_socket_channel/web_socket_channel.dart';

import 'economy.dart';

class GameError implements Exception {
  const GameError(this.message);
  final String message;
  @override
  String toString() => message;
}

abstract class Game {
  Stream<void> get changes;
  Future<Json> load(String? room);
  Future<dynamic> act(String name, Json args);
  void close();
}

class CloudGame implements Game {
  CloudGame(this.url, this.key) {
    final uri = Uri.tryParse(url);
    if (uri == null ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment ||
        !((uri.scheme == 'https' && uri.host.endsWith('.supabase.co')) ||
            (uri.scheme == 'http' &&
                ['localhost', '127.0.0.1'].contains(uri.host))) ||
        (uri.path.isNotEmpty && uri.path != '/')) {
      throw const GameError('Saisissez l’URL HTTPS du projet Supabase.');
    }
    if (!key.startsWith('sb_publishable_')) {
      try {
        final claims = object(
          jsonDecode(
            utf8.decode(
              base64Url.decode(base64Url.normalize(key.split('.')[1])),
            ),
          ),
        );
        if (claims['role'] != 'anon') throw const FormatException();
      } catch (_) {
        throw const GameError('La clé doit être de type publishable ou anon.');
      }
    }
  }

  final String url;
  final String key;
  final _client = http.Client();
  final _changes = StreamController<void>.broadcast();
  String? _access;
  String? _refresh;
  DateTime? _expiry;
  Future<void>? _refreshInFlight;
  WebSocketChannel? _channel;
  Timer? _heartbeat;
  Timer? _reconnect;
  int _ref = 0;
  bool _closed = false;
  bool _joined = false;
  int _beats = 0;

  @override
  Stream<void> get changes => _changes.stream;

  Future<bool> authenticate(
    String email,
    String password, {
    String? registrationName,
  }) async {
    final response = object(
      await _post(
        registrationName == null
            ? '/auth/v1/token?grant_type=password'
            : '/auth/v1/signup',
        {
          'email': email,
          'password': password,
          if (registrationName != null)
            'data': {'display_name': registrationName},
        },
      ),
    );
    if (response['access_token'] == null) return false;
    _saveSession(response);
    _connect();
    return true;
  }

  Future<dynamic> _post(String path, Json body, {String? access}) async {
    final root = url.endsWith('/') ? url.substring(0, url.length - 1) : url;
    late http.Response response;
    try {
      response = await _client
          .post(
            Uri.parse('$root$path'),
            headers: {
              'apikey': key,
              'Content-Type': 'application/json',
              if (access != null) 'Authorization': 'Bearer $access',
            },
            body: jsonEncode(body),
          )
          .timeout(const Duration(seconds: 18));
    } catch (_) {
      throw const GameError(
        'Serveur injoignable. Vérifiez la connexion et réessayez.',
      );
    }
    dynamic data;
    try {
      data = jsonDecode(response.body);
    } catch (_) {
      data = null;
    }
    if (response.statusCode >= 400) {
      final error = data is Map ? data : const {};
      final code = error['error_code'] ?? error['code'];
      final message = error['message'] ?? error['msg'];
      if (path.startsWith('/auth/')) {
        throw GameError(switch (code) {
          'invalid_credentials' => 'Adresse ou mot de passe incorrect.',
          'email_not_confirmed' =>
            'Confirmez votre adresse avant de vous connecter.',
          'over_email_send_rate_limit' ||
          'over_request_rate_limit' => 'Trop de demandes. Réessayez plus tard.',
          'user_already_exists' => 'Un compte existe déjà pour cette adresse.',
          'weak_password' => 'Choisissez un mot de passe plus robuste.',
          'refresh_token_not_found' ||
          'refresh_token_already_used' => 'Session expirée. Reconnectez-vous.',
          _ => 'Authentification refusée. Vérifiez les informations saisies.',
        });
      }
      throw GameError(
        code == 'P0001' && message is String
            ? message
            : 'Opération refusée par le serveur (HTTP ${response.statusCode}).',
      );
    }
    return data;
  }

  void _saveSession(Json response) {
    _access = response['access_token'] as String;
    _refresh = response['refresh_token'] as String;
    _expiry = DateTime.now().add(
      Duration(seconds: integer(response['expires_in'])),
    );
  }

  Future<void> _refreshSession() async {
    _saveSession(
      object(
        await _post('/auth/v1/token?grant_type=refresh_token', {
          'refresh_token': _refresh,
        }),
      ),
    );
    if (_joined) {
      _send('realtime:business-war', 'access_token', {'access_token': _access});
    }
  }

  Future<void> _ensureSession() async {
    if (_access == null) throw const GameError('Connectez-vous.');
    if (_expiry!.isAfter(DateTime.now().add(const Duration(seconds: 45)))) {
      return;
    }
    final pending = _refreshInFlight ??= _refreshSession();
    try {
      await pending;
    } finally {
      if (identical(_refreshInFlight, pending)) _refreshInFlight = null;
    }
  }

  @override
  Future<Json> load(String? room) async =>
      object(await act('dashboard', {'room': room}));

  @override
  Future<dynamic> act(String name, Json args) async {
    await _ensureSession();
    return _post('/rest/v1/rpc/bw_$name', {'p': args}, access: _access);
  }

  void _send(String topic, String event, Json payload) {
    _channel?.sink.add(
      jsonEncode({
        'topic': topic,
        'event': event,
        'payload': payload,
        'ref': '${++_ref}',
      }),
    );
  }

  void _connect() async {
    if (_closed) return;
    const topic = 'realtime:business-war';
    WebSocketChannel? socket;
    try {
      await _ensureSession();
      if (_closed) return;
      final endpoint = Uri.parse(url).replace(
        scheme: url.startsWith('https:') ? 'wss' : 'ws',
        path: '/realtime/v1/websocket',
        queryParameters: {'apikey': key, 'vsn': '1.0.0'},
      );
      final opened = WebSocketChannel.connect(endpoint);
      socket = opened;
      _channel = opened;
      await opened.ready.timeout(const Duration(seconds: 12));
      if (_closed || !identical(opened, _channel)) {
        await opened.sink.close();
        return;
      }
      opened.stream.listen(
        (packet) {
          if (!identical(opened, _channel) || _closed) return;
          try {
            final event = object(jsonDecode(packet as String));
            switch (event['event']) {
              case 'postgres_changes':
                _changes.add(null);
              case 'phx_reply':
                final payload = object(event['payload']);
                if (event['topic'] == 'phoenix') {
                  _beats = 0;
                } else if (!_joined && payload['status'] == 'ok') {
                  _joined = true;
                  _changes.add(null);
                } else if (payload['status'] == 'error') {
                  _retry(opened);
                }
              case 'phx_error' || 'phx_close':
                _retry(opened);
            }
          } catch (_) {
            _retry(opened);
          }
        },
        onError: (Object _) => _retry(opened),
        onDone: () => _retry(opened),
        cancelOnError: true,
      );
      _send(topic, 'phx_join', {
        'access_token': _access,
        'config': {
          'broadcast': {'self': false, 'ack': false},
          'presence': {'key': ''},
          'postgres_changes': [
            {'event': 'INSERT', 'schema': 'public', 'table': 'bw_events'},
          ],
        },
      });
      _beats = 0;
      _heartbeat = Timer.periodic(const Duration(seconds: 25), (_) async {
        if (!identical(opened, _channel)) return;
        try {
          if (!_joined || ++_beats >= 3) {
            _retry(opened);
          } else {
            await _ensureSession();
            if (identical(opened, _channel)) _send('phoenix', 'heartbeat', {});
          }
        } catch (_) {
          _retry(opened);
        }
      });
    } catch (_) {
      _retry(socket);
    }
  }

  void _retry(WebSocketChannel? socket) {
    if (_closed || !identical(socket, _channel)) return;
    _channel = null;
    _joined = false;
    _heartbeat?.cancel();
    unawaited(socket?.sink.close() ?? Future<void>.value());
    _reconnect?.cancel();
    _reconnect = Timer(const Duration(seconds: 6), _connect);
  }

  @override
  void close() {
    _closed = true;
    _heartbeat?.cancel();
    _reconnect?.cancel();
    _client.close();
    unawaited(_channel?.sink.close() ?? Future<void>.value());
    unawaited(_changes.close());
  }
}
