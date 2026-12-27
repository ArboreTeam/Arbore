# iOS Tests (front)

The iOS app's tests live in two targets: `ArboreUi/ArboreUiTests/` (unit + integration, XCTest) and `ArboreUi/ArboreUiUITests/` (XCUITest). They combine **deterministic pure tests** (3D reconstruction / morphing math, with no ARKit or network) and **integration tests** that hit the real backend and Firebase.

## Unit tests — AR pipeline / 3D reconstruction

These files only instantiate simple Swift types (`@testable import ArboreUi`, `XCTest`, `simd`): fast and deterministic.

| File | Covers |
|---|---|
| `ArboreUi/ArboreUiTests/MarchingCubesTests.swift` | `MarchingCubes.extractMesh(...)`: empty grid, all-positive/all-negative corners, one negative corner (3 vertices), SDF plane, `minWeight` filtering. |
| `ArboreUi/ArboreUiTests/ARTapSelectionTests.swift` | Tap selection in AR: tapping a plant selects it, tapping another changes the selection, tapping the selected plant changes nothing, tapping elsewhere after a deliberate selection deselects without placing, whereas after a placement (automatic selection) the next tap places the next plant. Hint under the reticle: the kit's four texts and their priorities. |
| `ArboreUi/ArboreUiTests/TSDFGridTests.swift` | Weighted-average SDF integration, truncation, outlier resistance, `maxWeight` cap, category voting, weighted carving, color, `snapshot()`/`clear()`, and **thread safety** (`test_concurrentIntegrate_isThreadSafe`). |
| `ArboreUi/ArboreUiTests/VoxelGridTests.swift` | Insert/lookup, voxel quantization, `snapshot()` independence, FIFO eviction + tombstones, noise filters (`minObservations`/`minNeighbors`), majority voting, thread safety. |
| `ArboreUi/ArboreUiTests/MeanValueCoordinatesTests.swift` | MVC coordinates for garden morphing: sums to 1, uniform weights at center, one-hot at a vertex, linear blend along an edge, numerical stability near a vertex, `signedArea`. |
| `ArboreUi/ArboreUiTests/ARReticleStateTests.swift` | AR cues: circle state (searching, ready, impossible) from the aimed surface, an unstable surface is not a refusal, one translated hint per state and placement mode, circle colour independent of the surface type. "Type · exposure" line of the selected plant card: never an assumed value. |
| `ArboreUi/ArboreUiTests/ReplacedPlantTests.swift` | Replacement preview: state of a replaced plant (in place, to check, outside the new outline), place relative to the viewpoint (nine zones, mirrored when seen from the other side), title counting every plant and pluralised. Suitability labels: the middle level gives "Plutôt adaptée" with no missing data or reservation, "À confirmer" otherwise, without changing the computed level. |
| `ArboreUi/ArboreUiTests/GardenOutlineRendererTests.swift` | Garden outline in AR, single source: the same points give the same nodes, materials and radii for creation and retracing; solid line with rim and one dot per corner, all the same size; previous outline dotted with no corners; values read from `ARGuideStyle`; redrawing replaces the previous outline. |
| `ArboreUi/ArboreUiTests/PlantAssemblerTests.swift` | Single assembly of a plant and its pot in AR: a placed trimmed plant carries the pot node, and so does its ghost, at the same place and size; the ghost only adds transparency and the ring; the pot stays after the switch to high definition; one pot model serves several plants. Ground shadow: an invisible plane that only shows the shadow, flat at the bottom of the pot, large enough for the longest shadow, identical for the ghost, absent under a hanging plant, never duplicated, not tappable. |
| `ArboreUi/ArboreUiTests/DistortionAnalyzerTests.swift` | `DistortionAnalyzer.score(...)` (identity, scale equivariance), `severity` thresholds (.ok/.moderate/.severe), `cardinalZone`. |
| `ArboreUi/ArboreUiTests/GardenMorpherTests.swift` | `GardenMorpher.morph(...)`: identity, scaling, translation, ground delta, inverted winding, out-of-polygon snap, fallback on vertex mismatch, perf (`measure {}`). |
| `ArboreUi/ArboreUiTests/SurfaceClassifierTests.swift` | Non-LiDAR heuristic classifier: wall, floor (±10 cm tolerance), ceiling, shelf vs table, windowsill. |
| `ArboreUi/ArboreUiTests/SceneUnderstandingControllerTests.swift` | `effectiveThrottleSeconds(for:)` (thermal scaling) and `shouldIntegrateForMotion(...)` (motion gating). |
| `ArboreUi/ArboreUiTests/SurfaceTapRoutingTests.swift` | Tapping in AR: a surface under the circle with no plant selected opens the picker; with no surface nothing new; with a plant selected the tap places as before; while a placed plant is being manipulated it releases it. The kept surface is used once, a new tap replaces it, closing the picker forgets it. |
| `ArboreUi/ArboreUiTests/ReticleHintTests.swift` | Hint under the reticle, single source: one state, hence one text whatever the combination; the priority order of the cases; the hint hides when another interface takes the screen. |
| `ArboreUi/ArboreUiTests/DepthCalibrationTests.swift` | `DepthCalibration.fitAffine(...)` (LS affine recovery, metric round-trip, outlier robustness) and the RANSAC variant `fitAffineRANSAC(...)`. |
| `ArboreUi/ArboreUiTests/PerimeterTracingTests.swift` | Garden perimeter tracing: four points placed in diagonal order still become a valid boundary (automatic reordering), a point too close to an existing one is rejected, `undo` removes the most recently **placed** point rather than the last one in the computed order. |
| `ArboreUi/ArboreUiTests/PlacementReliabilityTests.swift` | Placement reliability: existing geometry is placeable with no stability delay, an estimated plane needs a short stabilisation before commit, limited tracking or an incompatible surface blocks placement. |
| `ArboreUi/ArboreUiTests/GardenAutosaveTests.swift` | Automatic garden save, without AR: a burst of changes produces one save, a change arriving during a save triggers another, a scene that is not ready defers then forces, a network failure is retried but a guest session is not, "Terminer" saves without waiting. Single creation of a garden with no id: a creation whose response is lost does not produce a duplicate. Resend after an outage (`GardenPendingSync`): sent then forgotten, dropped after five failures. |
| `ArboreUi/ArboreUiTests/PlantPlacementCompatibilityTests.swift` | A plant's placement modes: only floor/wall/ceiling exist, trailing plants named in the catalogue allow ceiling, climbing and trailing plants allow wall, an ordinary floor plant allows neither — and structured flags alone are enough to unlock the special modes. |

