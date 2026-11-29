import 'package:flutter/material.dart';
import 'session.dart';
import 'theme.dart';
import 'widgets.dart';

String kindLabel(String k) {
  switch (k) {
    case 'urgent':
      return 'Urgent';
    case 'strategique':
      return 'Stratégique';
    case 'piege':
      return 'Opportunité';
  }
  return 'Routine';
}

Color kindColor(String k) {
  switch (k) {
    case 'urgent':
      return bwRed;
    case 'strategique':
      return bwGold;
    case 'piege':
      return bwBlue;
  }
  return bwTeal;
}

class DossiersTab extends StatelessWidget {
  final Session session;
  final Map<String, dynamic> data;
  final Future<void> Function() reload;
  final bool canAct;
  const DossiersTab({super.key, required this.session, required this.data, required this.reload, required this.canAct});

  @override
  Widget build(BuildContext context) {
    final list = (data['dossiers'] as List<dynamic>).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    final user = Map<String, dynamic>.from(data['user'] as Map);
    final game = Map<String, dynamic>.from(data['game'] as Map);
    final running = game['status'] == 'running';
    final pending = list.where((d) => d['status'] == 'open').length;
    if (list.isEmpty) return const Center(child: Padding(padding: EdgeInsets.all(24), child: Text('Aucun dossier pour cette année.')));
    return ListView(padding: const EdgeInsets.all(12), children: [
      Card(child: ListTile(leading: const Icon(Icons.inbox, color: bwGold), title: Text('$pending dossier${pending > 1 ? 's' : ''} en attente'), subtitle: const Text('Un dossier ignoré a quand même des conséquences. Chaque réponse est définitive.'))),
      for (final d in list)
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(color: kindColor('${d['kind']}').withAlpha(40), borderRadius: BorderRadius.circular(10), border: Border.all(color: kindColor('${d['kind']}'))),
                  child: Text(kindLabel('${d['kind']}'), style: TextStyle(color: kindColor('${d['kind']}'), fontSize: 12)),
                ),
                const SizedBox(width: 8),
                Expanded(child: Text('${d['post']}', style: const TextStyle(fontSize: 12))),
              ]),
              const SizedBox(height: 6),
              Text('${d['title']}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
              const SizedBox(height: 4),
              Text('${d['body']}'),
              const SizedBox(height: 8),
              if (d['status'] == 'answered')
                Text('Réponse : ${(d['options'] as List)[d['choice'] as int]} (${d['answeredBy']})', style: const TextStyle(color: bwTeal))
              else if (d['status'] == 'expired' || d['status'] == 'auto')
                const Text('Dossier non traité : les conséquences par défaut ont été appliquées.', style: TextStyle(color: bwRed))
              else
                Builder(builder: (context) {
                  final mine = user['role'] == 'ceo' || user['post'] == d['post'];
                  final enabled = canAct && running && mine;
                  return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    for (var i = 0; i < (d['options'] as List).length; i++)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: OutlinedButton(
                          onPressed: !enabled
                              ? null
                              : () async {
                                  final ok = await showDialog<bool>(
                                    context: context,
                                    builder: (ctx) => AlertDialog(
                                      title: const Text('Réponse définitive'),
                                      content: Text('${(d['options'] as List)[i]}\n\nTu ne pourras plus changer ce choix.'),
                                      actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')), FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Valider'))],
                                    ),
                                  );
                                  if (ok != true) return;
                                  try {
                                    await session.api.post('/company/dossiers/${d['id']}/answer', {'choice': i});
                                    await reload();
                                  } catch (e) {
                                    if (context.mounted) handleError(context, session, e);
                                  }
                                },
                          child: Align(alignment: Alignment.centerLeft, child: Text('${(d['options'] as List)[i]}')),
                        ),
                      ),
                    if (!mine) const Text('Ce dossier relève d’un autre poste.', style: TextStyle(fontSize: 12)),
                  ]);
                }),
            ]),
          ),
        ),
    ]);
  }
}

