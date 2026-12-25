# Hébergement : choix, justifications et limites assumées (compétence C30)

Relevé du 23/12/2026, section « Disponibilité » mise à jour le 25/12/2026. Ce document résume où tourne Arbore et pourquoi. Le détail d'exploitation reste dans les documents existants :

- vue de déploiement : [`../fr/architecture/05-infrastructure.md`](../fr/architecture/05-infrastructure.md) ; conteneurs : [`../fr/architecture/02-containers.md`](../fr/architecture/02-containers.md) ; contexte : [`../fr/architecture/01-context.md`](../fr/architecture/01-context.md) ;
- provisionnement du serveur : [`../fr/operations/vps-bootstrap.md`](../fr/operations/vps-bootstrap.md) ;
- environnements prod et dev : [`../fr/operations/environnements.md`](../fr/operations/environnements.md) ;
- stockage des modèles 3D : [`../fr/operations/stockage-assets.md`](../fr/operations/stockage-assets.md) ;
- fournisseur d'IA : [`../fr/operations/fournisseurs-llm.md`](../fr/operations/fournisseurs-llm.md) ;
- supervision : [`../fr/operations/observability.md`](../fr/operations/observability.md) ;
- configuration système versionnée : [`../../ops/README.md`](../../ops/README.md) ; Terraform : [`../../infra/README.md`](../../infra/README.md).

## 1. Ce qui tourne, et où

