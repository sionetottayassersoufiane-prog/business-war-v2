# Architecture et règles du jeu

## Composants

Le front-end Flutter utilise une base Dart commune pour Android, Windows, Linux, macOS, iOS et le Web. Le mode hors ligne stocke ses données fictives dans SharedPreferences. Les builds peuvent intégrer une URL Supabase et une clé publique. Un build générique peut les recevoir depuis son écran de configuration.

Le client transmet les identifiants à Supabase Auth et conserve ses jetons de session en mémoire. PostgreSQL applique les autorisations et les règles de gestion. Les lectures passent par des fonctions PostgreSQL, exposées en RPC via PostgREST. Les écritures liées aux tours prennent un verrou sur la ligne de simulation. Les décisions portent un numéro de version pour protéger une fiche partagée des modifications concurrentes.

Supabase Realtime écoute les écritures dans **bw_events**. Les événements contiennent les identifiants nécessaires au filtrage, et l’application recharge sa vue après réception. En cas de déconnexion, le client rouvre la souscription et actualise périodiquement sa vue. Les résultats, messages et décisions sont stockés dans le schéma privé **bw_private**.

## Données et autorisations

| Données | Accès |
| --- | --- |
| Profils et rôles | Le profil est créé par un déclencheur sur Supabase Auth. L’inscription reçoit le rôle étudiant. Le super administrateur peut rechercher des comptes et attribuer les rôles étudiant et professeur. |
| Simulations | L’étudiant voit ses simulations. Le professeur voit celles dont il est propriétaire. Le super administrateur peut toutes les superviser. |
| Équipes | Les membres et les encadrants accèdent à la simulation. Un code d’invitation complet est visible par l’équipe concernée et les encadrants. Les indicateurs de marché sont communs aux équipes. |
| Décisions | Les membres voient et modifient la fiche commune de leur équipe pendant le tour ouvert. Les professeurs reçoivent le nombre de fiches enregistrées. Les résultats sont publiés à la clôture. |
| Messages | Les participants accèdent au canal de classe et à leur canal d’équipe. Les encadrants autorisés peuvent lire les canaux de la simulation. |
| Événements | Les clients authentifiés peuvent lire les événements permis par RLS. Les fonctions SQL autorisées écrivent les événements. |

Le schéma privé bloque la lecture directe par les clients. Les fonctions publiques autorisées fixent leur search path et qualifient les références. Les actions de gestion procèdent à un contrôle de rôle côté serveur. Les comptes de super administrateur sont provisionnés par l’exploitant et protégés des modifications de rôle via l’application. Les codes générés par PostgreSQL utilisent 32 caractères hexadécimaux. Les messages sont limités à 1 000 caractères et douze envois par minute et par compte. Le tableau de bord récupère les 200 messages accessibles les plus récents et la recherche de comptes renvoie jusqu’à 100 résultats.

## Déroulement d’un tour

Toutes les quantités et tous les montants sont entiers. Les bornes du prix, de la production, du marketing, de la qualité et du nouvel emprunt sont respectivement 850–3 700 FCFA, 0–240 unités, 0–50 000 FCFA, 0–40 000 FCFA et 0–100 000 FCFA. La dette totale après nouvel emprunt est plafonnée à 200 000 FCFA. La production, le marketing et la qualité engagés doivent tenir dans la trésorerie disponible après décaissement des frais fixes et prise en compte du nouvel emprunt.

1. Le coût de production est de 680 FCFA par unité, les frais fixes de 12 000 FCFA par tour. Le stock d’ouverture s’ajoute à la production.
2. L’attractivité vaut 100 + partie entière de (3 700 − prix) / 25 + partie entière de marketing / 500 + partie entière de qualité / 600. La demande initiale est répartie selon l’attractivité, plafonnée par le stock disponible. Le reliquat est réparti à parts égales entre les entreprises qui ont de la capacité. Les unités restantes suivent l’attractivité décroissante et, à égalité, l’identifiant d’entreprise.
3. Le chiffre d’affaires vaut ventes × prix. Les charges comprennent les frais fixes, le coût des unités vendues, le marketing, la qualité et les intérêts. Le résultat vaut chiffre d’affaires moins charges.
4. Les intérêts correspondent à 3 % arrondis à l’entier supérieur, calculés sur la dette d’ouverture augmentée du nouvel emprunt. Le remboursement de principal vaut 20 % de cette dette, arrondis à l’entier supérieur. La trésorerie paie toutes les unités produites et les sorties de fonds, dont intérêts et remboursement. Une trésorerie peut devenir négative après clôture.
5. Le classement est trié par capitaux propres, définis comme trésorerie + (stock restant × 680) − dette. Une égalité de capitaux est départagée par l’identifiant d’entreprise. Avec un résultat négatif, les équipes peuvent ajuster les engagements du prochain tour.

La stratégie par défaut fixe le prix à 1 800 FCFA, produit 60 unités, consacre 6 000 FCFA au marketing et 4 000 FCFA à la qualité, sans nouvel emprunt. Sous 62 800 FCFA de trésorerie, elle conserve le prix et met la production et les dépenses discrétionnaires à zéro. Le stock antérieur reste disponible à la vente.

## Contrat des opérations

Chaque RPC reçoit un argument JSON **p**. Les identifiants de simulation, d’entreprise et de compte sont des UUID.

| Fonction | Entrée principale | Résultat |
| --- | --- | --- |
| bw_dashboard | room facultatif | Profil, simulations accessibles, détail de la simulation sélectionnée |
| bw_create_room | title, max_rounds, demand, start_cash | Identifiant de simulation |
| bw_add_team | room, name | Identifiant d’entreprise |
| bw_join | code | Identifiant de simulation |
| bw_decision | room, round, version et cinq valeurs de la décision | Nouvelle version |
| bw_resolve | room, round | Numéro du tour clôturé |
| bw_message | room, team facultatif, body | Identifiant du message |
| bw_accounts | query | Liste des comptes |
| bw_set_role | account, role | Rôle appliqué |

Une décision initiale utilise la version 0. Une simulation terminée reste consultable. Une clôture adressée à un ancien tour ne rejoue pas le traitement. L’APK, les exécutables et le site Web embarquent uniquement des paramètres publics lorsqu’ils sont préconfigurés.

