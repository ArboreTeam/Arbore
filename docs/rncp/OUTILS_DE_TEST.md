# Outils de test (compétence C26)

Relevé du 23/12/2026. Seuls les outils réellement utilisés sont listés. La colonne « Alternative écartée » ne cite une alternative que si son écart est écrit quelque part (code, workflow, PR, doc) ; sinon elle indique « aucune documentée ».

Documents de référence : [`../fr/testing/_index.md`](../fr/testing/_index.md), [`../fr/testing/backend.md`](../fr/testing/backend.md), [`../fr/testing/ios.md`](../fr/testing/ios.md), [`../fr/testing/web.md`](../fr/testing/web.md), [`../../.github/workflows/ci.yml`](../../.github/workflows/ci.yml).

## Tests fonctionnels

| Besoin | Outil retenu | Pourquoi | Alternative écartée, et pourquoi |
|---|---|---|---|
| Tests unitaires du back Go | `go test` (avec `-race`) et testify | outillage standard de Go ; `-race` détecte les accès concurrents | aucune documentée |
| Tester les handlers HTTP sans serveur | `net/http/httptest` et le mode test de Gin | le routeur réel (`buildRouter`) s'exécute dans le processus, sans réseau | aucune documentée |
| Tester les accès base sans base réelle | `mtest` (pilote MongoDB simulé) | tests hermétiques et rapides, aucune donnée réelle | aucune documentée. Conséquence assumée : aucun test ne tourne contre une vraie base |
| Tests unitaires de l'app iOS | XCTest (et quelques tests Swift Testing) | outillage d'Apple, intégré au schéma Xcode et à la couverture | aucune documentée |
| Tests d'interface iOS | XCUITest | pilote l'app réelle au simulateur ; sert aussi l'audit d'accessibilité (`performAccessibilityAudit`) | exécution parallèle des tests UI : désactivée, car deux clones saturaient le simulateur et faisaient expirer les captures (commentaire du job `ios_ui`). Remesuré le 27/12/2026 (PR #1020, fermée) : avec 2 clones, job de 46,6 min contre 37,2 min en séquentiel, et deux tests d'interface en faux rouge |
| Données d'interface déterministes | jardin factice `-mockGarden` | aucun appel réseau, mêmes écrans à chaque passage ([`../fr/testing/ios.md`](../fr/testing/ios.md)) | aucune documentée |
| Choisir un simulateur en CI | `scripts/pick-ios-simulator.sh` | prend un iPhone présent sur l'image, sur le runtime le plus récent | désigner le simulateur par son nom : écarté, car « iPhone 16 Pro » a disparu de l'image `macos-15` le 15/12/2026 |
| Ne compiler qu'une fois en CI iOS | `build-for-testing` puis `test-without-building` | l'ancienne étape de build séparée recompilait tout, environ 5 minutes perdues (#940) | `xcodebuild test` après un build distinct |
| Tests du web | Vitest, Testing Library, environnement jsdom | rapide, compatible TypeScript et React ; configuration `web/vitest.config.mts` | aucune documentée |
| Tests de l'outillage Python | `unittest` (bibliothèque standard) | aucune dépendance à installer ; job CI de quelques secondes | aucune documentée |
| Vérification visuelle des écrans | `scripts/verify-display.sh` (captures, Vision, comparaison au UI Kit) | détecte textes coupés, icônes qui débordent, variantes sombres absentes | aucune documentée |
| Recette sur appareil | matrice P1 sur iPhone réels ([`../fr/testing/p1-appareils-physiques.md`](../fr/testing/p1-appareils-physiques.md)) | caméra, LiDAR, ARKit et chauffe ne se simulent pas | aucune documentée |
| Distribution aux testeurs | fastlane et TestFlight | lanes versionnées dans [`../../fastlane/Fastfile`](../../fastlane/Fastfile) | aucune documentée |

## Couverture

| Besoin | Outil retenu | Pourquoi | Alternative écartée, et pourquoi |
|---|---|---|---|
| Mesurer la couverture | `go tool cover`, `xccov`, `@vitest/coverage-v8` avec `all: true` | mesure dans le job qui exécute les tests | v8 sans `all: true` : écarté, il annonçait 91,64 % pour 30,76 % réels, en ignorant les fichiers qu'aucun test ne charge (`web/vitest.config.mts`) |
| Empêcher la couverture de reculer | cliquet sur [`../../.github/couverture-planchers.json`](../../.github/couverture-planchers.json) | « ne pas reculer » se mesure exactement et n'oblige à aucun test de complaisance | objectif fixe (« 80 % ») : écarté comme arbitraire. Codecov : retiré (#747), l'envoi échouait à chaque exécution sans jeton, masqué par `continue-on-error` |

## Sécurité

| Besoin | Outil retenu | Pourquoi | Alternative écartée, et pourquoi |
|---|---|---|---|
| Test d'intrusion | `ArboreBackend/intrusion_test.go`, dans `go test` | rejoue les attaques sur le routeur réel, à chaque PR, sans toucher la production ([ADR 0010](../fr/decisions/0010-in-code-intrusion-tests.md)) | scan externe (ports, ZAP, requêtes vers les domaines de production ou de dev) : écarté le 23/12/2026, il viserait aussi l'infrastructure de tiers (Cloudflare, OVH) |
| Vulnérabilités des modules Go | govulncheck v1.8.0, épinglé | ne signale que le code réellement appelé, donc quasi aucun faux positif | `govulncheck@latest` : écarté, une nouvelle version a cassé tous les jobs le 17/09/2026 sans changement du projet |
| Analyse statique Go | golangci-lint v2.15.0 (dont `gosec`) | un seul outil, une seule config ([`../../.golangci.yml`](../../.golangci.yml)) | aucune documentée |
| Dépendances et images | Trivy, en deux passes (rapport complet, puis gate CRITICAL) | le rapport alimente l'onglet Security ; le gate bloque | gate en HIGH : écarté pour l'instant, il aurait cassé la CI sur des dépendances npm non encore corrigées |
| Analyse de code | CodeQL Go et Python sur chaque PR ; Swift chaque semaine et à chaque promotion | gratuit pour un dépôt public | Swift sur chaque PR : écarté, 58 minutes de runner macOS par analyse (mesuré le 27/12/2026), dont 45 de compilation de l'app |

## Charge

| Besoin | Outil retenu | Pourquoi | Alternative écartée, et pourquoi |
|---|---|---|---|
| Mesurer latence et tenue du limiteur | k6 v2.4.0, contre un back local et une base MongoDB jetable | scénario scriptable, seuils déclaratifs qui font échouer le passage | `mtest` comme base du test de charge : impossible, il n'existe qu'à l'intérieur de `go test` et ne peut servir un serveur lancé. Viser la production ou le dev : écarté, mêmes raisons que pour le test d'intrusion |

Le scénario k6 est versionné dans [`../../scripts/charge-k6/`](../../scripts/charge-k6/README.md) : un tiers peut le rejouer avec le mode opératoire du `README.md`. Ses deux gardes refusent toute cible autre que la boucle locale.
