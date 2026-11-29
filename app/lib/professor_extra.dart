import 'dart:async';
import 'package:flutter/material.dart';
import 'session.dart';
import 'theme.dart';
import 'widgets.dart';

const _postsD = ['PDG', 'Ressources humaines', 'Marketing', 'Finance', 'Production', 'Informatique', 'Commercial'];

class RulesTab extends StatefulWidget {
  final Session session;
  final int gameId;
  final Map<String, dynamic> game;
  final List<dynamic> companies;
  final Future<void> Function() reload;
  const RulesTab({super.key, required this.session, required this.gameId, required this.game, required this.companies, required this.reload});

  @override
  State<RulesTab> createState() => _RulesTabState();
}

class _RulesTabState extends State<RulesTab> {
  late final TextEditingController load;
  late final TextEditingController growth;
  late final TextEditingController years;
  bool seeded = false;

  Session get s => widget.session;
  Map<String, dynamic> get g => widget.game;

  @override
  void initState() {
    super.initState();
    load = TextEditingController(text: '${g['dossier_load']}');
    growth = TextEditingController(text: '${((g['board_growth'] as num) * 100).toStringAsFixed(0)}');
    years = TextEditingController(text: '${g['years']}');
  }

  Future<void> _set(Map<String, dynamic> body) async {
    try {
      await s.api.post('/games/${widget.gameId}/settings', body);
      await widget.reload();
    } catch (e) {
      if (mounted) handleError(context, s, e);
    }
  }

