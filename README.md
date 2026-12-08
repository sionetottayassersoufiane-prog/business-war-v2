# Business War Arena 1.6.0

Business War Arena est une simulation de gestion d’entreprise. Les équipes dirigent des entreprises concurrentes, prennent leurs décisions et comparent leurs résultats année après année. Projet de SIONE Totta Yasser Soufiane, étudiant en cycle ingénieur Informatique, Intelligence Artificielle et Applications à 2iE.

## Ouvrir l’application

- **Windows 64 bits.** Ferme l’ancienne fenêtre Arena, puis lance `Business-War-Arena-1.6.0-Windows.exe`. Garde la fenêtre ouverte pendant les parties.
- **Mac.** Ouvre le DMG universel, glisse **Business War.app** dans **Applications**, puis lance Arena depuis ce dossier. Laisse la fenêtre Terminal ouverte pendant les parties. [Indications d’Apple](https://support.apple.com/fr-fr/102445).
- **Android.** Ouvre le lien reçu dans Chrome, ou installe l’APK et saisis le lien dans Arena.
- **iPhone.** Ouvre le lien de la classe dans **Safari**. Choisis **Partager**, **Sur l’écran d’accueil**, puis **Ajouter**. Active **Ouvrir comme app web** si l’option apparaît. [Guide Apple](https://support.apple.com/guide/iphone/open-as-web-app-iphea86e5236/ios).
- **Ubuntu et Debian 64 bits.** Installe le paquet DEB, puis ouvre **Business War Arena** depuis le menu. L’adresse de classe fonctionne dans un navigateur.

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

Sur l’ordinateur qui héberge la classe, ouvre Arena et configure le compte professeur au premier démarrage. Installe Tailscale et connecte le compte du responsable de l’ordinateur. Pour un usage personnel non commercial, le forfait Personnel permet d’utiliser Funnel sans frais dans les limites de ce forfait. [Installer Tailscale](https://tailscale.com/download) · [Offres Tailscale](https://tailscale.com/pricing).

1. Depuis l’ordinateur du professeur, ouvre **Mes parties → Lien de classe → Activer le lien HTTPS**. Si Tailscale demande une autorisation, ouvre la page d’autorisation affichée, puis relance l’activation.
2. Attends la confirmation de la page de connexion et du temps réel. Arena teste le DNS public, le certificat HTTPS, les fichiers de l’interface et la connexion WebSocket. La mise en service DNS peut prendre quelques minutes. Utilise **Vérifier le lien** pour relancer le contrôle. [Configuration officielle de Funnel](https://tailscale.com/docs/features/tailscale-funnel).
3. Clique sur **Copier le lien**. Arena le contrôle de nouveau au moment de la copie. Pour inviter un autre professeur, transmets le même lien et son code d’invitation. Le collègue peut ouvrir **Espace professeur** depuis la page de connexion.
4. Avant le premier cours, ouvre le lien sur un téléphone dont le Wi-Fi est coupé. Avec un profil de test, vérifie la connexion et l’apparition d’une invitation. Les étudiants peuvent ensuite utiliser leur propre Wi-Fi ou leurs données mobiles.

Les étudiants ouvrent directement le lien, puis saisissent leur identifiant et leur mot de passe Arena. Le PC ou le Mac, Arena et Tailscale doivent rester allumés et connectés. Le même lien fonctionne après un redémarrage d’Arena tant que l’adresse Tailscale de l’ordinateur reste la même. Sur Windows, le mode **Run unattended** permet à Tailscale de rester connecté après la fermeture de session. [Mode serveur de Tailscale](https://tailscale.com/docs/how-to/run-unattended).

Pour fermer ce partage, utilise la commande Funnel correspondante avec `off`. Pour vérifier que le réseau extérieur atteint effectivement la classe, ouvre le lien sur un appareil utilisant ses données mobiles et connecte-toi avec un compte étudiant de test.

## Serveur commun et sauvegarde

Dans **Mes parties**, chaque professeur peut ouvrir le menu d’une de ses parties et choisir **Supprimer la partie**. Confirme pour retirer définitivement la partie, ses résultats et ses accès d’équipe. Les profils personnels restent disponibles.

Dans une partie, ouvre **Entreprises**, choisis une entreprise, puis sélectionne **Identifiant et code PDG**. Les codes provisoires émis par Arena 1.6.0 restent consultables jusqu’au choix d’un mot de passe. Pour un code antérieur ou oublié, **Générer un nouveau code** remplace l’ancien. Un PDG associé à son profil étudiant se connecte avec ses identifiants personnels.

Le serveur peut fonctionner gratuitement sur un ordinateur de l’établissement. Les comptes et les parties sont partagés entre les participants qui rejoignent le même serveur. Sur le réseau local, l’adresse affichée par le lanceur suffit.

Les comptes et les parties sont stockés dans le dossier de données du serveur. Avant une sauvegarde ou un transfert, arrête le serveur et copie l’intégralité du dossier, y compris les fichiers associés à SQLite et le secret conservé localement. Sous Windows, le dossier par défaut est sous `%LOCALAPPDATA%\BusinessWarClasse`. Sur Mac, les données sont sous `~/Library/Application Support/Business War`. En mode source, définis `DATA_DIR` pour choisir l’emplacement.

## Sources et vérifications

Le dossier `app` contient le projet Flutter. Le dossier `server` contient le serveur Node.js et l’interface Web compilée.

1. Installe Node.js 24 ou ultérieur. Dans `server`, lance `npm ci`, puis `npm start`.
2. Ouvre `http://localhost:3000` depuis la machine qui exécute le serveur et choisis le mot de passe. Pour utiliser Funnel en mode source, définis `ARENA_CLASS_PORT=39172` avant de lancer Node. Le port de classe écoute uniquement sur l’ordinateur hôte et les opérations de premier accès restent sur le port d’administration. Utilise `server/test/smoke.js`, `server/test/first-access.js` et `server/test/class-link.js` sur des bases de test isolées.
3. Sous Windows, avec Flutter dans le chemin des commandes, lance `reconstruire-web.ps1` pour mettre à jour les fichiers Web dans `server/public`. Le dossier `windows` contient le code du lanceur. Les scripts de conditionnement réutilisent les moteurs de la distribution Arena d’origine. Pour l’option `--share-runtime`, récupère les fichiers `cloudflared-windows-amd64.exe`, `cloudflared-darwin-amd64.tgz`, `cloudflared-darwin-arm64.tgz` et la licence `LICENSE-cloudflared.txt`. Vérifie les empreintes du fournisseur avant de les intégrer. [Cloudflared 2026.12.0](https://github.com/cloudflare/cloudflared/releases/tag/2026.12.0).

Pour exposer un serveur existant sur Internet, configure `BUSINESS_WAR_HOSTED=1`, un mot de passe initial de 12 caractères ou plus dans `PROFESSOR_PASSWORD`, un volume persistant et un proxy HTTPS compatible WebSocket. Active `TRUST_PROXY=1` uniquement avec un proxy de confiance directement devant Node.js. Le PDF simple, Word et la source LaTeX sont intégrés. Le PDF produit par pdfLaTeX requiert l’installation locale de ce programme sur le serveur.
