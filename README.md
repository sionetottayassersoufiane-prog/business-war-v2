# Business War Arena 1.1.1

Business War Arena est une simulation de gestion d’entreprise. Les équipes dirigent des entreprises concurrentes, prennent leurs décisions et comparent leurs résultats année après année. Projet de SIONE Totta Yasser Soufiane, étudiant en cycle ingénieur Informatique, Intelligence Artificielle et Applications à 2iE.

## Ouvrir l’application

- **Windows 64 bits**. Ferme la fenêtre Arena si elle est déjà ouverte, puis lance `Business-War-Arena-1.1.1-Windows.exe`. Garde la fenêtre du serveur ouverte pendant les parties. Pour les élèves sur le même réseau, communique l’adresse indiquée dans cette fenêtre.
- **Android ARM64**. Ouvre `Business-War-Arena-1.1.1-Android.apk` sur le téléphone. Android peut demander d’autoriser ce téléchargement à installer l’application. L’APK utilise la même signature que la version Arena précédente et conserve son dossier de parties en cas de mise à jour. Pour rejoindre une classe sur le serveur commun depuis un téléphone, ouvre l’adresse de ce serveur dans le navigateur. Le serveur embarqué dans l’APK est réservé au téléphone.
- **Mac Intel ou Apple Silicon**. Décompresse `Business-War-Arena-1.1.1-Mac.zip`, puis ouvre `Business War.app`. Le lanceur télécharge gratuitement le moteur Node.js au premier démarrage s’il ne le trouve pas sur le Mac. Garde le serveur ouvert pendant les parties.
- **Navigateur, y compris sur iPhone ou Linux**. Ouvre l’adresse du serveur Arena. Pour un cours sur le réseau de l’établissement, garde le serveur en marche sur l’ordinateur qui héberge la séance.

## Ajouter plusieurs professeurs

1. Sur un nouveau serveur, repère **Identifiant initial : professeur** et le mot de passe provisoire dans la fenêtre de démarrage. Sous Windows, tu peux sélectionner ou copier le mot de passe avant de cliquer sur **Ouvrir l’application**. Sur un serveur déjà utilisé, connecte-toi avec tes identifiants habituels.
2. Dans **Mes parties**, le premier professeur ouvre **Inviter des professeurs**, choisit **Générer un code**, puis copie le code. Il peut transmettre le même code à plusieurs collègues.
3. Les collègues ouvrent l’adresse du même serveur. Dans le bloc **Espace professeur** de l’écran de connexion, ils choisissent **Créer un compte professeur** puis renseignent leur nom, leur identifiant, leur mot de passe et le code.
4. Chaque professeur crée ses parties, distribue les identifiants aux élèves et gère ses propres résultats. Les comptes étudiants restent liés à leur partie. Un nouveau code d’invitation remplace le précédent. Les comptes créés avec l’ancien code restent actifs.

## Serveur commun et sauvegarde

Le serveur peut fonctionner gratuitement sur un ordinateur de l’établissement. Les professeurs et les élèves utilisent tous son adresse lorsqu’ils jouent ensemble. Depuis des réseaux différents, il faut disposer d’une adresse HTTPS accessible aux participants et d’un serveur qui reste allumé. L’installation d’Arena sur plusieurs appareils crée une base locale par appareil.

Les comptes et les parties sont stockés dans le dossier de données du serveur. Avant une sauvegarde ou un transfert, arrête le serveur et copie l’intégralité du dossier, y compris les fichiers associés à SQLite et le secret conservé localement. Sous Windows, le dossier par défaut est sous `%LOCALAPPDATA%\BusinessWarClasse`. Sur Mac, les données sont sous `~/Library/Application Support/Business War`. En mode source, définis `DATA_DIR` pour choisir l’emplacement.

## Sources et vérifications

Le dossier `app` contient le projet Flutter. Le dossier `server` contient le serveur Node.js et l’interface Web compilée.

1. Installe Node.js 24 ou ultérieur. Dans `server`, lance `npm ci`, puis `npm start`.
2. Ouvre `http://localhost:3000`. Le mot de passe provisoire du premier professeur apparaît dans le terminal. Utilise `server/test/smoke.js` sur un serveur de test avec une base vide. Le test crée des comptes et des parties et change le mot de passe initial.
3. Sous Windows, avec Flutter dans le chemin des commandes, lance `reconstruire-web.ps1` pour mettre à jour les fichiers Web dans `server/public`. Le dossier `windows` contient le code du lanceur. Les scripts de conditionnement réutilisent les moteurs de la distribution Arena d’origine.

Pour exposer un serveur existant sur Internet, configure `BUSINESS_WAR_HOSTED=1`, un mot de passe initial de 12 caractères ou plus dans `PROFESSOR_PASSWORD`, un volume persistant et un proxy HTTPS compatible WebSocket. Active `TRUST_PROXY=1` uniquement avec un proxy de confiance directement devant Node.js. Le PDF simple, Word et la source LaTeX sont intégrés. Le PDF produit par pdfLaTeX requiert l’installation locale de ce programme sur le serveur.
