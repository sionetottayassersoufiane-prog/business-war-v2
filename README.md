# Business War Arena

Business War Arena est une simulation de gestion d’entreprise pour la classe. Les équipes dirigent des entreprises concurrentes. Plusieurs professeurs se connectent au même serveur et gèrent chacun leurs parties.

## Télécharger Arena 1.6.0

- **Windows 64 bits.** Fermez l’ancienne fenêtre Arena, puis double-cliquez sur le nouveau fichier. [Télécharger le .exe](https://github.com/sionetottayassersoufiane-prog/business-war-v2/releases/download/installation-arena-v1.6.0/Business-War-Arena-1.6.0-Windows.exe).
- **macOS, Apple Silicon et Intel.** Ouvrez le fichier et glissez **Business War.app** dans **Applications**. Ouvrez ensuite Arena depuis ce dossier. [Télécharger le DMG universel](https://github.com/sionetottayassersoufiane-prog/business-war-v2/releases/download/installation-arena-v1.6.0/Business-War-Arena-1.6.0-Mac.dmg).
- **Android.** Ouvrez le fichier téléchargé pour installer Arena, puis collez le lien de classe envoyé par votre professeur. [Télécharger l’APK](https://github.com/sionetottayassersoufiane-prog/business-war-v2/releases/download/installation-arena-v1.6.0/Business-War-Arena-1.6.0-Android.apk).
- **Ubuntu et Debian, x64.** Ouvrez le paquet avec votre gestionnaire d’applications, puis lancez **Business War Arena** depuis le menu. En terminal, utilisez `sudo apt install ./Business-War-Arena-1.6.0-Linux-amd64.deb`. [Télécharger le .deb](https://github.com/sionetottayassersoufiane-prog/business-war-v2/releases/download/installation-arena-v1.6.0/Business-War-Arena-1.6.0-Linux-amd64.deb).
- **iPhone, iPad et Web.** Ouvrez l’adresse de votre classe dans le navigateur. Sur iPhone ou iPad, ajoutez Arena à l’écran d’accueil depuis Safari. [Guide Apple](https://support.apple.com/guide/iphone/open-as-web-app-iphea86e5236/ios).

Le lanceur Windows est non signé et l’application Mac est distribuée sans notarisation Apple. Les contrôles Windows ou macOS peuvent afficher une alerte au premier lancement.

[Voir la publication des installateurs](https://github.com/sionetottayassersoufiane-prog/business-war-v2/releases/tag/installation-arena-v1.6.0) · [Voir l’archive d’origine](https://github.com/sionetottayassersoufiane-prog/business-war-v2/releases/tag/arena-v1.3.0) · [Voir les sources d’Arena](https://github.com/sionetottayassersoufiane-prog/business-war-v2/tree/arena-multi-professeurs).

### Premier accès et récupération

Sur l’ordinateur qui héberge Arena, ouvrez l’application et choisissez le mot de passe du compte **`professeur`**. Pour récupérer un compte existant sous Windows, cliquez sur **Mot de passe professeur oublié**, puis choisissez votre nouveau mot de passe. Sur Mac, tapez **R**, puis **OUI** dans le Terminal d’Arena. La récupération conserve vos parties.

![Choix du mot de passe au premier accès](docs/arena-premier-acces.png)

### Rejoindre depuis un téléphone

Ouvrez le lien HTTPS de la classe depuis votre propre Wi-Fi ou vos données mobiles. Saisissez le lien dans l’application Android ou ouvrez-le dans le navigateur. Sur iPhone, utilisez Safari puis **Partager → Sur l’écran d’accueil → Ajouter**. [Guide Safari d’Apple](https://support.apple.com/guide/iphone/open-as-web-app-iphea86e5236/ios).

## Inviter des professeurs

1. Le professeur responsable réserve un identifiant à chaque collègue vérifié dans **Inviter des professeurs** et lui transmet son code à usage unique.
2. Le collègue choisit **Créer un compte professeur** et définit son propre mot de passe.
3. Dans sa partie, chaque professeur choisit **Comptes → Inviter un étudiant**. L’élève accepte l’invitation dans **Mes parties étudiantes** avec son compte.

## Jouer depuis des connexions Internet différentes

L’ordinateur du professeur héberge Arena et reste allumé et connecté. Sur cette machine, installez Tailscale et connectez-vous à votre compte. Dans Arena, ouvrez **Mes parties → Lien de classe → Activer le lien HTTPS**. Autorisez le partage si Tailscale le demande. Arena vérifie la page de connexion et le temps réel sur Internet, puis contrôle à nouveau l’adresse quand vous cliquez sur **Copier le lien**. Testez le lien depuis un téléphone en données mobiles avant de l’envoyer à la classe. Les étudiants ouvrent le lien dans leur navigateur et utilisent leurs identifiants Arena. [Guide de configuration](https://github.com/sionetottayassersoufiane-prog/business-war-v2/tree/arena-multi-professeurs#rejoindre-avec-sa-propre-connexion-internet).

## Gérer une partie

- Ouvrez **Entreprises → [entreprise] → Identifiant et code PDG** pour consulter l’identifiant, le code de la partie et le code provisoire encore actif. Pour un ancien compte PDG dont le code a expiré ou a été changé, le professeur peut générer un nouveau code provisoire. Un étudiant qui utilise son profil personnel conserve son mot de passe.
- Dans **Mes parties**, ouvrez le menu **⋮** de la partie, cliquez sur **Supprimer la partie**, puis confirmez. La suppression est définitive et les étudiants gardent leur profil Arena.

**Fondateur**

SIONE Totta Yasser Soufiane, étudiant en cycle ingénieur Informatique, Intelligence Artificielle et Applications à 2iE.

## Archives de Business War 2.0

<details>
<summary>Accéder aux fichiers et à la démonstration de la version 2.0.0</summary>

- **Windows x64** — [Télécharger l’installateur .exe](https://github.com/sionetottayassersoufiane-prog/business-war-v2/releases/download/v2.0.0/Business-War-2.0-Windows-x64-Setup.exe). Ouvrez le fichier et cliquez sur **Terminer** pour lancer Business War après l’installation.
- **Android** — [Télécharger le fichier .apk](https://github.com/sionetottayassersoufiane-prog/business-war-v2/releases/download/v2.0.0/Business-War-2.0.apk). Ouvrez le fichier téléchargé sur votre téléphone pour installer l’application.
- **Navigateur, iPhone et iPad** — [Ouvrir le jeu](https://sionetottayassersoufiane-prog.github.io/business-war-v2/), puis cliquer sur **Essayer la démonstration**.
- **Linux x64** — [Télécharger le paquet Linux](https://github.com/sionetottayassersoufiane-prog/business-war-v2/releases/download/v2.0.0/Business-War-Linux-x64.tar.gz).
- **macOS** — [Télécharger l’application pour Intel et Apple Silicon](https://github.com/sionetottayassersoufiane-prog/business-war-v2/releases/download/v2.0.0/Business-War-macOS.zip).

Retrouvez aussi l’archive complète dans les [téléchargements de la version 2.0.0](https://github.com/sionetottayassersoufiane-prog/business-war-v2/releases/tag/v2.0.0).

Business War 2.0 est une simulation de gestion d’entreprise destinée à l’enseignement. Des équipes dirigent des entreprises concurrentes, choisissent un prix, un volume de production, des budgets de marketing et de qualité, ainsi qu’un montant d’emprunt. Le professeur clôture les tours et compare les résultats avec la classe.

L’application est gratuite. Le projet ne prévoit ni abonnement, ni publicité, ni paiement intégré. Les comptes, les simulations et la synchronisation de classe utilisent le forfait Free de Supabase lorsqu’un projet est configuré.

## Jouer

La démonstration est accessible depuis l’écran d’accueil sans compte. Elle contient un marché de l’énergie solaire, trois entreprises et six tours. Le menu **Changer de rôle · démo** permet d’essayer les espaces étudiant, professeur et super administrateur sur le même appareil.

En classe, connectez-vous au projet indiqué par votre professeur. Un étudiant rejoint une équipe grâce à son code d’invitation. Un professeur crée le marché, forme les entreprises et clôture les tours. Le super administrateur attribue le rôle professeur et peut superviser toutes les simulations.

## Contenu du livrable

- **APPLICATIONS.zip** contient les compilations effectivement réalisées, avec leurs consignes de démarrage.
- **CODES_SOURCES.zip** contient le projet Flutter, les cibles natives, la migration et les tests PostgreSQL, les scripts et les workflows.
- **Documentation/** contient les guides, l’architecture, les procédures d’exploitation et le rapport de vérification.

L’état des compilations, de l’hébergement et des vérifications figure dans le **Rapport de livraison**. Pour le code téléchargé séparément, voir [la documentation du dépôt](docs/README.md).

</details>
