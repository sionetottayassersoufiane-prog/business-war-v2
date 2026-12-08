import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'api.dart';
import 'session.dart';
import 'theme.dart';

class LoginScreen extends StatefulWidget {
  final Session session;
  const LoginScreen({super.key, required this.session});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final user = TextEditingController();
  final pass = TextEditingController();
  final code = TextEditingController();
  late final TextEditingController server;
  bool busy = false;
  String? error;
  String? joined;

  Session get s => widget.session;

  @override
  void initState() {
    super.initState();
    server = TextEditingController(text: s.baseUrl);
  }

  @override
  void dispose() {
    user.dispose();
    pass.dispose();
    code.dispose();
    server.dispose();
    super.dispose();
  }

  Future<void> _lookup() async {
    if (code.text.trim().isEmpty) return;
    try {
      await s.setBaseUrl(server.text);
      final r = await Api(s.baseUrl, null).get('/join/${code.text.trim().toUpperCase()}');
      if (mounted) setState(() => joined = '${r['name']} · ${r['theme']}');
    } catch (e) {
      if (mounted) setState(() => joined = e.toString());
    }
  }

  Future<void> _login() async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await s.setBaseUrl(server.text);
      await s.login(user.text.trim(), pass.text);
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    }
    if (mounted) setState(() => busy = false);
  }

  Future<void> _registerProfile({required bool professor}) async {
    try {
      await s.setBaseUrl(server.text);
      if (!mounted) return;
      final account = await showDialog<Map<String, dynamic>>(
        context: context,
        barrierDismissible: false,
        builder: (_) => _RegistrationDialog(api: Api(s.baseUrl, null), professor: professor),
      );
      if (account == null || !mounted) return;
      await s.setToken(account['token'] as String, Map<String, dynamic>.from(account['user'] as Map));
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final form = ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 378),
      child: AutofillGroup(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
          Text(s.studentLink ? 'Connexion étudiante' : 'Connexion',
            style: TextStyle(fontSize: 34, letterSpacing: -1.4, fontWeight: FontWeight.w800, color: scheme.onSurface)),
          const SizedBox(height: 8),
          Text('Connecte-toi pour retrouver tes parties.', style: TextStyle(fontSize: 16, color: scheme.onSurfaceVariant)),
          const SizedBox(height: 30),
          TextField(
            controller: user,
            textInputAction: TextInputAction.next,
            autofillHints: const [AutofillHints.username],
            decoration: const InputDecoration(labelText: 'Identifiant', prefixIcon: Icon(Icons.person_outline_rounded)),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: pass,
            obscureText: true,
            autofillHints: const [AutofillHints.password],
            onSubmitted: (_) => _login(),
            decoration: const InputDecoration(labelText: 'Mot de passe', prefixIcon: Icon(Icons.lock_outline_rounded)),
          ),
          const SizedBox(height: 12),
          if (error != null)
            Padding(padding: const EdgeInsets.only(bottom: 12), child: Text(error!, style: TextStyle(color: scheme.error))),
          FilledButton(
            onPressed: busy ? null : _login,
            child: Padding(padding: const EdgeInsets.all(15), child: Text(busy ? 'Connexion…' : 'Se connecter')),
          ),
          TextButton.icon(
            onPressed: busy ? null : () => _registerProfile(professor: false),
            icon: const Icon(Icons.school_outlined),
            label: const Text('Créer un profil étudiant'),
          ),
          if (s.studentLink)
            TextButton(
              onPressed: busy ? null : () => launchUrl(
                Uri.base.replace(queryParameters: {'espace': 'professeur'}),
                webOnlyWindowName: '_self',
              ),
              child: const Text('Espace professeur'),
            ),
          if (!s.studentLink) ...[
          const SizedBox(height: 18),
          DecoratedBox(
            decoration: BoxDecoration(
              color: scheme.surfaceContainerLow,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: scheme.outlineVariant),
            ),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text('Espace professeur', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: scheme.onSurface)),
                const SizedBox(height: 5),
                Text('Tu as reçu un code d’invitation ? Crée ton compte pour gérer tes propres parties.',
                  style: TextStyle(color: scheme.onSurfaceVariant)),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: busy ? null : () => _registerProfile(professor: true),
                  icon: const Icon(Icons.person_add_alt_1_outlined),
                  label: const Text('Créer un compte professeur'),
                ),
              ]),
            ),
          ),
          const SizedBox(height: 14),
          ExpansionTile(
            tilePadding: EdgeInsets.zero,
            shape: Border(bottom: BorderSide(color: scheme.outline)),
            collapsedShape: Border(bottom: BorderSide(color: scheme.outline)),
            title: const Text('Code de la partie et serveur'),
            children: [
              Row(children: [
                Expanded(child: TextField(controller: code, textCapitalization: TextCapitalization.characters,
                  decoration: const InputDecoration(labelText: 'Code de la partie (facultatif)'))),
                IconButton(onPressed: _lookup, tooltip: 'Vérifier le code', icon: const Icon(Icons.search)),
              ]),
              if (joined != null) Padding(padding: const EdgeInsets.only(top: 6), child: Text(joined!)),
              const SizedBox(height: 10),
              TextField(controller: server, decoration: const InputDecoration(labelText: 'Adresse du serveur')),
              const SizedBox(height: 12),
            ],
          ),
          ],
        ]),
      ),
    );

    return Scaffold(
      body: SafeArea(child: LayoutBuilder(builder: (context, constraints) {
        final wide = constraints.maxWidth >= 880;
        final margin = wide ? 32.0 : 16.0;
        return Center(child: SingleChildScrollView(
          padding: EdgeInsets.all(margin),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1440),
            child: wide
                ? Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
                    Expanded(flex: 7, child: _intro(wide: true)),
                    Expanded(flex: 5, child: _formPanel(form, wide: true)),
                  ])
                : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    _intro(wide: false),
                    _formPanel(form, wide: false),
                  ]),
          ),
        ));
      })),
    );
  }

  Widget _formPanel(Widget form, {required bool wide}) {
    return Padding(
      padding: EdgeInsets.fromLTRB(wide ? 38 : 8, wide ? 16 : 18, wide ? 10 : 8, 16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.center, children: [
        Align(alignment: Alignment.centerRight, child: IconButton(
          tooltip: 'Thème clair / sombre',
          icon: Icon(s.dark ? Icons.light_mode_outlined : Icons.dark_mode_outlined),
          onPressed: s.toggleTheme,
        )),
        SizedBox(height: wide ? 30 : 6),
        form,
      ]),
    );
  }

  Widget _intro({required bool wide}) {
    return ArenaBackdrop(
      child: Padding(
        padding: EdgeInsets.all(wide ? 54 : 24),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: wide ? 510 : 0),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
            BwLogo(size: wide ? 65 : 40),
            SizedBox(height: wide ? 42 : 20),
            Text('Business\nWar', style: TextStyle(
              color: Colors.white,
              height: .87,
              fontSize: wide ? 94 : 46,
              letterSpacing: wide ? -7 : -2.7,
              fontWeight: FontWeight.w900,
            )),
            SizedBox(height: wide ? 18 : 12),
            Text('Arena', style: TextStyle(color: bwTeal, fontSize: wide ? 28 : 20,
              fontWeight: FontWeight.w800)),
            SizedBox(height: wide ? 18 : 12),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 330),
              child: Text('Dirige ton entreprise. Prends des décisions. Affronte le marché.',
                style: TextStyle(color: const Color(0xFFDEE8F8), fontSize: wide ? 20 : 15, height: 1.45)),
            ),
          ]),
        ),
      ),
    );
  }
}

