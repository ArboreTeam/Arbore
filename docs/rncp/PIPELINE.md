# Chaîne de livraison, du code à la production (compétence C31)

Relevé du 23/12/2026. Ce document montre le trajet d'une modification jusqu'aux utilisateurs, en séparant ce qui est automatique de ce qui est fait à la main. Le détail vit dans :

- [`../fr/architecture/05-infrastructure.md`](../fr/architecture/05-infrastructure.md) : trajet d'un commit, étiquetage des images, environnements ;
- [`../fr/operations/environnements.md`](../fr/operations/environnements.md) : contribuer et déployer ;
- [`../fr/operations/vps-bootstrap.md`](../fr/operations/vps-bootstrap.md) : serveur et contrôles après installation ;
- [`../fr/operations/testflight-deploy.md`](../fr/operations/testflight-deploy.md) et [`../fr/operations/publication-app-store.md`](../fr/operations/publication-app-store.md) : app iOS ;
- workflows : [`../../.github/workflows/ci.yml`](../../.github/workflows/ci.yml), [`../../.github/workflows/deploy.yml`](../../.github/workflows/deploy.yml), [`../../.github/workflows/release.yml`](../../.github/workflows/release.yml), [`../../.github/workflows/terraform.yml`](../../.github/workflows/terraform.yml), [`../../.github/workflows/docs.yml`](../../.github/workflows/docs.yml).

## Schéma

Les étapes automatiques sont en vert, les étapes manuelles en orange (bord épais).

```mermaid
flowchart TD
    dev_code["Branche de travail"]:::manuel --> pr_dev["PR vers dev"]:::manuel
    pr_dev --> ci_pr["CI ci.yml : filtre de chemins puis backend, ios_ui, ios_ar, web, outillage, security, build_summary"]:::auto
    pr_dev --> img_pr["deploy.yml : images construites, non publiées"]:::auto
    ci_pr --> merge_dev["Fusion dans dev"]:::manuel
    merge_dev --> img_dev["deploy.yml : images publiées sur ghcr, étiquette sha du commit"]:::auto
    img_dev --> dep_dev["Déploiement dev : ./deploy.sh sur le serveur, ARBORE_ENV=dev"]:::manuel
    merge_dev --> pr_main["PR de promotion dev vers main"]:::manuel
    pr_main --> ci_main["CI sans les jobs macOS, security, build_summary"]:::auto
    ci_main --> merge_main["Fusion dans main"]:::manuel
    merge_main --> img_main["deploy.yml : images publiées sur ghcr"]:::auto
    img_main --> dep_prod["Déploiement prod : ./deploy.sh sur le serveur"]:::manuel
    dep_prod --> checks["Contrôles du script : sauvegarde base, nginx -t, santé /health, page web"]:::auto
    checks --> prod["Production"]:::auto

    merge_dev --> ios_build["fastlane beta, beta_dev ou public_beta, sur un Mac"]:::manuel
    ios_build --> tf["TestFlight : envoi, traitement, Beta App Review pour l'externe"]:::auto
    tf --> asc["fastlane upload_metadata, upload_screenshots, soumettre"]:::manuel
    asc --> review["App Review Apple puis publication automatique à l'approbation"]:::auto

    site["Fusion sur main du dépôt du site vitrine"]:::manuel --> pages["GitHub Pages publie le site"]:::auto

    classDef auto fill:#d9f2e3,stroke:#2f6b46,color:#10291a
    classDef manuel fill:#fde7cf,stroke:#a35a00,stroke-width:3px,color:#3a2000
```

## Étapes, automatiques ou manuelles

