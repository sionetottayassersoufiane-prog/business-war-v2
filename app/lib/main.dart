import 'package:flutter/material.dart';
import 'company.dart';
import 'login.dart';
import 'professor.dart';
import 'session.dart';
import 'student.dart';
import 'theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const BusinessWarApp());
}

class BusinessWarApp extends StatefulWidget {
  const BusinessWarApp({super.key});

  @override
  State<BusinessWarApp> createState() => _BusinessWarAppState();
}

class _BusinessWarAppState extends State<BusinessWarApp> {
  final Session session = Session();

  @override
  void initState() {
    super.initState();
    session.init();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: session,
      builder: (context, _) {
        Widget home;
        if (!session.ready) {
          home = const Scaffold(body: Center(child: BwLogo(size: 96)));
        } else if (session.firstAccessUsername != null) {
          home = FirstAccessScreen(session: session);
        } else if (session.user == null) {
          home = LoginScreen(session: session);
        } else if (session.mustChange) {
          home = ForceChangeScreen(session: session);
        } else if (session.role == 'professor') {
          home = ProfessorHome(session: session);
        } else if (session.role == 'student') {
          home = StudentHome(session: session);
        } else {
          home = CompanyScreen(session: session);
        }
        return MaterialApp(
          key: ValueKey('${session.ready}-${session.firstAccessUsername}-${session.user?['id']}-${session.mustChange}'),
          title: 'Business War',
          debugShowCheckedModeBanner: false,
          theme: bwLightTheme(),
          darkTheme: bwDarkTheme(),
          themeMode: session.dark ? ThemeMode.dark : ThemeMode.light,
          home: home,
        );
      },
    );
  }
}
