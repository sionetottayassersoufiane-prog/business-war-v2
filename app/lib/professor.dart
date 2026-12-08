import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import 'api.dart';
import 'company.dart';
import 'professor_extra.dart';
import 'session.dart';
import 'theme.dart';
import 'widgets.dart';

class ProfessorHome extends StatefulWidget {
  final Session session;
  const ProfessorHome({super.key, required this.session});

  @override
  State<ProfessorHome> createState() => _ProfessorHomeState();
}

class _ProfessorHomeState extends State<ProfessorHome> {
  List<dynamic> games = [];
  bool loading = true;
  String? error;

  Session get s => widget.session;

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
      final r = await s.api.get('/games');
      if (!mounted) return;
      setState(() {
        games = r['games'] as List<dynamic>;
        loading = false;
        error = null;
      });
    } catch (e) {
      if (!mounted) return;
      if (e is ApiException && e.status == 401) {
        s.logout();
        return;
      }
      setState(() {
        loading = false;
        error = e.toString();
      });
    }
  }

  Future<void> _profile() async {
    final u = s.user ?? {};
    final name = TextEditingController(text: '${u['name'] ?? ''}');
    final un = TextEditingController(text: '${u['username'] ?? ''}');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Mon profil'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: name, decoration: const InputDecoration(labelText: 'Nom affiché')),
          const SizedBox(height: 10),
          TextField(controller: un, decoration: const InputDecoration(labelText: 'Identifiant')),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Enregistrer')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      final r = await s.api.put('/me', {'name': name.text, 'username': un.text});
      s.user = Map<String, dynamic>.from(r['user'] as Map);
      if (mounted) toast(context, 'Profil mis à jour');
    } catch (e) {
      if (mounted) handleError(context, s, e);
    }
  }

  Future<void> _inviteProfessors() async {
    var username = '';
    final confirmed = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Inviter des professeurs'),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Réserve un identifiant à un collègue. Son code est valable une semaine et utilisable une seule fois.'),
          const SizedBox(height: 12),
          TextField(autocorrect: false, decoration: const InputDecoration(labelText: 'Identifiant du collègue'),
            onChanged: (value) => username = value),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Annuler')),
          FilledButton(onPressed: () => Navigator.pop(ctx, username.trim()), child: const Text('Générer un code')),
        ],
      ),
    );
    if (confirmed == null || !mounted) return;
    try {
      final invitation = await s.api.post('/auth/professor-invitation', {'username': confirmed});
      final code = invitation['code'] as String;
      final details = 'Identifiant : ${invitation['username']}\nCode : $code';
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Code d’invitation professeur'),
          content: SelectableText(details),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Fermer')),
            FilledButton(onPressed: () async {
              await Clipboard.setData(ClipboardData(text: details));
              if (ctx.mounted) Navigator.pop(ctx);
            }, child: const Text('Copier le code')),
          ],
        ),
      );
    } catch (e) {
      if (mounted) handleError(context, s, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        leading: const Padding(padding: EdgeInsets.all(8), child: BwLogo(size: 32)),
        title: const Text('Mes parties'),
        actions: [
          IconButton(tooltip: 'Thème', icon: const Icon(Icons.brightness_6), onPressed: s.toggleTheme),
          IconButton(tooltip: 'Mon profil', icon: const Icon(Icons.manage_accounts), onPressed: _profile),
          IconButton(tooltip: 'Changer mon mot de passe', icon: const Icon(Icons.key), onPressed: () => changePasswordDialog(context, s)),
          IconButton(tooltip: 'Se déconnecter', icon: const Icon(Icons.logout), onPressed: s.logout),
        ],
      ),
      body: Column(children: [
        OfflineBanner(session: s),
        Expanded(
          child: loading
              ? const Center(child: CircularProgressIndicator())
              : error != null
                  ? Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(error!)))
                  : RefreshIndicator(
                      onRefresh: _load,
                      child: ListView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.fromLTRB(16, 24, 16, 40),
                        children: [
                          Center(child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 1150),
                            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                              ArenaBackdrop(child: Padding(
                                padding: const EdgeInsets.all(29),
                                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                  const Text('Espace professeur', style: TextStyle(color: bwTeal, fontWeight: FontWeight.w700, fontSize: 14)),
                                  const SizedBox(height: 9),
                                  const Text('Pilote tes parties', style: TextStyle(color: Colors.white, fontSize: 36, height: 1, letterSpacing: -1.5, fontWeight: FontWeight.w900)),
                                  const SizedBox(height: 13),
                                  const Text('Prépare la simulation, lance les années et suis le classement.', style: TextStyle(color: Color(0xFFE0E9F8), fontSize: 16)),
                                  const SizedBox(height: 24),
                                  Wrap(spacing: 12, runSpacing: 12, children: [
                                    FilledButton.icon(
                                      style: FilledButton.styleFrom(backgroundColor: bwLime, foregroundColor: bwBg),
                                      icon: const Icon(Icons.add),
                                      label: const Text('Nouvelle partie'),
                                      onPressed: () async {
                                        final created = await Navigator.push<bool>(context, MaterialPageRoute(builder: (_) => CreateGameScreen(session: s)));
                                        if (created == true) _load();
                                      },
                                    ),
                                    if (s.user?['canInviteProfessors'] == true)
                                      OutlinedButton.icon(
                                        style: OutlinedButton.styleFrom(foregroundColor: Colors.white,
                                          side: const BorderSide(color: Color(0xFF9CAFC7))),
                                        icon: const Icon(Icons.person_add_alt_1_outlined),
                                        label: const Text('Inviter des professeurs'),
                                        onPressed: _inviteProfessors,
                                      ),
                                    if (s.user?['canInviteProfessors'] == true &&
                                        const ['localhost', '127.0.0.1', '::1'].contains(Uri.base.host))
                                      OutlinedButton.icon(
                                        style: OutlinedButton.styleFrom(foregroundColor: Colors.white,
                                          side: const BorderSide(color: Color(0xFF9CAFC7))),
                                        icon: const Icon(Icons.public),
                                        label: const Text('Lien de classe'),
                                        onPressed: () => showDialog<void>(context: context,
                                          builder: (_) => _ClassLinkDialog(api: s.api)),
                                      ),
                                  ]),
                                ]),
                              )),
                              const SizedBox(height: 28),
                              Text('Parties', style: TextStyle(color: scheme.onSurface, fontSize: 24, letterSpacing: -.6, fontWeight: FontWeight.w800)),
                              const SizedBox(height: 12),
                              if (games.isEmpty)
                                const Card(child: Padding(
                                  padding: EdgeInsets.all(22),
                                  child: Text('Aucune partie pour le moment.'),
                                )),
                              for (final item in games) _gameCard(item as Map, scheme),
                            ]),
                          )),
                        ],
                      ),
                    ),
        ),
      ]),
    );
  }

  Future<void> _deleteGame(Map game) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Supprimer la partie ?'),
        content: Text('La partie « ${game['name']} » et ses résultats seront supprimés définitivement. Les étudiants garderont leur profil Arena.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Supprimer la partie')),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await s.api.delete('/games/${game['id']}');
      await _load();
      if (mounted) toast(context, 'Partie supprimée');
    } catch (e) {
      if (mounted) handleError(context, s, e);
    }
  }

  Widget _gameCard(Map game, ColorScheme scheme) {
    final running = game['status'] == 'running';
    return Card(
      margin: const EdgeInsets.only(bottom: 9),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
        leading: CircleAvatar(
          backgroundColor: scheme.primary.withAlpha(24),
          foregroundColor: scheme.primary,
          child: Icon(running ? Icons.play_arrow_rounded : Icons.stacked_line_chart_rounded),
        ),
        title: Text('${game['name']}', style: const TextStyle(fontWeight: FontWeight.w800)),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 5),
          child: Text('${game['theme']} · ${game['companies']} entreprises\n${statusLabel(game['status'] as String)} · Code ${game['code']}'),
        ),
        isThreeLine: true,
        trailing: PopupMenuButton<String>(
          tooltip: 'Actions de la partie',
          onSelected: (_) => _deleteGame(game),
          itemBuilder: (_) => const [
            PopupMenuItem(value: 'delete', child: Text('Supprimer la partie')),
          ],
        ),
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => GameScreen(session: s, gameId: game['id'] as int))),
      ),
    );
  }
}

