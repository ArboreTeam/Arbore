# Plan d'assurance qualité (compétence C28)

Relevé du 23/12/2026. Ce plan rassemble les normes visées, les processus qui les font respecter et les indicateurs mesurés, avec leur source et leur date. Il renvoie aux documents existants pour le détail.

Documents de référence :

- stratégie de test et cliquet de couverture : [`../fr/testing/_index.md`](../fr/testing/_index.md) ;
- tests iOS, dont l'audit d'accessibilité : [`../fr/testing/ios.md`](../fr/testing/ios.md) ;
- UI Kit : [`../design-system/README.md`](../design-system/README.md), [`../design-system/CHANGELOG.md`](../design-system/CHANGELOG.md), page `docs/design-system/index.html` (section 9, Accessibilité) ;
- environnements et règles de contribution : [`../fr/operations/environnements.md`](../fr/operations/environnements.md) ;
- architecture iOS : [`../fr/architecture/03-components-ios.md`](../fr/architecture/03-components-ios.md) ;
- phases de test : [`PLAN_DE_TESTS.md`](PLAN_DE_TESTS.md) ; chaîne de livraison : [`PIPELINE.md`](PIPELINE.md).

## 1. Normes visées

| Domaine | Norme ou convention | Comment elle est vérifiée | Bloquant en CI |
|---|---|---|---|
| Accessibilité de l'app iOS | WCAG 2.1 niveau AA, en particulier 1.4.3 (contraste du texte, 4,5:1) et 1.4.11 (contraste des contrôles, 3:1) ; cibles tactiles de 44 × 44 pt (repère Apple) ; Dynamic Type | tests `ContrastesCouleursTests`, `LibellesAccessibiliteTests`, `LibellesAccessibiliteUITests` ; audit Xcode lancé à la main | oui pour les tests ; non pour l'audit |
| Code Go | `go vet` ; golangci-lint v2 avec `errcheck`, `govet`, `staticcheck`, `revive`, `gocyclo` (24), `gosec`, `misspell`… ([`../../.golangci.yml`](../../.golangci.yml)) | job `backend` | oui |
| Formatage Go | `gofmt` et `goimports` | cible `make format` en local seulement | **non** : aucun contrôle `gofmt` en CI |
| Code web | ESLint 9 avec `eslint-config-next` (`web/eslint.config.mjs`) ; typage `tsc --noEmit` | job `web` | oui |
| Formatage web | Prettier | non utilisé dans le dépôt | sans objet |
| Code Swift | SwiftLint | non utilisé dans le dépôt ; deux gardes maison dans `ios_ui` : pas de couleur en dur dans la RA, retours haptiques par `ArboreFeedback` seulement | oui pour les deux gardes |
| Messages de commit | Conventional Commits, rédigés en français (`fix(ios): …`, `docs(rncp): …`) | relecture ; aucun outil (pas de commitlint) | non |
| Pull requests | titre et description en français, sans emoji dans le titre ; modèle `.github/pull_request_template.md` | relecture | non |
| Documentation | bilingue FR (canonique) et EN (miroir) ; diagrammes Mermaid ; chemins cités qui existent | workflow `docs.yml` : rendu Mermaid, liens internes (lychee), dérive des chemins | non (check non requis) |
| Dépendances | mises à jour hebdomadaires Dependabot vers `dev` (Go, npm ×2, Docker, Actions) | `.github/dependabot.yml` | sans objet |

Répartition des types de commit sur `dev` depuis le 01/12/2026 (`git log`) : 90 `fix`, 49 `feat`, 28 `docs`, 13 `chore`, 10 `test`, 7 `refactor`, 5 `ops`, 4 `ci`, 2 `legal`, et 1 message hors convention.

## 2. Processus

### Revue et fusion

