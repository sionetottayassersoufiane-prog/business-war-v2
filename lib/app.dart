import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'appearance.dart';
import 'cloud.dart';
import 'dashboard.dart';
import 'demo.dart';

class BusinessWar extends StatelessWidget {
  const BusinessWar(this.prefs, {super.key});
  final SharedPreferences prefs;
  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Business War 2.0',
    debugShowCheckedModeBanner: false,
    theme: buildTheme(),
    home: AppShell(prefs),
    locale: const Locale('fr'),
    supportedLocales: const [Locale('fr')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
  );
}

class AppShell extends StatefulWidget {
  const AppShell(this.prefs, {super.key});
  final SharedPreferences prefs;
  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  Game? _game;
  bool _register = false;
  bool _obscure = true;
  bool _busy = false;
  String? _status;
  bool _error = false;
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();

  String get _url =>
      widget.prefs.getString('bw-url') ??
      const String.fromEnvironment('SUPABASE_URL');
  String get _key =>
      widget.prefs.getString('bw-public-key') ??
      const String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY');

  @override
  void dispose() {
    _game?.close();
    _name.dispose();
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  void _leave() {
    _game?.close();
    setState(() {
      _game = null;
      _status = null;
    });
  }

  Future<void> _configure() async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (context) => _Configuration(widget.prefs, _url, _key),
    );
    if (saved == true && mounted) {
      setState(() {
        _error = false;
        _status = 'Paramètres du projet enregistrés sur cet appareil.';
      });
    }
  }

  Future<void> _authenticate() async {
    if (!_form.currentState!.validate() || _busy) return;
    if (_url.isEmpty || _key.isEmpty) {
      await _configure();
      return;
    }
    CloudGame? candidate;
    setState(() {
      _busy = true;
      _status = null;
    });
    try {
      candidate = CloudGame(_url, _key);
      final signedIn = await candidate.authenticate(
        _email.text.trim(),
        _password.text,
        registrationName: _register ? _name.text.trim() : null,
      );
      if (!mounted) return;
      if (signedIn) {
        await candidate.load(null);
        if (!mounted) return;
        _password.clear();
        setState(() {
          _game = candidate;
        });
      } else {
        _password.clear();
        setState(() {
          _register = false;
          _error = false;
          _status =
              'Vérifiez votre messagerie et confirmez votre adresse, puis connectez-vous.';
        });
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = true;
          _status = '$error';
        });
      }
    } finally {
      if (!identical(candidate, _game)) candidate?.close();
      if (mounted) {
        setState(() {
          _busy = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final game = _game;
    if (game != null) {
      return Dashboard(key: ObjectKey(game), game: game, onExit: _leave);
    }
    return Scaffold(
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final wide = constraints.maxWidth >= 900;
            return Center(
              child: SingleChildScrollView(
                padding: EdgeInsets.all(wide ? 32 : 17),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1040),
                  child: wide
                      ? Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            const Expanded(child: _Intro()),
                            const SizedBox(width: 27),
                            Expanded(child: _loginCard()),
                          ],
                        )
                      : Column(
                          children: [
                            const _Intro(compact: true),
                            const SizedBox(height: 16),
                            _loginCard(),
                          ],
                        ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _loginCard() => Panel(
    padding: const EdgeInsets.all(27),
    child: Form(
      key: _form,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            _register ? 'Créer un compte' : 'Accéder à ma classe',
            style: Theme.of(
              context,
            ).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 6),
          const Text(
            'Connectez-vous pour jouer en équipe.',
            style: TextStyle(color: muted),
          ),
          const SizedBox(height: 19),
          if (_register) ...[
            TextFormField(
              controller: _name,
              maxLength: 70,
              decoration: const InputDecoration(
                labelText: 'Nom affiché',
                counterText: '',
              ),
              validator: (v) => v == null || v.trim().length < 2
                  ? 'Saisissez votre nom.'
                  : null,
            ),
            const SizedBox(height: 12),
          ],
          TextFormField(
            controller: _email,
            keyboardType: TextInputType.emailAddress,
            autofillHints: const [AutofillHints.email],
            decoration: const InputDecoration(
              labelText: 'Adresse électronique',
            ),
            validator: (v) => v == null || !v.trim().contains('@')
                ? 'Adresse invalide.'
                : null,
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _password,
            obscureText: _obscure,
            autofillHints: _register
                ? const [AutofillHints.newPassword]
                : const [AutofillHints.password],
            onFieldSubmitted: (_) => _authenticate(),
            decoration: InputDecoration(
              labelText: 'Mot de passe',
              suffixIcon: IconButton(
                tooltip: _obscure
                    ? 'Afficher le mot de passe'
                    : 'Masquer le mot de passe',
                onPressed: () => setState(() {
                  _obscure = !_obscure;
                }),
                icon: Icon(
                  _obscure
                      ? Icons.visibility_outlined
                      : Icons.visibility_off_outlined,
                ),
              ),
            ),
            validator: (v) =>
                v == null || v.isEmpty || (_register && v.length < 10)
                ? (_register
                      ? 'Utilisez au moins 10 caractères.'
                      : 'Mot de passe requis.')
                : null,
          ),
          const SizedBox(height: 16),
          if (_status != null) ...[
            Semantics(
              liveRegion: true,
              child: Text(
                _status!,
                style: TextStyle(
                  color: _error ? Theme.of(context).colorScheme.error : teal,
                ),
              ),
            ),
            const SizedBox(height: 12),
          ],
          FilledButton(
            onPressed: _busy ? null : _authenticate,
            child: Text(
              _busy
                  ? 'Connexion…'
                  : _register
                  ? 'Créer mon compte'
                  : 'Se connecter',
            ),
          ),
          TextButton(
            onPressed: _busy
                ? null
                : () => setState(() {
                    _register = !_register;
                    _status = null;
                  }),
            child: Text(
              _register ? 'J’ai déjà un compte' : 'Créer un compte étudiant',
            ),
          ),
          const Divider(height: 26),
          OutlinedButton.icon(
            onPressed: _busy
                ? null
                : () => setState(() {
                    _game = DemoGame(widget.prefs);
                  }),
            icon: const Icon(Icons.play_circle_outline),
            label: const Text('Essayer la démonstration'),
          ),
          if (_url.isEmpty || _key.isEmpty) ...[
            const SizedBox(height: 6),
            TextButton.icon(
              onPressed: _busy ? null : _configure,
              icon: const Icon(Icons.settings_outlined),
              label: const Text('Configurer le serveur'),
            ),
          ],
        ],
      ),
    ),
  );
}

class _Intro extends StatelessWidget {
  const _Intro({this.compact = false});
  final bool compact;
  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(22),
    child: ColoredBox(
      color: nav,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: EdgeInsets.all(compact ? 23 : 34),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Brand(dark: true),
                SizedBox(height: compact ? 24 : 45),
                Text(
                  'Dirigez votre entreprise.',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: compact ? 34 : 49,
                    fontWeight: FontWeight.w800,
                    height: 1.02,
                    letterSpacing: -1.5,
                  ),
                ),
                const SizedBox(height: 14),
                const Text(
                  'Fixez vos prix, financez votre production et confrontez votre stratégie au marché.',
                  style: TextStyle(
                    color: Color(0xffc8e0e4),
                    fontSize: 16,
                    height: 1.5,
                  ),
                ),
              ],
            ),
          ),
          SizedBox(
            height: compact ? 65 : 145,
            child: const CustomPaint(painter: MarketGrid()),
          ),
        ],
      ),
    ),
  );
}