class _ClassLinkDialog extends StatefulWidget {
  final Api api;
  const _ClassLinkDialog({required this.api});

  @override
  State<_ClassLinkDialog> createState() => _ClassLinkDialogState();
}

class _ClassLinkDialogState extends State<_ClassLinkDialog> {
  bool _busy = false;
  Map? _status;
  String? _error;
  Timer? _verification;
  int _retries = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _verification?.cancel();
    super.dispose();
  }

  Future<void> _load({bool activate = false, bool automatic = false, bool copy = false}) async {
    if (_busy) return;
    _verification?.cancel();
    if (!automatic) _retries = 0;
    setState(() => _busy = true);
    try {
      final result = activate ? await widget.api.post('/class-link') : await widget.api.get('/class-link');
      final status = result as Map;
      if (!mounted) return;
      setState(() {
        _status = status;
        _error = status['error'] as String?;
      });
      if (status['pending'] == true && _retries < 15) {
        _retries++;
        _verification = Timer(const Duration(seconds: 4), () => _load(automatic: true));
      }
      final link = _verifiedUrl(status);
      if (copy && link != null) {
        try {
          await Clipboard.setData(ClipboardData(text: link));
          if (mounted) toast(context, 'Lien vérifié et copié');
        } catch (_) {
          if (mounted) toast(context, 'Sélectionne le lien affiché pour le copier.');
        }
      }
    } catch (error) {
      if (mounted) setState(() {
        _status = null;
        _error = error.toString();
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String? _verifiedUrl(Map? status) {
    final candidate = status?['url'] as String?;
    return candidate != null && Uri.tryParse(candidate)?.scheme == 'https' ? candidate : null;
  }

  @override
  Widget build(BuildContext context) {
    final url = _verifiedUrl(_status);
    final approval = Uri.tryParse(_status?['approval'] as String? ?? '');
    return AlertDialog(
      title: const Text('Lien Internet de la classe'),
      content: SingleChildScrollView(child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Partage le lien public sécurisé affiché ici. Les étudiants l’ouvrent dans leur navigateur, même sur les données mobiles. Laisse Arena ouvert sur cet ordinateur.'),
          if (_busy) const Padding(padding: EdgeInsets.only(top: 16), child: Text('Vérification du lien…')),
          if (url != null && !_busy) ...[
            const Padding(padding: EdgeInsets.only(top: 16), child: Text('Page de connexion et temps réel vérifiés sur Internet.')),
            SelectableText(url),
          ],
          if (_error != null) Padding(
            padding: const EdgeInsets.only(top: 16), child: Text(_error!)),
          if (_status?['installTailscale'] == true)
            TextButton(
              onPressed: () => launchUrl(Uri.parse('https://tailscale.com/download')),
              child: const Text('Télécharger Tailscale'),
            ),
          if (approval?.scheme == 'https' && approval?.host == 'login.tailscale.com') ...[
            TextButton(onPressed: () => launchUrl(approval!), child: const Text('Autoriser le partage dans Tailscale')),
            SelectableText(approval.toString()),
          ],
        ],
      )),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Fermer la fenêtre')),
        TextButton(onPressed: _busy ? null : _load, child: const Text('Vérifier le lien')),
        if (url == null && _status?['canActivate'] == true)
          FilledButton(onPressed: _busy ? null : () => _load(activate: true), child: const Text('Activer le lien HTTPS')),
        if (url != null) FilledButton(onPressed: _busy ? null : () => _load(copy: true),
          child: const Text('Copier le lien')),
      ],
    );
  }
}

class _CompanyForm {
  final name = TextEditingController();
  final cash = TextEditingController(text: '1000000');
  final debt = TextEditingController(text: '0');
  final rep = TextEditingController(text: '50');
  final staff = TextEditingController(text: '50');
  String bot = '';

  void apply(List<int> v) {
    cash.text = '${v[0]}';
    debt.text = '${v[1]}';
    rep.text = '${v[2]}';
    staff.text = '${v[3]}';
  }

  void dispose() {
    name.dispose();
    cash.dispose();
    debt.dispose();
    rep.dispose();
    staff.dispose();
  }
}

const _themes = ['Ciment', 'Technologie', 'Finance', 'Tourisme', 'Commerce responsable', 'Boissons', 'Télécoms', 'Agro-industrie', 'Libre'];

const _profiles = <String, List<int>>{
  'Leader installé': [1500000, 200000, 70, 70],
  'Challenger': [1000000, 500000, 55, 50],
  'Nouvel entrant': [600000, 300000, 40, 25],
  'Entreprise en difficulté': [300000, 1200000, 35, 60],
};

class CreateGameScreen extends StatefulWidget {
  final Session session;
  const CreateGameScreen({super.key, required this.session});

  @override
  State<CreateGameScreen> createState() => _CreateGameScreenState();
}

class _CreateGameScreenState extends State<CreateGameScreen> {
  final name = TextEditingController();
  final years = TextEditingController(text: '6');
  final minutes = TextEditingController(text: '10');
  final market = TextEditingController(text: '6000000');
  final growth = TextEditingController(text: '3');
  final briefing = TextEditingController();
  final notes = TextEditingController();
  String theme = 'Ciment';
  String level = 'complet';
  bool help = false;
  bool hideEnd = false;
  bool boardOn = true;
  String vacant = 'cumul';
  final dossierLoad = TextEditingController(text: '3');
  final boardGrowth = TextEditingController(text: '3');
  final List<_CompanyForm> cs = [];
  bool busy = false;

  Session get s => widget.session;

  @override
  void initState() {
    super.initState();
    _setCount(3);
  }

  void _setCount(int n) {
    n = math.max(2, math.min(20, n));
    while (cs.length < n) {
      final f = _CompanyForm();
      f.name.text = 'Entreprise ${String.fromCharCode(65 + (cs.length % 26))}${cs.length >= 26 ? cs.length ~/ 26 : ''}';
      cs.add(f);
    }
    while (cs.length > n) {
      cs.removeLast().dispose();
    }
    setState(() {});
  }

  Future<void> _submit() async {
    final body = {
      'name': name.text.trim(),
      'theme': theme,
      'level': level,
      'help': help,
      'notes': notes.text,
      'dossierLoad': int.tryParse(dossierLoad.text) ?? 3,
      'vacantPolicy': vacant,
      'hideEnd': hideEnd,
      'boardOn': boardOn,
      'boardGrowth': parseNum(boardGrowth.text) ?? 3,
      'years': int.tryParse(years.text) ?? 6,
      'yearSeconds': ((parseNum(minutes.text) ?? 10) * 60).round(),
      'marketBase': parseNum(market.text) ?? 6000000,
      'growth': parseNum(growth.text) ?? 3,
      'briefing': briefing.text,
      'companies': cs
          .map((c) => {
                'name': c.name.text.trim(),
                'cash': parseNum(c.cash.text) ?? 1000000,
                'debt': parseNum(c.debt.text) ?? 0,
                'reputation': parseNum(c.rep.text) ?? 50,
                'workforce': int.tryParse(c.staff.text) ?? 50,
                'bot': c.bot,
              })
          .toList(),
    };
    setState(() => busy = true);
    try {
      final r = await s.api.post('/games', body);
      final creds = (r['credentials'] as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
      if (!mounted) return;
      await showCredentials(context, creds, title: 'Accès des PDG. Code de la partie : ${r['code']}');
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) handleError(context, s, e);
    }
    if (mounted) setState(() => busy = false);
  }

