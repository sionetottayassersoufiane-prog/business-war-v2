import 'package:flutter/material.dart';
import 'api.dart';
import 'company_extra.dart';
import 'help.dart';
import 'session.dart';
import 'theme.dart';
import 'widgets.dart';

const _priorities = {'treso': 'Trésorerie', 'parts': 'Parts de marché', 'reputation': 'Réputation'};

class _Field {
  final String key;
  final String label;
  final String unit;
  const _Field(this.key, this.label, this.unit);
}

const _groups = <String, List<_Field>>{
  'Marché et ventes': [
    _Field('price', 'Indice de prix', '100 = prix de référence'),
    _Field('marketing', 'Budget marketing', ''),
    _Field('distribution', 'Distribution', ''),
  ],
  'Production et personnel': [
    _Field('invest', 'Investissement produit', ''),
    _Field('capex', 'Investissement en capacité', 'effet l’année suivante'),
    _Field('hiring', 'Embauches (+) ou départs (-)', 'nombre de personnes'),
    _Field('wage', 'Évolution des salaires', 'en %'),
    _Field('training', 'Formation', ''),
    _Field('csr', 'Responsabilité sociale et environnementale', ''),
  ],
  'Finance et risques': [
    _Field('protection', 'Assurance et sécurité', ''),
    _Field('loan', 'Nouvel emprunt', ''),
    _Field('repay', 'Remboursement de dette', ''),
  ],
};

const _baseKeys = ['invest', 'marketing'];

class CompanyScreen extends StatefulWidget {
  final Session session;
  final int? viewGameId;
  final int? viewCompanyId;
  const CompanyScreen({super.key, required this.session, this.viewGameId, this.viewCompanyId});

  @override
  State<CompanyScreen> createState() => _CompanyScreenState();
}

class _CompanyScreenState extends State<CompanyScreen> {
  Map<String, dynamic>? d;
  int offset = 0;
  String? error;
  final Map<String, TextEditingController> ctl = {};
  String strategy = 'prudent';
  String priority = 'treso';
  bool dirty = false;
  bool busy = false;
  final memberName = TextEditingController();
  String memberPost = 'Marketing';

  Session get s => widget.session;
  bool get usesStudentProfile => s.user?['studentProfileId'] != null;
  bool get isCeo => s.role == 'ceo';
  bool get readOnly => widget.viewCompanyId != null;
  bool get observer => d?['observer'] == true;
  bool get canAct => !readOnly && !observer && s.role != 'professor';
  Map<String, dynamic> get company => Map<String, dynamic>.from(d!['company'] as Map);
  Map<String, dynamic> get game => Map<String, dynamic>.from(d!['game'] as Map);
  Map<String, dynamic> get decision => Map<String, dynamic>.from(d!['decision'] as Map);
  bool get help => game['help'] == true;
  bool get basic => game['level'] == 'decouverte';

  @override
  void initState() {
    super.initState();
    for (final g in _groups.values) {
      for (final f in g) {
        ctl[f.key] = TextEditingController();
      }
    }
    s.tick.addListener(_load);
    _load();
  }