class _Configuration extends StatefulWidget {
  const _Configuration(this.prefs, this.url, this.keyText);
  final SharedPreferences prefs;
  final String url;
  final String keyText;
  @override
  State<_Configuration> createState() => _ConfigurationState();
}

class _ConfigurationState extends State<_Configuration> {
  late final _url = TextEditingController(text: widget.url);
  late final _key = TextEditingController(text: widget.keyText);
  String? _error;
  bool _saving = false;

  @override
  void dispose() {
    _url.dispose();
    _key.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      CloudGame(_url.text.trim(), _key.text.trim()).close();
      final urlSaved = await widget.prefs.setString('bw-url', _url.text.trim());
      final keySaved = await widget.prefs.setString(
        'bw-public-key',
        _key.text.trim(),
      );
      if (!urlSaved || !keySaved) {
        throw const GameError('Stockage indisponible.');
      }
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = '$e';
          _saving = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Connexion au projet Supabase'),
    content: SizedBox(
      width: 440,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _url,
              keyboardType: TextInputType.url,
              decoration: const InputDecoration(labelText: 'URL du projet'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _key,
              decoration: const InputDecoration(
                labelText: 'Clé publique publishable ou anon',
              ),
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(
                  _error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: _saving ? null : () => Navigator.pop(context),
        child: const Text('Annuler'),
      ),
      FilledButton(
        onPressed: _saving ? null : _save,
        child: const Text('Enregistrer'),
      ),
    ],
  );
}