  Widget _num(TextEditingController c, String label, {double width = 150}) => SizedBox(
        width: width,
        child: TextField(controller: c, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: label, isDense: true)),
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Nouvelle partie')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextField(controller: name, decoration: const InputDecoration(labelText: 'Nom de la partie')),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            value: theme,
            decoration: const InputDecoration(labelText: 'Thème / secteur'),
            items: _themes.map((t) => DropdownMenuItem(value: t, child: Text(t))).toList(),
            onChanged: (v) => setState(() => theme = v ?? theme),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            value: level,
            decoration: const InputDecoration(labelText: 'Niveau de difficulté'),
            items: const [
              DropdownMenuItem(value: 'decouverte', child: Text('Découverte : 4 décisions')),
              DropdownMenuItem(value: 'complet', child: Text('Complet : 14 décisions, crédit, personnel, capacité')),
            ],
            onChanged: (v) => setState(() => level = v ?? level),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Aide pédagogique « Comprendre »'),
            subtitle: const Text('Éteinte par défaut : les équipes n’ont aucune aide. Tu peux l’activer à tout moment.'),
            value: help,
            onChanged: (v) => setState(() => help = v),
          ),
          Wrap(spacing: 12, runSpacing: 12, children: [
            _num(dossierLoad, 'Dossiers par poste et par an'),
            _num(boardGrowth, 'Objectif du conseil (% par an)'),
          ]),
          SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Conseil d’administration actif'), value: boardOn, onChanged: (v) => setState(() => boardOn = v)),
          SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Fin de partie cachée'), subtitle: const Text('Les équipes ne savent pas combien d’années il reste.'), value: hideEnd, onChanged: (v) => setState(() => hideEnd = v)),
          DropdownButtonFormField<String>(
            value: vacant,
            decoration: const InputDecoration(labelText: 'Poste sans titulaire'),
            items: const [DropdownMenuItem(value: 'cumul', child: Text('Ses dossiers retombent sur le PDG')), DropdownMenuItem(value: 'auto', child: Text('Traités par défaut avec pénalité'))],
            onChanged: (v) => setState(() => vacant = v ?? vacant),
          ),
          const SizedBox(height: 8),
          Wrap(spacing: 12, runSpacing: 12, children: [
            _num(years, 'Nombre d’années'),
            _num(minutes, 'Durée d’une année (min)'),
            _num(market, 'Marché total / an'),
            _num(growth, 'Croissance (%)'),
          ]),
          const SizedBox(height: 12),
          TextField(controller: briefing, maxLines: 3, decoration: const InputDecoration(labelText: 'Message de lancement (année 1)')),
          const SizedBox(height: 12),
          TextField(controller: notes, maxLines: 3, decoration: const InputDecoration(labelText: 'Consignes pédagogiques (visibles seulement si l’aide est activée)')),
          const SizedBox(height: 16),
          Row(children: [
            const Expanded(child: Text('Nombre d’entreprises', style: TextStyle(fontWeight: FontWeight.bold))),
            IconButton(onPressed: () => _setCount(cs.length - 1), icon: const Icon(Icons.remove_circle_outline)),
            Text('${cs.length}', style: const TextStyle(fontSize: 18)),
            IconButton(onPressed: () => _setCount(cs.length + 1), icon: const Icon(Icons.add_circle_outline)),
          ]),
          for (var i = 0; i < cs.length; i++)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Expanded(child: TextField(controller: cs[i].name, decoration: const InputDecoration(labelText: 'Nom de l’entreprise', isDense: true))),
                    PopupMenuButton<String>(
                      tooltip: 'Profil de départ',
                      icon: const Icon(Icons.tune),
                      onSelected: (k) => setState(() => cs[i].apply(_profiles[k]!)),
                      itemBuilder: (_) => _profiles.keys.map((k) => PopupMenuItem(value: k, child: Text(k))).toList(),
                    ),
                  ]),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<String>(
                    value: cs[i].bot,
                    decoration: const InputDecoration(labelText: 'Joueur', isDense: true),
                    items: const [
                      DropdownMenuItem(value: '', child: Text('Équipe d’élèves')),
                      DropdownMenuItem(value: 'agressif', child: Text('IA agressive')),
                      DropdownMenuItem(value: 'prudent', child: Text('IA prudente')),
                      DropdownMenuItem(value: 'imitateur', child: Text('IA imitatrice')),
                    ],
                    onChanged: (v) => setState(() => cs[i].bot = v ?? ''),
                  ),
                  const SizedBox(height: 8),
                  Wrap(spacing: 10, runSpacing: 10, children: [
                    _num(cs[i].cash, 'Trésorerie', width: 130),
                    _num(cs[i].debt, 'Dette', width: 130),
                    _num(cs[i].rep, 'Réputation (0-100)', width: 130),
                    _num(cs[i].staff, 'Effectif', width: 110),
                  ]),
                ]),
              ),
            ),
          const SizedBox(height: 16),
          FilledButton(onPressed: busy ? null : _submit, child: Padding(padding: const EdgeInsets.all(12), child: Text(busy ? 'Création…' : 'Créer la partie et générer les accès PDG'))),
        ],
      ),
    );
  }
}

const _presets = <String, Map<String, num>>{
  'Personnalisé': {'m': 0, 'a': 0, 'c': 0, 'cash': 0, 'rep': 0, 'cl': 0},
  'Ralentissement économique': {'m': -15, 'a': 0, 'c': 0, 'cash': 0, 'rep': 0, 'cl': 0},
  'Krach boursier': {'m': -20, 'a': 0, 'c': 0, 'cash': -100000, 'rep': 0, 'cl': -3},
  'Contrôle fiscal': {'m': 0, 'a': 0, 'c': 0, 'cash': -200000, 'rep': -4, 'cl': 0},
  'Faillite d’un gros client': {'m': 0, 'a': 0, 'c': 0, 'cash': -300000, 'rep': -3, 'cl': 0},
  'Cyberattaque': {'m': 0, 'a': -5, 'c': 0, 'cash': -150000, 'rep': -10, 'cl': 0},
  'Rappel de produit': {'m': 0, 'a': -10, 'c': 8, 'cash': 0, 'rep': -12, 'cl': 0},
  'Succès viral': {'m': 0, 'a': 25, 'c': 0, 'cash': 0, 'rep': 5, 'cl': 0},
  'Rupture d’approvisionnement': {'m': 0, 'a': -20, 'c': 10, 'cash': 0, 'rep': 0, 'cl': 0},
  'Grève': {'m': 0, 'a': -10, 'c': 5, 'cash': 0, 'rep': -3, 'cl': -20},
  'Subvention': {'m': 0, 'a': 0, 'c': 0, 'cash': 300000, 'rep': 0, 'cl': 0},
  'Gros contrat': {'m': 0, 'a': 15, 'c': 0, 'cash': 200000, 'rep': 3, 'cl': 0},
};

const _macroPresets = <String, Map<String, dynamic>>{
  'Retour à la normale': {'i': 0.0, 't': 25.0, 'd': 1.0, 'c': 1.0, 'w': 1.0, 'l': false, 'n': ''},
  'Crise bancaire': {'i': 4.0, 't': 25.0, 'd': 0.92, 'c': 1.0, 'w': 1.0, 'l': true, 'n': 'Crise bancaire : taux en hausse, crédit bloqué'},
  'Récession': {'i': 1.0, 't': 25.0, 'd': 0.85, 'c': 1.0, 'w': 1.0, 'l': false, 'n': 'Récession'},
  'Inflation': {'i': 2.0, 't': 25.0, 'd': 0.97, 'c': 1.15, 'w': 1.04, 'l': false, 'n': 'Inflation : matières et salaires en hausse'},
  'Dévaluation': {'i': 3.0, 't': 25.0, 'd': 0.95, 'c': 1.12, 'w': 1.0, 'l': false, 'n': 'Dévaluation : importations plus chères'},
  'Choc énergétique': {'i': 0.0, 't': 25.0, 'd': 0.97, 'c': 1.2, 'w': 1.0, 'l': false, 'n': 'Flambée du coût de l’énergie'},
  'Hausse des impôts': {'i': 0.0, 't': 35.0, 'd': 1.0, 'c': 1.0, 'w': 1.0, 'l': false, 'n': 'Réforme fiscale'},
  'Relance économique': {'i': -2.0, 't': 20.0, 'd': 1.08, 'c': 1.0, 'w': 1.0, 'l': false, 'n': 'Plan de relance : taux bas, impôts allégés'},
};

class GameScreen extends StatefulWidget {
  final Session session;
  final int gameId;
  const GameScreen({super.key, required this.session, required this.gameId});

  @override
  State<GameScreen> createState() => _GameScreenState();
}