- Toute modification passe par une PR vers `dev` ; le push direct et le force-push sont refusés.
- Checks requis : `security` et `build_summary`, branche à jour exigée. 0 approbation requise. Conversations résolues exigées. La protection n'est pas appliquée aux administrateurs (API GitHub, 23/12/2026).
- `CODEOWNERS` attribue tout le dépôt à l'équipe : la revue est demandée, pas exigée.
- Le script `.github/scripts/verifier-avant-fusion.sh` refuse de déclarer une PR fusionnable tant qu'une vérification n'a pas conclu en `SUCCESS`, `SKIPPED` ou `NEUTRAL`. Il traite donc un job annulé comme bloquant, ce que la protection de branche ne fait pas. Il s'utilise à la main.

### Intégration continue

Décrite dans [`PIPELINE.md`](PIPELINE.md) et [`PLAN_DE_TESTS.md`](PLAN_DE_TESTS.md). Les jobs sont filtrés par chemin ; ce qui n'est pas bloquant est listé dans [`PLAN_DE_TESTS.md`](PLAN_DE_TESTS.md).

### Livraison

- Promotion `dev` vers `main` par une PR dédiée, fusionnée à la main.
- Déploiement serveur manuel par `./deploy.sh`, qui sauvegarde la base avant de redémarrer et vérifie la santé après (voir [`PIPELINE.md`](PIPELINE.md)).
- App iOS : fastlane, puis App Review d'Apple ([`../fr/operations/testflight-deploy.md`](../fr/operations/testflight-deploy.md), [`../fr/operations/publication-app-store.md`](../fr/operations/publication-app-store.md)).
- Historique des versions : [`CHANGELOG.md`](CHANGELOG.md).

### Décisions

Les décisions d'architecture sont consignées en ADR, format MADR, dans [`../fr/decisions/_index.md`](../fr/decisions/_index.md), en français et en anglais.

## 3. Indicateurs

