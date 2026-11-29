import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:shared_preferences/shared_preferences.dart';

import 'cloud.dart';
import 'economy.dart';

class DemoGame implements Game {
  DemoGame(this.prefs) {
    final saved = prefs.getString('business-war-demo-v2');
    if (saved != null) {
      try {
        _rooms = rows(jsonDecode(saved));
      } catch (_) {
        _rooms = [_seed()];
      }
    }
  }

  final SharedPreferences prefs;
  final _changes = StreamController<void>.broadcast();
  final _random = Random.secure();
  List<Json> _rooms = [_seed()];
  String role = 'student';
  String _id() =>
      List.generate(12, (_) => _random.nextInt(16).toRadixString(16)).join();
  bool get _staff => role != 'student';

  static Json _seed() => {
    'id': 'demo',
    'title': 'Marché Énergie Solaire',
    'round': 1,
    'max_rounds': 6,
    'demand': 175,
    'start_cash': 200000,
    'finished': false,
    'team_id': 'helios',
    'history': [],
    'messages': [],
    'decisions': {},
    'teams': [
      {
        ..._team('helios', 'Hélios Énergie', 200000, 'HELIOS'),
        'member_count': 1,
      },
      _team('nova', 'Nova Solaire', 200000, 'NOVABW'),
      _team('sahel', 'Sahel Innovations', 200000, 'SAHELB'),
    ],
  };

  static Json _team(String id, String name, int cash, String code) => {
    'id': id,
    'name': name,
    'cash': cash,
    'stock': 0,
    'debt': 0,
    'equity': cash,
    'code': code,
    'member_count': 0,
  };

  Json _room(dynamic id) => _rooms.firstWhere(
    (r) => r['id'] == id,
    orElse: () => throw const GameError('Simulation introuvable.'),
  );

  Json _getTeam(Json room, dynamic id) =>
      (room['teams'] as List).cast<Json>().firstWhere(
        (t) => t['id'] == id,
        orElse: () => throw const GameError('Entreprise introuvable.'),
      );

  @override
  Stream<void> get changes => _changes.stream;

  @override
  Future<Json> load(String? room) async {
    final accessible = _rooms
        .where((r) => _staff || r['team_id'] != null)
        .toList();
    final r =
        accessible.where((r) => r['id'] == room).firstOrNull ??
        accessible.firstOrNull;
    final snapshot = <String, dynamic>{
      'profile': {
        'id': 'demo-user',
        'name': _staff ? 'Compte de démonstration' : 'Awa Traoré',
        'role': role,
      },
      'rooms': [
        for (final item in accessible)
          {
            for (final k in [
              'id',
              'title',
              'round',
              'max_rounds',
              'demand',
              'finished',
            ])
              k: item[k],
          },
      ],
      if (role == 'admin')
        'accounts': [
          {
            'id': 'demo-teacher',
            'name': 'Professeur de démonstration',
            'role': 'professor',
          },
          {
            'id': 'demo-student',
            'name': 'Étudiant de démonstration',
            'role': 'student',
          },
        ],
    };
    if (r == null) return snapshot;
    final teams = rows(r['teams'])
      ..sort((a, b) {
        final score = integer(b['equity']).compareTo(integer(a['equity']));
        return score == 0
            ? (a['id'] as String).compareTo(b['id'] as String)
            : score;
      });
    final teamId = _staff ? null : r['team_id'];
    for (final t in teams) {
      if (!_staff && teamId != t['id']) t.remove('code');
    }
    final decisions = object(r['decisions']);
    return {
      ...snapshot,
      'room': {
        for (final key in [
          'id',
          'title',
          'round',
          'max_rounds',
          'finished',
          'demand',
          'start_cash',
          'history',
        ])
          key: r[key],
        'team_id': teamId,
        'teams': teams,
        'decision': teamId == null ? null : decisions[teamId],
        'submitted': decisions.length,
        'messages': rows(r['messages'])
            .where(
              (m) => m['team_id'] == null || _staff || teamId == m['team_id'],
            )
            .toList(),
      },
    };
  }

  @override
  Future<dynamic> act(String name, Json args) async {
    final before = jsonEncode(_rooms);
    try {
      final result = _apply(name, args);
      if (!await prefs.setString('business-war-demo-v2', jsonEncode(_rooms))) {
        throw const GameError('Le stockage de cet appareil est indisponible.');
      }
      _changes.add(null);
      return result;
    } catch (_) {
      _rooms = rows(jsonDecode(before));
      rethrow;
    }
  }