class _GameScreenState extends State<GameScreen> {
  Map<String, dynamic>? d;
  List<dynamic> accounts = [];
  List<dynamic> history = [];
  int offset = 0;
  final briefing = TextEditingController();
  final notes = TextEditingController();
  final mFrom = TextEditingController(text: '1');
  final mTo = TextEditingController(text: '1');
  final mInterest = TextEditingController(text: '0');
  final mTax = TextEditingController(text: '25');
  final mDemand = TextEditingController(text: '1');
  final mCogs = TextEditingController(text: '1');
  final mWage = TextEditingController(text: '1');
  final mNote = TextEditingController();
  bool mBlocked = false;
  bool seeded = false;
  String? error;

  Session get s => widget.session;
  Map<String, dynamic> get g => Map<String, dynamic>.from(d!['game'] as Map);
  List<dynamic> get companies => d!['companies'] as List<dynamic>;
  int get gid => widget.gameId;

  @override
  void initState() {
    super.initState();
    s.tick.addListener(_load);
    _load();
  }

  @override
  void dispose() {
    s.tick.removeListener(_load);
    briefing.dispose();
    notes.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final r = await s.api.get('/games/$gid');
      final a = await s.api.get('/games/$gid/accounts');
      final h = await s.api.get('/games/$gid/history');
      if (!mounted) return;
      setState(() {
        d = Map<String, dynamic>.from(r as Map);
        accounts = a['accounts'] as List<dynamic>;
        history = h['history'] as List<dynamic>;
        offset = (r['serverNow'] as num).toInt() - DateTime.now().millisecondsSinceEpoch;
        error = null;
        if (!seeded) {
          briefing.text = (g['briefing'] ?? '') as String;
          notes.text = (g['notes'] ?? '') as String;
          mFrom.text = '${math.max(1, g['year'] as int)}';
          mTo.text = mFrom.text;
          seeded = true;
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

  Future<void> _call(Future<dynamic> Function() f) async {
    try {
      await f();
      await _load();
    } catch (e) {
      if (mounted) handleError(context, s, e);
    }
  }

  Future<void> _act(String path, [Map<String, dynamic>? body]) => _call(() => s.api.post('/games/$gid/$path', body ?? {}));

  Future<void> _confirm(String title, String text, VoidCallback onYes) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(text),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Confirmer')),
        ],
      ),
    );
    if (ok == true) onYes();
  }

  Future<void> _showCred(Map<String, dynamic> r) async {
    if (!mounted) return;
    await showCredentials(context, [r]);
  }

