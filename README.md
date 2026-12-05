# Business War Arena 1.3.0

Business War Arena est une simulation de gestion d’entreprise. Les équipes dirigent des entreprises concurrentes, prennent leurs décisions et comparent leurs résultats année après année. Projet de SIONE Totta Yasser Soufiane, étudiant en cycle ingénieur Informatique, Intelligence Artificielle et Applications à 2iE.

## Ouvrir l’application

- **Windows 64 bits.** Ferme l’ancienne fenêtre Arena, puis lance `Business-War-Arena-1.3.0-Windows.exe`. Garde la fenêtre ouverte pendant les parties. Elle indique aussi l’adresse pour le réseau local.
- **Mac.** Dans **À propos de ce Mac**, regarde si ton ordinateur indique une puce **Apple** ou un processeur **Intel**. Télécharge le ZIP correspondant, décompresse-le et ouvre **Business War.app**. Le moteur Node.js est inclus. Laisse la fenêtre Terminal ouverte pendant les parties. Pour une alerte de macOS, consulte les [indications d’Apple](https://support.apple.com/fr-fr/102445).
- **Android.** Ouvre `Business-War-Arena-1.3.0-Android.apk`, puis saisis le lien de la classe. Tu peux aussi ouvrir sa page directement dans Chrome. Les données de l’ancienne édition Android autonome restent dans cette édition.
- **iPhone.** Ouvre le lien de la classe dans **Safari**. Choisis **Partager**, **Sur l’écran d’accueil**, puis **Ajouter**. Active **Ouvrir comme app web** si l’option apparaît. [Guide Apple](https://support.apple.com/guide/iphone/open-as-web-app-iphea86e5236/ios).
- **Linux et autres navigateurs.** Ouvre l’adresse du serveur Arena dans ton navigateur.

## Choisir ou récupérer le mot de passe

Au premier démarrage, Arena indique l’identifiant **`professeur`**. Sur l’ordinateur qui héberge la classe, choisis puis confirme ton mot de passe dans l’écran **Premier accès**.

Si le compte a déjà été configuré sous Windows, clique sur **Mot de passe professeur oublié** dans la fenêtre du lanceur et confirme. Arena ouvre la page où tu choisis un nouveau mot de passe, avec ton identifiant actuel. Sur Mac, tape **R**, puis **OUI** dans le Terminal d’Arena. La récupération conserve les parties et ferme les sessions du compte responsable.

## Ajouter plusieurs professeurs

1. Connecte-toi avec les identifiants du professeur qui a initialisé Arena.
2. Après avoir vérifié qu’il s’agit d’un collègue, le professeur responsable ouvre **Inviter des professeurs** dans **Mes parties**, saisit l’identifiant du collègue et génère son code personnel. Le code est valable sept jours et sert une fois.
3. Le collègue ouvre le lien du même serveur. Dans **Espace professeur**, il choisit **Créer un compte professeur**, reprend l’identifiant réservé et le code reçu, puis choisit son propre mot de passe.
4. Chaque professeur crée ses parties, invite ses étudiants et gère ses résultats.

## Inviter un étudiant qui possède déjà un profil

1. L’étudiant ouvre Arena avec son compte et transmet l’identifiant affiché dans **Mes parties étudiantes**. Il peut créer gratuitement un profil depuis l’accueil. Un étudiant qui utilise déjà un ancien accès d’équipe peut choisir **Activer mon profil étudiant** depuis son espace d’équipe.
2. Dans sa partie, le professeur ouvre **Comptes**, choisit **Inviter un étudiant**, saisit l’identifiant et sélectionne l’équipe et le poste.
3. L’invitation apparaît dans **Mes parties étudiantes**. L’étudiant choisit **Accepter et jouer** et retrouve ensuite cette partie avec le même profil. Un même profil peut participer à des parties de plusieurs professeurs.

## Rejoindre avec sa propre connexion Internet

1. Sur le PC ou le Mac qui héberge Arena, le professeur responsable ouvre **Mes parties → Ouvrir un lien Internet → Activer le lien**.
2. Il partage le lien HTTPS qui s’affiche. Chacun l’ouvre depuis son propre ordinateur ou téléphone, en Wi-Fi ou sur ses données mobiles, puis utilise son propre compte.
3. Le serveur doit rester allumé et connecté. **Couper l’accès Internet** ferme le lien. À la prochaine ouverture du partage, Arena génère une nouvelle adresse. Si le lien change, ouvre la nouvelle adresse et reconnecte-toi.

Le lien temporaire utilise gratuitement Cloudflare Quick Tunnels. Il est public et la connexion aux comptes protège l’accès aux parties. [Fonctionnement de Quick Tunnels](https://developers.cloudflare.com/tunnel/get-started/quick-tunnels/).

## Serveur commun et sauvegarde

Le serveur peut fonctionner gratuitement sur un ordinateur de l’établissement. Les comptes et les parties sont partagés entre les participants qui rejoignent le même serveur. Sur le réseau local, l’adresse affichée par le lanceur suffit.

Les comptes et les parties sont stockés dans le dossier de données du serveur. Avant une sauvegarde ou un transfert, arrête le serveur et copie l’intégralité du dossier, y compris les fichiers associés à SQLite et le secret conservé localement. Sous Windows, le dossier par défaut est sous `%LOCALAPPDATA%\BusinessWarClasse`. Sur Mac, les données sont sous `~/Library/Application Support/Business War`. En mode source, définis `DATA_DIR` pour choisir l’emplacement.

## Sources et vérifications

Le dossier `app` contient le projet Flutter. Le dossier `server` contient le serveur Node.js et l’interface Web compilée.

1. Installe Node.js 24 ou ultérieur. Dans `server`, lance `npm ci`, puis `npm start`.
2. Ouvre `http://localhost:3000` depuis la machine qui exécute le serveur et choisis le mot de passe. Utilise `server/test/smoke.js` et `server/test/first-access.js` sur des bases de test isolées. Ces tests créent des comptes, changent les mots de passe et créent des parties.
3. Sous Windows, avec Flutter dans le chemin des commandes, lance `reconstruire-web.ps1` pour mettre à jour les fichiers Web dans `server/public`. Le dossier `windows` contient le code du lanceur. Les scripts de conditionnement réutilisent les moteurs de la distribution Arena d’origine. Pour l’option `--share-runtime`, récupère les fichiers `cloudflared-windows-amd64.exe`, `cloudflared-darwin-amd64.tgz`, `cloudflared-darwin-arm64.tgz` et la licence `LICENSE-cloudflared.txt`. Vérifie les empreintes du fournisseur avant de les intégrer. [Cloudflared 2026.12.0](https://github.com/cloudflare/cloudflared/releases/tag/2026.12.0).

Pour exposer un serveur existant sur Internet, configure `BUSINESS_WAR_HOSTED=1`, un mot de passe initial de 12 caractères ou plus dans `PROFESSOR_PASSWORD`, un volume persistant et un proxy HTTPS compatible WebSocket. Active `TRUST_PROXY=1` uniquement avec un proxy de confiance directement devant Node.js. Le PDF simple, Word et la source LaTeX sont intégrés. Le PDF produit par pdfLaTeX requiert l’installation locale de ce programme sur le serveur.
