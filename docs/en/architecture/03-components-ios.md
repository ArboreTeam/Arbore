# C4 — Level 3: iOS Components

This view opens up the **Arbore iOS App** container and exposes its main modules. The SwiftUI source code is organized into functional folders grouped into three layers: presentation, domain, and infrastructure.

For the container overview, see [`02-containers.md`](02-containers.md). For the backend-side components, see [`03-components-backend.md`](03-components-backend.md).

## Diagram

The diagram below exposes **all the modules and their dependencies**. The arrows reflect the actual calls identified in the code.

**Color convention**: each module is colored according to the layer it belongs to.

- 🔵 **Blue** — Presentation layer (SwiftUI Views)
- 🟢 **Green** — Domain layer (Models and business Services)
- 🟣 **Purple** — Infrastructure layer (Network, persistence, config)
- ⚪ **Gray** — External systems (Firebase Auth SDK, Backend API)
- 🟦 **Navy blue** — Human actors

Representing this by classes rather than by nested subgraphs is a deliberate choice: the codebase contains calls that bypass the domain layer (`GardenARPlacementView` writing directly to `GardenLocalStore`, for example), which nested subgraphs struggle to render legibly. The color-coding approach is used by Shopify Polaris, Material Design 3, and IBM Carbon for the same reasons, and it remains consistent with C4 semantics (the layer is carried by the node's label and color).

```mermaid
flowchart TB
    user["👤 User"]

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
    save_auth["🌿 LoginAuth/saveAuthDB.swift<br/>(exponential retry + Firebase rollback)"]

    network["⚙️ Services/NetworkManager.swift<br/>(HTTP singleton)"]
    model_cache["⚙️ Services/ModelCacheManager.swift<br/>(USDZ cache)"]
    local_store["⚙️ Views/GardenLocalStore.swift<br/>(WorldMap + scene JSON)"]
    firestore["⚙️ DatabaseFireBaseStore/<br/>(deprecated)"]
    config["⚙️ Config/AppConfig.swift<br/>(Secrets.xcconfig)"]
    logger["⚙️ ARGarden/ArboreLog.swift<br/>(categorized os_log)"]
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

## Modules by layer

### Presentation layer — SwiftUI Views

| Folder / file | Role |
|---|---|
| `LoginAuth/` | Signup, login, email verification, password reset (`SignUpView`, `LoginView`, `VerifyEmailView`, `ReAuthView`). |
| `Views/GardenSteps/` | Wizard driven by `GardenWizardView` (in `QuestionnaireView.swift`): **seven to eight steps** depending on the space type — space type, style, exposure, maintenance, safety, soil (garden only), scan method, final suggestion. `ScanMethodStepView` opens the AR tracing view directly, which **creates the garden in the database** before the wizard takes over again on `AISuggestionStepView`. `GardenExposureCaptureOverlay` collects the light direction without leaving the camera for a room, balcony, or terrace; `GardenLocationCaptureView` requests a new location after every scan. `LiDARScanWizardView` handles RoomPlan. Details: [`../screens/questionnaire-wizard.md`](../screens/questionnaire-wizard.md). |
| `ARGarden/` | Placement and visualization of plants in AR: `GardenARPlacementView` (god object, see key points) and `PlantCatalogARView` — the plant picker of the AR journey, presented **full screen**, not as a sheet. The file is named `PlantCatalogView.swift`, the struct `PlantCatalogARView`: the drift check validates paths, not symbols, and the wrong name survived in four pages. |
| `ARGarden/SceneUnderstanding/` | Scene understanding (depth, semantic segmentation, fusion): `SceneUnderstandingController`, `VoxelGrid`/`TSDFGrid` grids, `MarchingCubes`, `SurfaceClassifier` classifier. |
| `ARGarden/ManualReplacement/` | Sub-module dedicated to the manual re-placement flow (#111). Components: `RelocationPhase`, `MeanValueCoordinates`, `GardenMorpher`, `DistortionAnalyzer`, `DistortionWarning`, `GhostRenderer`, plus four SwiftUI overlays (`Scanning`, `BoundaryTracing`, `MorphingPreview`, `Adjusting`). The state machine will be diagrammed in `state-machines/relocation-phase.md` (Phase 3). |
| `Views/Profile/` | Account management (`PersonalDetailsView`, `DataExportView`, `PrivacySettingsView`, `CloseAccountView`). |
| `measure app/` | Guided ground-boundary tracing with a centered reticle and ARKit raycasts (`ARViewContainerMeasure`). The outline is rendered in AR, automatically reordered, and uncrossed; used outside RoomPlan. It also exposes camera direction and ambient light to the exposure capture. |

### Domain layer — Models and business Services

| File | Role |
|---|---|
| `Models/User.swift` | User struct, mirroring the server-side MongoDB document. |
| `Models/Plant.swift` | Plant catalog struct with multilingual translations and USDZ URL. Also carries **the single safety predicate** — `safetyOutcome(for:)`, three branches (`satisfied`, `conflict`, `undetermined`) — and the two named policies `.browsable` / `.offerable`. `WizardPlantFilter` mixed that predicate with a display policy and was only ever called from tests: it was removed, since a dead safety control reads as coverage. |
| `Models/PlantDisplayName.swift` | A plant's name as it is shown: `PlantDisplayName.clean` removes the product's container code (".C 5") and gives proper-noun casing to an all-caps name, without writing anything to the database. The app's only cleaning function, also exposed as `Plant.displayName`; `matches` keeps search valid on the displayed name as well as the catalogue one. |
| `Models/GardenProject.swift` | Local representation of a garden (boundary, placed plants, metadata). |
| `Models/WateringRoutine.swift` | Watering routine attached to a plant. |
| `Models/PotMeasurement.swift` | Pot diameter measurement via ARKit (secondary feature). |
| `UserService.swift` | Fetches the current user via `GET /users/:uid`. |
| `Models/GardenProjectService.swift` | Garden CRUD via the backend. |
| `Services/GardenSuggestionEngine.swift` | Weighted multi-axis scoring (style, exposure, soil, maintenance, safety) that suggests plants suited to the wizard profile. Applies the `.offerable` policy **before** ranking: what the app offers excludes conflicts AND undetermined toxicity, whereas the catalogs show the latter, flagged. |
| `Services/CalendarService.swift` | Generates the watering calendar from the `WateringRoutine` entries. |
| `Services/PlantHealthScanner.swift` | Health scan: image-quality → Vision detection → colorimetry → AI diagnosis (`POST /diagnose`) pipeline, with an offline colorimetry fallback. See [`../screens/plant-health-scan.md`](../screens/plant-health-scan.md). |
| `Services/LLMService.swift` | Conversational assistant (`actor`): relays the history + message to `POST /chat`, with the app language (`language`: `fr`, `en`, `es`, `de`, from `AppLanguage`) which is the fallback language: the assistant answers in the language of the message, and in the app language only when the message is ambiguous. **Formerly `GeminiService`** — the provider's name no longer appears in the app, the backend picks it (#555). Consults `AIProcessingPreference` before any send. |
| `Models/PlantCatalogContext.swift` | Catalog filter dimensions + `PlantSuitabilityEvaluator` (plant ↔ garden-profile compatibility, 9 criteria). See [`../screens/plant-catalog.md`](../screens/plant-catalog.md). |
| `Notifications/NotificationManager.swift` + `ArboreNotificationPlanner.swift` | **Local** watering and care notifications (authorization, categories/quick actions, scheduling, weather adjustment). See [`notifications.md`](notifications.md). |
| `LoginAuth/saveAuthDB.swift` | Bridge between Firebase Auth and `POST /users` — implements exponential retry and Firebase rollback (issue #137). |

### Infrastructure layer

| File | Role |
|---|---|
| `Services/NetworkManager.swift` | HTTP singleton. Automatically injects `X-API-Key` (from `AppConfig`) and the Firebase `Bearer` token. Single retry on transient network errors (issue #90). |
| `Services/ModelCacheManager.swift` | Downloads and caches USDZ models from `GET /models/:filename` (issue #91). |
| `Views/GardenLocalStore.swift` | iOS disk persistence — `worldmap_{id}.arworldmap` (ARKit binary) and `scene_{id}.json` (plant positions). Local-only to date (origin of issue #114). |
| `DatabaseFireBaseStore/` | Legacy wrappers around Firestore. **Being deprecated**: new screens go through the Go backend via `NetworkManager`. |
| `Config/AppConfig.swift` | Reads `baseURL` and `apiKey` from the unversioned `Secrets.xcconfig` (see resolved issue #117: rotation + history purge). |
| `Config/ConsentDefaults.swift` | Single source of truth for GDPR consent defaults (#218) — **privacy by default**: every free consent is `false`. `ai` is the exception (`true`) because it is not a consent but a feature preference on a contractual basis, and therefore does **not** appear in `initialSnapshot`. |
| `Config/AIProcessingPreference.swift` | Centralised read of the “AI processing” setting (key `privacy_ai`, default `ConsentDefaults.ai`). Consulted by **both** send sites — health scan and assistant (#549). Off: the scan falls back to local colorimetry, the assistant becomes unavailable. |
| `Services/RemoteConfigService.swift` | Loads `GET /config` at launch (#236), caches it for offline use, and exposes it both as an `ObservableObject` (UI) **and** as a synchronous singleton (model layers). Every accessor has a hardcoded fallback: the app stays functional when the backend is unreachable. |
| `Thumbnail/PlantThumbnailCache.swift` | Plant thumbnails, **consumer side only**: a versioned disk cache (`version = "v22"`) and a staleness detector that rejects thumbnails from an earlier design. The version is shared by the local cache **and** the public URL: bumping it invalidates both the on-device files and Cloudflare's cached response. The app no longer renders thumbnails — the generator and its renderer have been removed (#696). |
| `ARGarden/ArboreLog.swift` | Categorized `os_log` wrapper (`plants`, `network`, `AR`). Used by all modules. |
| `ARGarden/Quality/` | Adaptive AR module. `ARQuality` decides `environmentTexturing` at startup based on `DeviceCapabilities` (physical RAM) + `ProcessInfo.thermalState`. `ARQualityObserver` (singleton) listens to the thermal state throughout the app's lifetime and republishes `.arboreThermalCritical`/`.arboreThermalRecovered`. `ThermalStateBanner` (SwiftUI) attaches as an overlay on AR views. `PlantLODPolicy` drives the adaptive 3D LOD (thermal/budget/distance) — see [`../3d-lod-architecture.md`](../3d-lod-architecture.md). Issue #80 + #82 closes. |
| `Observability/` | `SentryManager` — crash/error reporting, **GDPR opt-in** (off by default). Details in [`../operations/observability.md`](../operations/observability.md). |

## Key points

- **The three layers are clearly separated** by folder convention: presentation, domain, infrastructure. No MVVM framework is imposed; the discipline relies on PR review.
- **`GardenARPlacementView` is the only god object** in the codebase: **7,308 lines**, 7,876 including its two extensions (`wc -l`, 2026-11-13). This page claimed 4,700, the per-screen spec 3,300. A LOC figure is only quoted together with its measurement, otherwise it ages unnoticed. Its refactoring is tracked by issue #124.
- **`NetworkManager` is the single entry point** for HTTP calls. Every outgoing request goes through this singleton to guarantee credential injection and network retry.
- **`saveAuthDB.swift` is the only caller** to implement a business-level retry with exponential backoff and a Firebase Auth rollback. This logic is dedicated to signup (issue #137).
- **`DatabaseFireBaseStore/` is being deprecated** in favor of the Go backend for all business operations outside of authentication.
- **The 2D plan's markers are rasterised, and must stay that way.** The plan
  redraws everything on every touch event: each marker's position derives from a
  `@State offset` that dragging updates continuously. Every effect added to
  `PlantMapMarker` is therefore paid sixteen times per frame in a sixteen-plant
  garden. Symbols come from a cache bounded to ten entries (`PlantSymbolCache`),
  the halo is a gradient rather than a blur, and the marker is flattened by
  `drawingGroup()`. Adding a shadow or a blur here costs one offscreen render
  pass per marker per frame (#533).
- **`GardenLocalStore` is local-only**: no data is shared between devices, which motivates issue #114 (cross-install recovery). Since #394 the files stay on the device but are **partitioned per account**: `LocalDataOwnership` records the owner and filters on read. Nothing is deleted on logout — AR scenes exist only here, so a purge would destroy the only copy.

## Apple frameworks used

- **SwiftUI** for the entire UI layer (except SCNView/ARSCNView embedded via `UIViewRepresentable`).
- **ARKit** for AR tracking and `ARWorldMap` serialization.
- **SceneKit** for 3D rendering of plants — migration to RealityKit tracked by issue #83.
- **RealityKit** for admin thumbnail generation and pot measurement; the customer-facing catalog only consumes pre-generated PNGs.
- **RoomPlan** (LiDAR only) for structured room scanning. `RoomCaptureController` creates its `RoomCaptureView` (and so the ARKit and RoomPlan session) only on first use, never at launch, and starts the session only if `RoomCaptureSession.isSupported`.
- **FirebaseAuth** for user auth; **GoogleSignIn** for Google; **AuthenticationServices** for Sign in with Apple.

## Out of scope for this view

- The internal detail of `GardenARPlacementView` (gestures, raycasts, ARKit lifecycle) belongs to a per-screen spec (Phase 4).
- The state machine of `ManualReplacement/` (`RelocationPhase`) will be diagrammed in `state-machines/relocation-phase.md` (Phase 3).
- The fields and invariants of the backend-side models are documented in [`04-data-model.md`](04-data-model.md).

## Haptic feedback

All haptic feedback goes through `ArboreFeedback` (`ArboreUi/ArboreUi/Feedback/ArboreFeedback.swift`), following the scale in section 8 of UI Kit v0.18. A screen asks for a token (`ArboreFeedback.shared.play(.plantePosee)`), never for a specific vibration.

| Level | Tokens | iOS feedback |
|---|---|---|
| 0 · none | (none): toast, reticle hint, undo and redo, rotation | none |
| 1 · selection | `choix`, `suggestionCochee`, `planteSelectionnee` | selection |
| 1 · selection | `planteDeplacee`, `coinAjoute` | light impact |
| 1 · placement | `plantePosee` | medium impact |
| 2 · validation | `traceValide`, `exposition`, `enregistre`, `rappelActive` | success |
| 3 · refusal | `refus` (at most once per second), `echec` | warning, error |
| 4 · milestone | `jardinCree` (once per garden, on server confirmation) | Core Haptics pattern `jardinCree.ahap`, success fallback |

- `prepare()` is called at the start of frequent gestures: AR tap, drag, adding a corner.
- The "Vibrations" setting in Profile › Accessibility, on by default, turns off all of the app's feedback.
- No information is carried by vibration alone: a refused corner shows "Too close to another corner" under the reticle, and refusals are announced to VoiceOver.
- Room for sound is planned (`soundName`, an "ambient" audio session that is not activated); no sound exists yet.
- `scripts/check-feedback-central.py` fails CI if a screen creates a generator itself. The 5 sites of inactive code (auto-placement, `ARPage`) are marked and will be removed with their code.

### Plan with several plants (UI Kit v0.20 and v0.21)

`GardenPlanMap` (`Views/GardenPlanMap.swift`) draws the plan; its geometry lives in `GardenPlanLayout`, tested off device. Faulty data never crashes it: an outline point or a plant position without three finite coordinates is dropped (`GardenPlanLayout.groundPoint`), a zero, negative or NaN diameter counts as missing, and integer conversions go through `GardenPlanLayout.safeInt`.

- Framing fitted to the outline and the adult circles on opening, 12 pt margin; "Recenter" (`plan.recenter`, scope icon) returns to it, and only appears after a pinch or a drag (`GardenPlanLayout.isAdjusted`). No more + and - buttons.
- Outline in guide green with a white edge (`ARGuideStyle.guide` and `halo`), like the AR trace. 50 cm grid, scale bar in a round length. Planting zones are no longer drawn: they doubled the outline with a pale, offset line.
- Each plant as a circle of its adult diameter (`botanicalProfile.matureWidthCm`, upper value), its photo in the centre. Without an adult width but with the size category (`botanicalProfile.size`): estimated dashed circle, small 30 cm, medium 60 cm, large 120 cm (`GardenPlanLayout.estimatedDiameter`), and "Estimated adult size" in the short card. With nothing: 40 cm, dashed. The catalogue records of the placed plants are loaded by `Garden2DViewModel.loadCatalogPlants`.
- Labels: common name; a label that would overlap another label or another plant's circle is hidden; the tapped plant comes first (always shown), then the largest ones.
- Too close: two KNOWN adult circles overlapping by more than 10 cm; hatched area and a written card naming the plants and the distance to add, with "Adjust in AR". The card (`GardenPlanCrowdingCard`) sits below the plan, between it and the measurement tiles, and only when no plant is selected: inside the plan, it covered the plants (#999). A default or estimated circle never triggers the alert.
- Opaque short card on tap, with "Adult: Ø … · … tall" when the catalogue knows it; "See details" (`plan.sheet.details`) pushes `PlantDetailView`, the card opened from the catalogue.
- UI tests: `PlanJardinUITests` (full card, "Recenter" only after a pinch), on the mock garden.
- A single title, the garden's. The content margin (`Spacing.tabBarClearance`) keeps the last card above the iOS 26 tab bar.

As of 14/12/2026, no catalogue record has `matureWidthCm`: every circle is 40 cm and dashed, and the alert does not trigger.

## Enlarged text (Accessibility sizes)

Text follows the iOS text-size setting (`ArboreFont.scaled`,
`ArboreDesign.Typography`). At Accessibility sizes (AX1 to AX5), three helpers in
`ArboreUi/ArboreUi/DesignSystem/TexteAgrandi.swift` keep screens readable, and
are the only ones to use:

- `AccessibleHStack`: side by side at the usual setting, stacked and
  leading-aligned at Accessibility sizes. Built on `AnyLayout`, so views keep
  their state when the size changes. Do not rewrite the
  `VStackLayout`/`HStackLayout` switch by hand.
- `lineLimitHorsAccessibilite(n)`: `lineLimit(n)` at the usual setting, no
  limit at Accessibility sizes.
- `ColonneDefilante`: a screen that does not scroll at the usual setting, and
  scrolls as soon as enlarged text no longer fits (garden location, guest
  acceptance). Without it, iOS truncates texts to make them fit.

The calendar of the Care tab goes from seven to four columns at Accessibility
sizes, and each cell then carries its weekday.

Touch areas: `clipShape` clips the drawing, not the touch, and a transparent
background catches nothing. A button with an overflowing photo or no background
therefore declares its area with `contentShape`; the selected tab, day or card
carries `.isSelected`. `ZonesDeToucherUITests` checks it.

Four navigation elements cap their text size; the list and the reason for each
are in section 9 of the UI Kit (`docs/design-system/index.html`). Accessibility 3
captures are checked with `scripts/verify-display.sh` (see
[`../testing/ios.md`](../testing/ios.md)).