## Network, cache & privacy tests (unit + integration)

Live integration classes are disabled by default. They require
`ARBORE_RUN_LIVE_INTEGRATION_TESTS=1`, a signed test host (Keychain access),
Firebase, and the test backend. Without the flag, the tests emit an explicit
`XCTSkip` instead of creating accounts against production during a local run.

| File | Covers |
|---|---|
| `ArboreUi/ArboreUiTests/NetworkManagerTests.swift` | **Unit**: singleton, `AppConfig.baseURL`/`apiKey` validity, `HTTPMethod`, `NetworkError` cases, Codable decoding (`UserResponse`, `BackendConsent`, `User`…). **Integration**: creates a test Firebase user, `POST /users`, then `/health`, `/plants`, `/users/:uid`, `/consents`, self-authz deletion. |
| `ArboreUi/ArboreUiTests/RGPDEndpointsIntegrationTests.swift` | GDPR: `GET /users/export` (200 + structure), export without Authorization → 401, cascading `DELETE /users` (gardens/consents counters), delete without auth → 401. |
| `ArboreUi/ArboreUiTests/ModelCacheManagerTests.swift` | **Unit**: `ModelCacheError`, cache directory, `getCacheSize()`/`clearCache()`, `getModelURL(for:"")` → `.invalidModelURL`. **Integration**: download + cache of a USDZ, 2nd call via cache, non-existent model → 404, unauthenticated download rejected. |
| `ArboreUi/ArboreUiTests/PrivacySettingsViewTests.swift` | Local recording of consent changes (`consent_<type>_lastChanged`, history), `BackendConsent` decoding, presence of `AppConfig.privacyPolicyVersion`. Integration: push/pull consent sync, old insecure routes → 404, `/plants` requires the Firebase token. |
| `ArboreUi/ArboreUiTests/FirebaseConfigDiagnosticTests.swift` | CI diagnostics: `AppConfig` secrets loaded (no placeholder), `FirebaseApp.configure()`, Firebase connectivity (creation/deletion of a diagnostic user), backend `/health` connectivity. |
| `ArboreUi/ArboreUiTests/AIProcessingPreferenceTests.swift` | The “AI processing” setting (#549): with no stored value the project default applies, an explicit value is honoured, the key is the one used by the Privacy screen, and — the central point — **the setting is not recorded in the consent registry** (it is a feature preference, not GDPR consent) whereas real consents still are. |
| `ArboreUi/ArboreUiTests/PlantHealthScannerTests.swift` | Pure health-scan logic: non-empty error descriptions and distinct icons per case, `llmError` carrying its message, the brightness validator (dark image rejected / bright image accepted), colorimetry (green = healthy, brown ≠ green), and `/diagnose` contract decoding (normalised shape, optional fields tolerated, **a disease with no name fails decoding**). |
| `ArboreUi/ArboreUiTests/LocalDataOwnershipTests.swift` | Local data ownership: an unknown identifier has no owner, `forget` is idempotent, nothing is visible without a session, a claim without a session writes nothing, logout clears consent state **and nothing else** — scene files stay on disk. |
| `ArboreUi/ArboreUiTests/SentryAnonymisationTests.swift` | Sentry anonymisation: without consent no identifier survives, the IP address is **replaced rather than erased** (constant across two events), the install identifier is stripped, the binary UUID is kept; even with consent neither email nor name leaves; network breadcrumbs only pass with consent; the SDK stays off during tests. |
| `ArboreUi/ArboreUiTests/GuestAccessTests.swift` | Guest flow: `accountRequired` / `emailNotVerified` recognised, a banned account is not mistaken for a guest, malformed bodies fall back cleanly **without leaking internals**, wire codes match the backend contract, and guest strings are translated. |
| `ArboreUi/ArboreUiTests/LinkedProfileCompletionTests.swift` | Linked, unverified email account (F17): no backend call before verification, then profile, Firebase name and consents in that order, profile kept pending if the backend fails; on relaunch, gate re-armed only for an unverified linked email with a pending profile (`EmailVerificationResumeTests`). |
| `ArboreUi/ArboreUiTests/GuestLinkingTests.swift` | Guest to account linking (F17), without Firebase: anonymous session → link, otherwise normal path; `credentialAlreadyInUse` / `emailAlreadyInUse` → conflict without merge; token refreshed after the link and before the backend profile; no local purge (claims, consents, scenes); strings present in all four languages. UI: `LiaisonInviteUITests` (guest subtitle, guest profile → sign-up, via `-mockInvite`). |
| `ArboreUi/ArboreUiTests/AccountIdentityTests.swift` | Displayed account identity (F17), without Firebase: refreshed on link and after the name is saved, no publication without a change, provider name first, `displayName` written only when missing, first/last name split. |
| `ArboreUi/ArboreUiTests/DisplayNameRepairTests.swift` | Accounts signed up by email before 1.1.1 (3), without Firebase or network: backend name copied into Firebase only when missing, never over an existing name nor for a guest session, nothing without a backend name or on error; sign-up name (`signUpFullName`). |
| `ArboreUi/ArboreUiTests/PlantThumbnailDecodingTests.swift` | Thumbnail cache (`PlantThumbnailCache`): a prepared image exposes its pixels without waiting for rendering, downscaling to the card's needs without upscaling a small thumbnail, invalid bytes return `nil` rather than crashing, a second read returns the same instance, and a rewrite replaces the in-memory image. |
| `ArboreUi/ArboreUiTests/PlantClosedTraitsTests.swift` | Closed-value traits (#792). The test that decides everything: **a record whose prose and name contradict its stored values yields the same result** as a bare one — two snapshots built, one clean, the other stuffed with the keywords of all seven former inference functions, must be identical. Plus the floor of a tri-state (`unknown`, never `no`) and the three care criteria with no closed source, which return `nil`: the test documents the gap rather than letting it surprise. *Replaces `PlantCatalogTraitsCacheTests`, deleted along with the memoisation it measured — its performance test clocked "~15 ms per plant" of prose scanning, a cost that no longer exists.* |
| `ArboreUi/ArboreUiTests/GardenPlanLayoutTests.swift` | Garden plan with several plants (UI Kit v0.20): framing fitted to the outline with a 12 pt margin, even far from the origin, adult circles included; 40 cm dashed without a known diameter; plants too close beyond 10 cm of overlap, only between known diameters, spacing rounded up to 10 cm; labels hidden when they overlap; scale bar in a round length; faulty data: empty garden, single-point garden, plant without a width, zero, negative or NaN diameters, incomplete, NaN or infinite positions, integer conversions of NaN and infinity. |

## Catalogue, botanical data & localisation tests

These files protect the catalogue's **data contract**: what is displayed, what is
filtered, and what is translated. Their common rule is that **missing** data must
never be guessed — neither turned into a default value, nor allowed to make a
plant disappear.

| File | Covers |
|---|---|
| `ArboreUi/ArboreUiTests/PlantCatalogContextTests.swift` | Plant recommendation from garden context: a shaded garden recommends a shade-tolerant plant, **a toxic plant is never recommended** when pet safety was requested, unknown data stays flagged for review, preferences are OR within a group and AND between groups, a temperature conflict is a hard exclusion before ranking, a coastal garden rewards salt tolerance, a pot requirement can exclude a balcony plant. |
| `ArboreUi/ArboreUiTests/PlantCareDifficultyTests.swift` | Care difficulty and toxicity: missing data yields **“unknown”** rather than a default level, an explicit difficulty takes precedence over flags, the three levels are recognised in all four languages, “demanding” is tested before “easy”, the fallback never produces “intermediate”, unknown toxicity is excluded from a safety filter, and the botanical profile takes precedence over flags. |
| `ArboreUi/ArboreUiTests/PlantTranslationDecodingTests.swift` | Translation decoding: an incomplete language **does not make the plant disappear**, the English fallback stays available after a rejection, a translation with empty text is kept for its structured data, rich sections survive per-language decoding, a malformed block does not take the entry down with it. |
| `ArboreUi/ArboreUiTests/PlantDisplayNameTests.swift` | Displayed plant names: the product's container code is removed and an all-caps name gets proper-noun casing, an already clean name is left alone, cleaning is stable, and search finds the displayed name as well as the catalogue one. |
| `ArboreUi/ArboreUiTests/LocalizationCoverageTests.swift` | Localisation guardrail (#578): every critical key — including `AI_DISCLAIMER` and `AI_DISCLAIMER_SCAN` — is defined in all **four** languages (fr/en/es/de), and translations are not plain copies of the French. |
| `ArboreUi/ArboreUiTests/PlantThumbnailRenderingTests.swift` | Thumbnail rendering: the remote URL carries the design version to bypass the CDN cache, framing moves the camera back for a wide plant and accounts for depth when pitched, and the legacy detector rejects a thumbnail without the current design marker. |
| `ArboreUi/ArboreUiTests/GardenLocationDTOTests.swift` | Garden location DTO: the device position is **rounded before encoding**, a manually entered city carries no coordinates, site-profile round-trip (metadata and zones), an instant light reading is never turned into a daily sunlight estimate, and a remote manual profile stays authoritative during repair. |
| `ArboreUi/ArboreUiTests/ArboreNotificationPlannerTests.swift` | Reminder planning: identifier formats, the date is not shifted without a signal, hot + dry pulls it two days earlier, outdoor rain pushes it one day later, and the reminders (watering, care, project completion) carry the right identifier, category and fallback body. |
| `ArboreUi/ArboreUiTests/ARSceneLightingTests.swift` | AR scene lighting: the directional light replaces the camera one, its fixed direction comes from `ARLightingStyle`, it comes from above and from one side, with a soft shadow set by the style, which can be turned off without touching the light; its intensity and temperature follow the room estimate, proportionally, within their bounds and in small steps; base values without an estimate; applying it several times does not duplicate it; switching to the old lighting and back. |
| `ArboreUi/ArboreUiTests/ArboreFeedbackTests.swift` | Haptic feedback, central `ArboreFeedback` (UI Kit v0.18, section 8): each token maps to its scale feedback; minimum intervals (50 ms for a choice, 1 s for a refusal); garden created plays once per garden; with the "Vibrations" setting off, nothing is played or prepared; the `jardinCree.ahap` pattern ships in the app. |
| `scripts/check-feedback-central.py` | CI check (`ios_ui` job): no haptic generator, `.sensoryFeedback`, Core Haptics engine or system sound outside `ArboreFeedback`, except the 5 lines of inactive code, marked and capped. |
| `ArboreUi/ArboreUiTests/AISuggestionLoadingTests.swift` | Suggested garden loading: the displayed step moves forward with time, stays on the last one if the computation lasts, never leaves the list; every step is translated. With `GardenSuggestionCategoryTests`, no suggested plant is checked by default. |
| `ArboreUi/ArboreUiTests/PlantPlacementQueueTests.swift` | "To place" queue: head = first ready plant, a downloading plant never at the head, placement moving the counter, "Skip", thumbnail to the head, suspension without emptying, end of queue, queue saved with the garden and read back, older garden without a queue; hint naming the head plant. |
| `ArboreUi/ArboreUiTests/ContrastesCouleursTests.swift` | WCAG contrast of the colour tokens, computed in both themes (UI Kit §9 v0.23, A24 and A31): field placeholder text on a card and on the background, Care chips on their 12 % tint, compatibility scores, out-of-month days, white on the destructive button (at least 4.5); outline of the unchecked choice circle (at least 3). |
| `ArboreUi/ArboreUiTests/MargeBoutonFlottantTests.swift` | On the Care tab, the list's bottom margin leaves room for the floating button (its margin, its 56 pt, a spacing), never less than the tab bar's. |
| `ArboreUi/ArboreUiTests/PlanTailleDuTexteTests.swift` | Garden plan (A29): plant names and the scale bar keep 10 pt by default, grow with the text and stop at `xxxLarge`; numbers and legend only at Accessibility sizes (from AX1), numbers in the plan's reading order. |
| `ArboreUi/ArboreUiUITests/PlanTailleDuTexteUITests.swift` | On the mock garden's plan, at AX5, the "plants too close" alert stays below the plan, enlarged, with "Adjust in AR"; the legend below the plan gives each plant's number and name; at the default text size, no legend. |
| `ArboreUi/ArboreUiTests/IconesDansUnCadreTests.swift` | SF Symbols in a fixed frame (A35, UI Kit §9 v0.25): at AX5, each fixed site (symbol, size, weight, frame) fits in its frame; without the ceiling, all of them overflowed; at the default text size, the size does not change; a narrow symbol grows more than a wide one. |
| `ArboreUi/ArboreUiUITests/PlanFicheCourteUITests.swift` | Plan short sheet (A36): for each mock-garden plant, in French, English, German and Spanish, the adult-size line is as tall as it needs to be to fit whole in its width (a truncated line keeps the height of a single one). |
| `scripts/test_verify_display_noms.py` | `scripts/verify-display` checks on the plan screen: a name missing from the legend at Accessibility sizes, a name hidden on the plan that does not show on tap at the default text size; truncated text in the open short sheet, description excepted. |
| `ArboreUi/ArboreUiTests/LibellesAccessibiliteTests.swift` | Composed VoiceOver labels: day and month in the 4 languages ("21 décembre", "December 21", "21. Dezember", "21 de diciembre"), consent checkbox naming both documents, compatibility value ("72 %, Bonne compatibilité"). |

## UI tests (XCUITest)

| File | Covers |
|---|---|
| `ArboreUi/ArboreUiUITests/ArboreUiUITests.swift` | Startup smoke (#66), **state-agnostic**: the app launches and reaches an interactive state (foreground, at least one tappable control, login screen or Home tab), plus `test_launchPerformance`; screenshot in `tearDown`. |
| `ArboreUi/ArboreUiUITests/ArboreUiUITestsLaunchTests.swift` | Xcode-generated launch test (`testLaunch()` + "Launch Screen" screenshot). |
| `ArboreUi/ArboreUiUITests/VerificationAffichageUITests.swift` | Screen capture for `scripts/verify-display.sh`: photographs every screen of the mock garden and records its accessibility tree. **Skipped** without `ARBORE_VERIFY_DISPLAY=1`, so the `ios_ui` job never runs it. |
| `ArboreUi/ArboreUiUITests/PanneauPlanteUITests.swift` | Quick check of the plan's plant panel: taps a plant in the mock garden, photographs the panel, checks that it shows no unknown health status and that the zoom buttons stay reachable. **Skipped** without `ARBORE_VERIFY_DISPLAY=1`, so the `ios_ui` job never runs it. |
| `ArboreUi/ArboreUiUITests/PlanJardinUITests.swift` | Garden plan on the mock garden: the short card's "See details" opens the full plant card, and "Recenter" only appears after a pinch, stays inside the plan, then disappears. No environment variable needed. |
| `ArboreUi/ArboreUiUITests/ZonesDeToucherUITests.swift` | Touch areas on the mock garden: the edge of a style card selects that card and not its neighbour, the Plan and Care tabs and the calendar days react outside their text and announce which one is selected. No environment variable needed. |
| `ArboreUi/ArboreUiUITests/QuestionnaireEtapesUITests.swift` | Repeated taps in the creation questionnaire, on the mock garden: "Continue" and "Back" change one step only, and the scan cannot be skipped. No environment variable needed. |
| `ArboreUi/ArboreUiUITests/AuditAccessibiliteUITests.swift` | Xcode's automatic accessibility audit (`performAccessibilityAudit(for: .all)`) on the mock garden screens: records each alert with its element, a screenshot and the accessibility tree, page by page. It records, it does not judge: never fails because of an alert. **Skipped** without `ARBORE_AUDIT_A11Y=1`, so never run by the `ios_ui` job; run by hand (see [Automatic accessibility audit](#automatic-accessibility-audit)). |
| `ArboreUi/ArboreUiUITests/RappelArrosageUITests.swift` | Watering reminders on the mock garden: interval taken from `wateringIntervalDays` (2 to 4 days gives 2, 7 to 14 gives weekly), in Spanish and German, 7 days without data, user setting reused, user's choice kept when the plant card arrives later (`-mockDelaiFiche`). One screenshot per step. No environment variable needed. |
| `ArboreUi/ArboreUiUITests/DatesRappelUITests.swift` | Reminder form dates in the 4 languages: "Start on" ("14 déc. 2026", "14 dic 2026", "14.12.2026", "14 Dec 2026"), open calendar, language chosen in the app taking precedence, 24-hour wheel outside English. One screenshot per language. With `AppLocaleTests` (the "system" setting gives the device locale). |
| `ArboreUi/ArboreUiUITests/LibellesAccessibiliteUITests.swift` | What VoiceOver reads, on the mock garden: no icon read by its symbol name (A25), "Scanner la pièce en 3D" disabled without LiDAR (A26), consent checkbox naming both documents and calendar day announced with its month (A27), suggested garden compatibility read in one go (A30), Care floating button named "Créer une routine" and at least 44 pt. Headings (A23) are checked with idb: XCUITest does not expose that trait. No environment variable needed. |
| `ArboreUi/ArboreUiUITests/ZonesDeToucher44UITests.swift` | Touch targets of at least 44 × 44 pt (UI Kit §9, A32) on login, sign-up, guest acceptance, plant detail, catalogue, suggested garden and the "to place" queue; a tap below the "Mot de passe oublié ?" text opens the reset sheet; the password eye grows at AX5 and is named "Afficher le mot de passe" then "Masquer le mot de passe" (A28). A37: the small round buttons (plan short sheet, chat, Care calendar, profile photo, garden list, settings, forgot password) react on 44 pt, carry their VoiceOver name and their area overlaps no other; a tap outside the drawn circle closes the plan sheet; at AX5, the profile initials keep at least 8 pt from the edge of their circle. Mock screens `chat` and `chat-photo`. |

> `ArboreUi/ArboreUiTests/ArboreUiTests.swift` is a placeholder using the new `Testing` framework; the substantive tests use XCTest. The `ArboreARkit` project also has test targets (placeholders) built in CI with `continue-on-error`.

## Automatic display verification

`scripts/verify-display.sh` builds the app in Debug, opens it in the simulator on
a **mock garden**, photographs every screen reachable without a camera, compares
it with the UI Kit and flags display defects. It writes a standalone HTML report
(kit, app, app at Accessibility 3, light and dark) and a JSON summary.

```sh
scripts/verify-display.sh                       # everything, report in ~/Desktop/Arbore-refonte/verification
scripts/verify-display.sh --ecrans fiche,profil --variantes clair-defaut
scripts/verify-display.sh --udid <UDID> --derived-data <folder> --out <folder> --kit-zip <zip>
```

It returns `0` with no alert, `1` when there are some, `2` when the script itself
fails. A full pass (22 screens, 4 variants, 314 captures) takes about 33 minutes,
build included.

### The mock garden: `-mockGarden`

The `ArboreUi` scheme in Debug talks to the **production** API. Looking at a
screen by launching the app therefore reads real data, and sometimes writes it.
The mock garden removes that risk:

- `-mockGarden` opens the app straight on the home screen, "signed in", with the
  garden "Mon balcon" (terrace, 1.64 m², 5.90 m, facing east), four plants with
  complete sheets and upcoming care tasks;
- **nothing leaves the device**: a `URLProtocol` installed on every session of
  the process serves API responses from local data and refuses everything else
  (Firebase, downloads); Sentry stays off;
- **nothing is persisted**: seeded settings live in the volatile launch-argument
  domain, and the two files placed in `Documents` are removed on the first
  ordinary launch;
- `-mockScreen <name>` opens a screen at its real place in the app (`accueil`,
  `catalogue`, `fiche`, `sante`, `guide-lumiere`, `guide-eau`, `guide-sol`,
  `guide-securite`, `guide-cycle`, `guide-entretien`, `profil`, `jardin-plan`,
  `jardin-soins`, `questionnaire-<step>`, `questionnaire-lieu`, `celebration`);
- three options serve the accessibility audit: `-mockSansReperage` keeps the
  design icons hidden from accessibility, as in the real app (without it, they
  carry `arbore-icon:<name>` for this script); `-mockDeconnecte` opens the
  sign-in screen; `-mockSansJardin` gives an account with no garden.

The code lives in `ArboreUi/ArboreUi/MockGarden/`, entirely under `#if DEBUG`,
as is each of its hooks. The script checks this before building
(`scripts/verify-display/garde_release.py`): any reference to `MockGarden`
outside an `#if DEBUG` block makes it fail. The `Dev` configuration, which does
not define `DEBUG`, does not ship the mock garden either.

The absence of traffic is proven in two independent ways, both recorded in the
report: the interception log (every request seen, served or refused), and the
sockets of the process sampled by `lsof` four times a second during the whole
capture.

### What is flagged, and how

Capture is done by `VerificationAffichageUITests` (XCUITest), which records for
each screen the image and the accessibility tree: type, label and frame of every
element. The analysis cross-checks the two.

| Flag | Method | Limits |
|---|---|---|
| Truncated text | The text is **read from the image** (Vision). A line ending with "…" while the accessibility label has none is a truncation. | Misses text clipped without an ellipsis. An intended truncation goes into `scripts/verify-display/exceptions.json`. |
| Overlapping texts | Two "text" elements whose frames overlap by at least 30% of the smaller one. | Misses text covered by an image, and texts merged into a combined element. |
| Under the tab bar | At the bottom of the scroll, any text, button or image crossing the tab bar frame; on any capture, a non-scrolling element crossing it. | Assumes the bottom was reached (at most 14 captures per screen). |
| Empty image | Luminance standard deviation under 1.5 inside the image frame. | A non-uniform placeholder passes. |
| SF Symbol at a CSV location | For each row of `docs/design-system/presets/DA-icones-v2/liste-icones.csv`, the label is searched on screen, then the nearest image. Under `-mockGarden`, an art-direction icon carries the identifier `arbore-icon:<name>`; any other image there is an SF Symbol. | A reworded label, or one merged into a combined element, comes out "not verifiable", never "compliant". |
| Overflowing icon | Icon frame outside its container, frame crossing a neighbouring text, drawing touching the edge over more than 30% of a side, or drawing present just beyond the frame. | The accessibility tree does not describe badges: a badge smaller than the icon frame is only seen if the background changes at the edge. |
| Missing dark variant | The colours of the drawing, background excluded, are compared between the light and the dark capture. Mean difference under 6 out of 255: same image. | A dark variant almost identical to the light one is flagged wrongly. |
| Truncated text in the plan short sheet | On the `jardin-plan-toucher` captures, only the "truncated text" detection runs, limited to lines read inside the open sheet (`plan.sheet`). The description (`plan.sheet.description`), cut at two lines on purpose, is not looked at. The other detectors do not run on these captures: the accessibility tree there keeps the elements the sheet covers. | As for "Truncated text": it needs an ellipsis read in the image. |
| Unreadable plant name (plan screen) | Names come from the mock garden's manifest (`plantes`), never from a copied list. They are searched in the **text read from the image**, not in the accessibility tree. At Accessibility sizes (`ax3` variants): every name must be read in the legend below the plan (`plan.legend`); a missing name, or no legend at all, is an alert. At the default text size: the UI Kit (v0.20, v0.21) hides a label that gets in another's way, on purpose; a name missing from the plan (`plan.map`) must then be read when the plant is tapped. To that end, the capture relaunches the app and taps each plant in turn (`jardin-plan-toucher` screen in the report); a name that does not show on tap is an alert. | A name wrapped over two lines is joined back in reading order; a name misread by Vision (a confused letter) is flagged wrongly. The legend must fit within the screen's 14 captures. |

Only **alerts** make the script fail. "To check" items are hints too fragile to
block on: for instance an ellipsis read in the image that no accessibility label
confirms. An element scrolling under a fixed header or action bar is treated as
covered, hence ignored.

The report also contains the list of **SF Symbols remaining outside AR** (screen,
location, symbol, meaning), produced by `scripts/verify-display/symboles_sf.py`
from the sources and written as Markdown next to the report.

### Dependencies

None enters the repository. Playwright (kit capture) is taken from the `npx`
cache when present, otherwise installed in `~/Library/Caches/arbore-verify-display`.
The image measurement tool is a Swift file compiled on the fly. The kit archive is
passed with `--kit-zip` or `ARBORE_KIT_ZIP` and unpacked into
`/tmp/arbore-kit/<version>`.

## Automatic accessibility audit

`AuditAccessibiliteUITests` runs Xcode's audit, all types, on the mock garden
screens, and writes for each page a JSON file (alerts, target element,
accessibility tree) and a screenshot. Sorting real defects from false positives
is done afterwards, by hand. It does not run in CI: without
`ARBORE_AUDIT_A11Y=1`, it throws `XCTSkip`.

Screen names are the `-mockScreen` ones, plus `connexion`, `inscription`,
`acceptation-invite`, `accueil-sans-jardin` and `mesure-ra` (the AR tracing
view, in simulated mode). Set the text size on the simulator before launching.

```sh
cd ArboreUi
xcrun simctl ui <UDID> content_size large      # or accessibility-extra-extra-extra-large
TEST_RUNNER_ARBORE_AUDIT_A11Y=1 \
TEST_RUNNER_ARBORE_AUDIT_OUT="$PWD/build/audit" \
TEST_RUNNER_ARBORE_AUDIT_VARIANTE=defaut \
TEST_RUNNER_ARBORE_AUDIT_ECRANS=connexion,accueil,fiche \
xcodebuild test -workspace ArboreUi.xcworkspace -scheme ArboreUi \
  -destination "platform=iOS Simulator,id=<UDID>" -parallel-testing-enabled NO \
  -only-testing:ArboreUiUITests/AuditAccessibiliteUITests
```

Records go to `<ARBORE_AUDIT_OUT>/<variant>/<screen>__pNN.json|png`.
Limits: Apple's audit gives no severity, does not replace listening with
VoiceOver on an iPhone, and the Care screen audit at Accessibility 5 never ends
(a loop inside Apple's check).

## Running

> **List before copying.** Hard-coded destinations go stale with every Xcode
> release: measured on 2026-11-13 on a development machine, the only installed
> runtime was **iOS 26.2** and no "iPhone 16 Pro" existed; on 2026-12-15 it
> also vanished from CI's `macos-15` image. The commands below therefore **no
> longer ask for a simulator by name**: `scripts/pick-ios-simulator.sh` prints
> the UDID of an iPhone that actually exists, on the newest iOS runtime (CI does
> the same; `ARBORE_SIMULATOR_UDID` forces a specific one). To see what your
> machine carries:
>
> ```sh
> xcrun simctl list devices available
> ```
>
> The project's deployment target stays **iOS 18.2**
> (`IPHONEOS_DEPLOYMENT_TARGET`): that is the minimum supported version, not
> the simulator you test on.

```sh
# Whole suite (simulator)
cd ArboreUi && xcodebuild test \
  -workspace ArboreUi.xcworkspace -scheme ArboreUi \
  -destination "platform=iOS Simulator,id=$(../scripts/pick-ios-simulator.sh)" \
  -resultBundlePath build/TestResults.xcresult

# Firebase/backend integrations (signed host, test environment only)
ARBORE_RUN_LIVE_INTEGRATION_TESTS=1 xcodebuild test \
  -workspace ArboreUi.xcworkspace -scheme ArboreUi \
  -destination 'platform=iOS,id=<DEVICE_UDID>' \
  -only-testing:ArboreUiTests/NetworkManagerIntegrationTests \
  -only-testing:ArboreUiTests/ModelCacheManagerIntegrationTests \
  -only-testing:ArboreUiTests/PrivacySettingsIntegrationTests \
  -only-testing:ArboreUiTests/RGPDEndpointsIntegrationTests

# A targeted suite
cd ArboreUi && xcodebuild test \
  -workspace ArboreUi.xcworkspace -scheme ArboreUi \
  -destination "platform=iOS Simulator,id=$(../scripts/pick-ios-simulator.sh)" \
  -only-testing:ArboreUiTests/TSDFGridTests

# Local interactive menu
./ci-ui-local.sh
```

In CI (`.github/workflows/ci.yml`, `ios_ui` job), the secrets (`GoogleService-Info.plist`, `Secrets.xcconfig`) are reconstructed from GitHub Actions secrets, and — if `ARBORE_API_KEY_TEST` is provided — writes are routed to the `arbore_test` database (#159). Results are parsed from the `.xcresult` (xcresultparser) into CLI/txt/html/JUnit formats.

## Coverage

Collected since 2026-11-03. It was collected **nowhere** before: the scheme
carried no `codeCoverageEnabled`, and no CI `xcodebuild` invocation passed
`-enableCodeCoverage`. 54,000 lines of Swift with no number at all.

It is now enabled **in the shared scheme**, not just on the CI command line: a
local `xcodebuild test` and a ⌘U in Xcode collect it too.
`onlyGenerateCoverageForSpecifiedTargets` restricts it to `ArboreUi.app` —
counting the test bundles themselves teaches nothing.

```sh
# after an `xcodebuild test -resultBundlePath <bundle>.xcresult`
xcrun xccov view --report --only-targets <bundle>.xcresult
xcrun xccov view --report --files-for-target ArboreUi.app <bundle>.xcresult
```

First measurement, unit bundle only: **6.94%** — 6,164 / 88,850 lines, 335
tests passed, 26 skipped (the four integration suites, which stand down when
the backend is unreachable).

The distribution matters more than the total. The AR **mathematics** are
tested; the **view** is not at all:

```
   0.0%       0/14749   ARGarden          (10,513 of them in GardenARPlacementView.swift)
   0.0%       0/12563   Views/DetailPageInfo
   0.0%       0/8223    Views/GardenSteps
   2.7%     572/21511   Views
  20.9%    1517/7258    LoginAuth
  41.8%     394/943     ARGarden/SceneUnderstanding/Voxel
  46.2%      67/145     ARGarden/SceneUnderstanding/Calibration
  65.9%     489/742     Thumbnail
```

A **ratchet** is set (`.github/couverture-planchers.json`): the `ios_ui` job
fails if coverage drops below the floor. It is not a target: a threshold chosen
on a number you have just discovered would be arbitrary. The `ios_ui` job prints the total and the twenty files missing
the most coverage, so it can be seen moving on every PR. The gaps that matter
are listed in #725.

## Known limitations

- Integration tests depend on the test backend and Firebase; they are **skipped**
  without explicit opt-in or when `/health` does not respond. Do not enable the
  flag against production in the current CI.
- No deterministic E2E coverage for the login → garden → plant flows (currently out of scope for the UI tests).
- Camera, RoomPlan, real-world location, ARKit, and thermal behaviour must be
  validated on physical devices with the
  [P1 device matrix](p1-physical-devices.md).
