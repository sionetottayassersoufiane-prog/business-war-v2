import 'package:flutter/material.dart';
import 'session.dart';
import 'widgets.dart';

class StudentHome extends StatefulWidget {
  const StudentHome({super.key, required this.session});
  final Session session;

  @override
  State<StudentHome> createState() => _StudentHomeState();
}

class _StudentHomeState extends State<StudentHome> {
  List<dynamic>? games;
  String? error;
  bool busy = false;
  int refresh = 0;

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
    final request = ++refresh;
    try {
      final response = await s.api.get('/student/games');
      if (!mounted || request != refresh) return;
      setState(() { games = response['games'] as List<dynamic>; error = null; });
    } catch (e) {
      if (mounted && request == refresh) setState(() => error = e.toString());
    }
  }

  Future<void> _access(int id) async {
    setState(() => busy = true);
    try {
      final response = await s.api.post('/student/games/$id/access');
      if (!mounted) return;
      await s.setToken(response['token'] as String, Map<String, dynamic>.from(response['user'] as Map));
    } catch (e) {
      if (mounted) handleError(context, s, e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _decline(int id) async {
    try {
      await s.api.delete('/student/games/$id/invitation');
      await _load();
    } catch (e) {
      if (mounted) handleError(context, s, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Mes parties étudiantes'), actions: [
        IconButton(tooltip: 'Actualiser', icon: const Icon(Icons.refresh), onPressed: _load),
        IconButton(tooltip: 'Changer mon mot de passe', icon: const Icon(Icons.key),
          onPressed: () => changePasswordDialog(context, s)),
        IconButton(tooltip: 'Se déconnecter', icon: const Icon(Icons.logout), onPressed: s.logout),
      ]),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(padding: const EdgeInsets.all(20), children: [
          Text('${s.user?['name'] ?? ''}', style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: 8),
          SelectableText('Ton identifiant à donner aux professeurs : ${s.user?['username'] ?? ''}'),
          const SizedBox(height: 20),
          if (error != null) Text(error!),
          if (games == null && error == null) const Center(child: CircularProgressIndicator()),
          if (games?.isEmpty == true) const Text('Tes invitations et tes parties apparaîtront ici.'),
          for (final game in games ?? const [])
            Card(child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${game['name']}', style: Theme.of(context).textTheme.titleLarge),
                Text('${game['professor']} · ${game['company']} · ${game['post']}'),
                const SizedBox(height: 8),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  FilledButton(
                    onPressed: busy || game['suspended'] == 1 ||
                        (game['pending'] == 1 && game['status'] == 'finished') ? null : () => _access(game['id'] as int),
                    child: Text(game['suspended'] == 1 ? 'Accès suspendu' :
                      game['pending'] == 1 ? 'Accepter et jouer' : 'Ouvrir la partie'),
                  ),
                  if (game['pending'] == 1)
                    TextButton(onPressed: busy ? null : () => _decline(game['id'] as int), child: const Text('Refuser')),
                ]),
              ]),
            )),
        ]),
      ),
    );
  }
}
