import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'appearance.dart';
import 'cloud.dart';
import 'demo.dart';
import 'economy.dart';
import 'views.dart';

enum Section {
  overview('Tableau de bord', Icons.dashboard_outlined),
  decisions('Décisions', Icons.tune_rounded),
  teams('Entreprises', Icons.apartment_rounded),
  ranking('Classement', Icons.emoji_events_outlined),
  messages('Messagerie', Icons.forum_outlined),
  accounts('Comptes et rôles', Icons.admin_panel_settings_outlined);

  const Section(this.label, this.icon);
  final String label;
  final IconData icon;
}

class Dashboard extends StatefulWidget {
  const Dashboard({super.key, required this.game, required this.onExit});
  final Game game;
  final VoidCallback onExit;

  @override
  State<Dashboard> createState() => _DashboardState();
}

class _DashboardState extends State<Dashboard> with WidgetsBindingObserver {
  Json? _snapshot;
  String? _roomId;
  String? _error;
  Section _section = Section.overview;
  bool _busy = false;
  int _revision = 0;
  Timer? _poll;
  Timer? _debounce;
  late final StreamSubscription<void> _updates;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _updates = widget.game.changes.listen((_) {
      _debounce?.cancel();
      _debounce = Timer(const Duration(milliseconds: 350), _reload);
    });
    if (widget.game is CloudGame) {
      _poll = Timer.periodic(const Duration(seconds: 40), (_) => _reload());
    }
    _reload();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_updates.cancel());
    _poll?.cancel();
    _debounce?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _reload();
  }

  Future<void> _reload() async {
    final revision = ++_revision;
    try {
      final snapshot = await widget.game.load(_roomId);
      if (!mounted || revision != _revision) return;
      setState(() {
        _snapshot = snapshot;
        _error = null;
        if (snapshot['room'] case final Map room) {
          _roomId = room['id'] as String;
        }
      });
    } catch (error) {
      if (mounted && revision == _revision) {
        setState(() {
          _error = '$error';
        });
      }
    }
  }

  void _notify(String message) => ScaffoldMessenger.of(
    context,
  ).showSnackBar(SnackBar(content: Text(message)));

  Future<bool> _action(
    String name,
    Json payload,
    String confirmation, {
    bool switchRoom = false,
  }) async {
    if (_busy) return false;
    setState(() {
      _busy = true;
    });
    try {
      final result = await widget.game.act(name, payload);
      if (!mounted) return false;
      if (switchRoom) {
        _roomId = result as String;
        _section = Section.overview;
      }
      await _reload();
      if (!mounted) return false;
      _notify(confirmation);
      return true;
    } catch (error) {
      if (mounted) _notify('$error');
      return false;
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
        });
      }
    }
  }

  Future<void> _create() async {
    final values = await showFields(context, 'Créer une simulation', const [
      Entry('title', 'Nom de la simulation', min: 3, max: 80),
      Entry(
        'max_rounds',
        'Nombre de tours',
        start: '6',
        min: 1,
        max: 20,
        numeric: true,
      ),
      Entry(
        'demand',
        'Demande par tour (unités)',
        start: '175',
        min: 20,
        max: 4000,
        numeric: true,
      ),
      Entry(
        'start_cash',
        'Trésorerie initiale (FCFA)',
        start: '200000',
        min: 20000,
        max: 1000000,
        numeric: true,
      ),
    ], confirm: 'Créer la simulation');
    if (values != null && mounted) {
      await _action(
        'create_room',
        values,
        'Simulation créée.',
        switchRoom: true,
      );
    }
  }

  Future<void> _join() async {
    final values = await showFields(context, 'Rejoindre une équipe', const [
      Entry('code', 'Code donné par le professeur', min: 4, max: 40),
    ], confirm: 'Rejoindre');
    if (values != null && mounted) {
      await _action('join', values, 'Équipe rejointe.', switchRoom: true);
    }
  }

  Future<void> _add(Json room) async {
    final values = await showFields(context, 'Ajouter une entreprise', const [
      Entry('name', 'Nom de l’entreprise', min: 2, max: 50),
    ], confirm: 'Ajouter');
    if (values != null && mounted) {
      await _action('add_team', {
        ...values,
        'room': room['id'],
      }, 'Entreprise créée.');
    }
  }

  Future<void> _decide(Json room, Json team) async {
    final current = room['decision'] as Map?;
    final defaults = integer(team['cash']) >= 62800
        ? defaultDecision()
        : {...defaultDecision(), 'production': 0, 'marketing': 0, 'quality': 0};
    final values = await showFields(
      context,
      'Décider pour le tour ${room['round']}',
      [
        for (final field in decisionFields.entries)
          Entry(
            field.key,
            field.value.$1,
            min: field.value.$2,
            max: field.value.$3,
            start: '${current?[field.key] ?? defaults[field.key]}',
            numeric: true,
            hint: field.value.$5,
          ),
      ],
      confirm: 'Enregistrer la décision',
      validate: (value) => validateDecision(value, team),
    );
    if (values != null && mounted) {
      await _action('decision', {
        ...values,
        'room': room['id'],
        'round': room['round'],
        'version': integer(current?['version']),
      }, 'Décision partagée avec votre équipe.');
    }
  }

  Future<void> _resolve(Json room) async {
    final approved = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Clôturer le tour ${room['round']} ?'),
        content: Text(
          '${room['submitted']} décision(s) sur ${rows(room['teams']).length}. '
          'Le programme par défaut s’applique aux équipes sans décision. La clôture calcule et publie les résultats.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Clôturer le tour'),
          ),
        ],
      ),
    );
    if (approved == true && mounted) {
      await _action('resolve', {
        'room': room['id'],
        'round': room['round'],
      }, 'Résultats du tour publiés.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final data = _snapshot;
    if (data == null) {
      return Scaffold(
        body: Center(
          child: _error == null
              ? const CircularProgressIndicator()
              : Panel(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(_error!, textAlign: TextAlign.center),
                      TextButton(
                        onPressed: _reload,
                        child: const Text('Réessayer'),
                      ),
                      TextButton(
                        onPressed: widget.onExit,
                        child: const Text('Quitter'),
                      ),
                    ],
                  ),
                ),
        ),
      );
    }
    final profile = object(data['profile']);
    final role = profile['role'];
    final staff = role != 'student';
    final demo = widget.game is DemoGame;
    final sections = [
      Section.overview,
      if (!staff) Section.decisions,
      Section.teams,
      Section.ranking,
      Section.messages,
      if (role == 'admin') Section.accounts,
    ];
    final selected = sections.contains(_section) ? _section : Section.overview;
    final room = data['room'] == null ? null : object(data['room']);
    final teams = rows(room?['teams']);
    final own = teams.where((t) => t['id'] == room?['team_id']).firstOrNull;
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 1050;
        final sidebar = _sidebar(profile, selected, sections, demo);
        return Scaffold(
          drawer: wide ? null : Drawer(backgroundColor: nav, child: sidebar),
          body: Row(
            children: [
              if (wide) SizedBox(width: 242, child: sidebar),
              Expanded(
                child: SafeArea(
                  child: Column(
                    children: [
                      _header(profile, data, room, wide, demo),
                      if (_busy) const LinearProgressIndicator(minHeight: 2),
                      if (_error != null)
                        MaterialBanner(
                          content: Text(_error!),
                          actions: [
                            TextButton(
                              onPressed: _reload,
                              child: const Text('Actualiser'),
                            ),
                          ],
                        ),
                      Expanded(
                        child: Align(
                          alignment: Alignment.topCenter,
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 1320),
                            child: SingleChildScrollView(
                              key: PageStorageKey('${room?['id']}-$selected'),
                              padding: EdgeInsets.fromLTRB(
                                wide ? 30 : 15,
                                24,
                                wide ? 30 : 15,
                                35,
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  if (selected == Section.accounts)
                                    AccountsView(
                                      key: ValueKey(profile['id']),
                                      game: widget.game,
                                      demo: demo,
                                      demoAccounts: rows(data['accounts']),
                                      onSetRole: (account, role) => _action(
                                        'set_role',
                                        {'account': account, 'role': role},
                                        'Rôle mis à jour.',
                                      ),
                                    )
                                  else if (room == null)
                                    Panel(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            'Vos simulations',
                                            style: Theme.of(
                                              context,
                                            ).textTheme.titleLarge,
                                          ),
                                          const SizedBox(height: 10),
                                          Text(
                                            staff
                                                ? 'Créez une simulation puis ajoutez les entreprises participantes.'
                                                : 'Demandez un code d’équipe à votre professeur.',
                                            style: const TextStyle(
                                              color: muted,
                                            ),
                                          ),
                                          const SizedBox(height: 17),
                                          FilledButton.icon(
                                            onPressed: _busy
                                                ? null
                                                : staff
                                                ? _create
                                                : _join,
                                            icon: Icon(
                                              staff
                                                  ? Icons.add
                                                  : Icons.group_add_outlined,
                                            ),
                                            label: Text(
                                              staff
                                                  ? 'Créer une simulation'
                                                  : 'Rejoindre une équipe',
                                            ),
                                          ),
                                        ],
                                      ),
                                    )
                                  else
                                    switch (selected) {
                                      Section.overview => OverviewView(
                                        room: room,
                                        own: own,
                                        staff: staff,
                                        onPrimary: _busy
                                            ? null
                                            : staff
                                            ? () => (teams.isEmpty
                                                  ? _add(room)
                                                  : _resolve(room))
                                            : own == null
                                            ? _join
                                            : () => _decide(room, own),
                                        onRanking: () => setState(() {
                                          _section = Section.ranking;
                                        }),
                                      ),
                                      Section.decisions => DecisionsView(
                                        room: room,
                                        onEdit: _busy || own == null
                                            ? null
                                            : () => _decide(room, own),
                                      ),
                                      Section.teams => TeamsView(
                                        room: room,
                                        staff: staff,
                                        onAdd: _busy ? null : () => _add(room),
                                        onCopy: (code) async {
                                          await Clipboard.setData(
                                            ClipboardData(text: code),
                                          );
                                          if (mounted) _notify('Code copié.');
                                        },
                                      ),
                                      Section.ranking => RankingView(
                                        room: room,
                                      ),
                                      Section.messages => MessagesView(
                                        key: ValueKey(room['id']),
                                        room: room,
                                        staff: staff,
                                        busy: _busy,
                                        send: (team, message) =>
                                            _action('message', {
                                              'room': room['id'],
                                              'team': team,
                                              'body': message,
                                            }, 'Message envoyé.'),
                                      ),
                                      _ => const SizedBox(),
                                    },
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _header(Json profile, Json data, Json? room, bool wide, bool demo) {
    final rooms = rows(data['rooms']);
    final staff = profile['role'] != 'student';
    return Container(
      color: Colors.white,
      padding: EdgeInsets.fromLTRB(wide ? 30 : 9, 7, wide ? 30 : 8, 7),
      child: Row(
        children: [
          if (!wide)
            Builder(
              builder: (context) => IconButton(
                tooltip: 'Ouvrir le menu',
                icon: const Icon(Icons.menu),
                onPressed: () => Scaffold.of(context).openDrawer(),
              ),
            ),
          Expanded(
            child: rooms.isEmpty
                ? const Text(
                    'Mes simulations',
                    style: TextStyle(fontWeight: FontWeight.w800),
                  )
                : DropdownButtonHideUnderline(
                    child: DropdownButton<String>(
                      value: room?['id'] as String?,
                      isExpanded: true,
                      icon: const Icon(Icons.expand_more_rounded),
                      hint: const Text('Choisir une simulation'),
                      items: [
                        for (final entry in rooms)
                          DropdownMenuItem(
                            value: entry['id'] as String,
                            child: Text(
                              '${entry['title']}',
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                      ],
                      onChanged: _busy
                          ? null
                          : (id) {
                              setState(() {
                                _roomId = id;
                                _section = Section.overview;
                              });
                              _reload();
                            },
                    ),
                  ),
          ),
          const SizedBox(width: 9),
          if (wide) ...[
            Icon(
              demo ? Icons.science_outlined : Icons.cloud_outlined,
              size: 18,
              color: teal,
            ),
            const SizedBox(width: 6),
            Text(
              demo ? 'Démo locale' : 'Mode connecté',
              style: const TextStyle(color: muted),
            ),
            const SizedBox(width: 16),
            OutlinedButton.icon(
              onPressed: _busy
                  ? null
                  : staff
                  ? _create
                  : _join,
              icon: Icon(
                staff ? Icons.add : Icons.group_add_outlined,
                size: 18,
              ),
              label: Text(
                staff ? 'Nouvelle simulation' : 'Rejoindre une équipe',
              ),
            ),
          ] else
            IconButton(
              onPressed: _busy
                  ? null
                  : staff
                  ? _create
                  : _join,
              tooltip: staff ? 'Nouvelle simulation' : 'Rejoindre une équipe',
              icon: Icon(staff ? Icons.add : Icons.group_add_outlined),
            ),
          IconButton(
            onPressed: _reload,
            tooltip: 'Actualiser',
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
    );
  }

  Widget _sidebar(
    Json profile,
    Section selected,
    List<Section> sections,
    bool demo,
  ) {
    return Material(
      color: nav,
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 20, 14, 13),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 6),
                child: Brand(dark: true),
              ),
              const SizedBox(height: 25),
              Expanded(
                child: ListView(
                  padding: EdgeInsets.zero,
                  children: [
                    for (final item in sections)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 4),
                        child: Builder(
                          builder: (context) => ListTile(
                            visualDensity: VisualDensity.standard,
                            dense: false,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(11),
                            ),
                            selected: selected == item,
                            selectedTileColor: const Color(0xff24505a),
                            selectedColor: mint,
                            textColor: const Color(0xffcae0e5),
                            iconColor: const Color(0xffa9cbd2),
                            leading: Icon(item.icon, size: 21),
                            minLeadingWidth: 19,
                            title: Text(
                              item.label,
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                                fontSize: 14,
                              ),
                            ),
                            onTap: () {
                              setState(() {
                                _section = item;
                              });
                              final scaffold = Scaffold.maybeOf(context);
                              if (scaffold?.isDrawerOpen == true) {
                                scaffold!.closeDrawer();
                              }
                            },
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              if (demo)
                PopupMenuButton<String>(
                  tooltip: 'Changer de rôle en démonstration',
                  onSelected: (role) {
                    (widget.game as DemoGame).role = role;
                    setState(() {
                      _section = Section.overview;
                    });
                    _reload();
                  },
                  itemBuilder: (context) => [
                    for (final role in ['student', 'professor', 'admin'])
                      PopupMenuItem(value: role, child: Text(roleName(role))),
                  ],
                  child: const Padding(
                    padding: EdgeInsets.symmetric(vertical: 12, horizontal: 8),
                    child: Row(
                      children: [
                        Icon(Icons.swap_horiz, color: mint, size: 20),
                        SizedBox(width: 9),
                        Flexible(
                          child: Text(
                            'Changer de rôle · démo',
                            style: TextStyle(color: mint),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              const Divider(color: Color(0xff3c5d66), height: 12),
              ListTile(
                contentPadding: const EdgeInsets.only(left: 4),
                leading: CircleAvatar(
                  backgroundColor: mint,
                  child: Text(
                    initials('${profile['name']}'),
                    style: const TextStyle(
                      color: nav,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                title: Text(
                  '${profile['name']}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                  ),
                ),
                subtitle: Text(
                  roleName(profile['role']),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Color(0xffb8d1d6),
                    fontSize: 12,
                  ),
                ),
                trailing: IconButton(
                  onPressed: widget.onExit,
                  tooltip: 'Quitter la session',
                  icon: const Icon(Icons.logout, color: Colors.white, size: 19),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
