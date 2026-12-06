import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import 'api.dart';
import 'session.dart';

String fmt(num? v) {
  if (v == null) return '-';
  final neg = v < 0;
  final s = v.abs().round().toString();
  final b = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write(' ');
    b.write(s[i]);
  }
  return (neg ? '-' : '') + b.toString();
}

String pct(num? v) => v == null ? '-' : '${v.toStringAsFixed(1)} %';

double? parseNum(String s) => double.tryParse(s.replaceAll(' ', '').replaceAll(',', '.'));

Color colorFrom(String? hex) {
  try {
    return Color(int.parse((hex ?? '#455a64').replaceFirst('#', '0xFF')));
  } catch (_) {
    return Colors.blueGrey;
  }
}

String statusLabel(String s) {
  switch (s) {
    case 'draft':
      return 'En préparation';
    case 'running':
      return 'Année en cours';
    case 'paused':
      return 'En pause';
    case 'between':
      return 'Année terminée';
    case 'finished':
      return 'Partie terminée';
  }
  return s;
}

void toast(BuildContext c, String m) {
  ScaffoldMessenger.of(c).showSnackBar(SnackBar(content: Text(m)));
}

void handleError(BuildContext c, Session s, Object e) {
  if (e is ApiException && e.status == 401) {
    s.logout();
    return;
  }
  if (c.mounted) toast(c, e.toString());
}

class StatTile extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  const StatTile({super.key, required this.label, required this.value, required this.icon});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SizedBox(
      width: 165,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CircleAvatar(radius: 16, backgroundColor: scheme.primary.withAlpha(23),
                foregroundColor: scheme.primary, child: Icon(icon, size: 17)),
              const SizedBox(height: 12),
              Text(value, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, letterSpacing: -.5)),
              Text(label, style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 13)),
            ],
          ),
        ),
      ),
    );
  }
}

class ProfitChart extends StatelessWidget {
  const ProfitChart({super.key, required this.results});

  final List<dynamic> results;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final visible = results.reversed.take(8).toList().reversed.cast<Map>().toList();
    final peak = visible.fold<num>(1, (peak, row) {
      final magnitude = (row['profit'] as num).abs();
      return magnitude > peak ? magnitude : peak;
    });
    return Card(
      margin: const EdgeInsets.only(top: 16),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Text('Résultat par année', style: TextStyle(fontSize: 21, fontWeight: FontWeight.w800)),
          const SizedBox(height: 13),
          for (final row in visible)
            Builder(builder: (context) {
              final profit = row['profit'] as num;
              final color = profit < 0 ? scheme.error : scheme.primary;
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 5),
                child: Row(children: [
                  SizedBox(width: 74, child: Text('Année ${row['year']}')),
                  Expanded(child: LinearProgressIndicator(
                    value: profit.abs() / peak,
                    minHeight: 7,
                    borderRadius: BorderRadius.circular(5),
                    color: color,
                    backgroundColor: scheme.surfaceContainerHighest,
                    semanticsLabel: 'Amplitude du résultat pour l’année ${row['year']}',
                  )),
                  const SizedBox(width: 10),
                  SizedBox(width: 99, child: Text(fmt(profit), textAlign: TextAlign.end,
                    style: TextStyle(color: color, fontWeight: FontWeight.w700))),
                ]),
              );
            }),
        ]),
      ),
    );
  }
}

String _mmss(int s) {
  final m = s ~/ 60;
  final r = s % 60;
  return '${m.toString().padLeft(2, '0')}:${r.toString().padLeft(2, '0')}';
}

class Countdown extends StatefulWidget {
  final String status;
  final int? endsAt;
  final int? remainingMs;
  final int offset;
  const Countdown({super.key, required this.status, this.endsAt, this.remainingMs, required this.offset});

  @override
  State<Countdown> createState() => _CountdownState();
}

class _CountdownState extends State<Countdown> {
  Timer? _t;

  @override
  void initState() {
    super.initState();
    _t = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    String text = '--:--';
    Color? color;
    if (widget.status == 'running' && widget.endsAt != null) {
      final ms = widget.endsAt! - (DateTime.now().millisecondsSinceEpoch + widget.offset);
      final s = ms < 0 ? 0 : (ms / 1000).ceil();
      text = _mmss(s);
      if (s <= 30) color = Colors.red;
    } else if (widget.status == 'paused' && widget.remainingMs != null) {
      text = '${_mmss((widget.remainingMs! / 1000).ceil())}  (pause)';
      color = Colors.orange;
    }
    return Text(text, style: TextStyle(fontSize: 28, fontWeight: FontWeight.bold, color: color));
  }
}