| Étape | Type | Outil | Ce qui se passe | Source |
|---|---|---|---|---|
| Ouvrir une PR vers `dev` | manuel | `gh pr create` | push direct refusé sur `dev` et `main` | protection de branche (API GitHub) |
| CI de PR | automatique | `ci.yml` | le job `changes` (`dorny/paths-filter`) décide quels jobs tournent : `ArboreBackend/**` pour `backend`, `ArboreUi/**` pour `ios_ui`, `ArboreARkit/**` pour `ios_ar`, `web/**` pour `web`, `scripts/**` et `vignettes/**` pour `outillage` ; toute modification de `ci.yml` les déclenche tous. `security` tourne sur toute PR. `build_summary` agrège | `ci.yml` |
| Contrôles de PR hors `ci.yml` | automatique | `codeql.yml`, `docs.yml`, `terraform.yml` (sur `infra/**`) | non requis pour fusionner | workflows |
| Construction des images de PR | automatique | `deploy.yml` | images construites sans être publiées, pour détecter une image cassée | `deploy.yml` |
| Fusion dans `dev` | manuel | GitHub | possible quand `security` et `build_summary` sont verts et la branche à jour | protection de branche |
| Publication des images | automatique | `deploy.yml` | après une vérification web (typecheck et tests), images back, web et vignettes poussées sur ghcr.io, étiquetées `sha-<commit complet>` ; `latest` sur la branche par défaut seulement | `deploy.yml` ; [`../fr/architecture/05-infrastructure.md`](../fr/architecture/05-infrastructure.md) |
| Promotion `dev` vers `main` | manuel | PR dédiée | les jobs macOS (`ios_ui`, `ios_ar`) ne tournent pas sur cette PR | `ci.yml` |
| Déploiement serveur | manuel | `./deploy.sh`, lancé en SSH sur le serveur depuis le checkout de l'environnement | aucun workflow ne déploie : `deploy.yml` construit seulement | [`../fr/operations/environnements.md`](../fr/operations/environnements.md) |
| Ce que fait `deploy.sh` | automatique, une fois lancé | `deploy.sh` | `git pull --ff-only` avec garde-fou de branche (ou bascule sur une étiquette) ; pour l'environnement primaire, installation de `ops/` (crontab, systemd, pare-feu), déchiffrement des secrets, conf nginx validée par `nginx -t` avant rechargement ; `mongodump` avant redémarrage (arrêt si échec), rotation à 14 jours ; tirage des images `sha-<commit>` (build local en repli, signalé) ; `docker compose up -d` | `deploy.sh` |
| Contrôles après déploiement | automatique | `deploy.sh`, étape 7 | `/health` du back, 10 essais espacés de 2 s ; vérification que le fil communautaire est désactivé ; page d'accueil du web en 200. En cas d'échec : arrêt en erreur, **sans retour arrière automatique** | `deploy.sh` |
| Relance d'un conteneur malade | automatique | timer systemd, toutes les 2 minutes | relance un conteneur back ou web « unhealthy » | [`../../ops/README.md`](../../ops/README.md) |
| Mise à jour des plages Cloudflare | automatique | `cf-update-ranges.timer`, chaque dimanche | télécharge, valide, applique, vérifie `/health`, revient en arrière si la santé échoue | [`../fr/operations/vps-bootstrap.md`](../fr/operations/vps-bootstrap.md) |
| Release GitHub | automatique sur étiquette `v*` | `release.yml` | crée la release ; une seule existe, `v1.0.0` (07/09/2026) | `gh release list` |
| Infrastructure Cloudflare | `plan` automatique sur PR, `apply` manuel | `terraform.yml` | `apply` seulement en déclenchement manuel, avec la saisie « appliquer » et l'environnement protégé `infra-prod` | `terraform.yml` |
| Build iOS et TestFlight | manuel | fastlane à la racine du dépôt, sur un Mac : `beta` (groupe interne), `beta_dev` (configuration Dev, back de développement), `public_beta` (groupe externe, Beta App Review, notes en 4 langues) | les quatre fichiers de notes sont passés en argument | [`../../fastlane/Fastfile`](../../fastlane/Fastfile) ; [`../fr/operations/testflight-deploy.md`](../fr/operations/testflight-deploy.md) |
| Fiche et soumission App Store | manuel | `upload_metadata`, `upload_screenshots`, `soumettre` ; App Privacy, catégories et disponibilité à la main dans App Store Connect | `soumettre` vérifie le brouillon avant « Add for Review » | [`../fr/operations/publication-app-store.md`](../fr/operations/publication-app-store.md) |
| Revue Apple et mise en vente | automatique (côté Apple) | App Review | publication automatique à l'approbation | [`CHANGELOG.md`](CHANGELOG.md) |
| Site vitrine | fusion manuelle, publication automatique | GitHub Pages (dépôt `ArboreTeam/Arbore_SiteVitrine`, branche `main`, racine) | domaine personnalisé, HTTPS imposé | API GitHub `repos/ArboreTeam/Arbore_SiteVitrine/pages`, 23/12/2026 |

## Ce que ce découpage assume

- **Le déploiement serveur est manuel par choix** : « personne ne pousse en production sans le savoir » ([`../fr/operations/environnements.md`](../fr/operations/environnements.md)). Le prix : il faut attendre que `deploy.yml` ait publié l'image du commit, sinon `deploy.sh` construit en local.
- **Le retour arrière est manuel** : redéployer une étiquette (`ARBORE_DEPLOY_TAG`) ou un commit antérieur, et restaurer le `mongodump` si besoin.
- **La livraison iOS dépend d'un Mac de l'équipe** : aucune lane ne tourne en CI.