| Brique | Fournisseur | Lieu | Rôle | Source |
|---|---|---|---|---|
| Serveur applicatif | OVHcloud, VPS Debian 12 | Gravelines (GRA), France | back Go et site web Next.js, prod et dev sur la même machine dans deux checkouts ; nginx sur l'hôte ; Docker Compose | politique de confidentialité de l'app (`PRIVACY_SECTION_SHARING_ITEM1` dans `ArboreUi/ArboreUi/fr.lproj/Localizable.strings`) ; [`../fr/architecture/05-infrastructure.md`](../fr/architecture/05-infrastructure.md) |
| Base de données | MongoDB Atlas, offre M0 | AWS Paris, région eu-west-3, répliquée sur 3 nœuds | bases `arbore` (prod) et `arbore_dev` sur le même cluster | politique de confidentialité ; [`../fr/operations/vps-bootstrap.md`](../fr/operations/vps-bootstrap.md) ; #973 |
| Authentification | Firebase Auth (Google), connexion Apple et Google | pas de région configurable : Firebase Authentication est un service global, sans choix d'emplacement | identité, jetons vérifiés par le back | [ADR 0004](../fr/decisions/0004-firebase-auth.md) |
| Bordure réseau | Cloudflare (proxy, TLS « Full (strict) », certificat d'origine), DNS géré par Terraform | réseau Cloudflare | seul point d'entrée HTTP(S) de l'origine | [ADR 0009](../fr/decisions/0009-cloudflare-origin-firewall.md) ; [`../fr/operations/vps-bootstrap.md`](../fr/operations/vps-bootstrap.md) ; `infra/dns.tf` |
| Modèles 3D et photos | disque du VPS (`STORAGE_PROVIDER=filesystem`) ; R2 conservé en repli | Gravelines | servis par le back | [ADR 0011](../fr/decisions/0011-filesystem-model-storage.md) ; [`../fr/operations/stockage-assets.md`](../fr/operations/stockage-assets.md) |
| IA (assistant, diagnostic) | Mistral AI, seul fournisseur | Union européenne | appelé par le back uniquement | [ADR 0008](../fr/decisions/0008-mistral-single-llm-provider.md) ; [`../fr/operations/fournisseurs-llm.md`](../fr/operations/fournisseurs-llm.md) |
| Rapports d'erreurs | Sentry, un projet par composant, opt-in côté app | région UE (`de.sentry.io`, Allemagne) : les DSN de l'app et du web visent `ingest.de.sentry.io`, et l'organisation est rattachée à `https://de.sentry.io` (relevé le 24/12/2026) | erreurs iOS, web et back | [`../fr/operations/observability.md`](../fr/operations/observability.md) |
| Images Docker | GitHub Container Registry (ghcr.io) | GitHub | images construites par la CI, tirées au déploiement | [`../../.github/workflows/deploy.yml`](../../.github/workflows/deploy.yml) |
| Site vitrine | GitHub Pages, dépôt `ArboreTeam/Arbore_SiteVitrine`, branche `main`, domaine personnalisé, HTTPS imposé | GitHub | pages statiques | API GitHub `repos/ArboreTeam/Arbore_SiteVitrine/pages`, 23/12/2026 |
| App iOS | App Store et TestFlight (Apple) | Apple | distribution | [`../fr/operations/publication-app-store.md`](../fr/operations/publication-app-store.md) |

## 2. Justification des choix

### Données dans l'Union européenne

- Le serveur est en France, la base à Paris, l'IA chez Mistral dans l'UE. La politique de confidentialité publiée nomme chaque sous-traitant et son lieu.
- Pour l'IA, le choix est verrouillé dans le code : toute autre valeur que `mistral` pour `AI_PROVIDER` fait échouer le démarrage ([ADR 0008](../fr/decisions/0008-mistral-single-llm-provider.md)).
- L'entraînement sur nos données est désactivé dans la console Mistral (deux réglages, documentés dans [`../fr/operations/fournisseurs-llm.md`](../fr/operations/fournisseurs-llm.md)).

### Budget

- **Ce qui est documenté** : Atlas en offre M0 (gratuite) ; R2 abandonné pour la production parce que son palier gratuit plafonne à 10 Go alors que les modèles vont dépasser 30 Go ([`../fr/operations/stockage-assets.md`](../fr/operations/stockage-assets.md)) ; le dépôt est public, donc CodeQL et les minutes GitHub Actions sont gratuits (commentaire de [`../../.github/workflows/codeql.yml`](../../.github/workflows/codeql.yml)).
- **Coûts** :
  - **VPS OVHcloud** : pris en charge par Epitech (crédits de l'école) ; montant non communiqué à l'équipe.
  - **Compte Apple Developer** : 99 €/an, remboursé par Epitech.
  - **Mistral AI** : offre gratuite (« Experiment »), sans moyen de paiement enregistré. L'entraînement sur nos données est désactivé dans la console Mistral (deux réglages, voir [`../fr/operations/fournisseurs-llm.md`](../fr/operations/fournisseurs-llm.md)). L'offre gratuite a ses propres limites de débit : 188 requêtes/min accordées pour le modèle en service, `ministral-8b-2512` (mesuré en appelant l'API le 20/09/2026, [`../fr/operations/fournisseurs-llm.md`](../fr/operations/fournisseurs-llm.md), section « Quels modèles sont réellement accordés »). Le back applique les siennes pour rester en dessous : une porte globale à 3 requêtes/s (rafale de 1, `MISTRAL_RPS`), une attente de 5 s au plus avant refus (`AI_THROTTLE_MAX_WAIT`), et des quotas par utilisateur (`/chat` : 20/min et 10, 100 ou 500 par 24 h selon le palier ; `/diagnose` : 6/min et 3, 20 ou 100 par 24 h).

### Disponibilité

| Mécanisme | Où | Source |
|---|---|---|
| Contrôle de santé Docker du back et du web (`/health`) | `docker-compose.yml` | [`../fr/architecture/02-containers.md`](../fr/architecture/02-containers.md) |
| Redémarrage d'un conteneur qui plante (`restart: unless-stopped`) | `docker-compose.yml` | idem |
| Relance d'un conteneur « unhealthy », toutes les 2 minutes | `ops/sbin/relancer-conteneurs-malades.sh` et son timer systemd | [`../../ops/README.md`](../../ops/README.md) |
| Sauvegarde `mongodump` avant chaque déploiement ; le script refuse de continuer si elle échoue | `deploy.sh` | [`../fr/operations/vps-bootstrap.md`](../fr/operations/vps-bootstrap.md) |
| Contrôle de santé après déploiement (10 essais sur `/health`, puis page d'accueil du web) | `deploy.sh` | [`PIPELINE.md`](PIPELINE.md) |
| Réplication de la base sur 3 nœuds | Atlas | politique de confidentialité |
| Retour à une version antérieure : redéploiement d'une étiquette (`ARBORE_DEPLOY_TAG`), à la main | `deploy.sh` | [`../fr/architecture/05-infrastructure.md`](../fr/architecture/05-infrastructure.md) |

**Alertes d'erreur** : deux règles Sentry envoient un e-mail. La règle par défaut « Send a notification for high priority issues », sur le projet du back depuis le 31/05/2026, et « Mistral refuse l'appel (402 ou 429) », créée le 24/12/2026 sur le back en production.

**Sonde de disponibilité : une seule, pour l'API.** Le moniteur Sentry « API de production (/health) », créé le 25/12/2026 sur le projet du back, environnement prod, envoie `GET https://api.arbore.app/health` toutes les minutes, avec un délai de 5 s, et alerte après 3 échecs consécutifs (relu par l'API Sentry le 25/12/2026). Une panne complète de l'API, du serveur, de nginx ou de Cloudflare se voit donc en 3 minutes environ.

**Le web n'a pas de sonde.** L'offre gratuite de Sentry n'inclut qu'un moniteur de disponibilité : `web.arbore.app` et `generator.arbore.app` ne sont pas surveillés. Une panne du seul conteneur web, l'API restant en ligne, se découvre par l'usage.

**Où vont les résultats des contrôles.** Les données d'erreur d'Arbore sont stockées dans la région UE de Sentry, mais les contrôles de disponibilité sont lancés par Sentry depuis ses propres sites, et leurs résultats (code HTTP, durée, réponse de `/health`, qui ne contient que le commit déployé, le nom du service et un état) peuvent être stockés hors de l'Union européenne. Aucune donnée d'utilisateur n'y figure.

### Montée en charge

- Mesure du 23/12/2026 (k6, back local : scénario et compte rendu dans [`../../scripts/charge-k6/`](../../scripts/charge-k6/README.md), chiffres dans [`PLAN_ASSURANCE_QUALITE.md`](PLAN_ASSURANCE_QUALITE.md)) : 300 requêtes/s sur `/health` à environ 15 % du CPU d'un conteneur de 8 CPU. Ce n'est pas une mesure du VPS.
- Les conteneurs sont plafonnés : back à 1 Go et 2 CPU, web à 768 Mo et 1,5 CPU (`docker-compose.yml`).
- Le back limite le débit par utilisateur (par exemple 120 requêtes/min sur l'API authentifiée) et étrangle globalement les appels à Mistral (3 req/s par défaut). nginx compte les dépassements par visiteur en mode observation seulement (`limit_req_dry_run`, PR #983, 23/12/2026) : rien n'est refusé à ce niveau ([`../fr/architecture/05-infrastructure.md`](../fr/architecture/05-infrastructure.md)).
- Passer à une machine plus grosse ne demande pas de reconfiguration manuelle : le dépôt décrit tout le déploiement (`ops/`, `deploy.sh`, Terraform), et la bascule de VPS du 04/11/2026 l'a mis en pratique (#652). Les enregistrements DNS étant proxifiés par Cloudflare, changer d'origine se fait sans changer d'adresse publique.
- À compléter : aucune mesure de capacité du VPS lui-même, ni de la base Atlas M0 sous charge.

## 3. Limites assumées

| Limite | Conséquence | Décision | Référence |
|---|---|---|---|
| Atlas M0 n'a aucune sauvegarde automatique (« Backups Inactive ») | la réplication protège d'une panne de nœud, pas d'une suppression ou d'une écriture erronée. Seul filet : le `mongodump` avant chaque déploiement, gardé 14 jours | sauvegarde quotidienne chiffrée vers le VPS prévue **après la soutenance** | issue #973 (ouverte) |
| Un seul projet Firebase pour dev et prod | un compte créé en dev ou par la CI est un vrai compte de production ; une suppression depuis dev supprime l'identité commune et laisse des données orphelines en prod, rattrapées chaque dimanche par `reconcile-guests.sh` | second projet Firebase pour dev **après la soutenance** | issue #946 (ouverte) |
| Le compte d'exploitation du VPS a `sudo` sans mot de passe sur toutes les commandes (règle posée par l'image Debian du fournisseur) | aucune frontière entre ce compte et root : une clé SSH volée ou un script lancé sous ce compte obtient root | 23/12/2026 : rien n'est changé. Les clés autorisées ont été revues et sont toutes attribuées. Journalisation de `sudo` et restriction aux commandes de `deploy.sh` reportées **après la soutenance** | constat SEC-17 de [`AUDIT_SECURITE.md`](AUDIT_SECURITE.md) |
| Une seule sonde de disponibilité, pour l'API ; aucune pour le web (l'offre gratuite de Sentry n'inclut qu'un moniteur). Les résultats des contrôles peuvent être stockés hors de l'UE | une panne de l'API est signalée en 3 minutes environ ; une panne du seul web se découvre par l'usage | 25/12/2026 : moniteur « API de production (/health) » créé ; sonde du web seulement avec une offre payante | section « Disponibilité » plus haut ; constat SEC-13 de [`AUDIT_SECURITE.md`](AUDIT_SECURITE.md) |
| L'IP publique de l'origine figure dans `infra/envs/prod.ci.tfvars` (`origin_ip`, lue par Terraform pour les enregistrements DNS Cloudflare), dans un dépôt public, et reste dans l'historique Git des docs | l'adresse du serveur est connue. Elle ne permet pas de contourner Cloudflare pour le web : le pare-feu n'accepte `:80` et `:443` que depuis les plages Cloudflare ([ADR 0009](../fr/decisions/0009-cloudflare-origin-firewall.md)). Reste exposé `:22`, protégé par l'authentification par clé et fail2ban | risque accepté ; valeur inchangée avant le 08/01/2027. Préconisation : après la phase de test, passer `origin_ip` en secret GitHub (`TF_VAR_origin_ip`) et le retirer du fichier | `infra/envs/prod.ci.tfvars`, [`../../.github/workflows/terraform.yml`](../../.github/workflows/terraform.yml) |
| L'IA repose sur l'accès API de l'offre gratuite de Mistral, garanti par aucun écrit. Il a déjà été coupé du 25/11/2026 au plus tôt le 29/11/2026 (réponses 402), puis rétabli pour notre compte sans annonce | l'assistant et le diagnostic peuvent tomber sans préavis, et le rester tant que le compte n'est pas passé en offre payante | risque accepté. Mitigation : alerte Sentry par e-mail au premier refus 402 ou 429 de Mistral (« Mistral refuse l'appel (402 ou 429) », créée le 24/12/2026) ; côté app, aucun écran vide : le diagnostic se replie sur l'analyse faite sur le téléphone (netteté, lumière, détection de la plante, couleurs du feuillage) avec l'avertissement « Analyse IA indisponible », et l'assistant affiche un message traduit. Ce message dit « réessaie dans quelques instants », ce qui est faux pour un refus durable : à corriger après la 1.1.3 (issue #1010) | [`../fr/operations/fournisseurs-llm.md`](../fr/operations/fournisseurs-llm.md), issue #1010 |
| Prod et dev sur la même machine | une saturation du dev peut toucher la prod | assumé depuis la bascule du 04/11/2026 | [`../fr/operations/environnements.md`](../fr/operations/environnements.md) |
| Retour arrière manuel | un déploiement en échec s'arrête en erreur sans revenir seul à la version précédente | assumé | `deploy.sh` |