Future<void> showCredentials(BuildContext context, List<Map<String, dynamic>> creds,
    {String title = 'Identifiants et codes provisoires'}) {
  final text = creds
      .map((c) => '${c['company']}\nIdentifiant : ${c['username']}\nCode provisoire : ${c['password']}'
        '${c['gameCode'] == null ? '' : '\nCode de la partie : ${c['gameCode']}'}')
      .join('\n\n');
  return showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: SizedBox(width: 420, child: SingleChildScrollView(child: SelectableText(text))),
      actions: [
        TextButton(
          onPressed: () async {
            try {
              await Clipboard.setData(ClipboardData(text: text));
              if (ctx.mounted) toast(ctx, 'Copié');
            } catch (_) {
              if (ctx.mounted) toast(ctx, 'Sélectionne le texte affiché pour le copier.');
            }
          },
          child: const Text('Copier'),
        ),
        FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('J’ai noté, fermer')),
      ],
    ),
  );
}

Future<void> changePasswordDialog(BuildContext context, Session s) {
  final oldC = TextEditingController();
  final newC = TextEditingController();
  return showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Changer mon mot de passe'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(controller: oldC, obscureText: true, decoration: const InputDecoration(labelText: 'Ancien mot de passe')),
          TextField(controller: newC, obscureText: true, decoration: const InputDecoration(labelText: 'Nouveau mot de passe (8 caractères min.)')),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Annuler')),
        FilledButton(
          onPressed: () async {
            try {
              final r = await s.api.post('/auth/change-password', {'oldPassword': oldC.text, 'newPassword': newC.text});
              await s.setToken(r['token'] as String, Map<String, dynamic>.from(r['user'] as Map));
              if (ctx.mounted) Navigator.pop(ctx);
              if (context.mounted) toast(context, 'Mot de passe changé');
            } catch (e) {
              if (ctx.mounted) toast(ctx, e.toString());
            }
          },
          child: const Text('Valider'),
        ),
      ],
    ),
  );
}

Future<String?> askText(BuildContext context, String title, String hint, {String initial = '', int lines = 3}) {
  final c = TextEditingController(text: initial);
  return showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: TextField(controller: c, maxLines: lines, minLines: 1, decoration: InputDecoration(hintText: hint)),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Annuler')),
        FilledButton(onPressed: () => Navigator.pop(ctx, c.text), child: const Text('Valider')),
      ],
    ),
  );
}

Future<void> downloadReport(BuildContext context, Session s, String format, {int? gameId, int? companyId}) async {
  try {
    final r = await s.api.post('/download-token', {'format': format, 'gameId': gameId, 'companyId': companyId});
    final ok = await launchUrl(
      Uri.parse('${s.baseUrl}${r['url']}'),
      mode: LaunchMode.externalApplication,
      webOnlyWindowName: kIsWeb ? '_self' : null,
    );
    if (!ok && context.mounted) toast(context, 'Impossible d’ouvrir le téléchargement');
  } catch (e) {
    if (context.mounted) handleError(context, s, e);
  }
}

class ReportButtons extends StatelessWidget {
  final Session session;
  final int? gameId;
  final int? companyId;
  const ReportButtons({super.key, required this.session, this.gameId, this.companyId});

  @override
  Widget build(BuildContext context) {
    Widget b(String label, IconData icon, String fmt) => OutlinedButton.icon(
          icon: Icon(icon, size: 18),
          label: Text(label),
          onPressed: () => downloadReport(context, session, fmt, gameId: gameId, companyId: companyId),
        );
    return Wrap(spacing: 8, runSpacing: 8, children: [
      b('PDF (pdfLaTeX)', Icons.picture_as_pdf, 'pdf'),
      b('Source LaTeX (.tex)', Icons.code, 'tex'),
      b('Word (.docx)', Icons.description, 'docx'),
      b('PDF simple', Icons.article, 'pdfsimple'),
    ]);
  }
}

class OfflineBanner extends StatelessWidget {
  final Session session;
  const OfflineBanner({super.key, required this.session});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: session.connected,
      builder: (context, ok, _) => ok
          ? const SizedBox.shrink()
          : Container(
              width: double.infinity,
              color: Colors.red.shade800,
              padding: const EdgeInsets.all(6),
              child: const Text('Hors ligne : reconnexion en cours. Rien n’est envoyé tant que la connexion n’est pas rétablie.', textAlign: TextAlign.center, style: TextStyle(color: Colors.white, fontSize: 12)),
            ),
    );
  }
}