class _RegistrationDialog extends StatefulWidget {
  final Api api;
  final bool professor;
  const _RegistrationDialog({required this.api, required this.professor});

  @override
  State<_RegistrationDialog> createState() => _RegistrationDialogState();
}

class _RegistrationDialogState extends State<_RegistrationDialog> {
  final name = TextEditingController();
  final username = TextEditingController();
  final invitation = TextEditingController();
  final password = TextEditingController();
  bool busy = false;
  String? error;

  @override
  void dispose() {
    name.dispose();
    username.dispose();
    invitation.dispose();
    password.dispose();
    super.dispose();
  }

  Future<void> _create() async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final r = await widget.api.post(widget.professor ? '/auth/register-professor' : '/auth/register-student', {
        'name': name.text.trim(),
        'username': username.text.trim(),
        if (widget.professor) 'code': invitation.text.trim(),
        'password': password.text,
      });
      if (mounted) Navigator.pop(context, Map<String, dynamic>.from(r as Map));
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.professor ? 'Compte professeur' : 'Profil étudiant'),
      content: SizedBox(width: 380, child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(widget.professor
              ? 'Saisis l’identifiant et le code qui t’ont été remis par le responsable du serveur.'
              : 'Transmets ensuite ton identifiant à tes professeurs pour recevoir leurs invitations.'),
          const SizedBox(height: 16),
          TextField(controller: name, enabled: !busy, decoration: const InputDecoration(labelText: 'Ton nom')),
          const SizedBox(height: 12),
          TextField(controller: username, enabled: !busy, decoration: const InputDecoration(labelText: 'Ton identifiant')),
          const SizedBox(height: 12),
          if (widget.professor) ...[
            TextField(controller: invitation, enabled: !busy, autocorrect: false,
              decoration: const InputDecoration(labelText: 'Code d’invitation')),
            const SizedBox(height: 12),
          ],
          TextField(controller: password, enabled: !busy, obscureText: true,
            onSubmitted: (_) => _create(),
            decoration: const InputDecoration(labelText: 'Ton mot de passe', helperText: 'Au moins 8 caractères')),
          if (error != null)
            Padding(padding: const EdgeInsets.only(top: 12), child: Text(error!, style: TextStyle(color: Theme.of(context).colorScheme.error))),
        ]),
      )),
      actions: [
        TextButton(onPressed: busy ? null : () => Navigator.pop(context), child: const Text('Annuler')),
        FilledButton(onPressed: busy ? null : _create, child: Text(busy ? 'Création…' : 'Créer mon compte')),
      ],
    );
  }
}

