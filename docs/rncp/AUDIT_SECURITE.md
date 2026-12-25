# Audit de sécurité interne du serveur (compétence C30, BC06)

Compte rendu de l'audit du serveur de production, réalisé le **23/12/2026**, avec le statut de chaque constat au **24/12/2026**.

Cette version est expurgée pour un dépôt public : ni adresse IP, ni nom de machine, ni identifiant de compte, ni empreinte de clé. Le compte rendu complet, avec les sorties de commandes, est conservé hors du dépôt par l'équipe.

> Les constats de cet audit sont numérotés **SEC-01 à SEC-17**. Ils s'appelaient A1 à A17 dans le compte rendu d'origine ; ils ont été renommés pour ne plus les confondre avec les défauts de l'audit d'accessibilité ([`AUDIT_ACCESSIBILITE.md`](AUDIT_ACCESSIBILITE.md)), numérotés A17 à A34. Le constat **S1** des tests d'intrusion (aucun en-tête de sécurité sur l'API), cité sous ce nom dans `ArboreBackend/intrusion_test.go` et l'[ADR 0010](../fr/decisions/0010-in-code-intrusion-tests.md), correspond à la partie API de **SEC-14**.

## Méthode

- **Lecture seule, depuis une session SSH sur la machine**, avec le compte d'exploitation et sans sudo : ports en écoute, comptes et groupes, configuration SSH, réglages du noyau, paquets en attente, services et processus. Ce qui demandait sudo a été relevé ensuite par l'équipe, avec des commandes qui ne modifient rien.
- **Comparaison avec le dépôt** : `ops/` (pare-feu, systemd, nginx) et `docker-compose.yml`. Les scripts de pare-feu, leurs unités systemd et la configuration nginx sont identiques au dépôt à l'octet près (empreintes SHA-256).
- **Aucun test depuis l'extérieur** : ni scan de ports, ni requête vers Cloudflare, l'hébergeur ou un autre fournisseur. C'est une décision, justifiée dans l'[ADR 0010](../fr/decisions/0010-in-code-intrusion-tests.md) : la partie applicative est testée dans le code (`ArboreBackend/intrusion_test.go`, voir [`PLAN_DE_TESTS.md`](PLAN_DE_TESTS.md), section 4).
- Gravité attribuée par l'équipe : **haute** (exploitable ou correctifs de sécurité inactifs), **moyenne** (surface d'attaque inutile ou défense manquante), **faible** (durcissement).

## Synthèse

