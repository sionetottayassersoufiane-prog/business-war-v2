import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'appearance.dart';
import 'cloud.dart';
import 'economy.dart';

class OverviewView extends StatelessWidget {
  const OverviewView({
    super.key,
    required this.room,
    required this.own,
    required this.staff,
    required this.onPrimary,
    required this.onRanking,
  });
  final Json room;
  final Json? own;
  final bool staff;
  final VoidCallback? onPrimary;
  final VoidCallback onRanking;

  @override
  Widget build(BuildContext context) {
    final teams = rows(room['teams']);
    final reports = rows(room['history']);
    final focus = own ?? teams.firstOrNull;
    final last = reports.fold<int>(
      0,
      (n, r) => integer(r['round']) > n ? integer(r['round']) : n,
    );
    final current = reports
        .where((r) => r['round'] == last && r['team_id'] == focus?['id'])
        .firstOrNull;
    final finished = room['finished'] == true;
    final progress =
        (integer(room['round']) - (finished ? 0 : 1)) /
        integer(room['max_rounds']);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Heading(
          'Tableau de bord',
          'Suivez le marché et les résultats de votre simulation.',
        ),
        const SizedBox(height: 17),
        ClipRRect(
          borderRadius: BorderRadius.circular(18),
          child: ColoredBox(
            color: heroColor,
            child: LayoutBuilder(
              builder: (context, box) => Stack(
                children: [
                  Positioned.fill(
                    left: box.maxWidth * 0.59,
                    child: const CustomPaint(painter: MarketGrid()),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(25, 23, 25, 25),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Icon(Icons.circle, size: 8, color: mint),
                            const SizedBox(width: 7),
                            Flexible(
                              child: Text(
                                finished
                                    ? 'Simulation terminée'
                                    : 'Tour ${room['round']} sur ${room['max_rounds']} · ouvert',
                                style: const TextStyle(
                                  color: mint,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        ConstrainedBox(
                          constraints: BoxConstraints(
                            maxWidth: box.maxWidth * .79,
                          ),
                          child: Text(
                            '${room['title']}',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: box.maxWidth < 475 ? 26 : 34,
                              height: 1.08,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -.8,
                            ),
                          ),
                        ),
                        const SizedBox(height: 9),
                        SizedBox(
                          width: 160,
                          child: LinearProgressIndicator(
                            value: progress,
                            minHeight: 4,
                            color: mint,
                            backgroundColor: const Color(0xff42646e),
                            semanticsLabel: 'Tours clôturés',
                          ),
                        ),
                        const SizedBox(height: 17),
                        if (!finished)
                          FilledButton.icon(
                            onPressed: onPrimary,
                            style: FilledButton.styleFrom(
                              backgroundColor: mint,
                              foregroundColor: nav,
                            ),
                            icon: Icon(
                              staff
                                  ? (teams.isEmpty
                                        ? Icons.add
                                        : Icons.lock_outline)
                                  : Icons.tune,
                              size: 18,
                            ),
                            label: Text(
                              staff
                                  ? (teams.isEmpty
                                        ? 'Ajouter une entreprise'
                                        : 'Clôturer le tour')
                                  : own == null
                                  ? 'Rejoindre une équipe'
                                  : room['decision'] == null
                                  ? 'Saisir ma décision'
                                  : 'Modifier ma décision',
                            ),
                          )
                        else
                          const Text(
                            'Le classement final est disponible.',
                            style: TextStyle(color: Colors.white),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 17),
        LayoutBuilder(
          builder: (context, box) {
            final count = box.maxWidth >= 730 ? 4 : 2;
            final width = (box.maxWidth - (count - 1) * 11) / count;
            return Wrap(
              spacing: 11,
              runSpacing: 11,
              children: [
                _metric(
                  width,
                  Icons.query_stats,
                  'Demande',
                  '${formatNumber(integer(room['demand']))} unités',
                  'Par tour',
                ),
                _metric(
                  width,
                  Icons.apartment,
                  'Entreprises',
                  '${teams.length}',
                  staff && !finished
                      ? '${room['submitted']} décision(s) reçue(s)'
                      : 'Sur ce marché',
                ),
                _metric(
                  width,
                  Icons.account_balance_wallet_outlined,
                  'Trésorerie',
                  focus == null ? '—' : fcfa(integer(focus['cash'])),
                  '${focus?['name'] ?? 'Entreprise à créer'}',
                ),
                _metric(
                  width,
                  Icons.insights,
                  'Résultat net',
                  current == null ? '—' : fcfa(integer(current['profit'])),
                  current == null ? 'Premier tour en cours' : 'Tour $last',
                ),
              ],
            );
          },
        ),
        const SizedBox(height: 17),
        LayoutBuilder(
          builder: (context, box) {
            final market = _Evolution(room: room, team: focus);
            final ranking = Panel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Heading(
                    'Classement',
                    'Capitaux propres',
                    compact: true,
                  ),
                  const SizedBox(height: 12),
                  _ScoreList(teams: teams.take(4).toList(), own: own?['id']),
                  const SizedBox(height: 7),
                  TextButton.icon(
                    onPressed: onRanking,
                    icon: const Icon(Icons.emoji_events_outlined, size: 18),
                    label: const Text('Classement complet'),
                  ),
                ],
              ),
            );
            if (box.maxWidth < 740) {
              return Column(
                children: [market, const SizedBox(height: 13), ranking],
              );
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(flex: 11, child: market),
                const SizedBox(width: 14),
                Expanded(flex: 9, child: ranking),
              ],
            );
          },
        ),
      ],
    );
  }

  Widget _metric(
    double width,
    IconData icon,
    String title,
    String value,
    String context,
  ) => SizedBox(
    width: width,
    child: Panel(
      padding: const EdgeInsets.all(13),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: teal),
          const SizedBox(height: 8),
          Text(
            title,
            style: const TextStyle(
              color: muted,
              fontWeight: FontWeight.w600,
              fontSize: 13,
            ),
          ),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: const TextStyle(
                fontSize: 22,
                letterSpacing: -.5,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            context,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: muted, fontSize: 12),
          ),
        ],
      ),
    ),
  );
}

