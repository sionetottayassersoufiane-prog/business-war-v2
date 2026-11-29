import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:business_war/cloud.dart';
import 'package:business_war/economy.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Le client renouvelle la session et reçoit les événements', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    final join = Completer<Json>();
    WebSocket? linked;
    var renewals = 0;
    server.listen((request) async {
      if (request.uri.path == '/realtime/v1/websocket') {
        final socket = await WebSocketTransformer.upgrade(request);
        linked = socket;
        socket.listen((raw) {
          final message = object(jsonDecode(raw as String));
          if (message['event'] != 'phx_join') return;
          join.complete(message);
          socket.add(
            jsonEncode({
              'topic': message['topic'],
              'event': 'phx_reply',
              'payload': {'status': 'ok'},
              'ref': message['ref'],
            }),
          );
        });
        return;
      }
      final argument = object(
        jsonDecode(await utf8.decoder.bind(request).join()),
      );
      final reply = switch (request.uri.queryParameters['grant_type']) {
        'password' => {
          'access_token': 'initial',
          'refresh_token': 'renouvellement',
          'expires_in': 1,
        },
        'refresh_token' => {
          'access_token': 'actualise',
          'refresh_token': 'suivant',
          'expires_in': 3600,
          'count': ++renewals,
          'refresh': argument['refresh_token'],
        },
        _ => {
          'authorization': request.headers.value('authorization'),
          'parameters': argument['p'],
        },
      };
      request.response.headers.contentType = ContentType.json;
      request.response.write(jsonEncode(reply));
      await request.response.close();
    });

    final game = CloudGame(
      'http://127.0.0.1:${server.port}',
      'sb_publishable_fixture',
    );
    addTearDown(game.close);
    final signals = game.changes.take(2).toList();
    expect(
      await game.authenticate('demo@example.test', 'mot-de-passe-fictif'),
      isTrue,
    );
    final data = await game.load('simulation');
    expect(data['authorization'], 'Bearer actualise');
    expect(data['parameters'], {'room': 'simulation'});
    final subscribed = await join.future.timeout(const Duration(seconds: 8));
    final payload = object(subscribed['payload']);
    expect(payload['access_token'], 'actualise');
    expect(payload['config']['postgres_changes'][0]['table'], 'bw_events');
    linked!.add(
      jsonEncode({'event': 'postgres_changes', 'topic': subscribed['topic']}),
    );
    expect(await signals.timeout(const Duration(seconds: 8)), hasLength(2));
    expect(renewals, 1);
  });

  test('Une clé secrète est rejetée avant toute connexion', () {
    expect(
      () => CloudGame('https://exemple.supabase.co', 'sb_secret_fixture'),
      throwsA(isA<GameError>()),
    );
  });
}