class FirstAccessScreen extends StatefulWidget {
  const FirstAccessScreen({super.key, required this.session});
  final Session session;

  @override
  State<FirstAccessScreen> createState() => _FirstAccessScreenState();
}

class _FirstAccessScreenState extends State<FirstAccessScreen> {
  final password = TextEditingController();
  final confirmation = TextEditingController();
  bool busy = false;
  String? error;

  @override
  void dispose() {
    password.dispose();
    confirmation.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (busy) return;
    if (password.text != confirmation.text) {
      setState(() => error = 'Les deux mots de passe doivent être identiques.');
      return;
    }
    setState(() { busy = true; error = null; });
    try {
      await widget.session.completeFirstAccess(password.text);
    } catch (failure) {
      if (mounted) setState(() => error = failure.toString());
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      body: SafeArea(child: Center(child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Center(child: BwLogo(size: 72)),
            const SizedBox(height: 24),
            Text('Premier accès', style: theme.textTheme.headlineLarge),
            const SizedBox(height: 12),
            Text('Identifiant : ${widget.session.firstAccessUsername}', style: theme.textTheme.titleMedium),
            const SizedBox(height: 8),
            const Text('Choisis le mot de passe que tu utiliseras pour gérer tes parties.'),
            const SizedBox(height: 24),
            TextField(controller: password, enabled: !busy, obscureText: true,
              textInputAction: TextInputAction.next,
              decoration: const InputDecoration(labelText: 'Nouveau mot de passe', helperText: 'Au moins 8 caractères')),
            const SizedBox(height: 12),
            TextField(controller: confirmation, enabled: !busy, obscureText: true,
              decoration: const InputDecoration(labelText: 'Confirme le mot de passe'),
              onSubmitted: (_) => _submit()),
            if (error != null)
              Padding(padding: const EdgeInsets.only(top: 12),
                child: Text(error!, style: TextStyle(color: theme.colorScheme.error))),
            const SizedBox(height: 20),
            FilledButton(onPressed: busy ? null : _submit,
              child: Text(busy ? 'Enregistrement…' : 'Enregistrer mon mot de passe')),
          ]),
        ),
      ))),
    );
  }
}

class ForceChangeScreen extends StatefulWidget {
  final Session session;
  const ForceChangeScreen({super.key, required this.session});

  @override
  State<ForceChangeScreen> createState() => _ForceChangeScreenState();
}

class _ForceChangeScreenState extends State<ForceChangeScreen> {
  final oldC = TextEditingController();
  final newC = TextEditingController();
  final again = TextEditingController();
  String? error;
  bool busy = false;

  Future<void> _go() async {
    if (newC.text != again.text) {
      setState(() => error = 'Les deux mots de passe ne sont pas identiques');
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final r = await widget.session.api.post('/auth/change-password', {'oldPassword': oldC.text, 'newPassword': newC.text});
      await widget.session.setToken(r['token'] as String, Map<String, dynamic>.from(r['user'] as Map));
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    }
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Choisis ton mot de passe'), actions: [IconButton(icon: const Icon(Icons.logout), onPressed: widget.session.logout)]),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              const Center(child: BwLogo(size: 80)),
              const SizedBox(height: 16),
              const Text('Ton mot de passe actuel est temporaire. Choisis-en un nouveau (8 caractères minimum) pour continuer.'),
              const SizedBox(height: 16),
              TextField(controller: oldC, obscureText: true, decoration: const InputDecoration(labelText: 'Mot de passe temporaire')),
              const SizedBox(height: 12),
              TextField(controller: newC, obscureText: true, decoration: const InputDecoration(labelText: 'Nouveau mot de passe')),
              const SizedBox(height: 12),
              TextField(controller: again, obscureText: true, decoration: const InputDecoration(labelText: 'Répète le nouveau mot de passe')),
              if (error != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(error!, style: const TextStyle(color: bwRed))),
              const SizedBox(height: 16),
              FilledButton(onPressed: busy ? null : _go, child: Padding(padding: const EdgeInsets.all(12), child: Text(busy ? 'Enregistrement…' : 'Valider'))),
            ]),
          ),
        ),
      ),
    );
  }
}