class Heading extends StatelessWidget {
  const Heading(
    this.title,
    this.description, {
    super.key,
    this.compact = false,
  });
  final String title;
  final String description;
  final bool compact;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    children: [
      Semantics(
        header: true,
        child: Text(
          title,
          style: TextStyle(
            fontSize: compact ? 20 : 28,
            fontWeight: FontWeight.w800,
            letterSpacing: -.65,
            color: ink,
          ),
        ),
      ),
      const SizedBox(height: 4),
      Text(description, style: const TextStyle(color: muted, height: 1.35)),
    ],
  );
}

class _Evolution extends StatelessWidget {
  const _Evolution({required this.room, required this.team});
  final Json room;
  final Json? team;

  @override
  Widget build(BuildContext context) {
    final values =
        rows(room['history']).where((r) => r['team_id'] == team?['id']).toList()
          ..sort((a, b) => integer(a['round']).compareTo(integer(b['round'])));
    final series = [
      integer(room['start_cash']),
      for (final r in values) integer(r['equity']),
    ];
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Heading(
            'Évolution des capitaux',
            '${team?['name'] ?? 'Capital de départ'}',
            compact: true,
          ),
          const SizedBox(height: 17),
          Semantics(
            label:
                'Capitaux propres depuis l’ouverture : ${series.map(fcfa).join(', ')}',
            child: SizedBox(
              width: double.infinity,
              height: 105,
              child: CustomPaint(painter: _Series(series)),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              const Text(
                'Ouverture',
                style: TextStyle(color: muted, fontSize: 12),
              ),
              const Spacer(),
              if (values.isNotEmpty)
                Text(
                  'Tour ${values.last['round']}',
                  style: const TextStyle(color: muted, fontSize: 12),
                )
              else
                Text(
                  fcfa(series.first),
                  style: const TextStyle(
                    color: teal,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Series extends CustomPainter {
  const _Series(this.values);
  final List<int> values;
  @override
  void paint(Canvas canvas, Size size) {
    final grid = Paint()..color = lightStroke;
    for (var i = 0; i <= 4; i++) {
      final y = 8 + (size.height - 16) * i / 4;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), grid);
    }
    final low = values.reduce((a, b) => a < b ? a : b);
    final high = values.reduce((a, b) => a > b ? a : b);
    final points = <Offset>[
      for (var i = 0; i < values.length; i++)
        Offset(
          values.length == 1
              ? 8
              : 8 + (size.width - 16) * i / (values.length - 1),
          high == low
              ? size.height / 2
              : 9 + (size.height - 18) * (high - values[i]) / (high - low),
        ),
    ];
    final solid = Paint()..color = teal;
    if (points.length == 1) {
      canvas.drawCircle(points.first, 4, solid);
      return;
    }
    final path = Path()..moveTo(points.first.dx, points.first.dy);
    for (final p in points.skip(1)) {
      path.lineTo(p.dx, p.dy);
    }
    final fill = Path.from(path)
      ..lineTo(points.last.dx, size.height)
      ..lineTo(points.first.dx, size.height)
      ..close();
    canvas.drawPath(
      fill,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xffc8f0e4), Color(0x00c8f0e4)],
        ).createShader(Offset.zero & size),
    );
    canvas.drawPath(
      path,
      Paint()
        ..color = teal
        ..strokeWidth = 2.4
        ..style = PaintingStyle.stroke,
    );
    for (final p in points) {
      canvas.drawCircle(p, 3.2, solid);
    }
  }

  @override
  bool shouldRepaint(_Series oldDelegate) =>
      !identical(oldDelegate.values, values);
}

class _ScoreList extends StatelessWidget {
  const _ScoreList({required this.teams, required this.own});
  final List<Json> teams;
  final dynamic own;