  dynamic _apply(String name, Json args) {
    switch (name) {
      case 'create_room':
        _requireStaff();
        final id = _id();
        _rooms.add({
          'id': id,
          'title': _label(args['title'], 3, 80),
          'round': 1,
          'max_rounds': _number(args['max_rounds'], 1, 20),
          'demand': _number(args['demand'], 20, 4000),
          'start_cash': _number(args['start_cash'], 20000, 1000000),
          'finished': false,
          'team_id': null,
          'history': [],
          'messages': [],
          'decisions': {},
          'teams': [],
        });
        return id;
      case 'add_team':
        _requireStaff();
        final r = _room(args['room']);
        if (r['round'] != 1 || r['finished'] == true) {
          throw const GameError(
            'Les entreprises sont constituées avant la première clôture.',
          );
        }
        final label = _label(args['name'], 2, 50);
        final teams = r['teams'] as List;
        if (teams.length >= 16 ||
            teams.any(
              (t) => (t['name'] as String).toLowerCase() == label.toLowerCase(),
            )) {
          throw const GameError(
            'Nom déjà utilisé ou limite d’entreprises atteinte.',
          );
        }
        final id = _id();
        teams.add(
          _team(
            id,
            label,
            integer(r['start_cash']),
            _id().substring(0, 8).toUpperCase(),
          ),
        );
        return id;
      case 'join':
        if (_staff) {
          throw const GameError('Cette action est réservée aux étudiants.');
        }
        final code = (args['code'] as String? ?? '').trim().toUpperCase();
        final r = _rooms.firstWhere(
          (r) => rows(r['teams']).any((t) => t['code'] == code),
          orElse: () => throw const GameError('Code d’équipe invalide.'),
        );
        final t = rows(r['teams']).firstWhere((t) => t['code'] == code);
        if (r['team_id'] == t['id']) return r['id'];
        if (r['team_id'] != null || r['round'] != 1 || r['finished'] == true) {
          throw const GameError('L’inscription à cette équipe est fermée.');
        }
        r['team_id'] = t['id'];
        _getTeam(r, t['id'])['member_count'] = 1;
        return r['id'];
      case 'decision':
        final r = _room(args['room']);
        _verifyRound(r, args['round']);
        if (_staff || r['team_id'] == null) {
          throw const GameError('Équipe requise.');
        }
        final id = r['team_id'];
        final all = object(r['decisions']);
        final version = integer(all[id]?['version']);
        if (version != integer(args['version'])) {
          throw const GameError('La décision a changé. Rechargez la fiche.');
        }
        final d = {for (final key in decisionFields.keys) key: args[key]};
        validateDecision(d, _getTeam(r, id));
        all[id] = {...d, 'version': version + 1};
        r['decisions'] = all;
      case 'resolve':
        _requireStaff();
        final r = _room(args['room']);
        _verifyRound(r, args['round']);
        final teams = rows(r['teams']);
        if (teams.isEmpty) {
          throw const GameError('Créez au moins une entreprise.');
        }
        final decisions = object(
          r['decisions'],
        ).map((key, value) => MapEntry(key, object(value)));
        for (final row in simulate(teams, decisions, integer(r['demand']))) {
          final t = _getTeam(r, row['team_id']);
          for (final key in ['cash', 'stock', 'debt', 'equity']) {
            t[key] = row[key];
          }
          (r['history'] as List).add({...row, 'round': r['round']});
        }
        r['decisions'] = <String, dynamic>{};
        if (r['round'] == r['max_rounds']) {
          r['finished'] = true;
        } else {
          r['round'] = integer(r['round']) + 1;
        }
      case 'message':
        final r = _room(args['room']);
        final team = args['team'];
        if (!_staff &&
            (r['team_id'] == null || (team != null && team != r['team_id']))) {
          throw const GameError('Vous n’avez pas accès à ce canal.');
        }
        if (team != null) _getTeam(r, team);
        (r['messages'] as List).add({
          'body': _label(args['body'], 1, 1000),
          'team_id': team,
          'author': _staff ? 'Équipe pédagogique' : 'Awa Traoré',
          'created_at': DateTime.now().toUtc().toIso8601String(),
        });
      case 'set_role':
        throw const GameError(
          'La gestion des comptes est disponible dans un projet connecté.',
        );
      default:
        throw const GameError('Action inconnue.');
    }
  }

  void _requireStaff() {
    if (!_staff) throw const GameError('Action réservée au professeur.');
  }

  static void _verifyRound(Json room, dynamic expected) {
    if (room['finished'] == true || expected != room['round']) {
      throw const GameError(
        'Ce tour est déjà clôturé. Actualisez la simulation.',
      );
    }
  }

  static int _number(dynamic input, int min, int max) {
    if (input is! int || input < min || input > max) {
      throw GameError('Saisissez une valeur comprise entre $min et $max.');
    }
    return input;
  }

  static String _label(dynamic input, int min, int max) {
    final value = (input as String? ?? '').trim();
    if (value.length < min || value.length > max) {
      throw GameError('Le texte doit comporter de $min à $max caractères.');
    }
    return value;
  }

  @override
  void close() => unawaited(_changes.close());
}