| N° | Constat | Gravité | Statut au 24/12/2026 |
|---|---|---|---|
| SEC-01 | Redémarrage en attente : le noyau corrigé était installé mais pas chargé (9 semaines sans redémarrage) | Haute | **Corrigé** le 23/12 : redémarrage sur le noyau à jour |
| SEC-02 | 9 paquets de dépôts tiers en retard (Docker, containerd, nginx, outils MongoDB) : les mises à jour automatiques ne prennent que les paquets Debian | Moyenne | **Corrigé** le 23/12 : mise à jour manuelle groupée |
| SEC-03 | Entrée IPv6 non filtrée : adresse publique active, aucune règle sur `INPUT` en IPv6 | Moyenne | **Corrigé** le 23/12, de façon permanente : chaîne `ARBORE-IN6` versionnée (PR #991, déployée par #993, vérifiée après déploiement) |
| SEC-04 | LLMNR (port 5355) ouvert sur toutes les interfaces, en IPv4 et en IPv6 | Moyenne | **Corrigé** le 23/12 : LLMNR et mDNS coupés |
| SEC-05 | SSH : transfert X11 actif, connexion root par clé possible, pas de limite de tentatives ni de liste d'utilisateurs autorisés | Moyenne | **Corrigé** le 23/12 |
| SEC-06 | Aucune protection contre l'essai de mots de passe sur SSH | Moyenne | **Corrigé** le 23/12 : fail2ban installé, sur le journal systemd |
| SEC-07 | 7 clés SSH autorisées sur le compte d'exploitation, qui a sudo sans mot de passe (SEC-17) : une clé compromise donne root | Moyenne | **Revu** le 23/12 : les 7 clés sont attribuées (école et membres de l'équipe) et gardées. Retirer une clé le jour où son propriétaire quitte le projet ; refaire la revue à chaque changement d'équipe |
| SEC-08 | Les ouvriers de vignettes tournent en root, sans le durcissement du back et du web | Faible à moyenne | **Ouvert**. Préconisation : même bloc que le back (utilisateur non root, système de fichiers en lecture seule, `cap_drop: ALL`, `no-new-privileges`), à tester en dev |
| SEC-09 | Le service de stockage de développement (profil `dev`, arrêté) publierait ses ports sur toutes les interfaces, avec un mot de passe par défaut | Faible (latent) | **Ouvert**. Préconisation : publier sur la boucle locale et retirer le mot de passe par défaut |
| SEC-10 | Réglages réseau du noyau permissifs (envoi et acceptation de redirections, `kptr_restrict=0`) | Faible | **Ouvert**. Préconisation : un fichier `sysctl` versionné dans `ops/` |
| SEC-11 | Serveur de courrier local actif, sans usage visible | Faible | **Ouvert**, à décider : gain faible |
| SEC-12 | Le vhost de dev ne déclarait pas `ssl_protocols` | Faible | **Corrigé** : PR #987, en prod depuis la promotion #990 (23/12) |
| SEC-13 | Un conteneur en mauvaise santé n'était ni relancé ni signalé | Moyenne | **En partie corrigé** : relance automatique (au plus 3 fois par heure) en prod depuis #990. **Sonde de disponibilité pour l'API seulement** : moniteur Sentry sur `/health` depuis le 25/12/2026 (toutes les minutes, délai de 5 s, alerte après 3 échecs consécutifs). **Le web n'a pas de sonde** (l'offre gratuite n'inclut qu'un moniteur), et les résultats des contrôles peuvent être stockés hors de l'UE (voir [`HEBERGEMENT.md`](HEBERGEMENT.md)) |
| SEC-14 | En-têtes de sécurité absents de l'API (constat S1 des tests d'intrusion) ; pas de politique de sécurité du contenu (CSP) sur le web | Faible à moyenne | **Corrigé pour l'API** (en-têtes posés, en prod depuis #992, vérifiés par les tests d'intrusion). **CSP du web en rapport seulement** (#984) : elle observe sans bloquer |
| SEC-15 | Pas de limitation de débit dans nginx | Moyenne | **En observation** : règles en place en mode `limit_req_dry_run` (#983), maintenu jusqu'au 08/01/2027 inclus. Le back limite déjà le débit par utilisateur |
| SEC-16 | Version minimale de TLS acceptée par Cloudflare (TLS 1.0 et 1.1 acceptés au relevé de décembre) | Moyenne | **Corrigé** le 24/12 : version TLS minimale réglée sur 1.2, à la main dans le tableau de bord Cloudflare. Non vérifié par un test depuis l'extérieur, par choix (voir la méthode). À l'origine, nginx n'accepte que TLS 1.2 et 1.3 |
| SEC-17 | Le compte d'exploitation a sudo **sans mot de passe** sur toutes les commandes (règle par défaut de l'image Debian de l'hébergeur) | Moyenne | **Risque accepté** jusqu'après la soutenance (voir ci-dessous) |

**Bilan au 24/12, sur 17 constats** : 8 corrigés (SEC-01 à SEC-06, SEC-12, SEC-16) ; 3 en partie traités ou en observation (SEC-13, SEC-14 corrigé pour l'API mais pas encore appliqué au web, SEC-15) ; 1 revu (SEC-07) ; 4 ouverts, de gravité faible (SEC-08 à SEC-11) ; 1 risque accepté (SEC-17). Le seul constat de gravité haute (SEC-01) est corrigé, comme toutes les ouvertures réseau relevées (SEC-03, SEC-04).

## Ce qui est en ordre

Vérifié pendant l'audit, à conserver :

- **SSH** : connexion par mot de passe et par clavier interactif coupée.
- **Comptes** : deux comptes seulement ont un shell, et root est le seul uid 0.
- **Docker** : le compte d'exploitation n'est pas dans le groupe `docker`.
- **Ports** : le back et le web ne sont publiés que sur la boucle locale ; seul nginx est exposé, et `:80` et `:443` n'acceptent que les plages Cloudflare ([ADR 0009](../fr/decisions/0009-cloudflare-origin-firewall.md)).
- **Conteneurs du back et du web** : système de fichiers en lecture seule, `cap_drop: ALL`, `no-new-privileges`, utilisateurs non root, limites de mémoire, de CPU et de processus.
- **Secrets** : fichiers d'environnement en `600`, clés de chiffrement des sauvegardes dans un dossier en `700`.
- **Noyau** : AppArmor actif, adresses aléatoires (`randomize_va_space=2`), `dmesg` restreint, BPF non privilégié coupé, protection contre l'inondation SYN.
- **Mises à jour Debian** : automatiques, aucune mise à jour de sécurité en attente.
- **Tâches planifiées** : 4, toutes versionnées dans le dépôt.

## Le risque accepté : SEC-17

- **Constat** : `sudo -n true` réussit sans saisie ; la règle `NOPASSWD: ALL` vient de cloud-init, configuration par défaut de l'image Debian de l'hébergeur. Il n'y a donc aucune frontière entre le compte d'exploitation et root.
- **Pourquoi « moyenne » et pas « haute »** : l'accès SSH ne se fait que par clé (SEC-05) ; aucun service exposé ne tourne sous ce compte ; le script de déploiement a besoin de sudo pour Docker, nginx et systemd.
- **Préconisations, par coût croissant** :
  1. limiter les clés autorisées (SEC-07) : c'est ce qui borne le risque aujourd'hui ;
  2. journaliser sudo dans un fichier dédié ;
  3. restreindre le `NOPASSWD` aux commandes du déploiement et exiger un mot de passe pour le reste, à tester avec une session root ouverte (`visudo -c` avant chaque enregistrement).
- **Décision du 23/12/2026** : rien n'est changé avant la soutenance. Les clés ont été revues (SEC-07). Les préconisations 2 et 3 attendent un go, après le 08/01/2027.

## Limites de l'audit

- **Rien n'a été vu de l'extérieur** : ce qui est réellement joignable dépend aussi du filtrage de l'hébergeur, non testé.
- **Cloudflare, Firebase, MongoDB Atlas et Apple** sont hors périmètre.
- **L'application** est couverte par les tests d'intrusion dans le code (`ArboreBackend/intrusion_test.go`), pas par cet audit. Leur limite : le mode émulateur de Firebase ne vérifie pas la signature d'un jeton forgé.

## Documents liés

- [`HEBERGEMENT.md`](HEBERGEMENT.md) : choix d'hébergement et limites assumées
- [`PLAN_DE_TESTS.md`](PLAN_DE_TESTS.md), section 4 : tests de sécurité
- [`../fr/operations/vps-bootstrap.md`](../fr/operations/vps-bootstrap.md) : installation et durcissement du serveur
- [`../fr/architecture/05-infrastructure.md`](../fr/architecture/05-infrastructure.md) : pare-feu et chemins réseau
- [ADR 0009](../fr/decisions/0009-cloudflare-origin-firewall.md) et [ADR 0010](../fr/decisions/0010-in-code-intrusion-tests.md)