class StaffSection extends StatelessWidget {
  final Session session;
  final Map<String, dynamic> data;
  final Future<void> Function() reload;
  final bool canAct;
  const StaffSection({super.key, required this.session, required this.data, required this.reload, required this.canAct});

  @override
  Widget build(BuildContext context) {
    final staff = (data['staff'] as List<dynamic>).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    final user = Map<String, dynamic>.from(data['user'] as Map);
    final allowed = canAct && (user['role'] == 'ceo' || user['post'] == 'Ressources humaines');
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Padding(padding: EdgeInsets.only(top: 16, bottom: 6), child: Text('Cadres clés', style: TextStyle(fontWeight: FontWeight.bold, color: bwGold))),
      const Text('Leur humeur se devine, elle ne se mesure pas : une démission peut arriver sans prévenir.', style: TextStyle(fontSize: 12)),
      for (final s in staff)
        Card(
          child: ListTile(
            leading: const CircleAvatar(child: Icon(Icons.badge)),
            title: Text('${s['name']}'),
            subtitle: Text('${s['post']} · salaire ${fmt(s['salary'] as num)} · ${s['mood']}'),
            trailing: allowed
                ? TextButton(
                    child: const Text('Augmenter'),
                    onPressed: () async {
                      final t = await askText(context, 'Augmentation de ${s['name']}', 'Pourcentage (1 à 30)', initial: '10', lines: 1);
                      if (t == null) return;
                      try {
                        await session.api.post('/company/staff/${s['id']}/retain', {'raise': parseNum(t) ?? 10});
                        await reload();
                        if (context.mounted) toast(context, 'Augmentation accordée');
                      } catch (e) {
                        if (context.mounted) handleError(context, session, e);
                      }
                    },
                  )
                : null,
          ),
        ),
    ]);
  }
}

class MarketTab extends StatefulWidget {
  final Session session;
  final bool canAct;
  const MarketTab({super.key, required this.session, required this.canAct});

  @override
  State<MarketTab> createState() => _MarketTabState();
}

class _MarketTabState extends State<MarketTab> {
  Map<String, dynamic>? market;
  List<dynamic> deals = [];
  String? error;

  Session get s => widget.session;
  bool get isCeo => s.role == 'ceo' && widget.canAct;

  @override
  void initState() {
    super.initState();
    s.tick.addListener(_load);
    _load();
  }