  Future<void> _companyAccess(int cid) async {
    final route = '/games/$gid/companies/$cid';
    try {
      final r = Map<String, dynamic>.from(await s.api.get('$route/access') as Map);
      if (!mounted) return;
      if (r['password'] != null) {
        await _showCred(r);
        return;
      }
      final personal = r['personal'] == true;
      final reset = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text('Accès de ${r['company']}'),
          content: SelectableText('Identifiant : ${r['username']}\nCode de la partie : ${r['gameCode']}\n\n'
            '${personal ? 'Le PDG se connecte avec son profil étudiant.' : 'Un nouveau code provisoire remplacera le mot de passe actuel.'}'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Fermer')),
            if (!personal) FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Générer un nouveau code')),
          ],
        ),
      );
      if (reset == true && mounted) {
        final generated = await s.api.post('$route/reset-password');
        await _showCred(Map<String, dynamic>.from(generated as Map));
        if (mounted) await _load();
      }
    } catch (e) {
      if (mounted) handleError(context, s, e);
    }
  }

  Widget _controls() {
    final st = g['status'] as String;
    final buttons = <Widget>[];
    if (st == 'draft') {
      buttons.add(FilledButton.icon(icon: const Icon(Icons.play_arrow), label: const Text('Démarrer la partie'), onPressed: () => _confirm('Démarrer', 'L’année 1 démarre maintenant et le chrono tourne.', () => _act('start', {'briefing': briefing.text}))));
    }
    if (st == 'running') buttons.add(OutlinedButton.icon(icon: const Icon(Icons.pause), label: const Text('Pause'), onPressed: () => _act('pause')));
    if (st == 'paused') buttons.add(FilledButton.icon(icon: const Icon(Icons.play_arrow), label: const Text('Reprendre'), onPressed: () => _act('resume')));
    if (st == 'running' || st == 'paused') {
      buttons.add(OutlinedButton(onPressed: () => _act('extend', {'seconds': 60}), child: const Text('+1 min')));
      buttons.add(OutlinedButton(onPressed: () => _act('extend', {'seconds': -60}), child: const Text('−1 min')));
      buttons.add(FilledButton.tonal(onPressed: () => _confirm('Clôturer l’année', 'Les décisions sont figées et les résultats calculés maintenant.', () => _act('close-year')), child: const Text('Clôturer l’année')));
    }
    if (st == 'between') {
      buttons.add(FilledButton.icon(
        icon: const Icon(Icons.skip_next),
        label: const Text('Lancer l’année suivante'),
        onPressed: () async {
          final t = await askText(context, 'Instructions de l’année ${(g['year'] as int) + 1}', 'État du marché, consignes, contexte…', lines: 5);
          if (t != null) _act('next-year', {'briefing': t});
        },
      ));
    }
    if (st != 'finished' && st != 'draft') buttons.add(TextButton(onPressed: () => _confirm('Terminer la partie', 'La partie est close définitivement et les médailles finales sont attribuées.', () => _act('finish')), child: const Text('Terminer la partie')));
    buttons.add(TextButton(onPressed: () => _act('block-all', {'blocked': true}), child: const Text('Tout bloquer')));
    buttons.add(TextButton(onPressed: () => _act('block-all', {'blocked': false}), child: const Text('Tout débloquer')));
    return Wrap(spacing: 8, runSpacing: 8, children: buttons);
  }

  Widget _pilotage() {
    final st = g['status'] as String;
    return ListView(padding: const EdgeInsets.all(16), children: [
      ArenaBackdrop(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${g['theme']}', style: const TextStyle(color: bwTeal, fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            Text('${g['name']}', style: const TextStyle(color: Colors.white, fontSize: 34, height: 1.05, letterSpacing: -1.3, fontWeight: FontWeight.w900)),
            const SizedBox(height: 8),
            Text('${statusLabel(st)} · année ${g['year']} sur ${g['years']} · ${g['level'] == 'decouverte' ? 'Découverte' : 'Complet'}', style: const TextStyle(color: Color(0xFFD8E7FC))),
            const SizedBox(height: 4),
            SelectableText('Code de la partie : ${g['code']}', style: const TextStyle(color: bwGold, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            Countdown(status: st, endsAt: (g['ends_at'] as num?)?.toInt(), remainingMs: (g['remaining_ms'] as num?)?.toInt(), offset: offset),
            const SizedBox(height: 12),
            Theme(data: bwDarkTheme(), child: _controls()),
          ]),
        ),
      ),
      const SizedBox(height: 8),
      TextField(controller: briefing, maxLines: 4, decoration: const InputDecoration(labelText: 'Message affiché aux équipes')),
      Align(alignment: Alignment.centerRight, child: TextButton(onPressed: () => _act('briefing', {'briefing': briefing.text}), child: const Text('Publier le message'))),
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: const Text('Aide pédagogique « Comprendre »'),
        subtitle: const Text('Explications des décisions, glossaire, avertissements avant l’envoi et lecture des résultats.'),
        value: g['help'] == 1,
        onChanged: (v) => _act('settings', {'help': v}),
      ),
      TextField(controller: notes, maxLines: 3, decoration: const InputDecoration(labelText: 'Consignes pédagogiques (affichées si l’aide est activée)')),
      Align(alignment: Alignment.centerRight, child: TextButton(onPressed: () => _act('settings', {'notes': notes.text}), child: const Text('Enregistrer les consignes'))),
      const SizedBox(height: 8),
      const Text('Décisions de l’année en cours', style: TextStyle(fontWeight: FontWeight.bold)),
      for (final c in companies) _companyRow(Map<String, dynamic>.from(c as Map)),
    ]);
  }

  Widget _companyRow(Map<String, dynamic> c) {
    final dec = c['decision'] as Map?;
    String txt = 'Aucune décision';
    Color col = bwRed;
    if (dec != null && dec['submitted'] == 1) {
      txt = 'Envoyées par ${dec['updated_by']}';
      col = bwTeal;
    } else if (dec != null) {
      txt = 'Brouillon (${dec['updated_by']})';
      col = bwGold;
    }
    if (c['bankrupt'] == 1) {
      txt = 'En faillite';
      col = bwRed;
    }
    return Card(
      child: ListTile(
        leading: CircleAvatar(backgroundColor: colorFrom(c['color'] as String?), child: Text((c['name'] as String)[0], style: const TextStyle(color: Colors.white))),
        title: Text(c['name'] as String),
        subtitle: Text(txt, style: TextStyle(color: col)),
        trailing: Row(mainAxisSize: MainAxisSize.min, children: [
          if (c['blocked'] == 1) const Icon(Icons.lock, size: 18, color: bwRed),
          const SizedBox(width: 6),
          Icon(Icons.circle, size: 12, color: c['online'] == true ? bwTeal : Colors.grey),
        ]),
      ),
    );
  }

  Widget _entreprises() {
    return ListView(padding: const EdgeInsets.all(12), children: [
      for (final raw in companies)
        Builder(builder: (context) {
          final c = Map<String, dynamic>.from(raw as Map);
          final cid = c['id'] as int;
          return Card(
            child: ExpansionTile(
              leading: CircleAvatar(backgroundColor: colorFrom(c['color'] as String?), child: Text((c['name'] as String)[0], style: const TextStyle(color: Colors.white))),
              title: Text(c['name'] as String),
              subtitle: Text('${c['bot'] != null ? 'IA ${c['bot']}' : 'Compte PDG : ${c['ceoUsername']}'}${c['bankrupt'] == 1 ? ' · FAILLITE' : ''}${(c['strikes'] ?? 0) > 0 ? ' · conseil : ${c['strikes']} échec(s)' : ''}'),
              childrenPadding: const EdgeInsets.all(12),
              children: [
                Wrap(spacing: 8, runSpacing: 8, children: [
                  StatTile(label: 'Trésorerie', value: fmt(c['cash'] as num), icon: Icons.account_balance_wallet),
                  StatTile(label: 'Dette', value: fmt(c['debt'] as num), icon: Icons.money_off),
                  StatTile(label: 'Réputation', value: (c['reputation'] as num).toStringAsFixed(0), icon: Icons.star),
                  StatTile(label: 'Part de marché', value: pct(c['share'] as num), icon: Icons.pie_chart),
                  StatTile(label: 'Climat social', value: (c['climate'] as num).toStringAsFixed(0), icon: Icons.groups),
                  StatTile(label: 'Effectif', value: '${c['workforce']}', icon: Icons.badge),
                  StatTile(label: 'Capacité', value: fmt(c['capacity'] as num), icon: Icons.factory),
                ]),
                const SizedBox(height: 8),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  OutlinedButton(onPressed: () => _act('block', {'companyId': cid, 'blocked': c['blocked'] != 1}), child: Text(c['blocked'] == 1 ? 'Débloquer' : 'Bloquer')),
                  if (c['bot'] == null)
                    OutlinedButton(onPressed: () => _companyAccess(cid), child: const Text('Identifiant et code PDG')),
                  OutlinedButton(onPressed: () => _editCompany(c), child: const Text('Modifier les valeurs')),
                  OutlinedButton(onPressed: () => _newMedal(cid), child: const Text('Décerner une médaille')),
                  OutlinedButton(onPressed: () => Navigator.push(this.context, MaterialPageRoute(builder: (_) => CompanyScreen(session: s, viewGameId: gid, viewCompanyId: cid))), child: const Text('Voir comme le groupe')),
                  if (c['board_alert'] == 1) FilledButton.tonal(onPressed: () => _revoke(c), child: const Text('Révoquer le PDG')),
                ]),
              ],
            ),
          );
        }),
    ]);
  }

  Future<void> _revoke(Map<String, dynamic> c) async {
    final members = accounts.where((a) => (a as Map)['company_id'] == c['id'] && a['role'] == 'member').toList();
    if (members.isEmpty) {
      if (mounted) toast(context, 'Crée d’abord un accès membre pour cette entreprise (onglet Comptes).');
      return;
    }
    int? succ = (members.first as Map)['id'] as int;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: Text('Révoquer le PDG de ${c['name']}'),
          content: DropdownButtonFormField<int>(value: succ, decoration: const InputDecoration(labelText: 'Nouveau PDG'), items: [for (final m in members) DropdownMenuItem<int>(value: (m as Map)['id'] as int, child: Text('${m['name']}'))], onChanged: (v) => setD(() => succ = v)),
          actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')), FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Révoquer'))],
        ),
      ),
    );
    if (ok != true) return;
    await _call(() => s.api.post('/games/$gid/companies/${c['id']}/revoke-ceo', {'successorId': succ}));
  }

  Future<void> _editCompany(Map<String, dynamic> c) async {
    final fields = <String, TextEditingController>{
      'cash': TextEditingController(text: (c['cash'] as num).round().toString()),
      'debt': TextEditingController(text: (c['debt'] as num).round().toString()),
      'reputation': TextEditingController(text: (c['reputation'] as num).round().toString()),
      'workforce': TextEditingController(text: '${c['workforce']}'),
      'climate': TextEditingController(text: (c['climate'] as num).round().toString()),
      'capacity': TextEditingController(text: (c['capacity'] as num).round().toString()),
    };
    const labels = {'cash': 'Trésorerie', 'debt': 'Dette', 'reputation': 'Réputation', 'workforce': 'Effectif', 'climate': 'Climat social', 'capacity': 'Capacité'};
    bool bankrupt = c['bankrupt'] == 1;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: Text('Modifier ${c['name']}'),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              for (final e in fields.entries) TextField(controller: e.value, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: labels[e.key])),
              SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('En faillite'), value: bankrupt, onChanged: (v) => setD(() => bankrupt = v)),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Enregistrer')),
          ],
        ),
      ),
    );
    if (ok != true) return;
    await _call(() => s.api.put('/games/$gid/companies/${c['id']}', {for (final e in fields.entries) e.key: parseNum(e.value.text) ?? 0, 'bankrupt': bankrupt}));
  }

  Widget _numField(TextEditingController c, String label, {double width = 140}) =>
      SizedBox(width: width, child: TextField(controller: c, keyboardType: const TextInputType.numberWithOptions(signed: true, decimal: true), decoration: InputDecoration(labelText: label, isDense: true)));

  Widget _economie() {
    final macros = d!['macros'] as List<dynamic>;
    return ListView(padding: const EdgeInsets.all(12), children: [
      const Text('Environnement économique', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: bwGold)),
      const Text('Tu règles ici les années à venir : taux d’intérêt, impôts, demande, coût des matières, salaires et accès au crédit. Utilise un préréglage ou règle tout à la main.'),
      const SizedBox(height: 8),
      Wrap(spacing: 8, runSpacing: 4, children: [
        for (final e in _macroPresets.entries)
          ActionChip(
            label: Text(e.key),
            onPressed: () => setState(() {
              final p = e.value;
              mInterest.text = '${p['i']}';
              mTax.text = '${p['t']}';
              mDemand.text = '${p['d']}';
              mCogs.text = '${p['c']}';
              mWage.text = '${p['w']}';
              mBlocked = p['l'] as bool;
              mNote.text = p['n'] as String;
            }),
          ),
      ]),
      const SizedBox(height: 12),
      Wrap(spacing: 10, runSpacing: 10, children: [
        _numField(mFrom, 'De l’année', width: 110),
        _numField(mTo, 'À l’année', width: 110),
        _numField(mInterest, 'Taux (± points)'),
        _numField(mTax, 'Impôt (%)'),
        _numField(mDemand, 'Demande (×)'),
        _numField(mCogs, 'Matières (×)'),
        _numField(mWage, 'Salaires (×)'),
      ]),
      SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Crédit bloqué (aucun nouvel emprunt)'), value: mBlocked, onChanged: (v) => setState(() => mBlocked = v)),
      TextField(controller: mNote, decoration: const InputDecoration(labelText: 'Note (apparaît dans les rapports)')),
      const SizedBox(height: 8),
      FilledButton(
        onPressed: () => _call(() => s.api.put('/games/$gid/macro', {
              'fromYear': int.tryParse(mFrom.text) ?? 1,
              'toYear': int.tryParse(mTo.text) ?? 1,
              'interest_add': (parseNum(mInterest.text) ?? 0) / 100,
              'tax_rate': (parseNum(mTax.text) ?? 25) / 100,
              'demand_mult': parseNum(mDemand.text) ?? 1,
              'cogs_mult': parseNum(mCogs.text) ?? 1,
              'wage_mult': parseNum(mWage.text) ?? 1,
              'loans_blocked': mBlocked,
              'note': mNote.text,
            })),
        child: const Padding(padding: EdgeInsets.all(10), child: Text('Appliquer à ces années')),
      ),
      const SizedBox(height: 16),
      const Text('Années déjà réglées', style: TextStyle(fontWeight: FontWeight.bold)),
      if (macros.isEmpty) const Padding(padding: EdgeInsets.all(8), child: Text('Aucun réglage : environnement normal.')),
      for (final raw in macros)
        Builder(builder: (context) {
          final m = Map<String, dynamic>.from(raw as Map);
          return Card(
            child: ListTile(
              title: Text('Année ${m['year']} · ${m['note'] ?? ''}'),
              subtitle: Text('Taux ${((m['interest_add'] as num) * 100).toStringAsFixed(1)} pt · impôt ${((m['tax_rate'] as num) * 100).toStringAsFixed(0)} % · demande ×${m['demand_mult']} · matières ×${m['cogs_mult']} · salaires ×${m['wage_mult']} · crédit ${m['loans_blocked'] == 1 ? 'bloqué' : 'ouvert'}'),
              trailing: IconButton(icon: const Icon(Icons.delete_outline), onPressed: () => _call(() => s.api.delete('/games/$gid/macro/${m['year']}'))),
            ),
          );
        }),
    ]);
  }

  Future<void> _newEvent() async {
    String? target;
    String preset = 'Personnalisé';
    final year = TextEditingController(text: '${math.max(1, g['year'] as int)}');
    final title = TextEditingController();
    final desc = TextEditingController();
    final fx = <String, TextEditingController>{for (final k in ['m', 'a', 'c', 'cash', 'rep', 'cl']) k: TextEditingController(text: '0')};
    const fxLabels = {
      'm': 'Demande du marché (%)',
      'a': 'Attractivité (%)',
      'c': 'Coûts (%)',
      'cash': 'Trésorerie (±)',
      'rep': 'Réputation (± points)',
      'cl': 'Climat social (± points)',
    };
    bool announced = true;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: const Text('Nouvel événement ou crise'),
          content: SizedBox(
            width: 460,
            child: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                DropdownButtonFormField<String?>(
                  value: target,
                  decoration: const InputDecoration(labelText: 'Cible'),
                  items: [
                    const DropdownMenuItem<String?>(value: null, child: Text('Tout le marché')),
                    for (final c in companies) DropdownMenuItem<String?>(value: '${(c as Map)['id']}', child: Text(c['name'] as String)),
                  ],
                  onChanged: (v) => setD(() => target = v),
                ),
                DropdownButtonFormField<String>(
                  value: preset,
                  decoration: const InputDecoration(labelText: 'Préréglage'),
                  items: _presets.keys.map((k) => DropdownMenuItem(value: k, child: Text(k))).toList(),
                  onChanged: (v) => setD(() {
                    preset = v ?? preset;
                    final p = _presets[preset]!;
                    for (final k in fx.keys) {
                      fx[k]!.text = '${p[k]}';
                    }
                    if (preset != 'Personnalisé') title.text = preset;
                  }),
                ),
                TextField(controller: year, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Année de déclenchement')),
                TextField(controller: title, decoration: const InputDecoration(labelText: 'Titre')),
                TextField(controller: desc, maxLines: 2, decoration: const InputDecoration(labelText: 'Description (récit)')),
                for (final e in fx.entries) TextField(controller: e.value, keyboardType: const TextInputType.numberWithOptions(signed: true), decoration: InputDecoration(labelText: fxLabels[e.key])),
                SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Annoncé dès maintenant'), subtitle: const Text('Sinon, révélé à la fin de l’année'), value: announced, onChanged: (v) => setD(() => announced = v)),
              ]),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Créer')),
          ],
        ),
      ),
    );
    if (ok != true) return;
    double v(String k) => parseNum(fx[k]!.text) ?? 0;
    await _call(() => s.api.post('/games/$gid/events', {
          'companyId': target == null ? null : int.parse(target!),
          'year': int.tryParse(year.text) ?? 1,
          'type': preset,
          'title': title.text.trim(),
          'description': desc.text.trim(),
          'announced': announced,
          'effects': {
            'marketMult': 1 + v('m') / 100,
            'attractMult': 1 + v('a') / 100,
            'costMult': 1 + v('c') / 100,
            'cashDelta': v('cash'),
            'repDelta': v('rep'),
            'climateDelta': v('cl'),
          },
        }));
  }

  Widget _evenements() {
    final events = d!['events'] as List<dynamic>;
    return ListView(padding: const EdgeInsets.all(12), children: [
      FilledButton.icon(icon: const Icon(Icons.bolt), label: const Text('Créer un événement ou une crise'), onPressed: _newEvent),
      const SizedBox(height: 8),
      if (events.isEmpty) const Padding(padding: EdgeInsets.all(16), child: Text('Aucun événement programmé.')),
      for (final raw in events)
        Builder(builder: (context) {
          final e = Map<String, dynamic>.from(raw as Map);
          final cid = e['company_id'];
          final target = cid == null ? 'Tout le marché' : (companies.firstWhere((c) => (c as Map)['id'] == cid, orElse: () => {'name': '?'}) as Map)['name'];
          final fx = Map<String, dynamic>.from(e['effects'] as Map);
          return Card(
            child: ListTile(
              title: Text('Année ${e['year']} · ${e['title']}'),
              subtitle: Text('$target${e['announced'] == 1 ? '' : ' · secret'}\n${e['description'] ?? ''}\nDemande ${fx['marketMult']} · attractivité ${fx['attractMult']} · coûts ${fx['costMult']} · trésorerie ${fx['cashDelta']} · réputation ${fx['repDelta']} · climat ${fx['climateDelta']}'),
              isThreeLine: true,
              trailing: IconButton(icon: const Icon(Icons.delete_outline), onPressed: () => _call(() => s.api.delete('/games/$gid/events/${e['id']}'))),
            ),
          );
        }),
    ]);
  }

  Future<void> _newMedal([int? companyId]) async {
    int? target = companyId ?? (companies.isNotEmpty ? (companies.first as Map)['id'] as int : null);
    String tier = 'or';
    final title = TextEditingController();
    final note = TextEditingController();
    final year = TextEditingController(text: '${math.max(1, g['year'] as int)}');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: const Text('Décerner une médaille'),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              DropdownButtonFormField<int>(
                value: target,
                decoration: const InputDecoration(labelText: 'Entreprise'),
                items: [for (final c in companies) DropdownMenuItem<int>(value: (c as Map)['id'] as int, child: Text(c['name'] as String))],
                onChanged: (v) => setD(() => target = v),
              ),
              DropdownButtonFormField<String>(
                value: tier,
                decoration: const InputDecoration(labelText: 'Niveau'),
                items: const [
                  DropdownMenuItem(value: 'or', child: Text('Or')),
                  DropdownMenuItem(value: 'argent', child: Text('Argent')),
                  DropdownMenuItem(value: 'bronze', child: Text('Bronze')),
                  DropdownMenuItem(value: 'special', child: Text('Distinction spéciale')),
                ],
                onChanged: (v) => setD(() => tier = v ?? tier),
              ),
              TextField(controller: title, decoration: const InputDecoration(labelText: 'Titre de la médaille')),
              TextField(controller: note, decoration: const InputDecoration(labelText: 'Précision (facultatif)')),
              TextField(controller: year, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Année')),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Décerner')),
          ],
        ),
      ),
    );
    if (ok != true || target == null) return;
    await _call(() => s.api.post('/games/$gid/medals', {'companyId': target, 'year': int.tryParse(year.text) ?? 1, 'title': title.text.trim(), 'tier': tier, 'note': note.text.trim()}));
  }

  Widget _medailles() {
    final medals = d!['medals'] as List<dynamic>;
    return ListView(padding: const EdgeInsets.all(12), children: [
      FilledButton.icon(icon: const Icon(Icons.military_tech), label: const Text('Décerner une médaille'), onPressed: () => _newMedal()),
      const SizedBox(height: 8),
      const Text('Les médailles automatiques (classement, progression, rentabilité, climat social, réputation, pari, redressement, champion) sont attribuées à la clôture de chaque année.'),
      const SizedBox(height: 8),
      if (medals.isEmpty) const Padding(padding: EdgeInsets.all(16), child: Text('Aucune médaille pour l’instant.')),
      for (final raw in medals)
        Builder(builder: (context) {
          final m = Map<String, dynamic>.from(raw as Map);
          return Card(
            child: ListTile(
              leading: Icon(m['tier'] == 'special' ? Icons.workspace_premium : Icons.military_tech, color: tierColor('${m['tier']}'), size: 32),
              title: Text('${m['title']}'),
              subtitle: Text('${m['company']} · année ${m['year']}${(m['note'] ?? '').toString().isEmpty ? '' : '\n${m['note']}'}${m['manual'] == 1 ? '\nAttribuée par le professeur' : ''}'),
              trailing: IconButton(icon: const Icon(Icons.delete_outline), onPressed: () => _call(() => s.api.delete('/games/$gid/medals/${m['id']}'))),
            ),
          );
        }),
    ]);
  }

  Widget _resultats() {
    final results = d!['results'] as List<dynamic>;
    if (results.isEmpty) return const Center(child: Text('Aucun résultat pour l’instant.'));
    final byYear = <int, List<Map<String, dynamic>>>{};
    for (final r in results) {
      final m = Map<String, dynamic>.from(r as Map);
      byYear.putIfAbsent(m['year'] as int, () => []).add(m);
    }
    final years = byYear.keys.toList()..sort((a, b) => b.compareTo(a));
    final settlements = (d!['settlements'] as List<dynamic>).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    return ListView(padding: const EdgeInsets.all(12), children: [
      if (settlements.isNotEmpty)
        Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Règlement final', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: bwGold)),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: DataTable(
                  columns: const [DataColumn(label: Text('Entreprise')), DataColumn(label: Text('Trésorerie')), DataColumn(label: Text('Dette payée')), DataColumn(label: Text('Actifs vendus')), DataColumn(label: Text('Part fondateurs')), DataColumn(label: Text('Participations')), DataColumn(label: Text('Valeur finale')), DataColumn(label: Text('Faillite'))],
                  rows: [for (final x in settlements) DataRow(cells: [DataCell(Text('${x['company']}')), DataCell(Text(fmt(x['cash'] as num))), DataCell(Text(fmt(x['bank_paid'] as num))), DataCell(Text(fmt(x['assets_sold'] as num))), DataCell(Text(pct((x['founder_share'] as num) * 100))), DataCell(Text(fmt(x['holdings_value'] as num))), DataCell(Text(fmt(x['final_net'] as num))), DataCell(Text(x['bankrupt'] == 1 ? 'Oui' : 'Non'))])],
                ),
              ),
            ]),
          ),
        ),
      for (final y in years)
        Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Année $y', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: bwGold)),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: DataTable(
                  columns: const [
                    DataColumn(label: Text('#')),
                    DataColumn(label: Text('Entreprise')),
                    DataColumn(label: Text('CA')),
                    DataColumn(label: Text('Résultat')),
                    DataColumn(label: Text('Trésorerie')),
                    DataColumn(label: Text('Dette')),
                    DataColumn(label: Text('Part')),
                    DataColumn(label: Text('Valeur nette')),
                  ],
                  rows: [
                    for (final r in byYear[y]!)
                      DataRow(cells: [
                        DataCell(Text('${r['pos']}')),
                        DataCell(Text('${r['company']}')),
                        DataCell(Text(fmt(r['revenue'] as num))),
                        DataCell(Text(fmt(r['profit'] as num), style: TextStyle(color: (r['profit'] as num) < 0 ? bwRed : null))),
                        DataCell(Text(fmt(r['cash'] as num))),
                        DataCell(Text(fmt(r['debt'] as num?))),
                        DataCell(Text(pct(r['share'] as num))),
                        DataCell(Text(fmt(r['net'] as num?))),
                      ]),
                  ],
                ),
              ),
            ]),
          ),
        ),
    ]);
  }

  Future<void> _inviteStudent() async {
    final teams = companies.where((c) => c['bot'] == null).toList();
    if (teams.isEmpty) return;
    var team = teams.first['id'] as int;
    var username = '';
    var post = 'Marketing';
    final posts = ['PDG', ...(d!['posts'] as List).cast<String>()];
    final invitation = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (ctx) => StatefulBuilder(builder: (ctx, update) => AlertDialog(
        title: const Text('Inviter un étudiant'),
        content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(autocorrect: false, onChanged: (value) => username = value,
            decoration: const InputDecoration(labelText: 'Identifiant du profil étudiant')),
          const SizedBox(height: 12),
          DropdownButtonFormField<int>(initialValue: team, isExpanded: true,
            decoration: const InputDecoration(labelText: 'Équipe'),
            items: [for (final c in teams) DropdownMenuItem(value: c['id'] as int, child: Text(c['name'] as String))],
            onChanged: (value) => update(() => team = value ?? team)),
          DropdownButtonFormField<String>(initialValue: post, isExpanded: true,
            decoration: const InputDecoration(labelText: 'Poste'),
            items: posts.map((value) => DropdownMenuItem(value: value, child: Text(value))).toList(),
            onChanged: (value) => update(() => post = value ?? post)),
          if (post == 'PDG')
            const Text('L’invitation réserve une place de PDG libre. L’étudiant entrera avec son profil.'),
        ])),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Annuler')),
          FilledButton(onPressed: () => Navigator.pop(ctx, {'username': username.trim(), 'companyId': team, 'post': post}),
            child: const Text('Envoyer l’invitation')),
        ],
      )),
    );
    if (invitation == null || !mounted) return;
    try {
      await s.api.post('/games/$gid/student-invitations', invitation);
      await _load();
      if (mounted) toast(context, 'Invitation envoyée dans le profil étudiant.');
    } catch (e) {
      if (mounted) handleError(context, s, e);
    }
  }

  Widget _comptes() {
    final proposals = d!['proposals'] as List<dynamic>;
    final invitations = d!['studentInvitations'] as List<dynamic>? ?? const [];
    return ListView(padding: const EdgeInsets.all(12), children: [
      if (g['status'] != 'finished' && companies.any((c) => c['bot'] == null))
        FilledButton.icon(
          icon: const Icon(Icons.person_add_alt_1),
          label: const Text('Inviter un étudiant'),
          onPressed: _inviteStudent,
        ),
      for (final invitation in invitations)
        ListTile(
          title: Text('${invitation['name']} · ${invitation['username']}'),
          subtitle: Text('${invitation['company']} · ${invitation['post']} · ${invitation['pending'] == 1 ? 'En attente' : 'Acceptée'}'),
          trailing: invitation['pending'] == 1 ? IconButton(tooltip: 'Annuler cette invitation',
            icon: const Icon(Icons.close),
            onPressed: () => _call(() => s.api.delete('/games/$gid/student-invitations/${invitation['student_id']}'))) : null,
        ),
      const SizedBox(height: 12),
      if (proposals.isNotEmpty) ...[
        const Text('Demandes des PDG', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: bwGold)),
        for (final raw in proposals)
          Builder(builder: (context) {
            final p = Map<String, dynamic>.from(raw as Map);
            return Card(
              child: ListTile(
                title: Text('${p['name']} · ${p['post']}'),
                subtitle: Text('Proposé par ${p['by_name']} (${p['company']})'),
                trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                  IconButton(
                    tooltip: 'Approuver et créer l’accès',
                    icon: const Icon(Icons.check_circle, color: bwTeal),
                    onPressed: () async {
                      try {
                        final r = await s.api.post('/proposals/${p['id']}/approve');
                        await _load();
                        await _showCred(Map<String, dynamic>.from(r as Map));
                      } catch (e) {
                        if (mounted) handleError(this.context, s, e);
                      }
                    },
                  ),
                  IconButton(tooltip: 'Refuser', icon: const Icon(Icons.cancel, color: bwRed), onPressed: () => _call(() => s.api.post('/proposals/${p['id']}/reject'))),
                ]),
              ),
            );
          }),
        const SizedBox(height: 12),
      ],
      FilledButton.icon(
        icon: const Icon(Icons.person_add),
        label: const Text('Créer un accès directement'),
        onPressed: () async {
          int? target = (companies.first as Map)['id'] as int;
          final name = TextEditingController();
          String post = 'Marketing';
          final posts = (d!['posts'] as List<dynamic>).cast<String>();
          final ok = await showDialog<bool>(
            context: context,
            builder: (ctx) => StatefulBuilder(
              builder: (ctx, setD) => AlertDialog(
                title: const Text('Nouvel accès'),
                content: Column(mainAxisSize: MainAxisSize.min, children: [
                  DropdownButtonFormField<int>(value: target, decoration: const InputDecoration(labelText: 'Entreprise'), items: [for (final c in companies) DropdownMenuItem<int>(value: (c as Map)['id'] as int, child: Text(c['name'] as String))], onChanged: (v) => setD(() => target = v)),
                  TextField(controller: name, decoration: const InputDecoration(labelText: 'Nom de la personne')),
                  DropdownButtonFormField<String>(value: post, decoration: const InputDecoration(labelText: 'Poste'), items: posts.map((p) => DropdownMenuItem(value: p, child: Text(p))).toList(), onChanged: (v) => setD(() => post = v ?? post)),
                ]),
                actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')), FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Créer'))],
              ),
            ),
          );
          if (ok != true) return;
          try {
            final r = await s.api.post('/games/$gid/accounts', {'companyId': target, 'name': name.text.trim(), 'post': post});
            await _load();
            await _showCred(Map<String, dynamic>.from(r as Map));
          } catch (e) {
            if (mounted) handleError(context, s, e);
          }
        },
      ),
      const SizedBox(height: 12),
      const Text('Comptes de la partie', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: bwGold)),
      for (final raw in accounts)
        Builder(builder: (context) {
          final a = Map<String, dynamic>.from(raw as Map);
          final susp = a['suspended'] == 1;
          return Card(
            child: ExpansionTile(
              leading: Icon(a['role'] == 'ceo' ? Icons.workspace_premium : Icons.person, color: susp ? bwRed : null),
              title: Text('${a['name']}'),
              subtitle: Text('${a['company']} · ${a['post']} · ${a['username']}${susp ? ' · SUSPENDU' : ''}${a['must_change'] == 1 ? ' · mot de passe temporaire' : ''}'),
              childrenPadding: const EdgeInsets.all(12),
              children: [
                Wrap(spacing: 8, runSpacing: 8, children: [
                  OutlinedButton(onPressed: () => _call(() => s.api.put('/accounts/${a['id']}', {'suspended': !susp})), child: Text(susp ? 'Réactiver' : 'Suspendre')),
                  if (a['student_profile_id'] == null) OutlinedButton(
                    onPressed: () async {
                      try {
                        final r = await s.api.post('/accounts/${a['id']}/reset-password');
                        await _load();
                        await _showCred(Map<String, dynamic>.from(r as Map));
                      } catch (e) {
                        if (mounted) handleError(this.context, s, e);
                      }
                    },
                    child: const Text('Nouveau mot de passe'),
                  ),
                  OutlinedButton(onPressed: () => _call(() => s.api.post('/accounts/${a['id']}/revoke-sessions')), child: const Text('Fermer ses sessions')),
                  if (a['role'] != 'ceo') OutlinedButton(
                    onPressed: () => _confirm('Retirer de la partie', 'Retirer cet accès à la partie ?',
                      () => _call(() => s.api.delete('/accounts/${a['id']}'))),
                    child: const Text('Retirer')),
                ]),
              ],
            ),
          );
        }),
    ]);
  }

  Widget _historique() {
    final logins = d!['logins'] as List<dynamic>;
    String hh(num ms) {
      final at = DateTime.fromMillisecondsSinceEpoch(ms.toInt());
      return '${at.day}/${at.month} ${at.hour.toString().padLeft(2, '0')}:${at.minute.toString().padLeft(2, '0')}:${at.second.toString().padLeft(2, '0')}';
    }

    return ListView(children: [
      const Padding(padding: EdgeInsets.all(12), child: Text('Historique des décisions', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: bwGold))),
      if (history.isEmpty) const Padding(padding: EdgeInsets.all(12), child: Text('Aucune décision enregistrée.')),
      for (final raw in history)
        Builder(builder: (context) {
          final h = Map<String, dynamic>.from(raw as Map);
          return ListTile(
            dense: true,
            leading: Icon(h['action'] == 'envoi' ? Icons.send : Icons.edit_note, color: h['action'] == 'envoi' ? bwTeal : bwGold),
            title: Text('${h['company']} · année ${h['year']}'),
            subtitle: Text('${h['user_name']} a ${h['action'] == 'envoi' ? 'envoyé les décisions' : 'enregistré un brouillon'} · ${hh(h['at'] as num)}'),
          );
        }),
      const Divider(),
      const Padding(padding: EdgeInsets.all(12), child: Text('Connexions', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: bwGold))),
      for (final raw in logins)
        Builder(builder: (context) {
          final l = Map<String, dynamic>.from(raw as Map);
          return ListTile(
            dense: true,
            leading: Icon(l['ok'] == 1 ? Icons.check_circle : Icons.cancel, color: l['ok'] == 1 ? bwTeal : bwRed),
            title: Text('${l['username']}'),
            subtitle: Text('${hh(l['at'] as num)} · ${l['ip']}'),
          );
        }),
    ]);
  }

  Widget _rapports() {
    return ListView(padding: const EdgeInsets.all(16), children: [
      const Text('Rapport complet de la partie', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: bwGold)),
      const SizedBox(height: 4),
      const Text('Classement, résultats année par année, trajectoire de chaque entreprise, environnement économique, événements et médailles.'),
      const SizedBox(height: 10),
      ReportButtons(session: s, gameId: gid),
      const SizedBox(height: 8),
      const Text('Le PDF (pdfLaTeX) demande que TeX Live soit installé sur le serveur. Sinon, télécharge le fichier .tex ou utilise Word ou le PDF simple.', style: TextStyle(fontSize: 12)),
      const SizedBox(height: 24),
      const Text('Rapport d’une entreprise', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: bwGold)),
      for (final raw in companies)
        Builder(builder: (context) {
          final c = Map<String, dynamic>.from(raw as Map);
          return Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(c['name'] as String, style: const TextStyle(fontWeight: FontWeight.bold)), const SizedBox(height: 6), ReportButtons(session: s, gameId: gid, companyId: c['id'] as int)]),
          );
        }),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    if (d == null) {
      return Scaffold(appBar: AppBar(), body: Center(child: error != null ? Text(error!) : const CircularProgressIndicator()));
    }
    final pending = (d!['proposals'] as List<dynamic>).length;
    return DefaultTabController(
      length: 11,
      child: Scaffold(
        appBar: AppBar(
          title: Text(g['name'] as String),
          actions: [
            IconButton(tooltip: 'Mode projection', icon: const Icon(Icons.slideshow), onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ProjectionScreen(session: s, gameId: gid)))),
            IconButton(tooltip: 'Thème', icon: const Icon(Icons.brightness_6), onPressed: s.toggleTheme),
          ],
          bottom: TabBar(isScrollable: true, tabs: [
            const Tab(text: 'Pilotage'),
            const Tab(text: 'Entreprises'),
            const Tab(text: 'Économie'),
            const Tab(text: 'Règles et dossiers'),
            const Tab(text: 'Événements'),
            const Tab(text: 'Médailles'),
            const Tab(text: 'Résultats'),
            const Tab(text: 'Notation'),
            Tab(text: pending > 0 ? 'Comptes ($pending)' : 'Comptes'),
            const Tab(text: 'Historique'),
            const Tab(text: 'Rapports'),
          ]),
        ),
        body: Column(children: [
          OfflineBanner(session: s),
          Expanded(child: TabBarView(children: [_pilotage(), _entreprises(), _economie(), RulesTab(session: s, gameId: gid, game: g, companies: companies, reload: _load), _evenements(), _medailles(), _resultats(), GradingTab(session: s, gameId: gid), _comptes(), _historique(), _rapports()])),
        ]),
      ),
    );
  }
}
