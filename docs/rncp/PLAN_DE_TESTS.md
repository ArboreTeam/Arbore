# Plan de tests (compétence C25)

Relevé du 23/12/2026, sur la branche `dev`. Ce document ordonne les phases de test d'Arbore et dit, pour chacune, ce qui la déclenche, ce qui la fait passer et ce qu'elle bloque. Il ne décrit pas le détail des suites : il renvoie aux guides de test existants, qui font foi.

Documents de référence :

- stratégie et commandes : [`../fr/testing/_index.md`](../fr/testing/_index.md) ;
- inventaires par composant : [`../fr/testing/ios.md`](../fr/testing/ios.md), [`../fr/testing/backend.md`](../fr/testing/backend.md), [`../fr/testing/web.md`](../fr/testing/web.md) ;
- recette sur appareils physiques : [`../fr/testing/p1-appareils-physiques.md`](../fr/testing/p1-appareils-physiques.md) ;
- livraison TestFlight et App Store : [`../fr/operations/testflight-deploy.md`](../fr/operations/testflight-deploy.md), [`../fr/operations/publication-app-store.md`](../fr/operations/publication-app-store.md) ;
- workflow CI : [`../../.github/workflows/ci.yml`](../../.github/workflows/ci.yml).

## Vue d'ensemble