  @override
  Widget build(BuildContext context) {
    if (teams.isEmpty) return const Text('Aucune entreprise inscrite.');
    return Column(
      children: [
        for (final (index, t) in teams.indexed)
          DecoratedBox(
            decoration: const BoxDecoration(
              border: Border(bottom: BorderSide(color: lightStroke)),
            ),
            child: ListTile(
              dense: true,
              minLeadingWidth: 27,
              contentPadding: EdgeInsets.zero,
              leading: CircleAvatar(
                radius: 14,
                backgroundColor: t['id'] == own
                    ? const Color(0xffd2f4e7)
                    : background,
                child: Text(
                  '${index + 1}',
                  style: const TextStyle(
                    color: teal,
                    fontWeight: FontWeight.w700,
                    fontSize: 12,
                  ),
                ),
              ),
              title: Text(
                '${t['name']}',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 14,
                ),
              ),
              trailing: Text(
                fcfa(integer(t['equity'])),
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ),
      ],
    );
  }
}

class DecisionsView extends StatelessWidget {
  const DecisionsView({super.key, required this.room, required this.onEdit});
  final Json room;
  final VoidCallback? onEdit;
  @override
  Widget build(BuildContext context) {
    final decision = room['decision'] as Map?;
    final finished = room['finished'] == true;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Heading(
          'Décisions',
          'Tour ${room['round']} · une fiche commune à votre équipe.',
        ),
        const SizedBox(height: 16),
        Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                finished
                    ? 'Simulation terminée'
                    : decision == null
                    ? 'Décision à saisir'
                    : 'Décision enregistrée · version ${decision['version']}',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 9),
              if (!finished && decision == null)
                const Text(
                  'Une stratégie par défaut s’applique lors de la clôture si votre équipe ne remet aucune fiche.',
                ),
              if (decision != null)
                for (final field in decisionFields.entries)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(field.value.$1),
                    subtitle: Text(field.value.$5),
                    trailing: Text(formatNumber(integer(decision[field.key]))),
                  ),
              if (!finished) ...[
                const SizedBox(height: 14),
                FilledButton.icon(
                  onPressed: onEdit,
                  icon: const Icon(Icons.edit_outlined),
                  label: Text(
                    decision == null
                        ? 'Saisir ma décision'
                        : 'Modifier ma décision',
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class TeamsView extends StatelessWidget {
  const TeamsView({
    super.key,
    required this.room,
    required this.staff,
    required this.onAdd,
    required this.onCopy,
  });
  final Json room;
  final bool staff;
  final VoidCallback? onAdd;
  final ValueChanged<String> onCopy;
  @override
  Widget build(BuildContext context) {
    final teams = rows(room['teams']);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Heading(
          'Entreprises',
          'Consultez les entreprises, les effectifs et les invitations.',
        ),
        const SizedBox(height: 16),
        if (staff && room['round'] == 1 && room['finished'] != true) ...[
          Align(
            alignment: Alignment.centerLeft,
            child: FilledButton.icon(
              onPressed: onAdd,
              icon: const Icon(Icons.add),
              label: const Text('Ajouter une entreprise'),
            ),
          ),
          const SizedBox(height: 12),
        ],
        if (teams.isEmpty)
          const Panel(child: Text('Aucune entreprise inscrite.')),
        for (final t in teams)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Panel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.apartment_outlined, color: teal),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          '${t['name']}',
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '${t['member_count']} membre(s) · ${t['stock']} unité(s) en stock',
                  ),
                  Text(
                    'Trésorerie ${fcfa(integer(t['cash']))} · Dette ${fcfa(integer(t['debt']))}',
                    style: const TextStyle(color: muted),
                  ),
                  if (t['code'] case final String code) ...[
                    const SizedBox(height: 8),
                    const Text(
                      'Code d’invitation',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                    Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        SelectableText(
                          code,
                          style: const TextStyle(color: teal),
                        ),
                        IconButton(
                          onPressed: () => onCopy(code),
                          tooltip: 'Copier le code',
                          icon: const Icon(Icons.copy, size: 18),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class RankingView extends StatefulWidget {
  const RankingView({super.key, required this.room});
  final Json room;
  @override
  State<RankingView> createState() => _RankingViewState();
}

class _RankingViewState extends State<RankingView> {
  int? _selected;
  @override
  Widget build(BuildContext context) {
    final room = widget.room;
    final history = rows(room['history']);
    final rounds = history.map((r) => integer(r['round'])).toSet().toList()
      ..sort((a, b) => b.compareTo(a));
    final displayed = rounds.contains(_selected)
        ? _selected
        : rounds.firstOrNull;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Heading(
          'Classement',
          'Le rang dépend des capitaux propres : trésorerie et stock, moins la dette.',
        ),
        const SizedBox(height: 16),
        Panel(
          child: _ScoreList(teams: rows(room['teams']), own: room['team_id']),
        ),
        const SizedBox(height: 16),
        Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Résultats par tour',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 10),
              if (displayed == null)
                const Text(
                  'Les résultats paraissent après la première clôture.',
                )
              else ...[
                DropdownButton<int>(
                  value: displayed,
                  items: [
                    for (final round in rounds)
                      DropdownMenuItem(
                        value: round,
                        child: Text('Tour $round'),
                      ),
                  ],
                  onChanged: (round) => setState(() {
                    _selected = round;
                  }),
                ),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: DataTable(
                    columns: [
                      for (final title in [
                        'Entreprise',
                        'Ventes',
                        'Chiffre d’affaires',
                        'Charges',
                        'Bénéfice',
                        'Capitaux',
                      ])
                        DataColumn(label: Text(title)),
                    ],
                    rows: [
                      for (final report in history.where(
                        (r) => r['round'] == displayed,
                      ))
                        DataRow(
                          cells: [
                            DataCell(Text('${report['name']}')),
                            DataCell(Text('${report['sold']} unités')),
                            for (final key in [
                              'revenue',
                              'expense',
                              'profit',
                              'equity',
                            ])
                              DataCell(Text(fcfa(integer(report[key])))),
                          ],
                        ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class MessagesView extends StatefulWidget {
  const MessagesView({
    super.key,
    required this.room,
    required this.staff,
    required this.busy,
    required this.send,
  });
  final Json room;
  final bool staff;
  final bool busy;
  final Future<bool> Function(String?, String) send;
  @override
  State<MessagesView> createState() => _MessagesViewState();
}

class _MessagesViewState extends State<MessagesView> {
  final _text = TextEditingController();
  String _channel = '';
  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _send(String channel) async {
    final body = _text.text.trim();
    if (body.isEmpty || widget.busy) return;
    if (await widget.send(channel.isEmpty ? null : channel, body) &&
        mounted &&
        _text.text.trim() == body) {
      _text.clear();
    }
  }

  @override
  Widget build(BuildContext context) {
    final channels = rows(
      widget.room['teams'],
    ).where((t) => widget.staff || t['id'] == widget.room['team_id']).toList();
    final current = channels.any((t) => t['id'] == _channel) ? _channel : '';
    final messages = rows(
      widget.room['messages'],
    ).where((m) => (m['team_id'] ?? '') == current).toList().reversed;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Heading(
          'Messagerie',
          'Discutez avec la classe ou avec votre équipe.',
        ),
        const SizedBox(height: 16),
        Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              DropdownButton<String>(
                isExpanded: true,
                value: current,
                items: [
                  const DropdownMenuItem(
                    value: '',
                    child: Text('Toute la classe'),
                  ),
                  for (final t in channels)
                    DropdownMenuItem(
                      value: t['id'] as String,
                      child: Text('${t['name']}'),
                    ),
                ],
                onChanged: (value) => setState(() {
                  _channel = value ?? '';
                }),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _text,
                maxLines: 3,
                minLines: 1,
                maxLength: 1000,
                maxLengthEnforcement: MaxLengthEnforcement.enforced,
                decoration: const InputDecoration(labelText: 'Votre message'),
              ),
              Align(
                alignment: Alignment.centerRight,
                child: FilledButton.icon(
                  onPressed: widget.busy ? null : () => _send(current),
                  icon: const Icon(Icons.send_outlined, size: 18),
                  label: const Text('Envoyer'),
                ),
              ),
              const Divider(height: 27),
              if (messages.isEmpty)
                const Text(
                  'Aucun message dans ce canal.',
                  style: TextStyle(color: muted),
                ),
              for (final m in messages)
                Padding(
                  padding: const EdgeInsets.only(bottom: 11),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 9,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            '${m['author']}',
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          Text(
                            _time(m['created_at']),
                            style: const TextStyle(color: muted, fontSize: 12),
                          ),
                        ],
                      ),
                      const SizedBox(height: 3),
                      SelectableText('${m['body']}'),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  String _time(dynamic raw) {
    final time = DateTime.tryParse('$raw')?.toLocal();
    if (time == null) return '';
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(time.day)}/${two(time.month)} à ${two(time.hour)}:${two(time.minute)}';
  }
}

class AccountsView extends StatefulWidget {
  const AccountsView({
    super.key,
    required this.game,
    required this.demo,
    required this.demoAccounts,
    required this.onSetRole,
  });
  final Game game;
  final bool demo;
  final List<Json> demoAccounts;
  final Future<bool> Function(String, String) onSetRole;
  @override
  State<AccountsView> createState() => _AccountsViewState();
}

class _AccountsViewState extends State<AccountsView> {
  final _search = TextEditingController();
  List<Json> _accounts = [];
  String? _error;
  bool _loading = true;
  int _request = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final request = ++_request;
    final query = _search.text.trim().toLowerCase();
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final found = widget.demo
          ? widget.demoAccounts
                .where((a) => '${a['name']}'.toLowerCase().contains(query))
                .toList()
          : rows(await widget.game.act('accounts', {'query': query}));
      if (mounted && request == _request) {
        setState(() {
          _accounts = found;
        });
      }
    } catch (error) {
      if (mounted && request == _request) {
        setState(() {
          _error = '$error';
        });
      }
    } finally {
      if (mounted && request == _request) {
        setState(() {
          _loading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const Heading(
        'Comptes et rôles',
        'Recherchez les comptes et attribuez le rôle professeur.',
      ),
      const SizedBox(height: 16),
      Panel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (widget.demo)
              const Padding(
                padding: EdgeInsets.only(bottom: 10),
                child: Text(
                  'Les comptes affichés sont fictifs. Les changements de rôle se font en mode connecté.',
                ),
              ),
            TextField(
              controller: _search,
              onSubmitted: (_) => _load(),
              decoration: InputDecoration(
                labelText: 'Nom ou adresse électronique',
                suffixIcon: IconButton(
                  onPressed: _load,
                  tooltip: 'Rechercher',
                  icon: const Icon(Icons.search),
                ),
              ),
            ),
            const SizedBox(height: 12),
            if (_loading)
              const LinearProgressIndicator()
            else if (_error != null)
              Text(_error!)
            else if (_accounts.isEmpty)
              const Text('Aucun compte trouvé.')
            else
              for (final account in _accounts)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text('${account['name']}'),
                  subtitle: Text(
                    [
                      if (account['email'] != null) account['email'],
                      roleName(account['role']),
                    ].join(' · '),
                  ),
                  trailing: account['role'] == 'admin' || widget.demo
                      ? null
                      : PopupMenuButton<String>(
                          tooltip: 'Modifier le rôle de ${account['name']}',
                          onSelected: (role) async {
                            if (await widget.onSetRole(
                                  account['id'] as String,
                                  role,
                                ) &&
                                mounted) {
                              await _load();
                            }
                          },
                          itemBuilder: (context) => [
                            for (final role in ['student', 'professor'])
                              PopupMenuItem(
                                value: role,
                                enabled: account['role'] != role,
                                child: Text(roleName(role)),
                              ),
                          ],
                        ),
                ),
          ],
        ),
      ),
    ],
  );
}

class Entry {
  const Entry(
    this.key,
    this.label, {
    required this.min,
    required this.max,
    this.start = '',
    this.hint,
    this.numeric = false,
  });
  final String key;
  final String label;
  final int min;
  final int max;
  final String start;
  final String? hint;
  final bool numeric;
}

Future<Json?> showFields(
  BuildContext context,
  String title,
  List<Entry> entries, {
  required String confirm,
  void Function(Json)? validate,
}) => showDialog<Json>(
  context: context,
  builder: (context) => _EntryDialog(
    title: title,
    entries: entries,
    confirm: confirm,
    validate: validate,
  ),
);

class _EntryDialog extends StatefulWidget {
  const _EntryDialog({
    required this.title,
    required this.entries,
    required this.confirm,
    this.validate,
  });
  final String title;
  final List<Entry> entries;
  final String confirm;
  final void Function(Json)? validate;
  @override
  State<_EntryDialog> createState() => _EntryDialogState();
}

class _EntryDialogState extends State<_EntryDialog> {
  final _form = GlobalKey<FormState>();
  late final _controllers = [
    for (final f in widget.entries) TextEditingController(text: f.start),
  ];
  String? _error;

  @override
  void dispose() {
    for (final controller in _controllers) {
      controller.dispose();
    }
    super.dispose();
  }

  void _submit() {
    if (!_form.currentState!.validate()) return;
    final value = <String, dynamic>{};
    for (final (index, entry) in widget.entries.indexed) {
      final raw = _controllers[index].text.trim();
      value[entry.key] = entry.numeric ? int.parse(raw) : raw;
    }
    try {
      widget.validate?.call(value);
      Navigator.pop(context, value);
    } on FormatException catch (e) {
      setState(() {
        _error = e.message;
      });
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.title),
    content: SizedBox(
      width: 450,
      child: Form(
        key: _form,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final (index, f) in widget.entries.indexed)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: TextFormField(
                    controller: _controllers[index],
                    autofocus: index == 0,
                    keyboardType: f.numeric
                        ? TextInputType.number
                        : TextInputType.text,
                    inputFormatters: f.numeric
                        ? [FilteringTextInputFormatter.digitsOnly]
                        : null,
                    maxLength: f.numeric ? 9 : f.max,
                    decoration: InputDecoration(
                      labelText: f.label,
                      helperText: f.hint,
                      counterText: '',
                    ),
                    validator: (value) {
                      final raw = value?.trim() ?? '';
                      final amount = f.numeric
                          ? int.tryParse(raw)
                          : raw.characters.length;
                      return amount == null || amount < f.min || amount > f.max
                          ? '${f.min} à ${f.max} ${f.numeric ? '' : 'caractères'}'
                                .trim()
                          : null;
                    },
                    onFieldSubmitted: (_) => index == widget.entries.length - 1
                        ? _submit()
                        : FocusScope.of(context).nextFocus(),
                  ),
                ),
              if (_error != null)
                Text(
                  _error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
            ],
          ),
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Annuler'),
      ),
      FilledButton(onPressed: _submit, child: Text(widget.confirm)),
    ],
  );
}