  @override
  void dispose() {
    s.tick.removeListener(_load);
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final m = await s.api.get('/company/market');
      final d = await s.api.get('/company/deals');
      if (!mounted) return;
      setState(() {
        market = Map<String, dynamic>.from(m as Map);
        deals = d['deals'] as List<dynamic>;
        error = null;
      });
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    }
  }

  Future<void> _post(String path, [Map<String, dynamic>? body]) async {
    try {
      final r = await s.api.post(path, body ?? {});
      await _load();
      if (!mounted) return;
      if (r is Map && r['message'] != null) toast(context, '${r['message']}');
    } catch (e) {
      if (mounted) handleError(context, s, e);
    }
  }

  static const _types = {
    'shares_buy': 'Acheter des actions',
    'shares_issue': 'Vendre des actions de mon entreprise',
    'loan_lend': 'Prêter de l’argent',
    'loan_borrow': 'Emprunter à cette entreprise',
    'distribution': 'Partenariat : distribution commune',
    'coproduction': 'Partenariat : coproduction',
    'achats': 'Partenariat : achats groupés',
    'marketing': 'Partenariat : marketing conjoint',
    'exclusivite': 'Partenariat : exclusivité',
    'entente_prix': 'Entente sur les prix (illégale)',
  };

  Future<void> _propose(Map<String, dynamic> other) async {
    String type = 'shares_buy';
    final shares = TextEditingController(text: '50');
    final price = TextEditingController(text: '${other['sharePrice']}');
    final amount = TextEditingController(text: '200000');
    final rate = TextEditingController(text: '8');
    final years = TextEditingController(text: '2');
    final fee = TextEditingController(text: '0');
    final penalty = TextEditingController(text: '50000');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) {
          final isShare = type.startsWith('shares');
          final isLoan = type.startsWith('loan');
          final isPartner = !isShare && !isLoan;
          Widget f(TextEditingController c, String l) => TextField(controller: c, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: l));
          return AlertDialog(
            title: Text('Proposer à ${other['name']}'),
            content: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                DropdownButtonFormField<String>(value: type, decoration: const InputDecoration(labelText: 'Type d’accord'), items: _types.entries.map((e) => DropdownMenuItem(value: e.key, child: Text(e.value))).toList(), onChanged: (v) => setD(() => type = v ?? type)),
                if (isShare) ...[f(shares, 'Nombre d’actions (sur 1 000)'), f(price, 'Prix par action')],
                if (isLoan) ...[f(amount, 'Montant'), f(rate, 'Taux annuel (%)')],
                if (isPartner) ...[f(years, 'Durée (années)'), f(fee, 'Versement annuel que tu paies'), f(penalty, 'Pénalité de rupture')],
              ]),
            ),
            actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')), FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Envoyer l’offre'))],
          );
        },
      ),
    );
    if (ok != true) return;
    final body = <String, dynamic>{'counterId': other['id']};
    if (type.startsWith('shares')) {
      body.addAll({'kind': 'shares', 'mode': type == 'shares_buy' ? 'buy' : 'issue', 'shares': int.tryParse(shares.text) ?? 1, 'price': parseNum(price.text) ?? 1});
    } else if (type.startsWith('loan')) {
      body.addAll({'kind': 'loan', 'mode': type == 'loan_lend' ? 'lend' : 'borrow', 'amount': parseNum(amount.text) ?? 0, 'rate': parseNum(rate.text) ?? 8});
    } else {
      body.addAll({'kind': 'partner', 'type': type, 'years': int.tryParse(years.text) ?? 2, 'fee': parseNum(fee.text) ?? 0, 'penalty': parseNum(penalty.text) ?? 0});
    }
    await _post('/company/deals', body);
  }

  Future<void> _poach(Map<String, dynamic> staff) async {
    final t = await askText(context, 'Débaucher ${staff['name']}', 'Salaire annuel proposé', initial: '${(staff['salary'] as num).round() + 20000}', lines: 1);
    if (t == null) return;
    await _post('/company/staff/poach', {'staffId': staff['id'], 'offer': parseNum(t) ?? 0});
  }

  String _dealText(Map<String, dynamic> d) {
    final p = Map<String, dynamic>.from(d['params'] as Map);
    if (d['kind'] == 'shares') return '${p['shares']} actions à ${fmt(p['price'] as num)} pièce (total ${fmt((p['shares'] as num) * (p['price'] as num))})';
    if (d['kind'] == 'loan') return 'Prêt de ${fmt(p['amount'] as num)} à ${p['rate']} %${d['status'] == 'active' ? ' · reste ${fmt(p['principal'] as num)}' : ''}';
    return '${_types[p['type']] ?? p['type']} · ${p['years']} an(s) · versement ${fmt(p['fee'] as num)} · pénalité ${fmt(p['penalty'] as num)}';
  }

  Future<void> _counter(Map<String, dynamic> d) async {
    final p = Map<String, dynamic>.from(d['params'] as Map);
    String key = d['kind'] == 'shares' ? 'price' : d['kind'] == 'loan' ? 'rate' : 'fee';
    final t = await askText(context, 'Contre-offre', d['kind'] == 'shares' ? 'Nouveau prix par action' : d['kind'] == 'loan' ? 'Nouveau taux (%)' : 'Nouveau versement annuel', initial: '${p[key]}', lines: 1);
    if (t == null) return;
    await _post('/company/deals/${d['id']}/counter', {key: parseNum(t) ?? 0});
  }

  @override
  Widget build(BuildContext context) {
    if (market == null) return Center(child: error != null ? Text(error!) : const CircularProgressIndicator());
    final comps = (market!['companies'] as List<dynamic>).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    final dl = deals.map((e) => Map<String, dynamic>.from(e as Map)).toList();
    final incoming = dl.where((d) => d['incoming'] == true).toList();
    final outgoing = dl.where((d) => d['status'] == 'pending' && d['mine'] == true).toList();
    final active = dl.where((d) => d['status'] == 'active').toList();
    final past = dl.where((d) => !['pending', 'active'].contains(d['status'])).toList();
    return ListView(padding: const EdgeInsets.all(12), children: [
      Card(child: ListTile(leading: const Icon(Icons.account_balance_wallet, color: bwGold), title: Text('Trésorerie : ${fmt(market!['cash'] as num)}'), subtitle: const Text('Un accord n’existe que si les deux PDG sont d’accord.'))),
      if (incoming.isNotEmpty) const Padding(padding: EdgeInsets.only(top: 8), child: Text('Offres reçues', style: TextStyle(fontWeight: FontWeight.bold, color: bwGold))),
      for (final d in incoming)
        Card(
          child: ListTile(
            title: Text('${d['aName']} te propose :'),
            subtitle: Text(_dealText(d)),
            isThreeLine: true,
            trailing: isCeo
                ? Wrap(children: [
                    IconButton(tooltip: 'Accepter', icon: const Icon(Icons.check_circle, color: bwTeal), onPressed: () => _post('/company/deals/${d['id']}/accept')),
                    IconButton(tooltip: 'Contre-offre', icon: const Icon(Icons.swap_horiz, color: bwGold), onPressed: () => _counter(d)),
                    IconButton(tooltip: 'Refuser', icon: const Icon(Icons.cancel, color: bwRed), onPressed: () => _post('/company/deals/${d['id']}/refuse')),
                  ])
                : null,
          ),
        ),
      if (outgoing.isNotEmpty) const Padding(padding: EdgeInsets.only(top: 8), child: Text('Offres envoyées', style: TextStyle(fontWeight: FontWeight.bold, color: bwGold))),
      for (final d in outgoing)
        Card(child: ListTile(title: Text('À ${d['bName']}'), subtitle: Text(_dealText(d)), trailing: isCeo ? TextButton(onPressed: () => _post('/company/deals/${d['id']}/cancel'), child: const Text('Annuler')) : null)),
      if (active.isNotEmpty) const Padding(padding: EdgeInsets.only(top: 8), child: Text('Accords en cours', style: TextStyle(fontWeight: FontWeight.bold, color: bwGold))),
      for (final d in active)
        Card(
          child: ListTile(
            title: Text('${d['aName']} ↔ ${d['bName']}'),
            subtitle: Text(_dealText(d)),
            isThreeLine: true,
            trailing: isCeo
                ? PopupMenuButton<String>(
                    onSelected: (v) async {
                      if (v == 'terminate') await _post('/company/deals/${d['id']}/terminate');
                      if (v == 'repay') {
                        final t = await askText(context, 'Remboursement', 'Montant', initial: '50000', lines: 1);
                        if (t != null) await _post('/company/deals/${d['id']}/repay', {'amount': parseNum(t) ?? 0});
                      }
                    },
                    itemBuilder: (_) => [
                      if (d['kind'] == 'partner') const PopupMenuItem(value: 'terminate', child: Text('Rompre (pénalité)')),
                      if (d['kind'] == 'loan') const PopupMenuItem(value: 'repay', child: Text('Rembourser (emprunteur)')),
                    ],
                  )
                : null,
          ),
        ),
      const Padding(padding: EdgeInsets.only(top: 12, bottom: 6), child: Text('Entreprises du marché', style: TextStyle(fontWeight: FontWeight.bold, color: bwGold))),
      for (final c in comps)
        Card(
          child: ExpansionTile(
            leading: CircleAvatar(backgroundColor: colorFrom(c['color'] as String?), child: Text((c['name'] as String)[0], style: const TextStyle(color: Colors.white))),
            title: Text('${c['name']}${c['bot'] != null ? ' (IA)' : ''}${c['bankrupt'] == true ? ' · faillite' : ''}'),
            subtitle: Text('Action : ${fmt(c['sharePrice'] as num)} · disponibles ${c['availableShares']} · les miennes ${c['myShares']}'),
            childrenPadding: const EdgeInsets.all(12),
            children: [
              if (isCeo && c['bankrupt'] != true) Align(alignment: Alignment.centerLeft, child: FilledButton.tonal(onPressed: () => _propose(c), child: const Text('Proposer un accord'))),
              const SizedBox(height: 8),
              const Align(alignment: Alignment.centerLeft, child: Text('Cadres', style: TextStyle(fontWeight: FontWeight.bold))),
              for (final st in (c['staff'] as List<dynamic>).map((e) => Map<String, dynamic>.from(e as Map)))
                ListTile(dense: true, title: Text('${st['name']} · ${st['post']}'), subtitle: Text('Salaire environ ${fmt(st['salary'] as num)}'), trailing: isCeo ? TextButton(onPressed: () => _poach(st), child: const Text('Débaucher')) : null),
            ],
          ),
        ),
      if (past.isNotEmpty) const Padding(padding: EdgeInsets.only(top: 12), child: Text('Historique', style: TextStyle(fontWeight: FontWeight.bold))),
      for (final d in past) ListTile(dense: true, title: Text('${d['aName']} → ${d['bName']} · ${d['status']}'), subtitle: Text(_dealText(d))),
    ]);
  }
}