  Future<void> _announce() async {
    int? target;
    final text = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: const Text('Annonce flash'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            DropdownButtonFormField<int?>(
              value: target,
              decoration: const InputDecoration(labelText: 'Destinataire'),
              items: [const DropdownMenuItem<int?>(value: null, child: Text('Tout le monde')), for (final c in widget.companies) DropdownMenuItem<int?>(value: (c as Map)['id'] as int, child: Text(c['name'] as String))],
              onChanged: (v) => setD(() => target = v),
            ),
            TextField(controller: text, maxLines: 2, decoration: const InputDecoration(labelText: 'Message')),
          ]),
          actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')), FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Diffuser'))],
        ),
      ),
    );
    if (ok != true) return;
    try {
      await s.api.post('/games/${widget.gameId}/announce', {'text': text.text, 'companyId': target});
      if (mounted) toast(context, 'Annonce diffusée');
    } catch (e) {
      if (mounted) handleError(context, s, e);
    }
  }

  Future<void> _customDossier() async {
    int? target;
    String post = 'PDG';
    String kind = 'urgent';
    final title = TextEditingController();
    final body = TextEditingController();
    final ignoreRep = TextEditingController(text: '-3');
    final opts = List.generate(3, (_) => {for (final k in ['l', 'cash', 'rep', 'climate', 'attract', 'nextRep']) k: TextEditingController(text: k == 'l' ? '' : '0')});
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: const Text('Dossier personnalisé'),
          content: SizedBox(
            width: 480,
            child: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                DropdownButtonFormField<int?>(
                  value: target,
                  decoration: const InputDecoration(labelText: 'Entreprise ciblée'),
                  items: [const DropdownMenuItem<int?>(value: null, child: Text('Toutes les entreprises')), for (final c in widget.companies) DropdownMenuItem<int?>(value: (c as Map)['id'] as int, child: Text(c['name'] as String))],
                  onChanged: (v) => setD(() => target = v),
                ),
                DropdownButtonFormField<String>(value: post, decoration: const InputDecoration(labelText: 'Poste destinataire'), items: _postsD.map((p) => DropdownMenuItem(value: p, child: Text(p))).toList(), onChanged: (v) => setD(() => post = v ?? post)),
                DropdownButtonFormField<String>(
                  value: kind,
                  decoration: const InputDecoration(labelText: 'Type'),
                  items: const [DropdownMenuItem(value: 'routine', child: Text('Routine')), DropdownMenuItem(value: 'urgent', child: Text('Urgent')), DropdownMenuItem(value: 'strategique', child: Text('Stratégique')), DropdownMenuItem(value: 'piege', child: Text('Piège (affiché comme opportunité)'))],
                  onChanged: (v) => setD(() => kind = v ?? kind),
                ),
                TextField(controller: title, decoration: const InputDecoration(labelText: 'Titre')),
                TextField(controller: body, maxLines: 3, decoration: const InputDecoration(labelText: 'Situation')),
                const SizedBox(height: 8),
                for (var i = 0; i < opts.length; i++) ...[
                  Text('Option ${i + 1}', style: const TextStyle(fontWeight: FontWeight.bold, color: bwGold)),
                  TextField(controller: opts[i]['l'], decoration: const InputDecoration(labelText: 'Texte de l’option (vide = non utilisée)')),
                  Wrap(spacing: 8, children: [
                    for (final e in const {'cash': 'Trésorerie', 'rep': 'Réputation', 'climate': 'Climat', 'attract': 'Attractivité %', 'nextRep': 'Réput. an prochain'}.entries)
                      SizedBox(width: 105, child: TextField(controller: opts[i][e.key], keyboardType: const TextInputType.numberWithOptions(signed: true), decoration: InputDecoration(labelText: e.value, isDense: true))),
                  ]),
                ],
                const SizedBox(height: 8),
                TextField(controller: ignoreRep, keyboardType: const TextInputType.numberWithOptions(signed: true), decoration: const InputDecoration(labelText: 'Réputation si le dossier est ignoré')),
              ]),
            ),
          ),
          actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')), FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Envoyer'))],
        ),
      ),
    );
    if (ok != true) return;
    final options = <Map<String, dynamic>>[];
    for (final o in opts) {
      if (o['l']!.text.trim().isEmpty) continue;
      double v(String k) => parseNum(o[k]!.text) ?? 0;
      options.add({
        'l': o['l']!.text.trim(),
        'now': {'cash': v('cash'), 'rep': v('rep'), 'climate': v('climate'), 'attract': v('attract')},
        'next': {'rep': v('nextRep')},
      });
    }
    try {
      final r = await s.api.post('/games/${widget.gameId}/dossiers', {'companyId': target, 'post': post, 'kind': kind, 'title': title.text.trim(), 'body': body.text.trim(), 'options': options, 'ignore': {'rep': parseNum(ignoreRep.text) ?? 0}});
      await widget.reload();
      if (mounted) toast(context, 'Dossier envoyé à ${r['sent']} entreprise(s)');
    } catch (e) {
      if (mounted) handleError(context, s, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListView(padding: const EdgeInsets.all(16), children: [
      const Text('Dossiers de poste', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: bwGold)),
      const Text('Chaque poste reçoit chaque année plusieurs dossiers à traiter pendant le chrono. Ignorer un dossier a un coût.'),
      const SizedBox(height: 8),
      Row(children: [
        Expanded(child: TextField(controller: load, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Dossiers par poste et par année (0 à 20)'))),
        const SizedBox(width: 8),
        FilledButton(onPressed: () => _set({'dossier_load': int.tryParse(load.text) ?? 3}), child: const Text('Appliquer')),
      ]),
      const SizedBox(height: 8),
      DropdownButtonFormField<String>(
        value: (g['vacant_policy'] ?? 'cumul') as String,
        decoration: const InputDecoration(labelText: 'Poste sans titulaire'),
        items: const [DropdownMenuItem(value: 'cumul', child: Text('Ses dossiers retombent sur le PDG')), DropdownMenuItem(value: 'auto', child: Text('Traités par défaut, avec les conséquences d’un dossier ignoré'))],
        onChanged: (v) => _set({'vacant_policy': v}),
      ),
      const SizedBox(height: 8),
      Wrap(spacing: 8, runSpacing: 8, children: [
        FilledButton.icon(icon: const Icon(Icons.mail), label: const Text('Envoyer un dossier personnalisé'), onPressed: _customDossier),
        OutlinedButton.icon(icon: const Icon(Icons.campaign), label: const Text('Annonce flash'), onPressed: _announce),
      ]),
      const Divider(height: 32),
      const Text('Conseil d’administration', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: bwGold)),
      SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Conseil actif'), subtitle: const Text('Deux années de suite sous l’objectif : le conseil demande la révocation du PDG.'), value: g['board_on'] == 1, onChanged: (v) => _set({'board_on': v})),
      Row(children: [
        Expanded(child: TextField(controller: growth, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Croissance de valeur nette exigée par an (%)'))),
        const SizedBox(width: 8),
        FilledButton(onPressed: () => _set({'board_growth': parseNum(growth.text) ?? 3}), child: const Text('Appliquer')),
      ]),
      const Divider(height: 32),
      const Text('Durée de la partie', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: bwGold)),
      Row(children: [
        Expanded(child: TextField(controller: years, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Dernière année (modifiable à tout moment)'))),
        const SizedBox(width: 8),
        FilledButton(onPressed: () => _set({'years': int.tryParse(years.text) ?? g['years']}), child: const Text('Appliquer')),
      ]),
      SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Fin cachée'), subtitle: const Text('Les équipes ne voient pas combien d’années il reste. Les dettes sont payées à la clôture.'), value: g['hide_end'] == 1, onChanged: (v) => _set({'hide_end': v})),
    ]);
  }
}

class GradingTab extends StatefulWidget {
  final Session session;
  final int gameId;
  const GradingTab({super.key, required this.session, required this.gameId});

  @override
  State<GradingTab> createState() => _GradingTabState();
}

class _GradingTabState extends State<GradingTab> {
  Map<String, dynamic>? data;
  String? error;
  final Map<String, TextEditingController> w = {};
  final Map<int, TextEditingController> oral = {};

  Session get s => widget.session;
  static const _labels = {'results': 'Résultats', 'progression': 'Progression', 'social': 'Climat social', 'regularity': 'Régularité', 'strategy': 'Cohérence stratégique', 'board': 'Objectifs du conseil'};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final r = await s.api.get('/games/${widget.gameId}/grades');
      if (!mounted) return;
      setState(() {
        data = Map<String, dynamic>.from(r as Map);
        final weights = Map<String, dynamic>.from(data!['weights'] as Map);
        for (final k in _labels.keys) {
          w.putIfAbsent(k, () => TextEditingController()).text = '${weights[k]}';
        }
        for (final c in data!['companies'] as List<dynamic>) {
          for (final m in (c as Map)['members'] as List<dynamic>) {
            final id = (m as Map)['id'] ?? m['userId'];
            oral.putIfAbsent(id as int, () => TextEditingController()).text = m['oral'] == null ? '' : '${m['oral']}';
          }
        }
        error = null;
      });
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    }
  }

  Future<void> _save() async {
    try {
      await s.api.put('/games/${widget.gameId}/grading', {
        'weights': {for (final e in w.entries) e.key: parseNum(e.value.text) ?? 0},
        'oral': {for (final e in oral.entries) if (e.value.text.trim().isNotEmpty) '${e.key}': parseNum(e.value.text) ?? 0},
      });
      await _load();
      if (mounted) toast(context, 'Notation enregistrée');
    } catch (e) {
      if (mounted) handleError(context, s, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (data == null) return Center(child: error != null ? Text(error!) : const CircularProgressIndicator());
    final comps = (data!['companies'] as List<dynamic>).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    return ListView(padding: const EdgeInsets.all(12), children: [
      const Text('Pondération de la note', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: bwGold)),
      const Text('Les poids sont relatifs. La note d’équipe est sur 20. La note individuelle combine la note d’équipe (70 %), l’activité, l’évaluation des pairs et l’oral.'),
      const SizedBox(height: 8),
      Wrap(spacing: 8, runSpacing: 8, children: [for (final e in _labels.entries) SizedBox(width: 150, child: TextField(controller: w[e.key], keyboardType: TextInputType.number, decoration: InputDecoration(labelText: e.value, isDense: true)))]),
      const SizedBox(height: 8),
      Row(children: [FilledButton(onPressed: _save, child: const Text('Enregistrer pondération et notes orales')), const SizedBox(width: 8), OutlinedButton(onPressed: _load, child: const Text('Recalculer'))]),
      const SizedBox(height: 12),
      for (final c in comps)
        Card(
          child: ExpansionTile(
            title: Text('${c['company']} · ${c['grade']} / 20'),
            subtitle: Text('Rang ${c['rank']} · valeur finale ${fmt(c['finalNet'] as num)} · stratégie ${c['declaredStrategy'] == '' ? 'non déclarée' : c['declaredStrategy']}${c['coherence'] == null ? '' : ' (cohérence ${c['coherence']} %)'}'),
            childrenPadding: const EdgeInsets.all(12),
            children: [
              Wrap(spacing: 10, runSpacing: 4, children: [for (final e in (c['parts'] as Map).entries) Chip(label: Text('${_labels[e.key]} ${e.value} %'))]),
              for (final m in (c['members'] as List<dynamic>).map((e) => Map<String, dynamic>.from(e as Map)))
                ListTile(
                  dense: true,
                  title: Text('${m['name']} · ${m['post']}'),
                  subtitle: Text('Activité ${m['activity']} % · pairs ${m['peer'] ?? '-'} / 5 · note ${m['grade']} / 20'),
                  trailing: SizedBox(width: 80, child: TextField(controller: oral[(m['userId']) as int], keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Oral /20', isDense: true))),
                ),
            ],
          ),
        ),
    ]);
  }
}

class ProjectionScreen extends StatefulWidget {
  final Session session;
  final int gameId;
  const ProjectionScreen({super.key, required this.session, required this.gameId});

  @override
  State<ProjectionScreen> createState() => _ProjectionScreenState();
}

class _ProjectionScreenState extends State<ProjectionScreen> {
  Map<String, dynamic>? d;
  int offset = 0;
  Timer? _t;

  Session get s => widget.session;

  @override
  void initState() {
    super.initState();
    s.tick.addListener(_load);
    _t = Timer.periodic(const Duration(seconds: 5), (_) => _load());
    _load();
  }

  @override
  void dispose() {
    s.tick.removeListener(_load);
    _t?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final r = await s.api.get('/games/${widget.gameId}');
      if (!mounted) return;
      setState(() {
        d = Map<String, dynamic>.from(r as Map);
        offset = (r['serverNow'] as num).toInt() - DateTime.now().millisecondsSinceEpoch;
      });
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    if (d == null) return const Scaffold(body: Center(child: BwLogo(size: 120)));
    final g = Map<String, dynamic>.from(d!['game'] as Map);
    final results = (d!['results'] as List<dynamic>).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    final maxYear = results.isEmpty ? 0 : results.map((r) => r['year'] as int).reduce((a, b) => a > b ? a : b);
    final last = results.where((r) => r['year'] == maxYear).toList()..sort((a, b) => (a['pos'] as int).compareTo(b['pos'] as int));
    final colors = {for (final c in d!['companies'] as List<dynamic>) (c as Map)['id']: c['color']};
    final medals = (d!['medals'] as List<dynamic>).where((m) => (m as Map)['year'] == maxYear).take(8).toList();
    final ann = (d!['announcements'] as List<dynamic>).take(3).toList();
    return Scaffold(
      backgroundColor: bwBg,
      appBar: AppBar(backgroundColor: Colors.transparent, leading: IconButton(icon: const Icon(Icons.close), onPressed: () => Navigator.pop(context))),
      body: Padding(
        padding: const EdgeInsets.fromLTRB(32, 0, 32, 24),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            const BwLogo(size: 72),
            const SizedBox(width: 16),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('${g['name']}', style: const TextStyle(fontSize: 34, fontWeight: FontWeight.w900)), Text('${statusLabel(g['status'] as String)} · année ${g['year']}${g['hide_end'] == 1 && g['status'] != 'finished' ? '' : ' sur ${g['years']}'}', style: const TextStyle(fontSize: 18))])),
            Transform.scale(scale: 1.8, child: Countdown(status: g['status'] as String, endsAt: (g['ends_at'] as num?)?.toInt(), remainingMs: (g['remaining_ms'] as num?)?.toInt(), offset: offset)),
          ]),
          const SizedBox(height: 24),
          Expanded(
            child: last.isEmpty
                ? const Center(child: Text('Le classement apparaît après la première année.', style: TextStyle(fontSize: 22)))
                : ListView(children: [
                    for (final r in last)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Row(children: [
                          SizedBox(width: 60, child: Text('${r['pos']}', style: TextStyle(fontSize: 40, fontWeight: FontWeight.w900, color: r['pos'] == 1 ? bwGold : Colors.white70))),
                          SizedBox(width: 260, child: Text('${r['company']}', style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold))),
                          Expanded(child: TweenAnimationBuilder<double>(tween: Tween(begin: 0, end: ((r['share'] as num) / 100).clamp(0.0, 1.0).toDouble()), duration: const Duration(milliseconds: 900), builder: (c, v, _) => LinearProgressIndicator(value: v, minHeight: 26, color: colorFrom(colors[r['company_id']] as String?), backgroundColor: Colors.white12))),
                          SizedBox(width: 120, child: Text(pct(r['share'] as num), textAlign: TextAlign.right, style: const TextStyle(fontSize: 22))),
                          SizedBox(width: 180, child: Text(fmt(r['net'] as num?), textAlign: TextAlign.right, style: const TextStyle(fontSize: 18, color: Colors.white70))),
                        ]),
                      ),
                  ]),
          ),
          if (medals.isNotEmpty) Wrap(children: [for (final m in medals) MedalChip(tier: (m as Map)['tier'] as String, title: '${m['title']}', subtitle: '${m['company']}')]),
          for (final a in ann) Padding(padding: const EdgeInsets.only(top: 4), child: Row(children: [const Icon(Icons.campaign, color: bwGold), const SizedBox(width: 8), Expanded(child: Text('${(a as Map)['text']}', style: const TextStyle(fontSize: 18)))])),
        ]),
      ),
    );
  }
}