| Indicateur | Valeur | Date | Source |
|---|---|---|---|
| Couverture Go (instructions) | **64,1 %** ; plancher 52,7 % | 23/12/2026 | journal du job `backend`, run CI 51412620774 (PR #1005) |
| Couverture iOS (lignes de `ArboreUi.app`) | **34,64 %** ; plancher 6,5 % | 23/12/2026 | journal du job `ios_ui`, PR #1001 (run 51424027594) |
| Couverture web | **33,71 %** des instructions (plancher 32,0 %) ; 32,42 % des lignes, 31,54 % des branches, 26,07 % des fonctions | 23/12/2026 | journal du job `web`, run CI 51384161934 |
| Couverture Python | non mesurée (aucun outil) | — | [`../../.github/couverture-planchers.json`](../../.github/couverture-planchers.json) |
| Tests UI iOS | 48 exécutés, 5 sautés, 0 échec | 23/12/2026 | journal du job `ios_ui`, PR #1001 |
| Alertes d'analyse de code ouvertes (CodeQL et Trivy) | **0** ; 78 corrigées, 1 écartée | 23/12/2026 | API GitHub `code-scanning/alerts` |
| Alertes Dependabot ouvertes | **0** | 23/12/2026 | API GitHub `dependabot/alerts` |
| Accessibilité : défauts relevés | 18 (A17 à A34), 16 corrigés, 2 ouverts (A29, une partie d'A30) | 22/12/2026 | [`AUDIT_ACCESSIBILITE.md`](AUDIT_ACCESSIBILITE.md) |
| Accessibilité : alertes attribuées à un vrai défaut | de 129 à 18 sur les 13 écrans concernés | 22/12/2026 | même audit |
| Charge : `/health` | 300 req/s tenues, p95 2,09 ms, 0 erreur sur 49 799 requêtes ; point de rupture non atteint | 23/12/2026 | [`../../scripts/charge-k6/RESULTATS.md`](../../scripts/charge-k6/RESULTATS.md) |
| Charge : `GET /plants?lang=fr` (72/min) | p50 13,9 ms, p95 20,0 ms, 0 erreur | 23/12/2026 | idem |
| Charge : `GET /gardens` (36/min) | p50 4,2 ms, p95 11,3 ms, 0 erreur | 23/12/2026 | idem |
| Charge : limiteur sous rafale (300 req en 1 min) | 120 acceptées, 180 refusées en 429, aucune 5xx | 23/12/2026 | idem |

**Limites du test de charge**, telles qu'écrites dans son compte rendu : le back et k6 tournaient sur la même machine de développement, pas sur le VPS ; base locale et synthétique, sans l'aller-retour vers Atlas, donc des latences minimales ; un seul utilisateur (Firebase désactivé), donc pas de mesure de `/plants` et `/gardens` au-delà de 120 requêtes par minute ; une seule passe. `/chat` et `/diagnose` sont exclus, car ils appellent Mistral.

**Cliquet.** Les planchers ne sont pas des objectifs : la CI échoue si la couverture descend sous eux (voir [`../fr/testing/_index.md`](../fr/testing/_index.md)). Le plancher iOS n'a pas été relevé depuis le 03/11/2026 ; la PR #1006, ouverte le 23/12, propose 34,0 %.

## 4. L'accessibilité dans le UI Kit et dans le code

Le UI Kit fixe les règles (section 9 de `docs/design-system/index.html`) ; les jetons Swift de `ArboreUi/ArboreUi/DesignSystem/` en sont la source de vérité dans le code ([`../design-system/README.md`](../design-system/README.md)).

| Règle | Où dans le code | Vérifiée par |
|---|---|---|
| Cible tactile de 44 × 44 pt sans changer le dessin | modificateur `zoneDeToucherMinimale(_:)` dans `ArboreUi/ArboreUi/DesignSystem/ArboreComponents.swift` (paramètre pour les feuilles réduites) ; utilisé par exemple par `PasswordVisibilityButton` | `LibellesAccessibiliteUITests` (bouton flottant de Soins d'au moins 44 pt) |
| Le texte suit la taille choisie dans iOS | `ArboreFont.scaled(size:weight:relativeTo:)` dans `ArboreUi/ArboreUi/DesignSystem/ArboreFont.swift`, qui passe par `UIFontMetrics` | audit à la main en AX5 |
| La mise en page tient aux tailles Accessibilité (AX1 à AX5) | `AccessibleHStack`, `ColonneDefilante` et `lineLimitHorsAccessibilite` dans `ArboreUi/ArboreUi/DesignSystem/TexteAgrandi.swift` | vérification d'affichage par captures (à la main) |
| Contraste 4,5:1 pour le texte, 3:1 pour un contour de commande, dans les deux thèmes | jetons de `ArboreUi/ArboreUi/DesignSystem/ArboreDesignSystem.swift` (`textMuted`, `successText`, `infoText`, `warningText`, `dangerText`, `dangerFill`, `fieldBorder`…), validés en UI Kit v0.23 le 22/12 | `ContrastesCouleursTests`, en CI |
| Libellés VoiceOver, icônes décoratives masquées, titres marqués | composants du dossier `DesignSystem/` et écrans | `LibellesAccessibiliteTests`, `LibellesAccessibiliteUITests`, en CI |
| Préférence « Réduire les animations » respectée | écrans animés (notes de version 1.1.1) | non mesuré par un test dédié |

**Méthode de l'audit (21 et 22/12/2026)** : audit automatique d'Xcode (`performAccessibilityAudit`, tous types) au simulateur, sur chaque écran, au texte par défaut puis en AX5 ; tri manuel des alertes ; parcours VoiceOver sur iPhone réel ; nouvel audit après chaque correction. Corrections fusionnées : PR #964, #965, #970, #971, #972 et #978. Le test qui lance l'audit est décrit dans [`../fr/testing/ios.md`](../fr/testing/ios.md).

**Limites de l'audit**, d'après son compte rendu ([`AUDIT_ACCESSIBILITE.md`](AUDIT_ACCESSIBILITE.md)) : audit automatique au simulateur seulement ; gravités attribuées par l'équipe ; parcours VoiceOver non refait après les dernières corrections, et fait avec l'app en anglais ; audit automatique non repassé après la PR #978. Le compte rendu et le tableau de tri des 602 alertes sont tenus hors du dépôt. À compléter : les verser dans le dépôt.

**Le site web** n'a pas d'audit d'accessibilité documenté. À compléter.