| # | Phase | Outil | Déclencheur | Critère de passage | Bloque |
|---|---|---|---|---|---|
| 1 | Unitaire | `go test`, XCTest, Vitest, `unittest` | CI à chaque PR vers `dev` ou `main` (filtre de chemins) ; en local | 0 échec ; couverture au-dessus du plancher (Go, iOS, web) | la fusion, via `build_summary` (sauf Python, voir plus bas) |
| 2 | Intégration | `httptest` + `mtest` (Go) ; XCTest contre le back de dev (iOS) ; Vitest sur les routes API (web) | CI, mêmes jobs que l'unitaire | 0 échec | la fusion, via `build_summary` |
| 3 | Interface (UI) | XCUITest | CI, job `ios_ui` | 0 échec | la fusion, si le job aboutit (voir « Ce qui n'est pas bloquant ») |
| 4 | Sécurité | `intrusion_test.go`, govulncheck, golangci-lint (`gosec`), Trivy, CodeQL | CI à chaque PR ; CodeQL aussi chaque lundi | 0 échec ; 0 vulnérabilité CRITICAL corrigeable (Trivy) ; 0 vulnérabilité appelée (govulncheck) | la fusion (`security` et `build_summary`) ; CodeQL ne bloque pas |
| 5 | Charge | k6 | à la main, sur la machine de développement | seuils du scénario respectés | rien |
| 6 | Recette TestFlight | fastlane, TestFlight | à la main, par l'équipe | parcours de la matrice P1 sans régression | la livraison publique (décision humaine) |
| 7 | Test utilisateur | ATP Epitech, protocole d'utilisabilité avec SUS, test de message R1 à R10, bêta externe TestFlight | à la main ; ATP rejoué par Epitech du 04 au 08/01/2027 | résultat attendu de chaque fonctionnalité de l'ATP ; retours traités ou consignés en issue | rien d'automatique |
| 8 | Publication | fastlane `soumettre`, App Review d'Apple | à la main | contrôles de la lane, puis approbation d'Apple | la mise en vente |

## 1. Tests unitaires

| Composant | Outil | Où | Commande |
|---|---|---|---|
| Back Go | `go test -race` + testify | `ArboreBackend/*_test.go`, `ArboreBackend/middleware/` | `cd ArboreBackend && go test -race ./...` |
| App iOS | XCTest (quelques tests Swift Testing) | `ArboreUi/ArboreUiTests/` | voir [`../fr/testing/ios.md`](../fr/testing/ios.md) |
| Web | Vitest + Testing Library, couverture v8 | fichiers `*.test.ts(x)` de `web/` | `cd web && npm run test:coverage` |
| Outillage Python | `unittest` | `scripts/test_*.py` (230 fonctions `test_` comptées le 23/12) | `python3 -I -m unittest discover -s scripts -p 'test_*.py'` |

Critère de passage en CI : aucun test en échec, puis le **cliquet de couverture** : le job échoue si la couverture descend sous le plancher de [`../../.github/couverture-planchers.json`](../../.github/couverture-planchers.json). Le principe du cliquet est expliqué dans [`../fr/testing/_index.md`](../fr/testing/_index.md). Valeurs actuelles : voir [`PLAN_ASSURANCE_QUALITE.md`](PLAN_ASSURANCE_QUALITE.md).

## 2. Tests d'intégration

- **Back Go** : handlers HTTP appelés en `httptest`, base simulée par `mtest`. Aucun test ne s'exécute contre une vraie base MongoDB (voir [`../fr/testing/backend.md`](../fr/testing/backend.md)).
- **iOS** : une partie des suites appelle le vrai back de **dev**. Dans `ios_ui`, elles sont armées seulement si les secrets du back de dev existent (`TEST_RUNNER_ARBORE_RUN_LIVE_INTEGRATION_TESTS` dans [`../../.github/workflows/ci.yml`](../../.github/workflows/ci.yml)) ; sinon elles se sautent, et le journal le dit.
- **Web** : l'étape CI s'appelle « Tests unitaires et d'intégration » ; les routes API du générateur sont testées en Vitest.

## 3. Tests d'interface (UI)

- **Outil** : XCUITest, cible `ArboreUi/ArboreUiUITests/`, sur un simulateur choisi par `scripts/pick-ios-simulator.sh`.
- **Déclencheur** : job `ios_ui` (macOS), si `ArboreUi/**` change. Il ne tourne pas sur la PR de promotion `dev` vers `main`.
- **Mesure** : sur la PR #1001 (23/12/2026), la cible UI a exécuté 48 tests, dont 5 sautés, 0 échec (journal du job `ios_ui`).
- **Hors CI** : l'audit d'accessibilité automatique (`AuditAccessibiliteUITests`) et la vérification d'affichage (`VerificationAffichageUITests`) se sautent sans variable d'environnement et se lancent à la main (voir [`../fr/testing/ios.md`](../fr/testing/ios.md)).
- **Sur appareil** : caméra, LiDAR, RoomPlan, ARKit et chauffe ne se testent pas au simulateur ; c'est la matrice [`../fr/testing/p1-appareils-physiques.md`](../fr/testing/p1-appareils-physiques.md).

## 4. Tests de sécurité

| Contrôle | Outil | Où il tourne | Bloquant |
|---|---|---|---|
| Tests d'intrusion applicatifs | `ArboreBackend/intrusion_test.go` : 12 fonctions de test sur le routeur réel (jetons refusés, accès croisé, injections, limiteur, CORS, fuites, en-têtes) | job `backend`, avec les autres tests Go | oui, comme tout test Go |
| Vulnérabilités Go appelées | govulncheck v1.8.0 | job `backend` | oui |
| Analyse statique Go | golangci-lint v2.15.0, dont `gosec` ([`../../.golangci.yml`](../../.golangci.yml)) | job `backend` | oui |
| Dépendances et fichiers | Trivy, rapport SARIF puis gate CRITICAL | job `security` | oui, en CRITICAL seulement |
| Analyse de code | CodeQL Go et Python ([`../../.github/workflows/codeql.yml`](../../.github/workflows/codeql.yml)) ; Swift en manuel ou sur PR `dev` vers `main` ([`../../.github/workflows/codeql-swift-optional.yml`](../../.github/workflows/codeql-swift-optional.yml)) | workflows dédiés | non (check non requis) |

Le choix de tester l'intrusion dans le code plutôt que depuis l'extérieur est l'ADR [0010](../fr/decisions/0010-in-code-intrusion-tests.md). Le contenu des tests est décrit dans [`../fr/testing/backend.md`](../fr/testing/backend.md). Limite écrite dans le fichier de test : le mode émulateur Firebase ne vérifie pas la signature du jeton, donc le refus d'un jeton forgé n'est pas prouvé par ces tests.

## 5. Tests de charge

- **Outil** : k6 v2.4.0.
- **Où** : uniquement contre un back lancé en local, avec une base MongoDB jetable et des données synthétiques. Jamais contre la production ni le dev.
- **Déclencheur** : à la main, hors CI. Scénario, données synthétiques, mode opératoire et résultats sont versionnés dans [`../../scripts/charge-k6/`](../../scripts/charge-k6/README.md) (`scenario.js`, `seed.js`, `README.md`, `RESULTATS.md`).
- **Critère de passage** : les 8 seuils du scénario (par exemple p95 de `/health` sous 50 ms, p95 de `GET /plants` sous 250 ms, seules les réponses 200 ou 429 sous rafale).
- **Résultat du 23/12/2026** : 8 seuils sur 8 respectés. Chiffres et limites de la mesure dans [`PLAN_ASSURANCE_QUALITE.md`](PLAN_ASSURANCE_QUALITE.md).

## 6. Recette TestFlight

- **Outil** : fastlane, lancé à la main sur un Mac depuis la racine du dépôt ([`../../fastlane/Fastfile`](../../fastlane/Fastfile)).
  - `beta` : build et envoi au groupe interne, back de production ;
  - `beta_dev` : même chose avec la configuration « Dev », qui vise le back de développement ;
  - `public_beta` : groupe externe, avec Beta App Review d'Apple et notes dans les quatre langues.
- **Ce qui est testé** : les scénarios de [`../fr/testing/p1-appareils-physiques.md`](../fr/testing/p1-appareils-physiques.md) sur iPhone réel.
- **Critère** : décision de l'équipe. Une ligne vide dans la matrice P1 vaut « non validé ». Aucun outil ne bloque une livraison sur ce critère.

## 7. Test utilisateur

Trois preuves du dossier, conservées hors du dépôt, et la bêta publique :

- **ATP Epitech** (`atp_952_Arbore.xlsx`, version 7), publié sur la plateforme Innovation d'Epitech. Il décrit **20 fonctionnalités, F1 à F20, dont 14 critiques**, chacune avec son objectif, ses prérequis, ses étapes et le résultat attendu, et un onglet d'accès (App Store, TestFlight, web, jeux de données). Les 20 sont au statut « Done » dans la version 7. **Nouvelle phase de test par Epitech du 04 au 08/01/2027** ; aucun déploiement ni nouvelle version pendant cette phase, sauf correctif urgent.
- **Protocole d'utilisabilité avec questionnaire SUS** (System Usability Scale, score sur 100), dont une passe a eu lieu en **novembre 2026**. Le protocole et les scores sont dans le dossier.
- **Test de message R1 à R10** : son protocole et ses résultats sont dans le dossier.
- **Bêta publique** : les testeurs du groupe externe TestFlight reçoivent les builds de `public_beta`, et leurs retours sont consignés en issues GitHub.

## 8. Publication

- `fastlane upload_metadata`, `upload_screenshots`, puis `soumettre`. La lane `soumettre` vérifie le brouillon dans App Store Connect (version, build attachée, notes et captures dans les quatre langues) avant « Add for Review ».
- Le reste (App Privacy, catégories, disponibilité) se fait à la main ; la liste est dans [`../fr/operations/publication-app-store.md`](../fr/operations/publication-app-store.md).
- Le dernier mot appartient à l'App Review d'Apple.

## Ce qui bloque une fusion, exactement

Protection de branche lue par l'API GitHub le 23/12/2026, identique sur `dev` et sur `main` :

| Règle | Valeur |
|---|---|
| Checks requis | `security` et `build_summary` |
| Branche à jour exigée (`strict`) | oui |
| Approbations requises | 0 (PR obligatoire, revues périmées écartées) |
| Conversations résolues | exigé |
| Force-push | interdit |
| Appliqué aux administrateurs | **non** |

`build_summary` échoue seulement si l'un des quatre jobs vaut `failure`. Condition dans [`../../.github/workflows/ci.yml`](../../.github/workflows/ci.yml) :

```bash
if [[ "${{ needs.backend.result }}" == "failure" ]] || \
   [[ "${{ needs.ios_ui.result }}" == "failure" ]] || \
   [[ "${{ needs.ios_ar.result }}" == "failure" ]] || \
   [[ "${{ needs.web.result }}" == "failure" ]]; then
```

## Ce qui n'est pas bloquant aujourd'hui

Pour chaque point : ce qui n'est pas bloquant, pourquoi, et ce qui compense. Un seul est à corriger, après le 08/01/2027.

- **Deux checks requis seulement.** CodeQL et la validation de la documentation (`docs.yml`) ne sont pas requis : leur échec n'empêche pas une fusion. *Pourquoi* : CodeQL Swift demande une machine macOS, rare ; la validation de la documentation (syntaxe Mermaid, liens internes, chemins cités) ne concerne que les PR qui touchent `docs/`. Les exiger partout bloquerait des PR sans rapport. *Ce qui compense* : la règle du projet est de ne fusionner qu'après [`../../.github/scripts/verifier-avant-fusion.sh`](../../.github/scripts/verifier-avant-fusion.sh), qui exige que **chaque** vérification, requise ou non, ait conclu en succès, ignorée ou neutre ; 0 alerte CodeQL ouverte au 23/12/2026.
- **Un job annulé ne fait pas échouer `build_summary`.** Seul `failure` est testé (condition ci-dessus). Un job `cancelled`, par exemple `ios_ui` quand aucune machine macOS n'est attribuée, laisse `build_summary` au vert. *Pourquoi* : l'annulation faute de machine est fréquente et ne dit rien du code ; la compter comme un échec bloquerait le travail. *Ce qui compense* : `verifier-avant-fusion.sh` refuse une PR dont une vérification est annulée ; on relance le job jusqu'à ce qu'il conclue.
- **Le job Python n'est pas dans la condition.** `outillage` fait partie des `needs` de `build_summary`, mais son résultat n'est pas testé : un test Python en échec ne bloque pas la fusion. *Pourquoi* : un oubli, sans raison de fond. *Ce qui compense* : l'échec reste visible sur la PR, et `verifier-avant-fusion.sh` le refuse. **À corriger après le 08/01/2027** : ajouter `outillage` à la condition de `build_summary`.
- **Les tests du module RA ne bloquent pas.** L'étape « Run Unit Tests » du job `ios_ar` porte `continue-on-error: true`. *Pourquoi* : la réalité augmentée ne se teste pas au simulateur, qui n'a ni caméra, ni LiDAR, ni suivi ARKit ; un échec y dit peu de chose sur l'app. *Ce qui compense* : les calculs de la RA (reconstruction, voxels, Marching Cubes, calibration) sont testés de façon déterministe dans `ios_ui`, qui bloque ; le comportement réel est validé sur iPhone en recette TestFlight (phase 6), comme pour la 1.1.3 le 24/12/2026.
- **La promotion `dev` vers `main` ne rejoue pas les tests macOS** (`ios_ui` et `ios_ar` sautés sur cette PR). *Pourquoi* : le même code vient d'être testé sur la PR de fonctionnalité, branche à jour exigée ; le rejouer coûterait une heure de machine macOS. *Ce qui compense* : `dev` exige une branche à jour avant chaque fusion, et CodeQL Swift tourne sur la PR de promotion.
- **Le plancher iOS est bas.** 6,5 % pour une mesure à 34,64 % : il ne détecterait qu'un effondrement. *Pourquoi* : il a été posé à la première mesure (6,94 %, novembre 2026), et la couverture a monté depuis. *Ce qui compense* : la PR #1006 le relève à 34,0 % ; elle sera fusionnée après l'approbation de la 1.1.3.
- **Trivy ne bloque qu'en CRITICAL.** Les vulnérabilités HIGH sont visibles dans l'onglet Security sans bloquer. *Pourquoi* : une HIGH sans correctif publié bloquerait toutes les PR sans qu'on puisse rien y faire. *Ce qui compense* : Dependabot (0 alerte ouverte au 23/12/2026) et govulncheck, bloquant côté Go, qui ne signale que le code réellement appelé.
- **k6 n'est lancé qu'à la main**, hors CI ; le scénario est dans [`../../scripts/charge-k6/`](../../scripts/charge-k6/README.md). *Pourquoi* : en CI, il mesurerait la machine de GitHub, et un test de charge ne doit jamais viser la production. *Ce qui compense* : le scénario est versionné, rejouable, et ses gardes refusent toute cible autre que la boucle locale.
- **La protection ne s'applique pas aux administrateurs** (`enforce_admins` à `false`). *Pourquoi* : à deux sur le dépôt, elle garde une porte de secours en cas de blocage de la CI. *Ce qui compense* : la règle du projet interdit `--admin`, et toutes les fusions passent par une PR avec la CI verte.
- **Les recettes TestFlight et les tests utilisateurs** reposent sur une décision humaine ; aucun outil ne les impose. *Pourquoi* : le placement en RA et la compréhension d'un écran ne s'automatisent pas. *Ce qui compense* : aucune soumission à Apple sans recette sur iPhone (phase 6), et les tests de la phase 7 (ATP, SUS, test de message).
