# Guide d’utilisation

## Choisir le mode

L’écran d’accueil permet de se connecter à une classe ou de lancer la démonstration. La démonstration fonctionne sans projet Supabase, conserve les progrès dans le navigateur ou sur l’appareil et présente un marché de l’énergie solaire. Les changements de rôle en démonstration sont locaux. Les données de classe et les changements de rôle réels sont enregistrés sur Supabase.

Si le serveur n’a pas été intégré à votre application, choisissez **Configurer le serveur**, puis renseignez l’URL HTTPS et la **clé publique** du projet fournis par votre établissement. Une fois la clé enregistrée, utilisez votre adresse électronique et votre mot de passe. Si l’inscription publique est activée, choisissez **Créer un compte étudiant**. Suivez la confirmation envoyée à votre adresse avant de revenir vous connecter. Si la classe fournit un compte, utilisez ces identifiants.

## Installer ou ouvrir

| Appareil | Procédure |
| --- | --- |
| Web | Ouvrez l’adresse HTTPS fournie par le professeur. Pour une archive locale, extrayez le dossier Web et suivez le README d’APPLICATIONS.zip pour le servir sur localhost. |
| iPhone ou iPad | Ouvrez le site HTTPS dans Safari. Touchez **Partager**, puis **Sur l’écran d’accueil** et **Ajouter**. Le premier lancement charge les ressources. La démonstration peut ensuite fonctionner hors ligne si Safari conserve le cache. |
| Android | [Téléchargez l’APK](https://github.com/sionetottayassersoufiane-prog/business-war-v2/releases/download/v2.0.0/Business-War-2.0.apk) directement sur le téléphone et ouvrez le fichier. Lors d’une mise à jour, l’APK doit utiliser le même certificat et un numéro de version compatible. |
| Windows | [Téléchargez l’installateur .exe](https://github.com/sionetottayassersoufiane-prog/business-war-v2/releases/download/v2.0.0/Business-War-2.0-Windows-x64-Setup.exe), ouvrez-le et cliquez sur **Terminer** pour lancer le jeu après l’installation. Ensuite, retrouvez **Business War 2.0** dans le menu Démarrer. Dans l’archive complète, l’exécutable portable se trouve dans **Windows-x64/application/business_war.exe**. |
| Linux et macOS | Référez-vous au rapport pour la disponibilité des binaires. La version Web est également utilisable dans un navigateur compatible. |

## Étudiant

1. Connectez-vous ou lancez la démonstration.
2. En ligne, choisissez **Rejoindre une équipe** et saisissez le code transmis par le professeur avant la première clôture. Vous pouvez appartenir à une seule entreprise par simulation.
3. Choisissez la simulation dans la barre supérieure. Le tableau de bord indique le tour actif, la demande, la trésorerie et le dernier résultat de votre entreprise.
4. Ouvrez **Décisions** et saisissez les cinq valeurs du programme. Les champs affichent leur unité et leurs limites. L’application vérifie le budget avant d’envoyer la fiche.
5. Les équipiers voient la même décision. En cas de modification concurrente, fermez la fiche, actualisez et rouvrez-la pour prendre connaissance de la dernière version.
6. Dans **Messagerie**, choisissez **Toute la classe** ou votre entreprise. Dans **Classement**, consultez le rang et les résultats des tours clôturés.

## Professeur

1. Dans **Nouvelle simulation**, saisissez un titre, le nombre de tours (1 à 20), la demande (20 à 4 000 unités par tour) et la trésorerie initiale (20 000 à 1 000 000 FCFA).
2. Dans **Entreprises**, ajoutez jusqu’à 16 entreprises avant la première clôture. Copiez le code de chaque entreprise et communiquez-le à ses membres. Une équipe accueille jusqu’à huit étudiants.
3. Le tableau de bord indique combien d’entreprises ont remis une fiche. Annoncez l’échéance dans la messagerie de classe.
4. Choisissez **Clôturer le tour** et confirmez. Les entreprises sans fiche suivent le programme par défaut. Chaque clôture publie des résultats et ouvre le tour suivant, jusqu’au dernier tour.
5. Utilisez **Classement** pour le débriefing. Comparez notamment le prix, la demande, le chiffre d’affaires, les charges et la dette avec le rang obtenu. Les messages d’équipe sont également accessibles au professeur de la simulation.

## Super administrateur

Ouvrez **Comptes et rôles** pour chercher un compte par nom ou adresse et lui attribuer le rôle **Professeur**. Les changements sont journalisés. Le rôle étudiant permet de participer à une équipe. Le rôle professeur autorise la création de simulations et la gestion des simulations dont il est propriétaire. Le super administrateur voit l’ensemble des simulations. La création du premier super administrateur se fait depuis l’exploitation de Supabase.

## Dépannage

- **Code refusé** — vérifiez le code, votre rôle, le nombre de places et que la première clôture est encore à venir.
- **Trésorerie insuffisante** — réduisez la quantité ou les dépenses, ou ajustez l’emprunt dans les limites prévues.
- **Tour déjà clôturé** — actualisez la simulation et vérifiez le numéro du tour avant toute nouvelle saisie.
- **Serveur indisponible** — vérifiez l’URL, la connexion et l’état du projet Free. La démo reste accessible sans serveur.
- **Compte non confirmé** — vérifiez votre boîte de réception ou demandez à l’administrateur de provisionner le compte.
- **Changer de projet sur un appareil déjà configuré** — effacez les données locales du site ou de l’application, puis ouvrez de nouveau la configuration. Cette opération efface aussi la progression de démonstration sur cet appareil.
