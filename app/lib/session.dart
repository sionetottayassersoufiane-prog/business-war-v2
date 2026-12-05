import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:web_socket_channel/web_socket_channel.dart';
import 'api.dart';

class Session extends ChangeNotifier {
  String baseUrl = kIsWeb ? Uri.base.origin : 'http://10.0.2.2:3000';
  String? token;
  String? firstAccessUsername;
  Map<String, dynamic>? user;
  bool ready = false;
  bool dark = true;
  final ValueNotifier<bool> connected = ValueNotifier<bool>(true);
  final ValueNotifier<int> tick = ValueNotifier<int>(0);
  WebSocketChannel? _ws;
  Timer? _retry;

  Api get api => Api(baseUrl, token);
  String get role => (user?['role'] ?? '') as String;
  bool get mustChange => user?['mustChange'] == true;
  bool get studentLink => kIsWeb && Uri.base.queryParameters['espace'] == 'etudiant';

  Future<void> init() async {
    final p = await SharedPreferences.getInstance();
    final savedUrl = p.getString('baseUrl');
    if (!studentLink) baseUrl = savedUrl ?? baseUrl;
    dark = p.getBool('dark') ?? true;
    token = p.getString('token');
    if (studentLink && savedUrl != null && savedUrl != baseUrl) {
      token = null;
      await p.remove('token');
      await p.remove('baseUrl');
    }
    if (kIsWeb && Uri.base.scheme == 'http' && const ['localhost', '127.0.0.1', '::1'].contains(Uri.base.host)) {
      try {
        final state = await Api(Uri.base.origin, null).get('/setup/first-access');
        if (state is Map && state['username'] is String) firstAccessUsername = state['username'] as String;
      } on ApiException {
        // Older servers and unavailable connections use the regular sign-in screen.
      }
    }
    if (firstAccessUsername == null && token != null) {
      try {
        final r = await api.get('/me');
        user = Map<String, dynamic>.from(r['user'] as Map);
        _connect();
      } on ApiException catch (e) {
        if (e.status == 401) {
          token = null;
          await p.remove('token');
        }
      }
    }
    ready = true;
    notifyListeners();
  }

  Future<void> toggleTheme() async {
    dark = !dark;
    final p = await SharedPreferences.getInstance();
    await p.setBool('dark', dark);
    notifyListeners();
  }

  Future<void> setBaseUrl(String url) async {
    if (studentLink) return;
    var u = url.trim();
    while (u.endsWith('/')) {
      u = u.substring(0, u.length - 1);
    }
    if (!u.startsWith('http')) u = 'http://$u';
    baseUrl = u;
    final p = await SharedPreferences.getInstance();
    await p.setString('baseUrl', u);
    notifyListeners();
  }

  Future<void> _authenticate(String path, Map<String, dynamic> body) async {
    final r = await Api(baseUrl, null).post(path, body);
    token = r['token'] as String;
    user = Map<String, dynamic>.from(r['user'] as Map);
    final p = await SharedPreferences.getInstance();
    await p.setString('token', token!);
    _connect();
    notifyListeners();
  }

  Future<void> login(String username, String password) =>
      _authenticate('/auth/login', {'username': username, 'password': password});

  Future<void> completeFirstAccess(String password) async {
    final origin = Uri.base.origin;
    final result = await Api(origin, null).post('/setup/first-access', {'password': password});
    await setBaseUrl(origin);
    firstAccessUsername = null;
    await setToken(result['token'] as String, Map<String, dynamic>.from(result['user'] as Map));
  }

  Future<void> setToken(String t, [Map<String, dynamic>? u]) async {
    token = t;
    if (u != null) {
      user = u;
      notifyListeners();
    }
    final p = await SharedPreferences.getInstance();
    await p.setString('token', t);
    _connect();
  }

  Future<void> logout() async {
    token = null;
    user = null;
    _disconnect();
    final p = await SharedPreferences.getInstance();
    await p.remove('token');
    notifyListeners();
  }

  void _connect() {
    _disconnect();
    final t = token;
    if (t == null) return;
    connected.value = true;
    try {
      final wsUrl = '${baseUrl.replaceFirst('http', 'ws')}/ws?token=$t';
      final ch = WebSocketChannel.connect(Uri.parse(wsUrl));
      _ws = ch;
      ch.stream.listen(
        (_) {
          connected.value = true;
          tick.value++;
        },
        onDone: _scheduleRetry,
        onError: (_) => _scheduleRetry(),
        cancelOnError: true,
      );
    } catch (_) {
      _scheduleRetry();
    }
  }

  void _scheduleRetry() {
    connected.value = false;
    _retry?.cancel();
    if (token == null) return;
    _retry = Timer(const Duration(seconds: 3), () {
      if (token != null) _connect();
    });
  }

  void _disconnect() {
    _retry?.cancel();
    final ch = _ws;
    _ws = null;
    ch?.sink.close();
  }
}