class BoardTab extends StatefulWidget {
  final Session session;
  final Map<String, dynamic> data;
  final Future<void> Function() reload;
  final bool canAct;
  const BoardTab({super.key, required this.session, required this.data, required this.reload, required this.canAct});

  @override
  State<BoardTab> createState() => _BoardTabState();
}

class _BoardTabState extends State<BoardTab> {
  final Map<int, double> ratings = {};

  static const _strategies = {
    '': 'Aucune stratégie déclarée',
    'cout': 'Domination par les coûts',
    'diff': 'Différenciation',
    'niche': 'Niche',
    'croissance': 'Croissance externe (actions)',
    'alliances': 'Alliances',
  };

  Session get s => widget.session;

  @override
  Widget build(BuildContext context) {
    final data = widget.data;
    final board = Map<String, dynamic>.from(data['board'] as Map);
    final company = Map<String, dynamic>.from(data['company'] as Map);
    final members = (data['members'] as List<dynamic>).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    final me = (data['user'] as Map)['id'];
    final isCeo = s.role == 'ceo' && widget.canAct;
    final active = members.where((m) => m['role'] == 'member' && m['observer'] != true).toList();
    final mates = members.where((m) => m['id'] != me).toList();
    return ListView(padding: const EdgeInsets.all(12), children: [
      if (board['on'] == true)
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Conseil d’administration', style: TextStyle(fontWeight: FontWeight.bold, color: bwGold, fontSize: 16)),
              const SizedBox(height: 6),
              Text('Objectif : une valeur nette d’au moins ${fmt(board['target'] as num)} à la fin de l’année (+${((board['growth'] as num) * 100).toStringAsFixed(0)} %).'),
              Text('Échecs consécutifs : ${board['strikes']}', style: TextStyle(color: (board['strikes'] as num) > 0 ? bwRed : null)),
              if (board['alert'] == true) const Padding(padding: EdgeInsets.only(top: 6), child: Text('Le conseil demande la révocation du PDG. Le professeur doit trancher.', style: TextStyle(color: bwRed, fontWeight: FontWeight.bold))),
            ]),
          ),
        ),
      if (isCeo) ...[
        const SizedBox(height: 8),
        DropdownButtonFormField<String>(
          value: (company['strategy'] ?? '') as String,
          decoration: const InputDecoration(labelText: 'Stratégie déclarée'),
          items: _strategies.entries.map((e) => DropdownMenuItem(value: e.key, child: Text(e.value))).toList(),
          onChanged: (v) async {
            if (v == null || v.isEmpty) return;
            try {
              await s.api.post('/company/strategy', {'value': v});
              await widget.reload();
            } catch (e) {
              if (context.mounted) handleError(context, s, e);
            }
          },
        ),
        const SizedBox(height: 4),
        const Text('Le professeur compare la stratégie annoncée à tes décisions réelles.', style: TextStyle(fontSize: 12)),
        const SizedBox(height: 16),
        const Text('Équipe de direction', style: TextStyle(fontWeight: FontWeight.bold, color: bwGold)),
        for (final m in active)
          ListTile(
            dense: true,
            title: Text('${m['name']} · ${m['post']}'),
            trailing: TextButton(
              child: const Text('Démettre'),
              onPressed: () async {
                final ok = await showDialog<bool>(
                  context: context,
                  builder: (ctx) => AlertDialog(
                    title: const Text('Démettre ce membre ?'),
                    content: Text('${m['name']} garde un accès d’observateur, sans pouvoir de décision.'),
                    actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')), FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Confirmer'))],
                  ),
                );
                if (ok != true) return;
                try {
                  await s.api.post('/company/members/${m['id']}/dismiss');
                  await widget.reload();
                } catch (e) {
                  if (context.mounted) handleError(context, s, e);
                }
              },
            ),
          ),
        if (active.isNotEmpty)
          OutlinedButton(
            onPressed: () async {
              int? succ = active.first['id'] as int;
              final ok = await showDialog<bool>(
                context: context,
                builder: (ctx) => StatefulBuilder(
                  builder: (ctx, setD) => AlertDialog(
                    title: const Text('Démissionner du poste de PDG'),
                    content: DropdownButtonFormField<int>(value: succ, decoration: const InputDecoration(labelText: 'Successeur'), items: [for (final m in active) DropdownMenuItem<int>(value: m['id'] as int, child: Text('${m['name']}'))], onChanged: (v) => setD(() => succ = v)),
                    actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')), FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Démissionner'))],
                  ),
                ),
              );
              if (ok != true) return;
              try {
                await s.api.post('/company/resign', {'successorId': succ});
              } catch (e) {
                if (context.mounted) handleError(context, s, e);
              }
            },
            child: const Text('Démissionner de la direction'),
          ),
      ],
      if (mates.isNotEmpty) ...[
        const SizedBox(height: 20),
        const Text('Évaluer mes coéquipiers', style: TextStyle(fontWeight: FontWeight.bold, color: bwGold)),
        const Text('Note de 0 à 5. Ces évaluations alimentent la note individuelle.', style: TextStyle(fontSize: 12)),
        for (final m in mates)
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${m['name']} · ${m['post']} : ${(ratings[m['id'] as int] ?? 3).toStringAsFixed(1)} / 5'),
            Slider(value: ratings[m['id'] as int] ?? 3, min: 0, max: 5, divisions: 10, onChanged: widget.canAct ? (v) => setState(() => ratings[m['id'] as int] = v) : null),
          ]),
        FilledButton(
          onPressed: widget.canAct
              ? () async {
                  try {
                    await s.api.post('/company/peer-evals', {'ratings': {for (final e in ratings.entries) '${e.key}': e.value}});
                    if (context.mounted) toast(context, 'Évaluations enregistrées');
                  } catch (e) {
                    if (context.mounted) handleError(context, s, e);
                  }
                }
              : null,
          child: const Text('Enregistrer mes évaluations'),
        ),
      ],
    ]);
  }
}
