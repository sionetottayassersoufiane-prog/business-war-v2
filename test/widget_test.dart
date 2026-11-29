import 'package:business_war/app.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('Le tableau de bord et les trois espaces restent utilisables', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    await tester.pumpWidget(BusinessWar(prefs));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Essayer la démonstration'));
    await tester.pumpAndSettle();
    expect(find.text('Hélios Énergie'), findsWidgets);

    await tester.tap(find.text('Saisir ma décision'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Enregistrer la décision'));
    await tester.pumpAndSettle();
    expect(find.text('Modifier ma décision'), findsOneWidget);

    await tester.tap(find.text('Messagerie'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Bonjour à la classe');
    await tester.tap(find.text('Envoyer'));
    await tester.pumpAndSettle();
    expect(find.text('Bonjour à la classe'), findsOneWidget);

    await tester.tap(find.text('Changer de rôle · démo'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Professeur').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Clôturer le tour'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.widgetWithText(FilledButton, 'Clôturer le tour').last,
    );
    await tester.pumpAndSettle();
    expect(find.text('Tour 2 sur 6 · ouvert'), findsOneWidget);

    await tester.tap(find.text('Changer de rôle · démo'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Super administrateur').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Comptes et rôles'));
    await tester.pumpAndSettle();
    expect(find.text('Professeur de démonstration'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('À 360 px, le menu et la navigation restent accessibles', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 780);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    await tester.pumpWidget(BusinessWar(prefs));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Essayer la démonstration'));
    await tester.tap(find.text('Essayer la démonstration'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Ouvrir le menu'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ListTile, 'Entreprises'));
    await tester.pumpAndSettle();
    expect(find.text('Code d’invitation'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
