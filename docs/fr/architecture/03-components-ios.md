# C4 — Niveau 3 : Composants iOS

Cette vue ouvre le container **App iOS Arbore** et expose ses modules principaux. Le code source SwiftUI est organisé en dossiers fonctionnels regroupés en trois couches : présentation, domaine et infrastructure.

Pour la vue d'ensemble des containers, consulter [`02-containers.md`](02-containers.md). Pour les composants côté backend, consulter [`03-components-backend.md`](03-components-backend.md).

## Diagramme

Le diagramme ci-dessous expose **tous les modules et leurs dépendances**. Les flèches reflètent les appels effectifs identifiés dans le code.

**Convention de couleurs** : chaque module est colorisé selon sa couche d'appartenance.

- 🔵 **Bleu** — Couche présentation (SwiftUI Views)
- 🟢 **Vert** — Couche domaine (Models et Services métier)
- 🟣 **Violet** — Couche infrastructure (Network, persistance, config)
- ⚪ **Gris** — Systèmes externes (Firebase Auth SDK, Backend API)
- 🟦 **Bleu marine** — Acteurs humains

Cette représentation par classes plutôt que par subgraphs imbriqués est un parti pris assumé : la codebase contient des appels qui sautent la couche domaine (`GardenARPlacementView` qui écrit directement dans `GardenLocalStore`, par exemple), ce que les subgraphs imbriqués peinent à rendre lisiblement. L'approche par color-coding est utilisée par Shopify Polaris, Material Design 3 et IBM Carbon pour les mêmes raisons, et reste conforme à la sémantique C4 (la couche est portée par le label et la couleur du nœud).

```mermaid
flowchart TB
    user["👤 Utilisateur"]

    login["📱 LoginAuth/<br/>SignUpView · LoginView · VerifyEmailView · ReAuthView"]
    wizard["📱 Views/GardenSteps/<br/>GardenWizardView · SpaceTypeStepView<br/>ScanMethodStepView · AISuggestionStepView<br/>GardenExposureCaptureOverlay · GardenLocationCaptureView<br/>LiDARScanWizardView"]
    ar_view["📱 ARGarden/<br/>GardenARPlacementView · PlantCatalogARView"]
    manual_rep["📱 ARGarden/ManualReplacement/<br/>RelocationPhase · GardenMorpher · MVC · DistortionAnalyzer · Overlays"]
    profile["📱 Views/Profile/<br/>PersonalDetailsView · DataExportView · PrivacySettingsView · CloseAccountView"]
    measure["📱 measure app/<br/>ARViewContainerMeasure"]

    models["🌿 Models/<br/>User · Plant · GardenProject · WateringRoutine · PotMeasurement"]
    user_svc["🌿 UserService.swift"]
    garden_svc["🌿 GardenProjectService.swift"]
    suggest["🌿 Services/GardenSuggestionEngine.swift"]
    calendar["🌿 Services/CalendarService.swift"]
    save_auth["🌿 LoginAuth/saveAuthDB.swift<br/>(retry exponentiel + rollback Firebase)"]

    network["⚙️ Services/NetworkManager.swift<br/>(singleton HTTP)"]
    model_cache["⚙️ Services/ModelCacheManager.swift<br/>(cache USDZ)"]
    local_store["⚙️ Views/GardenLocalStore.swift<br/>(WorldMap + scene JSON)"]
    firestore["⚙️ DatabaseFireBaseStore/<br/>(deprecated)"]
    config["⚙️ Config/AppConfig.swift<br/>(Secrets.xcconfig)"]
    logger["⚙️ ARGarden/ArboreLog.swift<br/>(os_log catégorisé)"]
    quality["⚙️ ARGarden/Quality/<br/>ARQuality · DeviceCapabilities · ARQualityObserver · ThermalStateBanner"]

    fb_auth_ext["[System Ext] Firebase Auth SDK"]
    backend_ext["[Container] Backend API"]

    user --> login
    user --> wizard
    user --> ar_view
    user --> profile
    user --> measure

    login --> save_auth
    login --> fb_auth_ext
    save_auth --> network

    wizard --> garden_svc
    wizard --> models
    garden_svc --> models
    garden_svc --> network

    ar_view --> manual_rep
    ar_view --> local_store
    ar_view --> model_cache
    ar_view --> models
    ar_view --> quality
    model_cache --> network

    profile --> network
    profile --> fb_auth_ext

    measure --> local_store
    suggest --> models
    calendar --> models
    user_svc --> network

    network --> config
    network --> fb_auth_ext
    network --> backend_ext

    classDef person fill:#08427B,stroke:#073B6F,color:#fff
    classDef ui     fill:#1168BD,stroke:#0B4884,color:#fff
    classDef domain fill:#2E7D32,stroke:#1B5E20,color:#fff
    classDef infra  fill:#6A1B9A,stroke:#4A148C,color:#fff
    classDef ext    fill:#999,stroke:#666,color:#fff
    class user person
    class login,wizard,ar_view,manual_rep,profile,measure ui
    class models,user_svc,garden_svc,suggest,calendar,save_auth domain
    class network,model_cache,local_store,firestore,config,logger,quality infra
    class fb_auth_ext,backend_ext ext
```