  @override
  void dispose() {
    s.tick.removeListener(_load);
    for (final c in ctl.values) {
      c.dispose();
    }
    memberName.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final r = await s.api.get(readOnly ? '/games/${widget.viewGameId}/view-as/${widget.viewCompanyId}' : '/company');
      if (!mounted) return;
      setState(() {
        d = Map<String, dynamic>.from(r as Map);
        offset = (r['serverNow'] as num).toInt() - DateTime.now().millisecondsSinceEpoch;
        error = null;
        if (!dirty) {
          final dec = decision;
          for (final e in ctl.entries) {
            e.value.text = ((dec[e.key] ?? 0) as num).round().toString();
          }
          strategy = dec['strategy'] as String;
          priority = dec['priority'] as String;
        }
      });
    } catch (e) {
      if (!mounted) return;
      if (e is ApiException && e.status == 401) {
        s.logout();
        return;
      }
      setState(() => error = e.toString());
    }
  }

  Future<void> _studentProfile() async {
    if (!usesStudentProfile) {
      final accepted = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
        title: const Text('Activer mon profil étudiant'),
        content: const Text('Tu gardes ton identifiant, ton mot de passe et ton équipe. Tes autres invitations apparaîtront dans ce profil.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Activer mon profil')),
        ],
      ));
      if (accepted != true || !mounted) return;
    }
    try {
      final response = await s.api.post(usesStudentProfile ? '/student/profile' : '/student/enable-profile');
      if (!mounted) return;
      await s.setToken(response['token'] as String, Map<String, dynamic>.from(response['user'] as Map));
    } catch (e) {
      if (mounted) handleError(context, s, e);
    }
  }

  Map<String, dynamic> _body() {
    final b = <String, dynamic>{'strategy': strategy, 'priority': priority};
    for (final e in ctl.entries) {
      b[e.key] = parseNum(e.value.text) ?? 0;
    }
    return b;
  }

  num _n(String k) => parseNum(ctl[k]!.text) ?? 0;

  Future<void> _saveDraft() async {
    setState(() => busy = true);
    try {
      await s.api.put('/company/decision', _body());
      dirty = false;
      await _load();
      if (mounted) toast(context, 'Brouillon enregistré');
    } catch (e) {
      if (mounted) handleError(context, s, e);
    }
    if (mounted) setState(() => busy = false);
  }

  List<String> _warnings() {
    final w = <String>[];
    final spend = _n('invest') + _n('marketing') + _n('distribution') + _n('capex') + _n('training') + _n('csr') + _n('protection');
    final cash = (company['cash'] as num);
    if (spend > cash + _n('loan')) w.add('Les dépenses de décision (${fmt(spend)}) dépassent ta trésorerie et ton emprunt prévu (${fmt(cash + _n('loan'))}).');
    if (_n('repay') > cash) w.add('Le remboursement prévu (${fmt(_n('repay'))}) dépasse ta trésorerie.');
    if (_n('hiring') < 0) w.add('Des départs de personnel dégradent le climat social et coûtent des indemnités.');
    if (game['status'] == 'running' && decision['submitted'] != true && !dirty) w.add('Tu n’as modifié aucune décision : celles de l’année précédente seront reprises.');
    return w;
  }

  Future<void> _submit() async {
    final b = _body();
    final lines = <String>[
      'Stratégie : ${strategy == 'prudent' ? 'prudente' : 'audacieuse'}',
      'Priorité : ${_priorities[priority]}',
      for (final g in _groups.values)
        for (final f in g)
          if (!basic || _baseKeys.contains(f.key)) '${f.label} : ${fmt(b[f.key] as num)}',
    ];
    final warnings = help ? _warnings() : <String>[];
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Envoyer les décisions ?'),
        content: SizedBox(
          width: 440,
          child: SingleChildScrollView(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              ...lines.map((l) => Padding(padding: const EdgeInsets.symmetric(vertical: 2), child: Text(l))),
              if (warnings.isNotEmpty) ...[
                const SizedBox(height: 12),
                const Text('Points d’attention', style: TextStyle(fontWeight: FontWeight.bold, color: bwGold)),
                ...warnings.map((w) => Padding(padding: const EdgeInsets.only(top: 4), child: Text('• $w'))),
              ],
              const SizedBox(height: 12),
              const Text('C’est définitif : le PDG ne pourra plus modifier ces choix pour l’année en cours.', style: TextStyle(fontWeight: FontWeight.bold)),
            ]),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Revenir')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Envoyer')),
        ],
      ),
    );
    if (ok != true) return;
    setState(() => busy = true);
    try {
      await s.api.post('/company/decision/submit', b);
      dirty = false;
      await _load();
      if (mounted) toast(context, 'Décisions envoyées');
    } catch (e) {
      if (mounted) handleError(context, s, e);
    }
    if (mounted) setState(() => busy = false);
  }

  void _showHelp(String key) {
    final h = helpEntries[key];
    if (h == null) return;
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(h.title),
        content: SingleChildScrollView(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            const Text('À quoi ça sert', style: TextStyle(fontWeight: FontWeight.bold, color: bwGold)),
            Text(h.what),
            const SizedBox(height: 8),
            const Text('Ce que cela peut influencer', style: TextStyle(fontWeight: FontWeight.bold, color: bwGold)),
            Text(h.indicators),
            const SizedBox(height: 8),
            const Text('Risques', style: TextStyle(fontWeight: FontWeight.bold, color: bwGold)),
            Text(h.risks),
            const SizedBox(height: 8),
            const Text('Exemple neutre', style: TextStyle(fontWeight: FontWeight.bold, color: bwGold)),
            Text(h.example),
            if ((game['notes'] as String).isNotEmpty) ...[
              const SizedBox(height: 8),
              const Text('Consigne du professeur', style: TextStyle(fontWeight: FontWeight.bold, color: bwTeal)),
              Text(game['notes'] as String),
            ],
          ]),
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Fermer'))],
      ),
    );
  }

  void _showGlossary() {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Glossaire'),
        content: SizedBox(
          width: 420,
          child: ListView(shrinkWrap: true, children: [
            for (final e in glossary.entries)
              Padding(padding: const EdgeInsets.only(bottom: 10), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(e.key, style: const TextStyle(fontWeight: FontWeight.bold, color: bwGold)), Text(e.value)])),
          ]),
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Fermer'))],
      ),
    );
  }

  Widget _header() {
    final g = game;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${g['name']}', style: const TextStyle(fontWeight: FontWeight.bold)),
            Text('${statusLabel(g['status'] as String)} · année ${g['year']} sur ${g['years'] ?? '?'}'),
          ]),
        ),
        Countdown(status: g['status'] as String, endsAt: (g['endsAt'] as num?)?.toInt(), remainingMs: (g['remainingMs'] as num?)?.toInt(), offset: offset),
      ]),
    );
  }

  Widget _dashboard() {
    final c = company;
    final results = d!['results'] as List<dynamic>;
    final events = d!['events'] as List<dynamic>;
    final medals = (d!['medals'] as List<dynamic>).where((m) => (m as Map)['company_id'] == c['id']).toList();
    final briefing = (game['briefing'] ?? '') as String;
    return ListView(padding: const EdgeInsets.fromLTRB(16, 18, 16, 30), children: [
      ArenaBackdrop(child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(statusLabel(game['status'] as String), style: const TextStyle(color: bwTeal, fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          Text('${c['name']}', style: const TextStyle(color: Colors.white, fontSize: 34, height: 1.05, letterSpacing: -1.3, fontWeight: FontWeight.w900)),
          if (canAct && !readOnly) ...[
            const SizedBox(height: 17),
            Builder(builder: (tabContext) => FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: bwLime, foregroundColor: bwBg),
              onPressed: () => DefaultTabController.of(tabContext).animateTo(2),
              icon: const Icon(Icons.tune_rounded),
              label: const Text('Ouvrir les décisions'),
            )),
          ],
        ]),
      )),
      const SizedBox(height: 14),
      if (c['bankrupt'] == true)
        const Card(color: Color(0xFF4A1519), child: ListTile(leading: Icon(Icons.dangerous, color: bwRed), title: Text('Ton entreprise est en faillite.'), subtitle: Text('Tu restes en observation jusqu’à la fin de la partie.'))),
      Wrap(spacing: 8, runSpacing: 8, children: [
        StatTile(label: 'Trésorerie', value: fmt(c['cash'] as num), icon: Icons.account_balance_wallet),
        StatTile(label: 'Dette', value: fmt(c['debt'] as num), icon: Icons.money_off),
        StatTile(label: 'Réputation', value: (c['reputation'] as num).toStringAsFixed(0), icon: Icons.star),
        StatTile(label: 'Part de marché', value: pct(c['share'] as num), icon: Icons.pie_chart),
        StatTile(label: 'Climat social', value: (c['climate'] as num).toStringAsFixed(0), icon: Icons.groups),
        StatTile(label: 'Effectif', value: '${c['workforce']}', icon: Icons.badge),
        StatTile(label: 'Capacité', value: fmt(c['capacity'] as num), icon: Icons.factory),
      ]),
      if (results.isNotEmpty) ProfitChart(results: results),
      if (c['blocked'] == true) const Card(child: ListTile(leading: Icon(Icons.lock, color: bwRed), title: Text('Ton entreprise est bloquée par le professeur.'))),
      if (medals.isNotEmpty) ...[
        const Padding(padding: EdgeInsets.only(top: 12, bottom: 6), child: Text('Médailles', style: TextStyle(fontWeight: FontWeight.bold))),
        Wrap(children: [for (final m in medals) MedalChip(tier: (m as Map)['tier'] as String, title: '${m['title']}', subtitle: 'année ${m['year']}')]),
      ],
      if (briefing.isNotEmpty) Card(child: Padding(padding: const EdgeInsets.all(14), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [const Text('Message du professeur', style: TextStyle(fontWeight: FontWeight.bold, color: bwGold)), const SizedBox(height: 6), Text(briefing)]))),
      if ((d!['announcements'] as List<dynamic>).isNotEmpty) ...[
        const Padding(padding: EdgeInsets.only(top: 12, bottom: 4), child: Text('Annonces', style: TextStyle(fontWeight: FontWeight.bold))),
        for (final a in (d!['announcements'] as List<dynamic>).take(6)) Card(child: ListTile(dense: true, leading: const Icon(Icons.campaign, color: bwGold), title: Text('${(a as Map)['text']}'))),
      ],
      if (events.isNotEmpty) const Padding(padding: EdgeInsets.only(top: 12, bottom: 4), child: Text('Événements', style: TextStyle(fontWeight: FontWeight.bold))),
      for (final raw in events)
        Builder(builder: (context) {
          final e = Map<String, dynamic>.from(raw as Map);
          return Card(child: ListTile(leading: const Icon(Icons.bolt, color: bwGold), title: Text('Année ${e['year']} · ${e['title']}'), subtitle: Text('${e['scope']}${(e['description'] ?? '').toString().isEmpty ? '' : '\n${e['description']}'}')));
        }),
      if (results.isNotEmpty) const Padding(padding: EdgeInsets.only(top: 12, bottom: 4), child: Text('Résultats des années passées', style: TextStyle(fontWeight: FontWeight.bold))),
      for (final raw in results.reversed)
        Builder(builder: (context) {
          final r = Map<String, dynamic>.from(raw as Map);
          final profit = r['profit'] as num;
          final b = r['breakdown'] == null ? null : Map<String, dynamic>.from(r['breakdown'] as Map);
          String extra = '';
          if (b != null) {
            final f = Map<String, dynamic>.from(b['factors'] as Map);
            extra = '\nFacteurs vs moyenne : qualité ${f['quality']} · marketing ${f['marketing']} · distribution ${f['distribution']} · prix ${f['price']} · réputation ${f['reputation']}';
            if (b['capacityLimited'] == true) extra += '\nVentes limitées par la capacité de production.';
            if (b['strike'] == true) extra += '\nUne grève a touché l’entreprise.';
          }
          return Card(
            child: ListTile(
              title: Text('Année ${r['year']} · rang ${r['pos']}'),
              subtitle: Text('Chiffre d’affaires ${fmt(r['revenue'] as num)}\nCharges ${fmt(r['costs'] as num)} · impôt ${fmt((r['tax'] ?? 0) as num)}\nTrésorerie ${fmt(r['cash'] as num)} · part ${pct(r['share'] as num)}$extra'),
              isThreeLine: true,
              trailing: Text(fmt(profit), style: TextStyle(fontWeight: FontWeight.bold, color: profit < 0 ? bwRed : bwTeal)),
            ),
          );
        }),
    ]);
  }

  Widget _numField(_Field f, bool open) {
    final lim = Map<String, dynamic>.from(d!['limits'] as Map);
    final range = lim[f.key] as List<dynamic>?;
    final helper = [if (f.unit.isNotEmpty) f.unit, if (range != null) 'de ${fmt(range[0] as num)} à ${fmt(range[1] as num)}'].join(' · ');
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextField(
        controller: ctl[f.key],
        enabled: open,
        keyboardType: const TextInputType.numberWithOptions(signed: true),
        onChanged: (_) => dirty = true,
        decoration: InputDecoration(
          labelText: f.label,
          helperText: helper,
          suffixIcon: help ? IconButton(tooltip: 'Comprendre', icon: const Icon(Icons.help_outline, color: bwTeal), onPressed: () => _showHelp(f.key)) : null,
        ),
      ),
    );
  }

  Widget _decisionTab() {
    final dec = decision;
    final g = game;
    final open = g['status'] == 'running' && company['blocked'] != true && company['bankrupt'] != true && dec['submitted'] != true && !readOnly && !observer;
    String? banner;
    if (dec['submitted'] == true) {
      banner = 'Décisions envoyées${dec['updatedBy'] == null ? '' : ' (${dec['updatedBy']})'}. Elles ne peuvent plus être modifiées.';
    } else if (observer) {
      banner = 'Tu es en observation, sans pouvoir de décision.';
    } else if (company['bankrupt'] == true) {
      banner = 'Ton entreprise est en faillite.';
    } else if (g['status'] != 'running') {
      banner = 'Les décisions sont fermées pour le moment.';
    } else if (company['blocked'] == true) {
      banner = 'Ton entreprise est bloquée par le professeur.';
    }
    final groups = <Widget>[];
    for (final e in _groups.entries) {
      final fields = e.value.where((f) => !basic || _baseKeys.contains(f.key)).toList();
      final showStrat = e.key == 'Marché et ventes';
      if (fields.isEmpty && !showStrat) continue;
      groups.add(Padding(padding: const EdgeInsets.only(top: 8, bottom: 8), child: Text(e.key, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: bwGold))));
      for (final f in fields) {
        groups.add(_numField(f, open));
      }
      if (showStrat) {
        groups.add(Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: DropdownButtonFormField<String>(
            value: strategy,
            decoration: InputDecoration(labelText: 'Stratégie', suffixIcon: help ? IconButton(icon: const Icon(Icons.help_outline, color: bwTeal), onPressed: () => _showHelp('strategy')) : null),
            items: const [DropdownMenuItem(value: 'prudent', child: Text('Prudente')), DropdownMenuItem(value: 'audacieux', child: Text('Audacieuse'))],
            onChanged: open ? (v) => setState(() {
                  strategy = v ?? strategy;
                  dirty = true;
                }) : null,
          ),
        ));
        groups.add(Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: DropdownButtonFormField<String>(
            value: priority,
            decoration: InputDecoration(labelText: 'Priorité de l’équipe', suffixIcon: help ? IconButton(icon: const Icon(Icons.help_outline, color: bwTeal), onPressed: () => _showHelp('priority')) : null),
            items: _priorities.entries.map((e) => DropdownMenuItem(value: e.key, child: Text(e.value))).toList(),
            onChanged: open ? (v) => setState(() {
                  priority = v ?? priority;
                  dirty = true;
                }) : null,
          ),
        ));
      }
    }
    return ListView(padding: const EdgeInsets.all(16), children: [
      if (banner != null) Card(child: Padding(padding: const EdgeInsets.all(14), child: Text(banner))),
      ...groups,
      const SizedBox(height: 8),
      OutlinedButton(onPressed: open && !busy ? _saveDraft : null, child: const Padding(padding: EdgeInsets.all(10), child: Text('Enregistrer le brouillon'))),
      if (isCeo) ...[
        const SizedBox(height: 8),
        FilledButton(onPressed: open && !busy ? _submit : null, child: const Padding(padding: EdgeInsets.all(12), child: Text('Valider et envoyer (définitif)'))),
      ] else
        const Padding(padding: EdgeInsets.only(top: 12), child: Text('Seul le PDG peut envoyer les décisions au professeur.')),
      const SizedBox(height: 24),
    ]);
  }

  Widget _teamTab() {
    final members = d!['members'] as List<dynamic>;
    final proposals = d!['proposals'] as List<dynamic>;
    final posts = (d!['posts'] as List<dynamic>).cast<String>();
    const labels = {'pending': 'En attente du professeur', 'approved': 'Accès créé', 'rejected': 'Refusée'};
    return ListView(padding: const EdgeInsets.all(12), children: [
      for (final raw in members)
        Builder(builder: (context) {
          final m = Map<String, dynamic>.from(raw as Map);
          return Card(child: ListTile(leading: const CircleAvatar(child: Icon(Icons.person)), title: Text('${m['name']}'), subtitle: Text('${m['post']}')));
        }),
      if (isCeo) ...[
        const SizedBox(height: 12),
        const Text('Proposer un membre', style: TextStyle(fontWeight: FontWeight.bold, color: bwGold)),
        const Text('Seul le professeur crée les accès. Ta demande lui sera transmise.', style: TextStyle(fontSize: 12)),
        const SizedBox(height: 8),
        TextField(controller: memberName, decoration: const InputDecoration(labelText: 'Nom du membre')),
        const SizedBox(height: 8),
        DropdownButtonFormField<String>(
          value: memberPost,
          decoration: const InputDecoration(labelText: 'Poste souhaité'),
          items: posts.map((p) => DropdownMenuItem(value: p, child: Text(p))).toList(),
          onChanged: (v) => setState(() => memberPost = v ?? memberPost),
        ),
        const SizedBox(height: 8),
        FilledButton(
          onPressed: () async {
            try {
              await s.api.post('/company/proposals', {'name': memberName.text.trim(), 'post': memberPost});
              memberName.clear();
              await _load();
              if (mounted) toast(context, 'Demande envoyée au professeur');
            } catch (e) {
              if (mounted) handleError(context, s, e);
            }
          },
          child: const Text('Envoyer la demande'),
        ),
        if (proposals.isNotEmpty) const Padding(padding: EdgeInsets.only(top: 16, bottom: 4), child: Text('Mes demandes', style: TextStyle(fontWeight: FontWeight.bold))),
        for (final raw in proposals)
          Builder(builder: (context) {
            final p = Map<String, dynamic>.from(raw as Map);
            return ListTile(dense: true, title: Text('${p['name']} · ${p['post']}'), trailing: Text(labels[p['status']] ?? '${p['status']}'));
          }),
      ],
      StaffSection(session: s, data: d!, reload: _load, canAct: canAct),
    ]);
  }

  Widget _standingsTab() {
    final st = d!['standings'] as List<dynamic>;
    final medals = d!['medals'] as List<dynamic>;
    return ListView(padding: const EdgeInsets.all(12), children: [
      if (st.isEmpty) const Padding(padding: EdgeInsets.all(24), child: Center(child: Text('Le classement apparaîtra après la première année.'))),
      for (final raw in st)
        Builder(builder: (context) {
          final r = Map<String, dynamic>.from(raw as Map);
          return Card(
            color: r['me'] == true ? const Color(0xFF1B2A3D) : null,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  CircleAvatar(radius: 14, backgroundColor: colorFrom(r['color'] as String?), child: Text('${r['pos']}', style: const TextStyle(color: Colors.white, fontSize: 12))),
                  const SizedBox(width: 10),
                  Expanded(child: Text('${r['name']}', style: const TextStyle(fontWeight: FontWeight.bold))),
                  Text(pct(r['share'] as num)),
                ]),
                const SizedBox(height: 8),
                LinearProgressIndicator(value: ((r['share'] as num) / 100).clamp(0.0, 1.0).toDouble(), minHeight: 8, color: colorFrom(r['color'] as String?)),
              ]),
            ),
          );
        }),
      if (medals.isNotEmpty) const Padding(padding: EdgeInsets.only(top: 16, bottom: 6), child: Text('Palmarès', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16))),
      Wrap(children: [for (final m in medals) MedalChip(tier: (m as Map)['tier'] as String, title: '${m['title']}', subtitle: '${m['company']} · an ${m['year']}')]),
    ]);
  }

  Widget _reportsTab() {
    return ListView(padding: const EdgeInsets.all(16), children: [
      const Text('Rapport de mon entreprise', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: bwGold)),
      const SizedBox(height: 8),
      const Text('Le rapport reprend les résultats de chaque année, le classement, les événements et les médailles. Il se télécharge dans le navigateur.'),
      const SizedBox(height: 12),
      ReportButtons(session: s, companyId: company['id'] as int),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    if (d == null) {
      return Scaffold(
        appBar: AppBar(
          leading: usesStudentProfile && !readOnly
              ? IconButton(tooltip: 'Retour à mes parties', icon: const Icon(Icons.arrow_back), onPressed: _studentProfile)
              : null,
          actions: [IconButton(icon: const Icon(Icons.logout), onPressed: s.logout)],
        ),
        body: Center(child: error != null ? Padding(padding: const EdgeInsets.all(24), child: Text(error!)) : const BwLogo(size: 80)),
      );
    }
    final u = s.user ?? {};
    return DefaultTabController(
      length: 8,
      child: Scaffold(
        appBar: AppBar(
          leading: readOnly ? null : usesStudentProfile
              ? IconButton(tooltip: 'Retour à mes parties', icon: const Icon(Icons.arrow_back), onPressed: _studentProfile)
              : const Padding(padding: EdgeInsets.all(8), child: BwLogo(size: 32)),
          title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(company['name'] as String),
            Text('${u['name'] ?? ''} · ${u['post'] ?? ''}', style: const TextStyle(fontSize: 12)),
          ]),
          actions: readOnly ? [] : [
            if (help) IconButton(tooltip: 'Glossaire', icon: const Icon(Icons.menu_book), onPressed: _showGlossary),
            IconButton(tooltip: 'Thème', icon: const Icon(Icons.brightness_6), onPressed: s.toggleTheme),
            if (!usesStudentProfile) PopupMenuButton<String>(
              tooltip: 'Mon compte',
              icon: const Icon(Icons.manage_accounts_outlined),
              onSelected: (action) {
                if (action == 'profile') {
                  _studentProfile();
                } else {
                  changePasswordDialog(context, s);
                }
              },
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'profile', child: Text('Activer mon profil étudiant')),
                PopupMenuItem(value: 'password', child: Text('Changer mon mot de passe')),
              ],
            ),
            IconButton(tooltip: 'Se déconnecter', icon: const Icon(Icons.logout), onPressed: s.logout),
          ],
          bottom: const TabBar(isScrollable: true, tabs: [
            Tab(text: 'Tableau'),
            Tab(text: 'Dossiers'),
            Tab(text: 'Décisions'),
            Tab(text: 'Marché'),
            Tab(text: 'Équipe'),
            Tab(text: 'Conseil'),
            Tab(text: 'Classement'),
            Tab(text: 'Rapport'),
          ]),
        ),
        body: Column(children: [
          OfflineBanner(session: s),
          _header(),
          const Divider(height: 1),
          Expanded(
            child: TabBarView(children: [
              _dashboard(),
              DossiersTab(session: s, data: d!, reload: _load, canAct: canAct),
              _decisionTab(),
              readOnly ? const Center(child: Text('Non disponible en mode lecture.')) : MarketTab(session: s, canAct: canAct),
              _teamTab(),
              BoardTab(session: s, data: d!, reload: _load, canAct: canAct),
              _standingsTab(),
              readOnly ? const Center(child: Text('Les rapports se téléchargent depuis l’onglet Rapports du professeur.')) : _reportsTab(),
            ]),
          ),
        ]),
      ),
    );
  }
}
