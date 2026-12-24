# Journal des versions d'Arbore

Il n'existait pas de journal global du produit : ce fichier le reconstitue à partir de sources vérifiables, relevées le 23/12/2026.

- **App iOS** : commits de changement de version marketing (`MARKETING_VERSION` dans le projet Xcode) et historique de `fastlane/metadata/fr-FR/release_notes.txt`. Les notes sont résumées ; le texte complet, en quatre langues, est dans `fastlane/metadata/` et `fastlane/changelogs/`.
- **Serveur (back et web)** : PR fusionnées dans `main` (`gh pr list --state merged --base main`), qui marquent ce qui devient déployable en production. Le déploiement lui-même est manuel ([`PIPELINE.md`](PIPELINE.md)) et sa date n'est pas journalisée dans le dépôt.
- **Étiquettes** : une seule étiquette de release, `v1.0.0` (release GitHub du 07/09/2026), qui concerne le serveur et non l'app.

Les dates de soumission à Apple sont relevées dans App Store Connect plus bas. Le journal du UI Kit est à part : [`../design-system/CHANGELOG.md`](../design-system/CHANGELOG.md).

## App iOS

| Version | Ouverture du train | Contenu (notes de version) | Sources |
|---|---|---|---|
| 1.1.2 | 22/12/2026 | Accessibilité : titres et champs annoncés par VoiceOver, icônes décoratives masquées, mises en page aux très grandes tailles de texte, contrastes relevés, zones de toucher agrandies ; questionnaire qui ne saute plus d'étape ; politique de confidentialité qui dit où sont hébergées les données | `d82370db`, `b78a4765`, PR #980 |
| 1.1.1 | 18/12/2026 | Jardins créés en invité conservés à la création du compte ; reprise de la vérification d'e-mail ; « Réduire les animations » respecté ; formats de mesure selon la langue | `f6cc2fe7`, `d3ad94e4`, PR #950 et #954 |
| 1.1.0 | 14/12/2026 | Réalité augmentée repensée ; file « à placer » ; nouveau plan du jardin à taille adulte avec alerte de proximité ; rappels d'arrosage calés sur la fiche ; vibrations réglables | `63bb2d21`, `5709ed5e`, PR #922 |
| 1.0.5 | 01/12/2026 | restée sur TestFlight, jamais publiée sur l'App Store (la 1.1.0 lui a succédé) ; aucune note de version dans le dépôt | `8f5987e4` (#875) |
| 1.0.4 | 28/11/2026, soumise le 29/11/2026 | Le scan santé ne ferme plus l'app sur iPad (flash demandé sur un appareil qui n'en a pas) | `2ba6dec5` (#866), #867, [`../fr/operations/publication-app-store.md`](../fr/operations/publication-app-store.md) |
| 1.0.3 | 13/11/2026 | Conditions d'utilisation : portée des informations botaniques et de toxicité, IA sans valeur de diagnostic, acceptation par case à cocher, écran d'accord en invité, conditions versionnées | `7ac2715f` (#826), #848, PR #849 et #851 |
| 1.0.2 | 09/11/2026 (bêta publique) | Catalogue de 123 à 274 plantes, avec verdict de toxicité sourcé ; pots conservés à la réouverture d'un jardin ; filtres appliqués à toutes les plantes | `568f082e`, #817, PR #814 |
| 1.0.1 | 22/10/2026 | Notes en vigueur le 06/11/2026 : nouveaux modèles 3D, plantes à leur hauteur réelle, cache-pots, accord demandé avant tout envoi à l'assistant | `390bd216`, `372d93d8` |
| 1.0.0 | 23/09/2026, soumise le 24/09/2026 | Première version App Store : conception du jardin en RA, placement automatique, suggestions par questionnaire, catalogue avec guides et rappels, connexion Apple ou Google | `c86604db`, PR #593, [`../fr/operations/publication-app-store.md`](../fr/operations/publication-app-store.md) |

### Soumissions à Apple

Relevé dans l'API App Store Connect le 24/12/2026, heure de Paris. Toutes ces versions sont à l'état « prête à la vente », publiées automatiquement à l'approbation.

| Version | Soumission terminée |
|---|---|
| 1.1.2 | 22/12/2026, 15 h 31 |
| 1.1.1 | 19/12/2026, 08 h 53 |
| 1.1.0 | 16/12/2026, 09 h 59 |
| 1.0.4 | 29/11/2026, 20 h 02 |
| 1.0.3 | 16/11/2026, 11 h 11 |
| 1.0.2 | 13/11/2026, 01 h 48 |
| 1.0.1 | 06/11/2026, 14 h 57 |
| 1.0.0 | 06/10/2026, 16 h 08 |

**Date d'approbation : non exposée par l'API.** Elle n'apparaît que dans l'interface web d'App Store Connect (historique de chaque version) : à compléter à la main. **Écart sur la 1.0.0** : deux dates coexistent. Le guide de publication ([`../fr/operations/publication-app-store.md`](../fr/operations/publication-app-store.md)) date la soumission du 24/09/2026 ; l'API ne garde qu'une soumission terminée, celle du 06/10/2026. Les deux sont conservées ici ; l'interface d'App Store Connect dira laquelle a mené à l'approbation.

Règle du projet : une version publiée ferme son train, et toute build ultérieure exige un nouveau numéro de version marketing (voir [`../fr/operations/publication-app-store.md`](../fr/operations/publication-app-store.md)).

## Serveur (back Go, web, exploitation)

Regroupé par mois ; chaque ligne est une PR de promotion vers `main`.

### Décembre 2026

- 23/12 : filtrage de l'entrée IPv6 de l'hôte (#993) ; en-têtes de sécurité de l'API, tests d'intrusion applicatifs, politique de sécurité du contenu du web en mode rapport seulement (#992) ; limitation de débit nginx en observation, TLS explicite sur l'API de dev, relance des conteneurs malades (#990) ; configuration nginx remise dans le dépôt (#985).
- 22/12 : version 1.1.2 (#980) ; CodeQL et journaux sans adresse IP complète (#977).
- 21/12 : inscriptions du site vitrine (#963).
- 18 et 19/12 : chat dans la langue de l'utilisateur, rattachement des jardins invités, CI sur `macos-15` (#950, #954, #961).
- 14/12 : lot de textes courts, rappels et vignettes (#922).
- 01/12 : retrait de la clé Gemini (#877).

### Novembre 2026

- 29/11 : correctif iPad et refus du fournisseur d'IA rendu visible (#872).
- 13 et 14/11 : clauses opposables et consentement actif, notes de la 1.0.3, campagne de documentation, fermeture d'alertes de sécurité (#821, #828, #840, #847, #849, #851).
- 12/11 : catalogue à 274 plantes et traits en valeurs closes (#814).
- 03 au 06/11 : bascule vers le nouveau serveur, rétention Docker, vignettes de production, trois CVE CRITICAL corrigées (#736, #740, #741, #744, #760, #763, #766, #769).

### Octobre 2026

- 21/10 : migration de VPS et sortie de R2 (#657, #661).
- 04 au 20/10 : atelier 3D (coupe, recoupe, pots, tailles réelles) et correctifs CVE (#612 à #651).

### Septembre 2026

- 20 et 21/09 : migration vers Mistral et dépose de l'ancien service d'IA Python (#561, #571, #577, #581, #586).
- 23 et 24/09 : version 1.0.0 sur TestFlight, provenance des assets et parcours de publication (#589, #591, #593, #596).
- 08 au 18/09 : Sentry, correctif Next.js d'une RCE CRITICAL, catalogue en quatre langues, photos de fiche hébergées, bêta publique automatisée, lots de dépendances (#474 à #547).
- 07/09 : release GitHub `v1.0.0` du serveur.