## Modules par couche

### Couche présentation — SwiftUI Views

| Dossier / fichier | Rôle |
|---|---|
| `LoginAuth/` | Signup, login, vérification email, reset mot de passe (`SignUpView`, `LoginView`, `VerifyEmailView`, `ReAuthView`). |
| `Views/GardenSteps/` | Wizard piloté par `GardenWizardView` (dans `QuestionnaireView.swift`) : **sept à huit étapes** selon le type d'espace — type d'espace, style, exposition, entretien, sécurité, sol (jardin seulement), méthode de scan, suggestion finale. `ScanMethodStepView` ouvre directement la vue de tracé AR, qui **crée le jardin en base** avant que le wizard ne reprenne la main sur `AISuggestionStepView`. `GardenExposureCaptureOverlay` collecte la direction lumineuse sans quitter la caméra pour une pièce, un balcon ou une terrasse ; `GardenLocationCaptureView` demande une nouvelle localisation après chaque scan. `LiDARScanWizardView` gère RoomPlan. Détail : [`../screens/questionnaire-wizard.md`](../screens/questionnaire-wizard.md). |
| `ARGarden/` | Placement et visualisation des plantes en AR : `GardenARPlacementView` (god object, cf. points clés) et `PlantCatalogARView` — le sélecteur de plantes du parcours AR, ouvert en **plein écran** et non en feuille. Le fichier s'appelle `PlantCatalogView.swift`, la structure `PlantCatalogARView` : le contrôle de dérive valide les chemins, pas les symboles, et le mauvais nom a survécu dans quatre pages. |
| `ARGarden/SceneUnderstanding/` | Compréhension de scène (profondeur, segmentation sémantique, fusion) : `SceneUnderstandingController`, grilles `VoxelGrid`/`TSDFGrid`, `MarchingCubes`, classifieur `SurfaceClassifier`. |
| `ARGarden/ManualReplacement/` | Sous-module dédié au flow de re-placement manuel (#111). Composants : `RelocationPhase`, `MeanValueCoordinates`, `GardenMorpher`, `DistortionAnalyzer`, `DistortionWarning`, `GhostRenderer`, plus quatre overlays SwiftUI (`Scanning`, `BoundaryTracing`, `MorphingPreview`, `Adjusting`). La machine d'états sera diagrammée dans `state-machines/relocation-phase.md` (Phase 3). |
| `Views/Profile/` | Gestion du compte (`PersonalDetailsView`, `DataExportView`, `PrivacySettingsView`, `CloseAccountView`). |
| `measure app/` | Tracé guidé du périmètre au sol via viseur central et raycasts ARKit (`ARViewContainerMeasure`). Le contour est rendu en AR, réordonné automatiquement et décroisé ; utilisé hors RoomPlan. Il expose aussi la direction caméra et la luminosité ambiante à la capture d'exposition. |

### Couche domaine — Models et Services métier

| Fichier | Rôle |
|---|---|
| `Models/User.swift` | Struct utilisateur, miroir du document MongoDB côté serveur. |
| `Models/Plant.swift` | Struct catalogue plante avec traductions multilingues et URL USDZ. Porte aussi **le prédicat de sûreté unique** — `safetyOutcome(for:)`, trois branches (`satisfied`, `conflict`, `undetermined`) — et les deux politiques nommées `.browsable` / `.offerable`. `WizardPlantFilter` mêlait ce prédicat à une politique d'affichage et n'était appelé que depuis les tests : il a été supprimé, un contrôle de sécurité mort se lisant comme une couverture. |
| `Models/PlantDisplayName.swift` | Le nom d'une plante tel qu'on le montre : `PlantDisplayName.clean` retire le code de conteneur du produit (« .C 5 ») et rend une casse de nom propre à un nom en capitales, sans rien écrire en base. Seule fonction de nettoyage de l'app, exposée aussi par `Plant.displayName` ; `matches` garde la recherche valable sur le nom affiché comme sur celui du catalogue. |
| `Models/GardenProject.swift` | Représentation locale d'un jardin (boundary, plants placées, métadonnées). |
| `Models/WateringRoutine.swift` | Routine d'arrosage attachée à une plante. |
| `Models/PotMeasurement.swift` | Mesure du diamètre d'un pot via ARKit (feature secondaire). |
| `UserService.swift` | Récupère l'utilisateur courant via `GET /users/:uid`. |
| `Models/GardenProjectService.swift` | CRUD des jardins via le backend. |
| `Services/GardenSuggestionEngine.swift` | Scoring multi-axes pondéré (style, exposition, sol, entretien, sécurité) qui propose les plantes adaptées au profil du wizard. Applique la politique `.offerable` **avant** le classement : ce qui est proposé exclut le conflit ET la toxicité non établie, là où les catalogues laissent voir la seconde, marquée. |
| `Services/CalendarService.swift` | Génère le calendrier d'arrosage à partir des `WateringRoutine`. |
| `Services/PlantHealthScanner.swift` | Scan de santé : pipeline qualité d'image → détection Vision → colorimétrie → diagnostic IA (`POST /diagnose`), avec repli colorimétrie hors-ligne. Cf. [`../screens/plant-health-scan.md`](../screens/plant-health-scan.md). |
| `Services/LLMService.swift` | Assistant conversationnel (`actor`) : relaie l'historique + le message vers `POST /chat`, avec la langue de l'app (`language` : `fr`, `en`, `es`, `de`, d'après `AppLanguage`) qui sert de langue de repli : l'assistant répond dans la langue du message, et dans celle de l'app seulement si le message est ambigu. **Ex-`GeminiService`** — le nom du fournisseur ne figure plus côté app, c'est le backend qui choisit (#555). Consulte `AIProcessingPreference` avant tout envoi. |
| `Models/PlantCatalogContext.swift` | Dimensions de filtre du catalogue + `PlantSuitabilityEvaluator` (compatibilité plante ↔ profil de jardin, 9 critères). Cf. [`../screens/plant-catalog.md`](../screens/plant-catalog.md). |
| `Notifications/NotificationManager.swift` + `ArboreNotificationPlanner.swift` | Notifications **locales** d'arrosage et de soin (autorisation, catégories/actions rapides, planification, ajustement météo). Cf. [`notifications.md`](notifications.md). |
| `LoginAuth/saveAuthDB.swift` | Pont entre Firebase Auth et `POST /users` — implémente retry exponentiel et rollback Firebase (issue #137). |

### Couche infrastructure

| Fichier | Rôle |
|---|---|
| `Services/NetworkManager.swift` | Singleton HTTP. Injecte automatiquement `X-API-Key` (depuis `AppConfig`) et `Bearer` token Firebase. Retry unique sur erreurs réseau transitoires (issue #90). |
| `Services/ModelCacheManager.swift` | Télécharge et cache les modèles USDZ depuis `GET /models/:filename` (issue #91). |
| `Views/GardenLocalStore.swift` | Persistance disque iOS — `worldmap_{id}.arworldmap` (binaire ARKit) et `scene_{id}.json` (positions des plantes). Local-only à ce jour (origine de l'issue #114). |
| `DatabaseFireBaseStore/` | Wrappers historiques autour de Firestore. **En cours de dépréciation** : les nouveaux écrans passent par le backend Go via `NetworkManager`. |
| `Config/AppConfig.swift` | Lit `baseURL` et `apiKey` depuis `Secrets.xcconfig` non versionné (cf. issue #117 résolue : rotation + purge historique). |
| `Config/ConsentDefaults.swift` | Source unique des valeurs par défaut des consentements RGPD (#218) — **privacy by default** : tout consentement libre est `false`. `ai` fait exception (`true`) car ce n'est pas un consentement mais une préférence de fonctionnalité en base contractuelle, et n'apparaît donc **pas** dans `initialSnapshot`. |
| `Config/AIProcessingPreference.swift` | Lecture centralisée du réglage « Traitement IA » (clé `privacy_ai`, défaut `ConsentDefaults.ai`). Consulté par les **deux** points d'envoi — scan de santé et assistant (#549). Éteint : le scan se rabat sur la colorimétrie locale, l'assistant devient indisponible. |
| `Services/RemoteConfigService.swift` | Charge `GET /config` au lancement (#236), le met en cache pour l'hors-ligne, et l'expose comme `ObservableObject` (UI) **et** comme singleton synchrone (couches modèle). Chaque accesseur a un repli codé en dur : l'app reste fonctionnelle backend injoignable. |
| `Thumbnail/PlantThumbnailCache.swift` | Vignettes de plantes, côté **consommateur uniquement** : cache disque versionné (`version = "v22"`) et détecteur d'ancienneté qui refuse les vignettes d'un design antérieur. La version est partagée par le cache local **et** l'URL publique : la bumper invalide les fichiers sur l'appareil et la réponse mise en cache par Cloudflare. L'app ne rend plus de vignettes — le générateur et son renderer ont été retirés (#696). |
| `ARGarden/ArboreLog.swift` | Wrapper `os_log` catégorisé (`plants`, `network`, `AR`). Utilisé par tous les modules. |
| `ARGarden/Quality/` | Module adaptatif AR. `ARQuality` décide `environmentTexturing` au démarrage selon `DeviceCapabilities` (RAM physique) + `ProcessInfo.thermalState`. `ARQualityObserver` (singleton) écoute le thermal state au long de la vie de l'app et republie `.arboreThermalCritical`/`.arboreThermalRecovered`. `ThermalStateBanner` (SwiftUI) s'attache en overlay des vues AR. `PlantLODPolicy` pilote le LOD 3D adaptatif (thermique/budget/distance) — cf. [`../3d-lod-architecture.md`](../3d-lod-architecture.md). Issue #80 + #82 closes. |
| `Observability/` | `SentryManager` — reporting crash/erreurs **opt-in RGPD** (off par défaut). Détails dans [`../operations/observability.md`](../operations/observability.md). |

## Points clés

- **Trois couches sont clairement séparées** par convention de dossiers : présentation, domaine, infrastructure. Aucun framework MVVM n'est imposé ; la discipline tient à la review des PRs.
- **`GardenARPlacementView` est le seul god object** du codebase : **7 308 lignes**, 7 876 avec ses deux extensions (`wc -l`, 2026-11-13). Cette page annonçait 4 700, la per-screen spec 3 300. Un chiffre de LOC ne se cite qu'avec sa mesure, sinon il vieillit sans que personne ne le voie. Sa refactorisation est suivie par l'issue #124.
- **`NetworkManager` est le point d'entrée unique** des appels HTTP. Toute requête sortante passe par ce singleton afin de garantir l'injection des credentials et le retry réseau.
- **`saveAuthDB.swift` est le seul appelant** à implémenter un retry métier avec backoff exponentiel et un rollback Firebase Auth. Cette logique est dédiée à la signup (issue #137).
- **`DatabaseFireBaseStore/` est en cours de dépréciation** au profit du backend Go pour toutes les opérations métier hors authentification.
- **Les marqueurs du plan 2D sont rastérisés, et doivent le rester.** Le plan
  redessine tout à chaque événement tactile : la position de chaque marqueur
  dérive d'un `@State offset` que le glissement met à jour en continu. Chaque
  effet posé sur `PlantMapMarker` est donc payé seize fois par image sur un
  jardin de seize plantes. Les symboles viennent d'un cache borné à dix entrées
  (`PlantSymbolCache`), le halo est un dégradé et non un flou, et le marqueur est
  aplati par `drawingGroup()`. Ajouter une ombre ou un flou ici coûte une passe
  de rendu hors écran par marqueur et par image (#533).
- **`GardenLocalStore` est local-only** : aucune donnée n'est partagée entre appareils, ce qui motive l'issue #114 (récupération cross-install). Depuis #394, les fichiers restent sur l'appareil mais sont **cloisonnés par compte** : `LocalDataOwnership` enregistre le propriétaire et filtre à la lecture. Rien n'est supprimé à la déconnexion — les scènes AR n'existent qu'ici, une purge détruirait le seul exemplaire.

## Frameworks Apple utilisés

- **SwiftUI** pour l'ensemble de la couche UI (sauf SCNView/ARSCNView intégrés via `UIViewRepresentable`).
- **ARKit** pour le tracking AR et la sérialisation `ARWorldMap`.
- **SceneKit** pour le rendu 3D des plantes — migration vers RealityKit suivie par l'issue #83.
- **RealityKit** pour la génération admin des thumbnails et la mesure de pots ; le catalogue utilisateur consomme uniquement les PNG prégénérés.
- **RoomPlan** (LiDAR uniquement) pour le scan structuré de pièces. `RoomCaptureController` ne crée sa `RoomCaptureView` (et donc la session ARKit et RoomPlan) qu'au premier usage, jamais au lancement, et ne lance la session que si `RoomCaptureSession.isSupported`.
- **FirebaseAuth** pour l'auth utilisateur ; **GoogleSignIn** pour Google ; **AuthenticationServices** pour Sign in with Apple.

## Hors-scope de cette vue

- Le détail interne de `GardenARPlacementView` (gestures, raycasts, cycle de vie ARKit) relève d'une per-screen spec (Phase 4).
- La machine d'états de `ManualReplacement/` (`RelocationPhase`) sera diagrammée dans `state-machines/relocation-phase.md` (Phase 3).
- Les champs et invariants des modèles côté backend sont documentés dans [`04-data-model.md`](04-data-model.md).

## Retours haptiques

Tous les retours haptiques passent par `ArboreFeedback` (`ArboreUi/ArboreUi/Feedback/ArboreFeedback.swift`), d'après le barème de la section 8 du UI Kit v0.18. Un écran demande un jeton (`ArboreFeedback.shared.play(.plantePosee)`), jamais une vibration précise.

| Niveau | Jetons | Retour iOS |
|---|---|---|
| 0 · rien | (aucun) : toast, consigne du réticule, annuler et rétablir, rotation | aucun |
| 1 · sélection | `choix`, `suggestionCochee`, `planteSelectionnee` | sélection |
| 1 · sélection | `planteDeplacee`, `coinAjoute` | impact léger |
| 1 · pose | `plantePosee` | impact moyen |
| 2 · validation | `traceValide`, `exposition`, `enregistre`, `rappelActive` | succès |
| 3 · refus | `refus` (au plus une fois par seconde), `echec` | avertissement, erreur |
| 4 · jalon | `jardinCree` (une fois par jardin, à la confirmation du serveur) | motif Core Haptics `jardinCree.ahap`, repli succès |

- `prepare()` est appelé au début des gestes fréquents : toucher en RA, glisser, ajout de coin.
- Le réglage « Vibrations » de Profil › Accessibilité, activé par défaut, coupe tout retour de l'app.
- Aucune information ne passe par la seule vibration : un coin refusé affiche « Trop près d'un autre coin » sous le réticule, et les refus sont annoncés à VoiceOver.
- La place du son est prévue (`soundName`, session audio « ambient » non activée) ; aucun son n'existe encore.
- `scripts/check-feedback-central.py` fait échouer la CI si un écran crée un générateur lui-même. Les 5 sites du code inactif (pose automatique, `ARPage`) sont marqués et seront supprimés avec leur code.

### Plan avec plusieurs plantes (UI Kit v0.20 et v0.21)

`GardenPlanMap` (`Views/GardenPlanMap.swift`) dessine le plan ; sa géométrie vit dans `GardenPlanLayout`, testée hors appareil. Les données défectueuses n'y font jamais planter : un point de contour ou une position de plante sans trois coordonnées finies est écarté (`GardenPlanLayout.groundPoint`), un diamètre nul, négatif ou NaN compte comme absent, et les conversions en entier passent par `GardenPlanLayout.safeInt`.

- Cadrage ajusté au contour et aux cercles adultes à l'ouverture, marge de 12 pt ; « Recentrer » (`plan.recenter`, icône de visée) y revient, et n'apparaît qu'après un pincement ou un déplacement (`GardenPlanLayout.isAdjusted`). Plus de boutons + et -.
- Contour en vert guide avec liseré blanc (`ARGuideStyle.guide` et `halo`), comme le tracé en RA. Quadrillage de 50 cm, barre d'échelle en longueur ronde. Les zones de plantation ne sont plus tracées : elles doublaient le contour d'un trait pâle décalé.
- Chaque plante en cercle de son diamètre adulte (`botanicalProfile.matureWidthCm`, valeur haute), sa photo au centre. Sans largeur adulte mais avec la catégorie de taille (`botanicalProfile.size`) : cercle estimé en pointillés, petite 30 cm, moyenne 60 cm, grande 120 cm (`GardenPlanLayout.estimatedDiameter`), et « Taille adulte estimée » dans la fiche courte. Sans rien : 40 cm en pointillés. Les fiches du catalogue des plantes posées sont chargées par `Garden2DViewModel.loadCatalogPlants`.
- Étiquettes : nom commun ; une étiquette qui chevaucherait une autre étiquette ou le cercle d'une autre plante est masquée ; priorité à la plante touchée (toujours affichée), puis aux plus grandes.
- Trop serrées : deux cercles adultes CONNUS qui se recouvrent de plus de 10 cm ; zone hachurée et carte écrite qui nomme les plantes et la distance à ajouter, avec « Ajuster en RA ». La carte (`GardenPlanCrowdingCard`) est posée sous le plan, entre lui et les tuiles de mesures, et seulement quand aucune plante n'est sélectionnée : dans le plan, elle recouvrait les plantes (#999). Un cercle par défaut ou estimé ne déclenche jamais d'alerte.
- Fiche courte opaque au toucher, avec « Adulte : Ø … · … de haut » quand le catalogue le sait ; « Voir détails » (`plan.sheet.details`) pousse `PlantDetailView`, la fiche ouverte depuis le catalogue.
- Tests d'interface : `PlanJardinUITests` (fiche complète, « Recentrer » seulement après un pincement), sur le jardin factice.
- Un seul titre, celui du jardin. La marge de contenu (`Spacing.tabBarClearance`) laisse la dernière carte au-dessus de la barre d'onglets d'iOS 26.

Au 14/12/2026, aucune fiche du catalogue ne porte `matureWidthCm` : tous les cercles sont de 40 cm en pointillés, et l'alerte ne se déclenche pas.

## Texte agrandi (tailles Accessibilité)

Le texte suit le réglage de taille d'iOS (`ArboreFont.scaled`,
`ArboreDesign.Typography`). Aux tailles Accessibilité (AX1 à AX5), trois
utilitaires de `ArboreUi/ArboreUi/DesignSystem/TexteAgrandi.swift` gardent les
écrans lisibles, et sont les seuls à employer :

- `AccessibleHStack` : côte à côte au réglage habituel, empilé et aligné à
  gauche aux tailles Accessibilité. Passe par `AnyLayout`, donc les vues gardent
  leur état quand la taille change. Ne pas réécrire la bascule
  `VStackLayout`/`HStackLayout` à la main.
- `lineLimitHorsAccessibilite(n)` : `lineLimit(n)` au réglage habituel, sans
  limite aux tailles Accessibilité.
- `ColonneDefilante` : un écran sans défilement au réglage habituel, qui défile
  dès que le texte agrandi ne tient plus (localisation du jardin, acceptation
  en invité). Sans elle, iOS coupe les textes pour les faire tenir.

Le calendrier de l'onglet Soins passe de sept à quatre colonnes aux tailles
Accessibilité, et chaque case porte alors son jour de la semaine.

Zones de toucher : `clipShape` coupe le dessin, pas le toucher, et un fond
transparent ne capte rien. Un bouton à photo débordante ou sans fond déclare
donc sa zone avec `contentShape` ; l'onglet, le jour ou la carte choisis portent
`.isSelected`. `ZonesDeToucherUITests` le vérifie.

Quatre éléments de navigation plafonnent leur taille de texte ; la liste et
leur raison sont dans la section 9 du UI Kit (`docs/design-system/index.html`).
Les captures en Accessibilité 3 se vérifient avec `scripts/verify-display.sh`
(voir [`../testing/ios.md`](../testing/ios.md)).
