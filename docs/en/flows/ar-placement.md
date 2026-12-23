# Flow — AR placement (creation and reopening)

This document describes the **complete flow for opening the AR view** that lets the user place plants in augmented reality. There are two main entry points: creating a brand-new garden (from the wizard) and reopening an existing garden (from the Home). The reference code is `ARGarden/GardenARPlacementView.swift`.

## Overview

| Mode | Entry point | Behavior |
|---|---|---|
| `.create` | Wizard exit → `ARViewContainerMeasure` (perimeter) **or** `LiDARScanWizardView` (LiDAR) | Starts a fresh ARKit session, the user places plants manually, final save via `Valider`. |
| `.reopen` | Tap on a garden card on the Home | Attempts to relocalize the saved `ARWorldMap`. On failure, manual replace (#111) takes over. |

The switch between these two modes is driven by the [`RelocationPhase`](../state-machines/relocation-phase.md) state machine, documented separately.

## Diagram

```mermaid
flowchart TB
    home([Tap on Home garden card])
    wizard([Wizard exit<br/>Place my plants in AR button])

    open["GardenARPlacementView.onAppear"]
    detect_mode{mode ?}

    create_flow["Mode .create<br/>fresh ARKit session<br/>boundary known from wizard"]
    place_create["User places plants<br/>via catalog picker + Floor/Wall/Ceiling modes"]

    reopen_flow["Mode .reopen<br/>loads arworldmap worldmap"]
    arkit_reloc["ARKit relocalizes the WorldMap"]
    reloc_result{relocalize OK ?}

    load_normal["loadGardenFromDisk<br/>plants restored via ARAnchor"]

    manual["RelocationPhase.scanning<br/>coaching overlay + button<br/>Replace manually"]
    user_choice{user choice}
    trace["RelocationPhase.tracingBoundary"]
    morph["RelocationPhase.morphingPreview"]
    adjust["RelocationPhase.adjusting"]

    save["captureCurrentState<br/>+ archivedData WorldMap<br/>+ PUT /gardens.plants"]
    dismiss([Back to Home])

    home --> open
    wizard --> open
    open --> detect_mode

    detect_mode -->|create| create_flow
    create_flow --> place_create
    place_create --> save

    detect_mode -->|reopen| reopen_flow
    reopen_flow --> arkit_reloc
    arkit_reloc --> reloc_result

    reloc_result -->|OK mapped| load_normal
    load_normal --> save

    reloc_result -->|KO limited| manual
    manual --> user_choice
    user_choice -->|tap Replace manually| trace
    user_choice -->|tap X| dismiss
    trace --> morph
    morph -->|confirm placement| adjust
    morph -->|cancel| trace
    adjust --> save

    save --> dismiss

    classDef startN fill:#08427B,stroke:#073B6F,color:#fff
    classDef state  fill:#1168BD,stroke:#0B4884,color:#fff
    classDef cond   fill:#2E7D32,stroke:#1B5E20,color:#fff
    classDef ar     fill:#6A1B9A,stroke:#4A148C,color:#fff
    classDef endN   fill:#999,stroke:#666,color:#fff
    class home,wizard startN
    class open,create_flow,reopen_flow,load_normal,save state
    class detect_mode,reloc_result,user_choice cond
    class place_create,manual,trace,morph,adjust ar
    class dismiss endN
```

## Mode `.create` — new session creation

Entry happens from the wizard exit (see [`garden-creation.md`](garden-creation.md)). The AR view already receives:

- `selectedPlants: [Plant]` — the set of plants chosen by the user.
- `boundaryPoints: [SIMD3<Float>]` — the ground polygon traced in non-LiDAR mode.
- `measurementWorldMapId: String?` — UUID populated if the scan was done in LiDAR (the WorldMap has already been saved by `LiDARScanWizardView` at the path `worldmap_{measurementWorldMapId}.arworldmap`).
- `mode: .create`.

**Behavior**:

1. `ARSession` started fresh (no relocalization to attempt).
2. The boundary is drawn on the ground as blue cylinders.
3. The user chooses **Floor**, **Wall**, or **Ceiling**, opens the **catalog picker** via the **+** button, then taps on a compatible surface to place a plant. They can then drag/scale/rotate it.
4. Every change (placing, moving, rotating, deleting, undo/redo) saves the garden with no action from the user: the current WorldMap is archived, the `scene_{id}.json` is written, and `PUT /gardens/:id` sends the plant state to the backend. The **Terminer** (Finish) button saves nothing more than one last state: it is the way out of the view. See "Automatic save".
5. Back to Home with success feedback.

At this stage, `RelocationPhase` stays at its initial value `.scanning`, but no manual-replace overlay appears — the machine is not relevant in `.create` mode.

### Placement Interface

The HUD keeps the camera as the primary surface: the top bar contains back, undo/redo, and validation with compact buttons, while the bottom dock fits on one row. In placement mode, the dock shows the **Floor/Wall/Ceiling** modes, the share photo/video capture, and plant add, then automatically folds back to the active mode to free up the camera. When a plant is selected, that same dock replaces placement actions with compact edit mode: plant name, exit edit mode, rotate, zoom +/−, and delete. The lux indicator is no longer shown; light level stays only as an internal signal for legacy auto-placement heuristics. The share button opens a dedicated Camera-inspired capture mode: hidden HUD, hidden placement reticle, central shutter, compact **Photo/Video** selector, recording counter for video, and last-capture thumbnail. The thumbnail opens a local AR gallery persisted for the garden; captures can be deleted, and tapping a capture then opens a separate edit/share page with retake, sharing, and an optional Arbore logo overlay.

The AR catalog opens in a two-height sheet (see "Touching a surface opens the plant choice") and receives the garden's `GardenWizardDTO`. **For this spot** is selected by default and uses sourced botanical profiles plus facts that are actually available: indoor/outdoor use, hardiness, direct sun, known safety, pot volume, drainage, watering, wind, humidity, and dimensions. Critical constraints run before ranking. The three verdicts are **Suitable**, **Probably compatible**, and **Not suitable**. An unaudited profile can never be labelled Suitable; it may remain in the default scope as probably compatible when at least one known criterion matches. **All plants** keeps the badges and asks for confirmation before placing a plant marked Not suitable. Physical **Floor/Wall/Ceiling** compatibility remains a separate hard filter.

Search is complemented by three shortcuts (**Flowering**, **Compact**, **Easy care**) and a preference page organized into five families: goal, plant type, colors and foliage, dimensions, then care. Each family opens a visual subpage whose options adapt to the space type and the Floor/Wall/Ceiling placement mode. Multiple choices within one family use OR; active families are combined with AND. The sticky action previews the result count before applying the preferences.

The page makes it clear that **Arbore adaptation** remains active: light, available climate, wind, drainage, watering, humidity, known safety, dimensions, and planting mode come from the garden and are not asked for again as preferences. Manual filters only express user intent. Tapping a card badge separately shows positive reasons, conflicts, and missing information.

To keep interaction responsive, every plant's textual and structured traits are indexed once outside SwiftUI's render path. The index stays in memory for fifteen minutes, garden-specific suitability is computed once when the catalog opens, and search and filters reuse the existing sort. Thumbnails check the disk cache first and then the remote render. A PNG without the current design signature is rejected: the catalog photo appears immediately as a preview while a corrected thumbnail is regenerated locally from the USDZ.

### Scene lighting

The AR scene no longer uses SceneKit's default lighting (`autoenablesDefaultLighting`), which attaches a light to the camera: lit head-on, a matte surface loses all relief, and the ceramic pot came out smooth and white. `ARSceneLighting` (`ARGarden/ARSceneLighting.swift`) instead adds a directional light coming from above and slightly from the side. The ambient light estimated by ARKit (`automaticallyUpdatesLighting`) and `environmentTexturing` are unchanged: only the key light is replaced.

The direction of that light is fixed in the world: it is what gives relief. Its intensity and temperature follow the room: on every frame, `ARSceneLighting.follow` moves them towards what ARKit estimates (`ARLightEstimate.ambientIntensity` and `ambientColorTemperature`), in small steps so the light does not flicker, and within bounds. A fixed light, too strong and too warm, made foliage look yellow and glossy.

The base values, the bounds, the direction and the follow step live in `ArboreDesign.ARLightingStyle` (`DesignSystem/ARLightingStyle.swift`) and nowhere else. It casts the plants' shadow, see "Ground shadow".

With the `SHOW_DEBUG_TOOLS` compilation flag (Debug builds only), a row in the profile's Debug Tools restores the old lighting, for comparison. Nothing is displayed in the AR view. Every five seconds the console receives the current lighting, the frames per second, the thermal state and the light's values (`AR.Session` category). None of this exists in a shipped build.

### Plants to place

The plants checked in the suggested garden reach AR as a "to place" queue above the dock (`PlantPlacementQueue`, `PlantPlacementQueueBar`, UI Kit v0.19).

- Each tap on a surface places the plant at the head, then moves to the next one. The hint under the reticle names it ("Touche pour planter : Hibiscus").
- "Skip" sends the head to the end of the queue; tapping a thumbnail moves it to the head.
- AR opens as soon as the first model is ready; the others download while placing, with a ring on their thumbnail. A plant still downloading cannot be at the head.
- Empty queue: it disappears, a toast says "Your N plants are placed", and the "+" as well as tapping a surface open the catalogue again.
- A deliberately selected placed plant, or a plant chosen from the catalogue, dims the queue without emptying it; releasing the plant, or tapping a thumbnail, resumes it. A plain placement never suspends it.
- The queue is saved with the garden (`PersistedARScene.pendingPlants`): when reopening, the plants not yet placed are still there.
- VoiceOver announces "To place, 4 of 7, hibiscus". The `plantePosee` token plays on each placement, nothing more.

Auto-placement stays off (`automaticSuggestionPlacementEnabled = false`).

### Ground shadow

Every placed plant casts a soft shadow on the ground, consistent with the key light. The real floor is a camera image, not geometry: it cannot receive a shadow. `PlantAssembler` therefore puts an invisible plane (`arbore_ombre`) under each plant, whose material only shows the shadow it receives (`lightingModel = .shadowOnly`), and the key light casts a deferred shadow (`ARSceneLighting.configureShadow`).

- The plane is added by `Assembly.place`: the placed plant, its high-definition replacement and its ghost have the same shadow. A hanging plant has none.
- Its size covers the plant's footprint plus its height laid down by the light, so the blurred edge is never cut.
- It writes its depth, otherwise the deferred shadow does not appear, and it is lifted by 2 mm to avoid flickering against the floor.
- It cannot be tapped: it extends well beyond the plant, and the AR view's hit tests exclude it (`PlantAssembler.hitTestOptions`).
- Opacity, blur, sample count, shadow map size, range and plane size live in `ArboreDesign.ARLightingStyle`.

Cost: one 1024-pixel shadow map and a single cascade for the whole scene. With `SHOW_DEBUG_TOOLS`, a row in the Debug Tools turns the shadow off for comparison, and the `AR.Session` log shows `ombre=oui` or `ombre=non` next to the frames per second and the thermal state.

### Multi-surface modes

The ARKit session now detects both horizontal and vertical planes (`planeDetection = [.horizontal, .vertical]`). The reticle chooses its raycast from the current placement mode:

| Mode | Accepted surfaces | Plant rule |
|---|---|---|
| **Floor** | `floor`, `shelf`, `table`, `windowsill`, `furniture`, or horizontal estimated fallback | All plants. Shelves/tables/windowsills stay in Floor mode. |
| **Wall** | `wall`, vertical existing-plane infinite, or vertical estimated fallback | `climbing`/`trailing` plants or catalog keyword matches (ivy, pothos, philodendron scandens, hoya, ceropegia, etc.). |
| **Ceiling** | `ceiling`, horizontal existing-plane infinite above the camera, or estimated fallback above the camera | Trailing/hanging plants only. |

The raycast tries `existingPlaneGeometry`, then `existingPlaneInfinite`, then `estimatedPlane`. This makes white walls/ceilings easier to target while keeping plant/surface compatibility checks before commit. Before creating the final `ARAnchor`, `PlacementReliabilityScorer` combines the hit source, tracking state, plane size, camera distance, and reticle stability over a few tenths of a second. Estimated surfaces must therefore stay stable briefly before commit; otherwise a short feedback message asks the user to sweep the surface. The catalog is filtered in Wall/Ceiling mode, and a short HUD message appears when the selected plant or aimed surface is incompatible.

Each placement also saves a `surfaceAnchor` relative to the surface: hit source, score, normal, plane center/extent, local offset, and world position. On reopen, if a current plane matches that saved surface, the plant is snapped back onto that plane before falling back to a Y-coordinate snap. If a plant was initially placed on an estimated hit and ARKit later detects a compatible real plane, the app automatically migrates the plant to that plane and updates the persisted metadata.

## Mode `.reopen` — reopening an existing garden

Entry happens from the Home, tapping on a garden card. The AR view receives:

- `existingGardenId: String` — the Mongo garden ID.
- `mode: .reopen`.

**Behavior**:

1. `onAppear` loads in parallel:
   - The WorldMap from disk (`GardenLocalStore.worldMapURL(for: id)`).
   - The scene JSON (plant positions) from disk.
2. `ARSession` is started with `initialWorldMap` set to the loaded WorldMap → ARKit enters **relocalization** mode.
3. The coaching overlay (`ScanningCoachingOverlay` component) is shown at the bottom of the screen as a compact Arbore-themed card, **non-blocking**: the user sees the camera, the expected gestures, and can move their phone.
4. ARKit launches a relocalization thread that runs as long as `frame.camera.trackingState != .normal`.

From here, two paths are possible.

### Nominal path: relocalization succeeds

`session(_:didUpdate:)` detects that the WorldMap has switched to the `.mapped` state:

1. `loadGardenFromDisk` is called. It restores:
   - Each plant via its `ARAnchor` read from the WorldMap (the anchors resume their exact position).
   - The USDZ models from `ModelCacheManager` (already cached on disk, no re-download).
2. The view switches to edit mode: the user can modify positions and add/remove plants via the picker.
3. On validation, the same save flow as `.create`.

This path is the fastest in UX (a few seconds for relocalization if the lighting is similar).

### Degraded path: relocalization fails

If after a few seconds the WorldMap stays in `.limited` (lighting change between sessions, modified environment — see issue #96), the coaching overlay remains displayed with the secondary **"Replace manually"** button accessible.

At that point, two options for the user:

| Action | Effect |
|---|---|
| Keep waiting / moving the phone | ARKit `relocalize` may still succeed if the lighting becomes compatible. If it never does, the machine stays at `.scanning`. |
| Tap **"Replace manually"** | `enterManualReplacement()` → the [`RelocationPhase`](../state-machines/relocation-phase.md) machine switches to `.tracingBoundary` and the manual flow takes over. |
| Tap back | Full dismiss, back to Home with no changes to the garden. |

Once manual replace is launched (`tracingBoundary` → `morphingPreview` → `adjusting`), the end of the flow rejoins the common save path.

## Automatic save

The garden no longer depends on a button. The first round of usability measurement showed three participants out of five leaving the view without touching the green checkmark, and losing their garden: work already done depended on an action nothing announced.

**When.** The coordinator calls `noteGardenChanged()` after every change made by the user: a plant whose model has just been attached to the scene, the end of a move, a rotation, a deletion, an undo or a redo. Nothing while a reopened garden is reloading, during relocalization, while retracing or during the manual replace preview: plants are in transit there, and saving would overwrite the garden with an intermediate state. Adjusting (`adjusting`), however, saves like placing does: the preview has been confirmed, and every moved plant is a choice. Its button is therefore called **Valider**, no longer "Valider et sauvegarder".

**Batching.** `GardenAutosaveScheduler` (`ARGarden/GardenAutosave.swift`) waits for 1.5 s of silence after the last change, lets only one save run at a time, and defers while a model is still loading (the capture would not see its plant). A burst of gestures therefore produces a single `PUT`.

**Network failure.** The local write always comes first, and it is what guarantees the garden: Garden > Care and the map read `scene_{id}.json`. A refused upload is retried after 5, 15 then 30 s while the view is open, then on the way out. If nothing got through, the garden id is recorded in `GardenPendingSync` and the plant list is sent again the next time Home loads, five attempts at most. A guest session is never retried: the server will refuse, and the "account required" alert only shows on **Terminer**.

**Garden without an id.** In the wizard, the garden is created when the perimeter is traced: its first save is already a `PUT`. For a garden opened without an id, `GardenRemoteIdentity` creates it on the first save, once. If the response to a creation is lost, the next attempt reads `GET /gardens` again and adopts the garden already created instead of creating a second one; if the list cannot be read, it creates nothing.

**Leaving.** **Terminer** forces one last save, then calls `onValidated`. The back arrow also writes the last pending change before closing: it no longer discards changes. A "Jardin enregistré automatiquement" toast (`Views/ArboreToast.swift`, the first toast in the app) fades in after each save, then fades out. The top bar follows the UI Kit: back, undo/redo and **Terminer** as 42 pt glass buttons, **Terminer** in brand green, each with its VoiceOver label.

## What a save contains

Whatever the origin of the flow (`create`, nominal `reopen`, `reopen` manual replace), every save calls `captureCurrentState`, which:

1. Iterates over the plant nodes and reads their 4×4 transform. For each plant:
   - If a drag/teleport override is present in `pendingDragTransform[uuid]`, it is used (issue #138 — guarantees that the user's last gesture is persisted even if `rebaseAnchorAtCurrentPosition` fails silently).
   - Otherwise, it reads the transform of the associated `ARAnchor`.
   - As a last resort, it reads `node.simdWorldTransform` directly.
2. Also persists `surfaceType`, `surfaceHeight`, `placementMode`, and `surfaceAnchor` so the placement intent (`floor`, `wall`, `ceiling`) and the relative relationship to the surface survive reopening.
3. Archives the current `ARWorldMap` via `NSKeyedArchiver` and writes it to disk (`worldmap_{id}.arworldmap`).
4. Serializes the scene JSON (positions, models, scales) and writes it to disk (`scene_{id}.json`).
5. Emits a `PUT /gardens/:id` with the updated positions (the `plants[]` field of the `gardens` document).

**Saved outline.** The outline, its area and its perimeter are saved with the plants, in `scene_{id}.json` and in the `PUT` measurements. They must be in the same frame as the plants, the current session's; `GardenSaveBoundary.resolve` (`ARGarden/ManualReplacement/GardenSaveBoundary.swift`) chooses, in one place for both the local file and the server:

- on creation, the outline that was just measured;
- after a validated manual replacement (`adjusting`, `completed`, then `scanning` if the user adds plants), the **new** traced outline if it has at least 3 points, its area and the sum of its sides on the ground;
- otherwise, the outline of the existing save: on a reopen relocalized by ARKit, the session has recovered the former frame.

Before this choice (#997), a manual replacement saved the plants in the new frame and read back the former outline: on the 2D plan, plants landed far from the outline. Gardens already replaced that way do not fix themselves; their replacement must be redone. `GardenReplacementPlanFrameTests` covers the case.

`pendingDragTransform` is only purged on **Terminer**, right before closing: an automatic save still needs it for the next one.

## Edge cases

| Situation | Behavior |
|---|---|
| **First launch, freshly installed app, garden created on an old device** | No `worldmap_{id}.arworldmap` file exists on the new device. Relocalization is impossible. → Issue #114: reconstruction from the backend, planned for Sprint 3+. |
| **Plant whose USDZ model is not downloaded** | `ModelCacheManager` downloads in the background. The plant appears as a placeholder (gray sphere), then is replaced by the real model when available. |
| **Camera permission denied** | iOS blocks the opening of `ARSession`. The view shows an error state with a button to open Settings. |
| **Device without LiDAR opening a garden created with LiDAR** | The LiDAR WorldMap contains highly densified planes. Relocalization is still possible but with degraded quality. No special support as of today. |
| **App backgrounded for 30+ seconds** | ARKit loses tracking. On return, `session(_:didUpdate:)` detects `.limited` and the coaching overlay may reappear if in `.reopen` mode. |

## Available gestures

| Gesture | Effect |
|---|---|
| Tap on a placed plant | Selects it: `handleTapToPlace` first tests the model under the finger (`ARTapSelectionRoute`, `ARGarden/ARTapSelection.swift`). Tapping another plant changes the selection; tapping elsewhere releases it without placing anything, but only when the selection is deliberate (tap on the plant or long press). A plant that has just been placed is **not** selected: a confirmation ring surrounds it for about a second (`ARGuideStyle.placementConfirmationDuration`), then fades, with no edit dock and no suspended "to place" queue. The next tap on a surface places the next plant: placing several plants in a row stays at one tap per plant. Only a deliberate selection opens the edit dock and dims the queue; tapping elsewhere releases it and the queue comes back. Undo stays the quick way to fix the last placement. Long press still selects. In `.adjusting`, selection stays reticle-based. The tap takes the plant under the finger, otherwise the one the reticle aims at. The pill under the reticle follows what is aimed at (cases of `ReticleHintState`, the single hint state): "Touche pour planter" on a free surface, "Touche pour modifier" on a plant, "Touche ailleurs pour la relâcher" when a plant is deliberately selected, "Touche le sol pour ajouter un coin" while retracing. One pill, no extra help bubble. |
| Tap on a compatible surface with a plant selected | Teleports the plant to the current mode's raycast position. |
| Long-press + drag | Moves the plant continuously. |
| Pinch | Scales (if allowed for the plant). |
| Two-finger rotate | Rotation around the Y axis. |
| Tap anywhere, a surface under the aiming circle, with **no** plant selected | Opens the plant picker; the chosen plant is placed where the circle was at the time of the tap. |

### Touching a surface opens the plant choice

In the first round of usability measurement, all five participants tapped the aiming circle and got nothing: the app asked for the plant first (**+** button) and the surface second, while they pointed at the spot before wondering what to put there. The order is therefore accepted both ways.

`handleTapToPlace` asks `SurfaceTapRouting.route` (`ARGarden/SurfaceTapRouting.swift`) for its decision:

- no surface under the circle: nothing new, the usual message shows;
- surface and a selected plant: places it, as before;
- surface, no plant, an already placed plant being manipulated: the tap releases it, as before;
- surface, no plant: the circle's hit and its reliability are kept (`TouchedSurfaceMemory`), and `onSurfaceTappedWithoutPlant` opens `PlantCatalogARView`.

Once the plant is chosen and its models are downloaded, the view posts `.gardenARPlaceAtTouchedSurface` and the coordinator places the plant on the kept hit, through the same `place(...)` function and with the same checks (plant/surface compatibility, reliability) as an ordinary tap. The kept surface is used once: the plant stays selected, and the following taps place under the circle. Closing the picker without choosing forgets the surface.

**Hint.** While a surface is ready under the circle and no plant is chosen, the pill under the circle says "Surface prête · touche pour planter", dark text on light glass. There is a single pill in the whole AR view (`ReticleHint`), driven by a single state (`ReticleHintState`, `ARGarden/ReticleHint.swift`) computed in a single place: a change that wants to say something else under the reticle adds its case to that state, it does not add its own pill. Two hints therefore cannot overlap. When the hint changes, the content of the pill changes at once, with no cross-fade: the old and the new text are never readable at the same time. Only the appearance and disappearance of the pill are faded.

**Two-height sheet (UI Kit version A).** The catalog stays a single component, `PlantCatalogARView`, presented as a `.sheet` with the `.medium` and `.large` heights and an always-visible grabber. After a tap on a surface it opens at half height on the **For this spot** tab: AR stays visible, the quick filters and the counter are hidden, and a line invites the user to pull the sheet up. Pulled up, it switches to **All** with every filter, unless the user already picked a tab themselves. The **+** button opens the same sheet directly at full height.

Placement happens under the aiming circle, not under the finger: placement itself has not changed. The circle's colour code, haptic feedback, the **+** button and the manipulation of a placed plant are unchanged.

## Out of scope for this flow

- The details of the `RelocationPhase` state machine (transitions, guards, cancel behavior) are documented in [`../state-machines/relocation-phase.md`](../state-machines/relocation-phase.md).
- The mathematical details of MVC morphing are in `ManualReplacement/MeanValueCoordinates.swift` (pure math, testable in isolation).
- The complete **per-screen spec** of `GardenARPlacementView` — the inventory of its internal widgets and overlays — is in [`../screens/garden-ar-placement.md`](../screens/garden-ar-placement.md).
- The backend spec for the save (`PUT /gardens/:id`) is in [`../architecture/03-components-backend.md`](../architecture/03-components-backend.md).

## Visual cues of the AR view

Styling taken from UI Kit v0.17 (`docs/design-system/index.html`, "Vue RA · repères" and the "RA · …" screens).

**A single source.** `ArboreDesign.ARGuideStyle` (`DesignSystem/ARGuideStyle.swift`) holds every visual value of AR: guide colour `#3D7749` and its white rim, diameter of the outline tube (1 cm) and of the corners (2.5 cm), dash pattern, colour of the previous outline, reticle, rings, state colours. No screen hard-codes any of them, and `scripts/check-ar-hardcoded-colors.py`, run by the iOS CI check before compiling, fails if it finds a hand-built colour in `ARGarden/` or in the creation tracing screen.

**A single outline.** `GardenOutlineRenderer` (`ARGarden/GardenOutlineRenderer.swift`) is the only component that draws a garden's outline. It takes points and a kind, current outline or previous outline, and returns SceneKit nodes; it knows no screen and has no value of its own. Garden creation (`ARViewContainerMeasure`) and the retracing of a reopened garden both call it and draw nothing themselves: their rendering is identical by construction, and `GardenOutlineRendererTests` checks it. The current outline is a solid line in the guide colour, white rim, a small dot at each corner; the previous outline is dotted, with no corners. There is no big sphere for the current point any more: the reticle is enough.

**One reticle, three states.** The circle no longer changes colour with the surface type. `ARReticleState.resolve` decides between searching, ready and impossible, and the single pill under the circle (`ReticleHint`, driven by `ReticleHintState`) says it in words:

| State | Hint (Floor mode) | When |
|---|---|---|
| Searching | "Balaye lentement le sol" | no surface, or a surface that is still unstable |
| Ready | "Touche pour planter" | reliable surface accepted by the mode |
| Impossible | "Surface trop inclinée" | a surface is there but refused |

In Wall and Ceiling modes, the hint names the surface being looked for. On a ready surface, the hint depends on the chosen plant: "Touche pour planter" if there is one, "Surface prête · touche pour planter" otherwise, since tapping then opens the plant choice. These cases are added to `ReticleHintState` in priority order; the visual batch has no pill of its own. Hints and panels use dark text on light glass (`arLightGlass`), readable in front of a white wall.

**Selection.** A selected plant is no longer recoloured: a ring, built once when the model is attached, appears at its foot. It is centred under the pot and barely wider than it (pot radius × 1.3), from `PlantFootprint`. When the pot is a separate node (trimmed plant, pot placed from `potBase`, often a few centimetres away from the model origin), the pot itself is measured. When the pot is part of the model, the centre comes from the slice touching the ground and the radius from the bottom slice, without drooping leaves. Neither the model origin nor the centre of its bounding box will do: leaning foliage shifts them away from the pot. While adjusting a reopened garden, selectable plants carry the same ring, faded. The dock becomes `ARSelectedPlantCard`: name stripped of the product's container code ("ABELIA EDWARD GOUCHER.C 5" becomes "Abelia Edward Goucher"), then "type · exposure" taken from two closed values of the record, the botanical kind and the exposure tolerances, translated by the app (never the catalogue prose, whose "type" field is a sentence; if one is missing the other shows alone), then ✕, rotate and bin, the only one in solid red.

**Reopening a garden.** Retracing is titled "Retrace ton jardin", with the instruction, the previous outline as a dotted line and the "points · m²" counter, pluralised through `Localizable.stringsdict`. Under the circle, the hint becomes "Touche le sol pour ajouter un coin": never a planting hint. As on the kit screen, the new outline is a solid brand-green line with a small dot at each corner; the previous one is a grey dotted line. Cancel and Erase are on light glass, Validate in brand green; the replacement preview follows the same rule.

**A single assembly.** `PlantAssembler` (`ARGarden/PlantAssembler.swift`) is the only way to assemble a plant and its pot: model, axis correction, pot of a trimmed plant placed on its base. The placed plant, its high-definition replacement and its ghost in the preview all go through it. Before, the ghost and the high-definition model each had their own loading, and both lost the pot.

**Replacement preview.** Each former plant shows as a ghost at its new spot: the plant assembled by `PlantAssembler`, pot included, on which `GhostRenderer.makeGhost` only adds transparency and the dotted ring. The ghost stays on the light model for the duration of the preview. While the model is not available (or if it never comes), a named marker stands in. The state is said in words (`ReplacedPlantStatus`, `ARGarden/ManualReplacement/ReplacedPlant.swift`): "À sa place", "À vérifier" when the distortion analysis raises a warning (at least 20% change to the three nearest corners), "Hors du nouveau tracé" when `GardenMorpher` had to bring the plant back onto the edge. Above each ghost, a small pill says its state; it keeps the same size on screen whatever the distance and never leaves the screen. A dotted ring marks its foot. Each state has its sign and colour, which only double the word: green ✓, dark gold !, red ↘. The panel title gives two disjoint counts, "X à leur place, Y à vérifier", which add up to the length of the list ("N plantes replacées, M à vérifier" read as two categories, #1000); with no plant to check, "N plantes replacées". It is pluralised, and lists the plants with their place and state; its title only carries a warning icon when a plant is outside the outline. That place (`GardenRelativeZone`) is relative to the user's viewpoint, "au fond à gauche", "au centre": it is not a compass direction, the compass is not used.

**End of replacement.** Validating the adjustment no longer closes the garden automatically: `ReplacementDoneSheet` announces "Ton jardin est replacé" with the plant count, and offers "Ajouter des plantes" (back to ordinary placement, dock and "+" included) or "Fermer le jardin".

**Catalog suitability badge.** The computation keeps its three levels and thresholds, but the middle level has two labels (`PlantSuitabilityLabel`): "Plutôt adaptée" when every fact is known and no reservation is raised, "À confirmer" as soon as a fact is missing or a reservation exists. Same icon and colour for both. The former "Probablement compatible" was truncated on the cards.

**VoiceOver.** The three placement modes have a label ("Mode de pose : Sol") and announce their selected state; selecting a plant is announced ("Abélia, sélectionnée"); decorative icons are hidden. The labels of the top bar (back, undo, redo) come with the change that rebuilds that bar.
