# Business War Arena 1.2.0

Business War Arena est une simulation de gestion d’entreprise. Les équipes dirigent des entreprises concurrentes, prennent leurs décisions et comparent leurs résultats année après année. Projet de SIONE Totta Yasser Soufiane, étudiant en cycle ingénieur Informatique, Intelligence Artificielle et Applications à 2iE.

## Ouvrir l’application

- **Windows 64 bits.** Ferme l’ancienne fenêtre Arena, puis lance `Business-War-Arena-1.2.0-Windows.exe`. Garde la fenêtre ouverte pendant les parties. Elle indique l’adresse à communiquer aux participants sur le même réseau.
- **Mac.** Dans **À propos de ce Mac**, regarde si ton ordinateur indique une puce **Apple** ou un processeur **Intel**. Télécharge le ZIP correspondant, décompresse-le et ouvre **Business War.app**. Le moteur Node.js est inclus. Laisse la fenêtre Terminal ouverte pendant les parties. Pour une alerte de macOS, consulte les [indications d’Apple](https://support.apple.com/fr-fr/102445).
- **Android.** Ouvre `Business-War-Arena-1.2.0-Android.apk`, puis indique l’adresse du PC ou du Mac qui héberge la classe. Si l’installation est refusée, ouvre cette même adresse directement dans Chrome. La version Android est un client du serveur Arena. Les données d’une ancienne application Android locale restent dans cette application.
- **iPhone.** Connecte l’iPhone au Wi-Fi de l’ordinateur qui héberge Arena. Ouvre dans **Safari** l’adresse affichée par Arena sur l’ordinateur. Choisis **Partager**, **Sur l’écran d’accueil**, puis **Ajouter**. Active **Ouvrir comme app web** si l’option apparaît. [Guide Apple](https://support.apple.com/guide/iphone/open-as-web-app-iphea86e5236/ios).
- **Linux et autres navigateurs.** Ouvre l’adresse du serveur Arena dans ton navigateur.

## Choisir ou récupérer le mot de passe

Au premier démarrage, Arena indique l’identifiant **`professeur`**. Sur l’ordinateur qui héberge la classe, choisis puis confirme ton mot de passe dans l’écran **Premier accès**.

Si le compte a déjà été configuré sous Windows, clique sur **Mot de passe professeur oublié** dans la fenêtre du lanceur et confirme. Arena ouvre la page où tu choisis un nouveau mot de passe, avec ton identifiant actuel. Sur Mac, tape **R**, puis **OUI** dans le Terminal d’Arena. La récupération conserve les parties et ferme les sessions du compte responsable.

## Ajouter plusieurs professeurs

1. Connecte-toi avec les identifiants du professeur qui a initialisé Arena.
2. Dans **Mes parties**, le premier professeur ouvre **Inviter des professeurs**, choisit **Générer un code**, puis copie le code. Il peut transmettre le même code à plusieurs collègues.
3. Les collègues ouvrent l’adresse du même serveur. Dans le bloc **Espace professeur** de l’écran de connexion, ils choisissent **Créer un compte professeur** puis renseignent leur nom, leur identifiant, leur mot de passe et le code.
4. Chaque professeur crée ses parties, distribue les identifiants aux élèves et gère ses propres résultats. Les comptes étudiants restent liés à leur partie. Un nouveau code d’invitation remplace le précédent. Les comptes créés avec l’ancien code restent actifs.

## Serveur commun et sauvegarde

Le serveur peut fonctionner gratuitement sur un ordinateur de l’établissement. Les professeurs et les élèves utilisent tous son adresse lorsqu’ils jouent ensemble. Depuis des réseaux différents, il faut disposer d’une adresse HTTPS accessible aux participants et d’un serveur qui reste allumé. L’installation d’Arena sur plusieurs appareils crée une base locale par appareil.

Les comptes et les parties sont stockés dans le dossier de données du serveur. Avant une sauvegarde ou un transfert, arrête le serveur et copie l’intégralité du dossier, y compris les fichiers associés à SQLite et le secret conservé localement. Sous Windows, le dossier par défaut est sous `%LOCALAPPDATA%\BusinessWarClasse`. Sur Mac, les données sont sous `~/Library/Application Support/Business War`. En mode source, définis `DATA_DIR` pour choisir l’emplacement.

## Sources et vérifications

Le dossier `app` contient le projet Flutter. Le dossier `server` contient le serveur Node.js et l’interface Web compilée.

1. Installe Node.js 24 ou ultérieur. Dans `server`, lance `npm ci`, puis `npm start`.
2. Ouvre `http://localhost:3000` depuis la machine qui exécute le serveur et choisis le mot de passe. Utilise `server/test/smoke.js` et `server/test/first-access.js` sur des bases de test isolées. Ces tests créent des comptes, changent les mots de passe et créent des parties.
3. Sous Windows, avec Flutter dans le chemin des commandes, lance `reconstruire-web.ps1` pour mettre à jour les fichiers Web dans `server/public`. Le dossier `windows` contient le code du lanceur. Les scripts de conditionnement réutilisent les moteurs de la distribution Arena d’origine.

Pour exposer un serveur existant sur Internet, configure `BUSINESS_WAR_HOSTED=1`, un mot de passe initial de 12 caractères ou plus dans `PROFESSOR_PASSWORD`, un volume persistant et un proxy HTTPS compatible WebSocket. Active `TRUST_PROXY=1` uniquement avec un proxy de confiance directement devant Node.js. Le PDF simple, Word et la source LaTeX sont intégrés. Le PDF produit par pdfLaTeX requiert l’installation locale de ce programme sur le serveur.
