import SwiftUI
import RoomPlan

// MARK: - Answer Models

enum ScanMethod: String {
    case gardenPerimeter   // ton GardenMeasureView
    case roomScan          // LiDAR / RoomPlan
}

enum GardenStyle: String, CaseIterable, Identifiable {
    case modern = "Moderne & minimaliste"
    case floral = "Fleuri & coloré"
    case wild = "Champêtre & sauvage"
    case zen = "Zen & japonais"
    case mediterranean = "Méditerranéen"
    case noPreference = "Sans préférence"

    var id: String { rawValue }

    /// Clé stable (nom de cas) utilisée pour mapper l'option sur la config
    /// distante (tier free/premium, issue #236). Indépendante du libellé affiché.
    var key: String {
        switch self {
        case .modern: return "modern"
        case .floral: return "floral"
        case .wild: return "wild"
        case .zen: return "zen"
        case .mediterranean: return "mediterranean"
        case .noPreference: return "noPreference"
        }
    }

    var iconName: String {
        switch self {
        case .modern: return "square.grid.2x2"
        case .floral: return "camera.macro"
        case .wild: return "leaf"
        case .zen: return "wind"
        case .mediterranean: return "sun.max"
        case .noPreference: return "sparkles"
        }
    }
    
    var title: String {
        switch self {
        case .modern: return L10n.t("WIZARD_STYLE_MODERN_TITLE")
        case .floral: return L10n.t("WIZARD_STYLE_FLORAL_TITLE")
        case .wild: return L10n.t("WIZARD_STYLE_WILD_TITLE")
        case .zen: return L10n.t("WIZARD_STYLE_ZEN_TITLE")
        case .mediterranean: return L10n.t("WIZARD_STYLE_MEDITERRANEAN_TITLE")
        case .noPreference: return L10n.t("WIZARD_STYLE_NO_PREFERENCE_TITLE")
        }
    }
    
    var subtitle: String {
        switch self {
        case .modern: return L10n.t("WIZARD_STYLE_MODERN_SUBTITLE")
        case .floral: return L10n.t("WIZARD_STYLE_FLORAL_SUBTITLE")
        case .wild: return L10n.t("WIZARD_STYLE_WILD_SUBTITLE")
        case .zen: return L10n.t("WIZARD_STYLE_ZEN_SUBTITLE")
        case .mediterranean: return L10n.t("WIZARD_STYLE_MEDITERRANEAN_SUBTITLE")
        case .noPreference: return L10n.t("WIZARD_STYLE_NO_PREFERENCE_SUBTITLE")
        }
    }
    
    /// 🔹 Nom de l'image dans tes assets (à adapter à tes fichiers)
    var imageName: String {
        switch self {
        case .modern:        return "modern"
        case .floral:        return "fleuri"
        case .wild:          return "sauvage"
        case .zen:           return "zen"
        case .mediterranean: return "mediterraneen"
        case .noPreference:  return ""  // pas d’image, fond uni
        }
    }
}

enum GardenSpaceType: String, CaseIterable, Identifiable {
    case interior = "Intérieur d'appartement"
    case balcony = "Terrasse / balcon"
    case terrace = "Terrasse"
    case garden = "Jardin extérieur"

    var id: String { rawValue }

    /// Icône de la direction artistique v2 (`ArboreIcons`).
    ///
    /// Le CSV de la DA fait foi, identifiant par identifiant
    /// (`questionnaire.piece`, `.balcon`, `.terrasse`, `.jardin`) : la
    /// terrasse porte la maison au jardin, le jardin la maison au balcon
    /// fleuri. Le transat, lui, appartient à `plan.type-d-espace`.
    var iconName: String {
        switch self {
        case .interior: return ArboreIcons.salon
        case .balcony: return ArboreIcons.immeuble
        case .terrace: return ArboreIcons.maisonJardin
        case .garden: return ArboreIcons.balconJardin
        }
    }

    var title: String {
        switch self {
        case .interior: return L10n.t("WIZARD_SPACE_INTERIOR_TITLE")
        case .balcony: return L10n.t("WIZARD_SPACE_BALCONY_TITLE")
        case .terrace: return L10n.t("WIZARD_SPACE_TERRACE_TITLE")
        case .garden: return L10n.t("WIZARD_SPACE_GARDEN_TITLE")
        }
    }

    var subtitle: String {
        switch self {
        case .interior: return L10n.t("WIZARD_SPACE_INTERIOR_SUBTITLE")
        case .balcony: return L10n.t("WIZARD_SPACE_BALCONY_SUBTITLE")
        case .terrace: return L10n.t("WIZARD_SPACE_TERRACE_SUBTITLE")
        case .garden: return L10n.t("WIZARD_SPACE_GARDEN_SUBTITLE")
        }
    }

    var imageName: String {
        switch self {
        case .interior: return "space_interior"
        case .balcony: return "space_balcony"
        case .terrace: return "space_terrace"
        case .garden: return "space_garden"
        }
    }
}

enum SunExposure: String, CaseIterable, Identifiable {
    case fullSun = "Soleil direct (6h+)"
    case partialShade = "Mi-ombre"
    case shade = "Ombragé"
    case unknown = "Je ne sais pas"
    
    var id: String { rawValue }
    
    /// Icône de la direction artistique v2 (`ArboreIcons`), comme à l'étape
    /// « Choisir l'espace ». Les symboles SF faisaient de cette étape la
    /// seule du questionnaire à mélanger deux dessins d'icônes.
    var iconName: String {
        switch self {
        case .fullSun: return ArboreIcons.soleilPlein
        case .partialShade: return ArboreIcons.soleilVoile
        case .shade: return ArboreIcons.nuage
        // « Je ne sais pas » n'a pas de concept météo : l'info-feuille, déjà
        // employée ailleurs pour une précision, est le plus proche.
        case .unknown: return ArboreIcons.infoFeuille
        }
    }
    
    var title: String {
        switch self {
        case .fullSun: return L10n.t("WIZARD_EXPOSURE_FULLSUN_TITLE")
        case .partialShade: return L10n.t("WIZARD_EXPOSURE_PARTIAL_TITLE")
        case .shade: return L10n.t("WIZARD_EXPOSURE_SHADE_TITLE")
        case .unknown: return L10n.t("WIZARD_EXPOSURE_UNKNOWN_TITLE")
        }
    }
    
    var subtitle: String {
        switch self {
        case .fullSun: return L10n.t("WIZARD_EXPOSURE_FULLSUN_SUBTITLE")
        case .partialShade: return L10n.t("WIZARD_EXPOSURE_PARTIAL_SUBTITLE")
        case .shade: return L10n.t("WIZARD_EXPOSURE_SHADE_SUBTITLE")
        case .unknown: return L10n.t("WIZARD_EXPOSURE_UNKNOWN_SUBTITLE")
        }
    }
}

enum MaintenanceLevel: String, CaseIterable, Identifiable {
    case veryEasy = "Très facile"
    case easy = "Facile"
    case demanding = "Exigeant"
    
    var id: String { rawValue }
    
    /// Icône de la direction artistique v2 (`ArboreIcons`), comme à l'étape
    /// « Choisir l'espace ».
    ///
    /// Le pouce levé ne disait rien du jardinage : il félicitait. Les trois
    /// niveaux se lisent maintenant par l'effort qu'ils demandent — une seule
    /// goutte pour « arrosage minimal », une plante en pot pour « un peu
    /// d'attention », des outils croisés pour « y consacrer du temps ».
    var iconName: String {
        switch self {
        case .veryEasy: return ArboreIcons.goutteUnique
        case .easy: return ArboreIcons.potMonstera
        case .demanding: return ArboreIcons.outilsCroises
        }
    }
    
    var title: String {
        switch self {
        case .veryEasy: return L10n.t("WIZARD_MAINTENANCE_VERY_EASY_TITLE")
        case .easy: return L10n.t("WIZARD_MAINTENANCE_EASY_TITLE")
        case .demanding: return L10n.t("WIZARD_MAINTENANCE_DEMANDING_TITLE")
        }
    }
    
    var subtitle: String {
        switch self {
        case .veryEasy: return L10n.t("WIZARD_MAINTENANCE_VERY_EASY_SUBTITLE")
        case .easy: return L10n.t("WIZARD_MAINTENANCE_EASY_SUBTITLE")
        case .demanding: return L10n.t("WIZARD_MAINTENANCE_DEMANDING_SUBTITLE")
        }
    }
}

enum SafetyOption: String, CaseIterable, Identifiable {
    case pets = "Éviter les plantes toxiques pour les animaux"
    case children = "Éviter les plantes dangereuses pour les enfants"
    case none = "Aucune contrainte"
    
    var id: String { rawValue }
    
    var iconName: String {
        switch self {
        case .pets: return "pawprint"
        case .children: return "person.2"
        case .none: return "checkmark.shield"
        }
    }
    
    var title: String {
        switch self {
        case .pets: return L10n.t("WIZARD_SAFETY_PETS_TITLE")
        case .children: return L10n.t("WIZARD_SAFETY_CHILDREN_TITLE")
        case .none: return L10n.t("WIZARD_SAFETY_NONE_TITLE")
        }
    }
}

enum SoilType: String, CaseIterable, Identifiable {
    case rich = "Riche"
    case dry = "Sec"
    case rocky = "Rocailleux"
    case waterRetentive = "Retient l'eau"
    case unknown = "Je ne sais pas"
    
    var id: String { rawValue }
    
    var iconName: String {
        switch self {
        case .rich: return "leaf"
        case .dry: return "sun.max"
        case .rocky: return "mountain.2"
        case .waterRetentive: return "drop"
        case .unknown: return "questionmark.circle"
        }
    }
    
    var title: String {
        switch self {
        case .rich: return L10n.t("WIZARD_SOIL_RICH_TITLE")
        case .dry: return L10n.t("WIZARD_SOIL_DRY_TITLE")
        case .rocky: return L10n.t("WIZARD_SOIL_ROCKY_TITLE")
        case .waterRetentive: return L10n.t("WIZARD_SOIL_WATER_RETENTIVE_TITLE")
        case .unknown: return L10n.t("WIZARD_SOIL_UNKNOWN_TITLE")
        }
    }
}

// MARK: - Wizard State

final class GardenWizardState: ObservableObject {
    @Published var style: GardenStyle?
    @Published var spaceType: GardenSpaceType?
    @Published var exposure: SunExposure?
    @Published var maintenance: MaintenanceLevel?
    @Published var safetySelections: Set<SafetyOption> = []
    @Published var soil: SoilType?
    @Published var scanMethod: ScanMethod?
    @Published var location: GardenLocationDTO?
    @Published var lightExposure: GardenLightExposureDTO?
    @Published var siteProfile: GardenSiteProfileDTO?
    @Published var isClimateEnrichmentPending = false
    @Published var climateEnrichmentFailed = false
    @Published var conditionalAnswers = GardenConditionalAnswersDTO()

    /// ID Mongo du jardin créé au step `scanMethod` une fois le tracé validé.
    /// Le tracé entraîne un `POST /gardens` avec `plants: []` ; cet identifiant
    /// est ensuite utilisé par le step `aiSuggestion` puis par
    /// `GardenARPlacementView` pour ouvrir le jardin en mode `.create` avec
    /// la WorldMap déjà sauvée sur disque.
    @Published var createdGardenId: String?

    /// Données mesurées au step `scanMethod` et persistées dans Mongo via le
    /// `POST /gardens` ci-dessus. Conservées en mémoire pour passer à
    /// `GardenARPlacementView` qui les recevra par paramètres.
    @Published var measuredBoundaryPoints: [SIMD3<Float>] = []
    @Published var measuredArea: Float = 0
    @Published var measuredPerimeter: Float = 0
}

// MARK: - Wizard Steps

enum GardenWizardStep: Int, CaseIterable, Identifiable {
    case spaceType
    case style
    case exposure
    case maintenance
    case safety
    case soil
    case scanMethod      // Choose perimeter vs LiDAR room scan, then trace.
    case aiSuggestion    // 🤖 AI garden suggestion step — last step, exposes the
                         //   "Placer mes plantes en AR" CTA.

    var id: Int { rawValue }

    /// Première étape du parcours : le type d'espace, sans écran
    /// d'introduction. Le lieu conditionne la suite (l'étape `soil` n'existe
    /// que pour un jardin), il se demande donc en premier.
    static let first: GardenWizardStep = .spaceType

    /// Étapes parcourues, dans l'ordre, pour un type d'espace donné.
    static func flow(for spaceType: GardenSpaceType?) -> [GardenWizardStep] {
        var steps: [GardenWizardStep] = [.spaceType, .style, .exposure, .maintenance, .safety]

        if spaceType == .garden {
            steps.append(.soil)
        }

        // 🆕 Ordre inversé : on trace d'abord (scanMethod déclenche le
        // tracé AR + crée le jardin en base avec sa boundary), puis on
        // suggère des plantes en s'appuyant sur les vraies dimensions
        // mesurées. L'étape summary a été retirée — l'AI suggestion est
        // désormais la dernière étape et expose le CTA placement.
        steps.append(contentsOf: [.scanMethod, .aiSuggestion])
        return steps
    }

    /// Étape qui précède `step` dans `steps`, ou `nil` s'il n'y en a pas :
    /// « Retour » ferme alors le questionnaire au lieu de rester inerte.
    static func previous(of step: GardenWizardStep, in steps: [GardenWizardStep]) -> GardenWizardStep? {
        guard let index = steps.firstIndex(of: step), index > 0 else { return nil }
        return steps[index - 1]
    }

    /// Étape qui suit `step` dans `steps`, ou `nil` s'il n'y en a pas.
    ///
    /// Le scan est obligatoire : la suggestion se fonde sur les mesures du
    /// jardin et le placement sur son identifiant. Tant que le jardin n'est pas
    /// créé, rien ne mène au-delà du scan (accessibilité A34).
    static func next(after step: GardenWizardStep, in steps: [GardenWizardStep], gardenCreated: Bool) -> GardenWizardStep? {
        guard let index = steps.firstIndex(of: step), index + 1 < steps.count else { return nil }
        let next = steps[index + 1]
        if next == .aiSuggestion && !gardenCreated { return nil }
        return next
    }
}

/// Décide si un appui sur « Continuer » ou « Retour » compte.
///
/// Pendant le glissement, l'étape qui part reste à l'écran avec ses boutons
/// actifs, et celle qui arrive place les siens au même endroit. Des appuis
/// répétés faisaient donc avancer de plusieurs étapes (accessibilité A34).
struct GardenWizardTapGuard {
    /// Un peu plus long que le glissement (0,35 s) : couvre l'écart entre deux
    /// appuis répétés, sans gêner deux appuis voulus.
    static let delay: TimeInterval = 0.6

    private var lastChange: TimeInterval?

    /// `origin` est l'étape dont le bouton a été touché.
    func accepts(from origin: GardenWizardStep, current: GardenWizardStep, now: TimeInterval) -> Bool {
        guard origin == current else { return false }
        guard let lastChange else { return true }
        return now - lastChange >= Self.delay
    }

    mutating func stepChanged(at now: TimeInterval) {
        lastChange = now
    }
}

struct GardenWizardView: View {
    @StateObject private var state = GardenWizardState()
    @State private var currentStep: GardenWizardStep = .first

    /// Sens de la dernière navigation, pour que la transition glisse du bon
    /// côté. Le geste est parti (#500), l'animation reste.
    @State private var isMovingForward = true

    // Step `scanMethod` déclenche immédiatement l'un de ces deux flows
    // selon la méthode choisie par l'utilisateur :
    // - perimeter → ouvre ARViewContainerMesure pour tracer la boundary
    // - roomScan  → ouvre LiDARScanWizardView pour le scan RoomPlan
    // À la fin de l'AR (tracé validé + POST /gardens réussi), le wizard
    // récupère le `createdGardenId` via `state.createdGardenId` et avance
    // automatiquement vers `aiSuggestion`.
    @State private var showPerimeterFlow = false
    @State private var showLiDARFlow = false
    @State private var showLocationFlow = false

    // Step `aiSuggestion` est désormais le dernier step du wizard. Au tap
    // sur « Placer mes plantes en AR », on ouvre `GardenARPlacementView`
    // en mode `.create` avec le `createdGardenId` posé au step `scanMethod`,
    // ce qui chargera la WorldMap déjà sauvée et déclenchera
    // l'auto-placement IA des plantes sélectionnées.
    struct FinalPlacementData: Identifiable {
        let id = UUID()
        let gardenId: String
        let plants: [Plant]
    }
    @State private var finalPlacementData: FinalPlacementData? = nil

    /// Date de modification du jardin sur le serveur, relevée avant le
    /// placement. Elle sert à confirmer l'enregistrement d'un jardin sans
    /// plante, où il n'y a rien d'autre à comparer (`GardenSaveConfirmation`).
    @State private var placementBaselineUpdatedAt: Date? = nil

    // 🤖 AI Suggestion: all catalogue plants + user's selection
    @State private var allCataloguePlants: [Plant] = []
    @State private var aiSelectedPlants: [Plant] = []
    @State private var finalPlacementPlants: [Plant] = []

    /// Les mises à jour intermédiaires du wizard sont sérialisées. Sans cela,
    /// le PUT de localisation et celui des questions pouvaient terminer dans
    /// l'ordre inverse et réécrire un snapshot plus ancien sur le backend.
    @State private var pendingWizardPersistence: Task<Void, Never>?
    @State private var pendingClimateEnrichment: Task<Void, Never>?
    /// Avance automatique de l'étape en cours (friction F1), gardée pour être
    /// annulable : elle attend 350 ms, et l'écran peut disparaître avant.
    @State private var pendingAutoAdvance: Task<Void, Never>?
    @State private var tapGuard = GardenWizardTapGuard()

    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    // ✅ router tab
    @EnvironmentObject private var tabRouter: TabRouter

    let uid: String
    let selectedPlants: [Plant]
    let onFinish: (GardenWizardState) -> Void

    private var visibleSteps: [GardenWizardStep] {
        GardenWizardStep.flow(for: state.spaceType)
    }

    private var currentIndex: Int {
        visibleSteps.firstIndex(of: currentStep) ?? 0
    }

    /// L'étape affichée. `soil` reste dans l'énumération même hors jardin :
    /// `visibleSteps` l'écarte alors de la navigation, donc `currentStep` ne
    /// peut pas s'y poser.
    @ViewBuilder
    private var currentStepView: some View {
        switch currentStep {
        case .style:
            StyleStepView(
                state: state,
                onNext: { continueTapped(on: .style) },
                onChoose: { goToNextAfterChoice(from: .style) },
                onBack: { backTapped(on: .style) }
            )
        case .spaceType:
            SpaceTypeStepView(
                state: state,
                onNext: { continueTapped(on: .spaceType) },
                onChoose: { goToNextAfterChoice(from: .spaceType) },
                onBack: { backTapped(on: .spaceType) }
            )
        case .exposure:
            ExposureStepView(
                state: state,
                onNext: { continueTapped(on: .exposure) },
                onChoose: { goToNextAfterChoice(from: .exposure) },
                onBack: { backTapped(on: .exposure) }
            )
        case .maintenance:
            MaintenanceStepView(
                state: state,
                onNext: { continueTapped(on: .maintenance) },
                onChoose: { goToNextAfterChoice(from: .maintenance) },
                onBack: { backTapped(on: .maintenance) }
            )
        case .safety:
            SafetyStepView(
                state: state,
                onNext: { continueTapped(on: .safety) },
                onBack: { backTapped(on: .safety) }
            )
        case .soil:
            SoilStepView(
                state: state,
                onNext: { continueTapped(on: .soil) },
                onChoose: { goToNextAfterChoice(from: .soil) },
                onBack: { backTapped(on: .soil) }
            )
        case .scanMethod:
            ScanMethodStepView(
                state: state,
                onStartScan: startScanFlow,
                onBack: { backTapped(on: .scanMethod) }
            )
        case .aiSuggestion:
            AISuggestionStepView(
                state: state,
                allPlants: allCataloguePlants,
                onPlaceInAR: startFinalPlacement(with:),
                onBack: { backTapped(on: .aiSuggestion) },
                selectedPlants: $aiSelectedPlants
            )
        }
    }

    /// Conserve le glissement latéral du style `.page`, dans le sens de la
    /// navigation : ce qu'on retire, c'est le geste, pas l'animation.
    private var stepTransition: AnyTransition {
        isMovingForward
            ? .asymmetric(insertion: .move(edge: .trailing), removal: .move(edge: .leading))
            : .asymmetric(insertion: .move(edge: .leading), removal: .move(edge: .trailing))
    }

    private func continueTapped(on step: GardenWizardStep) {
        guard tapGuard.accepts(from: step, current: currentStep, now: ProcessInfo.processInfo.systemUptime) else { return }
        goToNext(from: step)
    }

    private func backTapped(on step: GardenWizardStep) {
        guard tapGuard.accepts(from: step, current: currentStep, now: ProcessInfo.processInfo.systemUptime) else { return }
        goToPrevious()
    }

    /// Avance d'une étape depuis `step`. L'étape de départ est donnée par
    /// l'appelant : lue au moment d'agir, elle aurait déjà changé si un autre
    /// appel est passé avant, et l'on en sauterait une.
    private func goToNext(from step: GardenWizardStep) {
        guard step == currentStep,
              let next = GardenWizardStep.next(
                after: step,
                in: visibleSteps,
                gardenCreated: state.createdGardenId != nil
              )
        else { return }
        show(next, forward: true)
    }

    private func show(_ step: GardenWizardStep, forward: Bool) {
        tapGuard.stepChanged(at: ProcessInfo.processInfo.systemUptime)
        isMovingForward = forward
        withAnimation(.easeInOut) { currentStep = step }
    }

    /// Friction F1 : sur une étape à choix unique, choisir suffit pour avancer.
    /// En séance, 4 personnes sur 5 cherchaient la suite après avoir choisi.
    ///
    /// Le court délai laisse voir la carte cochée avant le glissement. Si l'on
    /// a déjà quitté l'étape entre-temps (double appui, « Retour »), on ne fait
    /// rien : un second choix ne saute pas une étape. Avec VoiceOver, l'écran
    /// ne change pas sous le doigt : on garde « Continuer ».
    ///
    /// La tâche est retenue et annulable. `try?` avalait l'annulation du
    /// sommeil et laissait l'avance se produire quand même : l'annulation se
    /// lit donc explicitement, et un choix plus récent remplace le précédent.
    private func goToNextAfterChoice(from step: GardenWizardStep) {
        guard !UIAccessibility.isVoiceOverRunning else { return }
        pendingAutoAdvance?.cancel()
        pendingAutoAdvance = Task { @MainActor in
            do {
                try await Task.sleep(nanoseconds: 350_000_000)
            } catch {
                return
            }
            guard !Task.isCancelled, currentStep == step else { return }
            pendingAutoAdvance = nil
            goToNext(from: step)
        }
    }

    private func goToPrevious() {
        // Sur la première étape, il n'y a rien avant : « Retour » ferme le
        // questionnaire, comme la croix, plutôt que de ne rien faire.
        guard let previous = GardenWizardStep.previous(of: currentStep, in: visibleSteps) else {
            dismiss()
            return
        }
        show(previous, forward: false)
    }

    /// Déclenché par le CTA primaire du step `scanMethod`. Ouvre la
    /// fullScreenCover AR correspondant à la méthode choisie. À la fin de
    /// l'AR, le callback `onTraceValidated` (cf. plus bas dans la view)
    /// pose `state.createdGardenId` puis appelle `goToNext(from:)` pour avancer
    /// vers `aiSuggestion`.
    private func startScanFlow() {
        guard currentStep == .scanMethod else { return }
        switch state.scanMethod {
        case .roomScan:
            showLiDARFlow = true
        case .gardenPerimeter, .none:
            showPerimeterFlow = true
        }
    }

    /// Reçoit le jardin créé par la vue de scan, conserve les mesures et
    /// ouvre la capture de localisation avant la suggestion IA.
    private func handleCompletedScan(
        gardenId: String,
        boundary: [SIMD3<Float>],
        area: Float,
        perimeter: Float,
        lightExposure: GardenLightExposureDTO?,
        dismissScan: @escaping () -> Void
    ) {
        state.createdGardenId = gardenId
        state.measuredBoundaryPoints = boundary
        state.measuredArea = area
        state.measuredPerimeter = perimeter
        state.lightExposure = lightExposure
        dismissScan()

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
            showLocationFlow = true
        }
    }

    private func completeLocationStep(with location: GardenLocationDTO?) {
        let shouldAdvanceToSuggestion = currentStep == .scanMethod
        state.location = location
        showLocationFlow = false
        if let location {
            enqueueClimateEnrichment(for: location)
        } else {
            pendingClimateEnrichment?.cancel()
            pendingClimateEnrichment = nil
            state.isClimateEnrichmentPending = false
            state.climateEnrichmentFailed = false
        }

        // Le jardin existe déjà depuis la fin du scan : on enrichit son
        // wizard avec l'exposition, le profil déduit et la localisation
        // fraîche. La file garantit que le prochain snapshot ne pourra pas
        // être écrasé par celui-ci s'il termine plus tard.
        queueWizardPersistence(wizardDTO)

        if shouldAdvanceToSuggestion {
            Task {
                if pendingClimateEnrichment != nil {
                    try? await Task.sleep(nanoseconds: 800_000_000)
                }
                await MainActor.run {
                    goToNext(from: .scanMethod)
                }
            }
        }
    }

    private func enqueueClimateEnrichment(for location: GardenLocationDTO) {
        pendingClimateEnrichment?.cancel()
        state.isClimateEnrichmentPending = true
        state.climateEnrichmentFailed = false
        pendingClimateEnrichment = Task {
            do {
                let response = try await GardenAPI.shared.fetchClimateProfile(for: location)
                guard !Task.isCancelled else { return }
                await MainActor.run {
                    guard state.location == location else { return }
                    mergeClimateProfile(response.siteProfile)
                    queueWizardPersistence(wizardDTO)
                    state.isClimateEnrichmentPending = false
                    state.climateEnrichmentFailed = false
                    pendingClimateEnrichment = nil
                }
            } catch {
                guard !Task.isCancelled else { return }
                AppLog.gardenSave.warning(
                    "Profil climat indisponible: \(error.localizedDescription, privacy: .public)"
                )
                await MainActor.run {
                    guard state.location == location else { return }
                    state.isClimateEnrichmentPending = false
                    state.climateEnrichmentFailed = true
                    pendingClimateEnrichment = nil
                }
            }
        }
    }

    private func mergeClimateProfile(_ profile: GardenSiteProfileDTO) {
        var merged = state.siteProfile ?? GardenSiteProfileDTO()
        if let climate = profile.climate {
            merged.climate = climate
        }
        if merged.wind == nil {
            merged.wind = profile.wind
        }
        if merged.availableHeight == nil {
            merged.availableHeight = profile.availableHeight
        }
        if merged.plantingZones.isEmpty {
            merged.plantingZones = profile.plantingZones
        }
        state.siteProfile = merged
    }

    private func queueWizardPersistence(_ wizard: GardenWizardDTO) {
        guard let gardenId = state.createdGardenId else { return }
        let previousPersistence = pendingWizardPersistence

        do {
            try GardenLocalStore.saveWizard(wizard, for: gardenId)
        } catch {
            AppLog.gardenSave.warning(
                "Snapshot wizard local non sauvegardé: \(error.localizedDescription, privacy: .public)"
            )
        }

        pendingWizardPersistence = Task {
            await previousPersistence?.value
            do {
                try await GardenAPI.shared.updateGarden(
                    id: gardenId,
                    patch: GardenAPI.GardenPatch(wizard: wizard)
                )
            } catch {
                AppLog.gardenSave.warning(
                    "Mise à jour intermédiaire du wizard différée: \(error.localizedDescription, privacy: .public)"
                )
            }
        }
    }

    /// Ouvre directement `GardenARPlacementView` après la dernière question.
    /// La vue AR charge la WorldMap du jardin déjà créé pendant le scan.
    private func startFinalPlacement(with plants: [Plant]) {
        guard let gardenId = state.createdGardenId else { return }
        finalPlacementPlants = plants
        aiSelectedPlants = plants
        let pendingPersistence = pendingWizardPersistence
        // Relevé de l'état du serveur avant le placement, à part, pour ne pas
        // retarder l'ouverture de la RA.
        placementBaselineUpdatedAt = nil
        if GardenSaveConfirmation.isCelebrationEnabled {
            Task {
                await pendingPersistence?.value
                let baseline = try? await GardenSaveConfirmation.fetchFromAPI(gardenId: gardenId).updatedAt
                await MainActor.run { placementBaselineUpdatedAt = baseline }
            }
        }
        Task {
            await pendingPersistence?.value
            // On entre en RA dès que le PREMIER modèle est prêt : les autres
            // se téléchargent pendant la pose, dans la file « à placer »
            // (UI Kit v0.19). Attendre toute la sélection laissait l'écran
            // figé plusieurs secondes après la validation.
            await prewarmSelectedPlantModels(Array(plants.prefix(1)))
            await MainActor.run {
                finalPlacementData = FinalPlacementData(gardenId: gardenId, plants: plants)
            }
        }
    }

    // ✅ state -> DTO pour AR + backend
    private var wizardDTO: GardenWizardDTO {
        let wizard = GardenWizardDTO(
            style: state.style?.rawValue ?? "",
            spaceType: state.spaceType?.rawValue ?? "",
            exposure: state.exposure?.rawValue,
            maintenance: state.maintenance?.rawValue,
            safety: state.safetySelections.isEmpty
                ? nil
                : state.safetySelections.map(\.rawValue).sorted(),
            soil: state.soil?.rawValue,
            scanMethod: state.scanMethod?.rawValue,
            location: state.location,
            lightExposure: state.lightExposure,
            siteProfile: state.siteProfile,
            conditionalAnswers: state.conditionalAnswers.isEmpty
                ? nil
                : state.conditionalAnswers
        )
        return GardenSiteProfileResolver.wizardByPersistingResolvedProfile(wizard)
    }

    private var gardenName: String { L10n.t("MY_GARDEN_TITLE") }

    /// Si tu veux une clé d’image cohérente: utilise imageName
    private var thumbnailKey: String? { state.style?.imageName }

    /// Charge une seule fois les contraintes durables du foyer. Elles sont
    /// copiées dans le snapshot du jardin afin que le moteur puisse appliquer
    /// les exclusions de toxicité sans ajouter une question au parcours.
    private func loadHouseholdSafetyProfile() async {
        do {
            let response: UserResponse = try await NetworkManager.shared.request(
                endpoint: "/users/\(uid)",
                method: .GET
            )
            guard let safety = response.user?.householdSafety else { return }
            await MainActor.run {
                var selections: Set<SafetyOption> = []
                if safety.avoidPetToxicity { selections.insert(.pets) }
                if safety.avoidChildToxicity { selections.insert(.children) }
                state.safetySelections = selections
            }
        } catch {
            AppLog.gardenSave.warning(
                "Préférences de sécurité du profil indisponibles: \(error.localizedDescription, privacy: .public)"
            )
        }
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            ArboreDesign.Colors.background.ignoresSafeArea()

            VStack(spacing: 0) {

                // Progress header
                // Aux tailles Accessibilité, la croix de fermeture mesure
                // jusqu'à 65 pt : l'en-tête descend sous elle au lieu de passer
                // dessous (accessibilité A13).
                WizardProgressHeader(currentIndex: currentIndex, total: visibleSteps.count)
                    .padding(.horizontal, 24)
                    .padding(.top, dynamicTypeSize.isAccessibilitySize ? 96 : 60)
                    .padding(.bottom, 12)

                // Une seule étape est montée à la fois, et seuls `goToNext` /
                // `goToPrevious` la changent.
                //
                // C'était auparavant un `TabView` en style `.page`. Sa pagination
                // au doigt n'était utile à rien — la navigation a toujours été
                // pilotée par les boutons — mais elle laissait glisser d'une
                // question à l'autre sans y répondre, jusqu'à la validation
                // (#500, remonté par un bêta-testeur). Chaque étape verrouille
                // pourtant son bouton « Continuer » tant qu'aucune réponse n'est
                // donnée : le glissement était la seule porte dérobée, et sauter
                // une question ne produisait pas d'erreur mais une recommandation
                // qui ignorait ce critère en silence.
                ZStack {
                    currentStepView
                        .id(currentStep)
                        .transition(stepTransition)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .clipped()
            }

            // bouton close
            Button { dismiss() } label: {
                Image(systemName: "xmark")
                    .font(ArboreFont.scaled(size: 16, weight: .semibold))
                    .foregroundColor(colorScheme == .dark ? .white : .black)
                    .padding(10)
                    .background(
                        Circle().fill((colorScheme == .dark ? Color.white : Color.black).opacity(0.08))
                    )
                    // Plafonnée pour rester une commande, pas un titre : au
                    // texte le plus grand, elle recouvrait « ÉTAPE 1 SUR 7 »
                    // (accessibilité A13).
                    .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                    // Le rond fait 36 pt ; la cible en fait 44 (UI Kit §9).
                    // Les marges perdent 4 pt pour que le rond ne bouge pas.
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel(L10n.t("COMMON_CLOSE"))
            .padding(.top, 12)
            .padding(.leading, 16)
        }
        .navigationBarBackButtonHidden(true)
        .toolbar(.hidden, for: .navigationBar)
        .toolbar(.hidden, for: .tabBar)

        // Mode « tracer le périmètre au sol » — branche non-LiDAR.
        // ARViewContainerMesure trace les coins puis POST /gardens avec la
        // boundary (plants vides à ce stade) et renvoie le `gardenId` créé.
        // On stocke l'id et les mesures dans `state`, on ferme la cover,
        // et le wizard avance automatiquement vers `aiSuggestion`.
        .fullScreenCover(isPresented: $showPerimeterFlow) {
            ARViewContainerMesure(
                selectedPlants: [],
                uid: uid,
                wizard: wizardDTO,
                gardenName: gardenName,
                thumbnailKey: thumbnailKey,
                existingGardenId: nil,
                measurementOnly: false,
                exposureSpaceType: state.spaceType,
                onTraceValidated: { gardenId, boundary, area, perimeter, lightExposure in
                    handleCompletedScan(
                        gardenId: gardenId,
                        boundary: boundary,
                        area: area,
                        perimeter: perimeter,
                        lightExposure: lightExposure,
                        dismissScan: { showPerimeterFlow = false }
                    )
                },
                onCancel: {
                    showPerimeterFlow = false
                }
            )
        }
        // Mode « scan 3D » — branche LiDAR. Même contrat que la branche
        // perimeter : POST /gardens à la fin du scan, callback avec l'id
        // créé, retour au wizard à l'étape aiSuggestion.
        .fullScreenCover(isPresented: $showLiDARFlow) {
            LiDARScanWizardView(
                uid: uid,
                selectedPlants: [],
                wizard: wizardDTO,
                gardenName: gardenName,
                thumbnailKey: thumbnailKey,
                exposureSpaceType: state.spaceType,
                onTraceValidated: { gardenId, boundary, area, perimeter, lightExposure in
                    handleCompletedScan(
                        gardenId: gardenId,
                        boundary: boundary,
                        area: area,
                        perimeter: perimeter,
                        lightExposure: lightExposure,
                        dismissScan: { showLiDARFlow = false }
                    )
                },
                onCancel: {
                    showLiDARFlow = false
                }
            )
        }
        .fullScreenCover(isPresented: $showLocationFlow) {
            GardenLocationCaptureView(
                onReady: { location in
                    completeLocationStep(with: location)
                },
                onSkip: {
                    completeLocationStep(with: nil)
                }
            )
        }
        // Placement final — déclenché par le CTA du step `aiSuggestion`.
        // Ouvre le jardin tout neuf (créé au step `scanMethod`) en mode
        // `.create` pour que la WorldMap soit chargée mais que les plantes
        // soient instanciées à partir de `aiSelectedPlants` (pas du JSON
        // disque qui n'existe pas encore). À la validation finale, la save
        // logic de `GardenARPlacementView` détecte `existingGardenId != nil`
        // et déclenche un `PUT /gardens/:id` au lieu d'un POST.
        .fullScreenCover(item: $finalPlacementData) { data in
            GardenARPlacementView(
                selectedPlants: data.plants,
                uid: uid,
                wizard: wizardDTO,
                gardenName: gardenName,
                thumbnailKey: thumbnailKey,
                existingGardenId: data.gardenId,
                mode: .create,
                boundaryPoints: state.measuredBoundaryPoints,
                area: state.measuredArea,
                perimeter: state.measuredPerimeter,
                measurementWorldMapId: data.gardenId,
                onValidated: {
                    // Le placement vient d'enregistrer la scène sur disque :
                    // on y lit les plantes réellement posées, la sélection
                    // des suggestions n'étant qu'une intention.
                    let gardenId = data.gardenId
                    let sceneData = try? Data(contentsOf: GardenLocalStore.sceneURL(for: gardenId))
                    let candidate = GardenCelebrationCoordinator.Celebration(
                        gardenId: gardenId,
                        plantCount: GardenCelebrationSummary.placedPlantCount(
                            sceneData: sceneData,
                            fallback: data.plants.count
                        ),
                        spaceType: state.spaceType
                    )
                    let baseline = placementBaselineUpdatedAt

                    // La fin du parcours n'attend rien : retour à l'accueil.
                    finalPlacementData = nil
                    onFinish(state)
                    tabRouter.selectedTab = .home
                    dismiss()

                    // `onValidated` arrive aussi quand l'envoi final a échoué
                    // et que la scène n'est gardée que sur l'appareil. « Ton
                    // jardin est prêt ! » ne s'affichera donc que si le
                    // serveur confirme l'enregistrement, en arrière-plan, et
                    // seulement si la personne est encore sur l'accueil.
                    guard GardenSaveConfirmation.isCelebrationEnabled else { return }
                    let router = tabRouter
                    let probe = GardenCelebrationPresentationProbe(
                        endTab: .home,
                        currentTab: { router.selectedTab }
                    )
                    GardenCelebrationCoordinator.shared.verify(
                        candidate,
                        context: { probe.context() },
                        confirm: {
                            await GardenSaveConfirmation.confirm(
                                gardenId: gardenId,
                                sceneData: sceneData,
                                baselineUpdatedAt: baseline,
                                timeout: GardenCelebrationCoordinator.defaultTimeout,
                                fetch: { try await GardenSaveConfirmation.fetchFromAPI(gardenId: $0) }
                            )
                        }
                    )
                }
            )
            .id(data.id)
        }
        // ✅ super important: quand tu ré-ouvres un wizard, on repart de 0
        .onAppear {
            currentStep = .first
            isMovingForward = true
            state.scanMethod = nil
            // Reset des champs liés au tracé pour éviter qu'un ancien tracé
            // ne soit réutilisé sur une session wizard fraîche (sinon, lors
            // du second jardin créé dans la même session app, l'AR placement
            // chargerait la WorldMap du jardin précédent).
            state.createdGardenId = nil
            state.style = nil
            state.measuredBoundaryPoints = []
            state.measuredArea = 0
            state.measuredPerimeter = 0
            state.location = nil
            state.lightExposure = nil
            state.siteProfile = nil
            state.isClimateEnrichmentPending = false
            state.climateEnrichmentFailed = false
            state.conditionalAnswers = GardenConditionalAnswersDTO()
            finalPlacementPlants = []
            aiSelectedPlants = []
            pendingClimateEnrichment?.cancel()
            pendingClimateEnrichment = nil
            pendingAutoAdvance?.cancel()
            pendingAutoAdvance = nil

            // 🤖 Fetch all catalogue plants for AI suggestion
            fetchCataloguePlants()
            Task {
                await loadHouseholdSafetyProfile()
            }
            #if DEBUG
            if let etape = MockGarden.etapeDuQuestionnaire(state) { currentStep = etape }
            // Le lieu se demande après la mesure en RA, impossible au simulateur.
            if MockGarden.ecranDemande == "questionnaire-lieu" { showLocationFlow = true }
            #endif
        }
        .onChange(of: state.spaceType) { _, newValue in
            if newValue != .garden {
                state.soil = nil
            }
            state.location = nil
            state.lightExposure = nil
            state.siteProfile = nil
            state.isClimateEnrichmentPending = false
            state.climateEnrichmentFailed = false
            state.conditionalAnswers = GardenConditionalAnswersDTO()
            pendingClimateEnrichment?.cancel()
            pendingClimateEnrichment = nil

            if !visibleSteps.contains(currentStep) {
                currentStep = .scanMethod
            }
        }
        // Quitter le questionnaire pendant les 350 ms de l'avance automatique
        // laissait la tâche se réveiller sur un écran parti.
        .onDisappear {
            pendingAutoAdvance?.cancel()
            pendingAutoAdvance = nil
        }
    }

    // MARK: - Fetch Catalogue Plants for AI Suggestion

    /// Loads the full plant catalogue from the backend.
    /// Called once on wizard appear — the data is used by the AI suggestion step.
    private func fetchCataloguePlants() {
        guard allCataloguePlants.isEmpty else { return } // Already loaded
        Task {
            do {
                let plants: [Plant] = try await NetworkManager.shared.request(
                    endpoint: "/plants",
                    method: .GET
                )
                await MainActor.run {
                    self.allCataloguePlants = plants
                }
            } catch {
                print("⚠️ AI Suggestion: Failed to fetch plants — \(error.localizedDescription)")
                // Non-blocking: the AI step will work with empty array and show a message
            }
        }
    }
    
    /// Prefetch USDZ models for selected plants so AR placement can start immediately on first entry.
    private func prewarmSelectedPlantModels(_ plants: [Plant]) async {
        guard !plants.isEmpty else { return }
        await withTaskGroup(of: Void.self) { group in
            for plant in plants {
                if let model = plant.modelURL, !model.isEmpty {
                    group.addTask {
                        do {
                            _ = try await ModelCacheManager.shared.getModelURL(for: model)
                        } catch {
                            // Non-blocking: AR will retry on demand if needed
                            print("⚠️ Prefetch model failed for \(model): \(error)")
                        }
                    }
                }
            }
        }
    }
} // <-- Added to properly close GardenWizardView struct

// MARK: - Progress Header

struct WizardProgressHeader: View {
    let currentIndex: Int
    let total: Int
    
    var progress: CGFloat {
        guard total > 0 else { return 0 }
        return CGFloat(currentIndex + 1) / CGFloat(total)
    }
    
    var body: some View {
        VStack(spacing: 10) {
            Text(L10n.f("WIZARD_STEP_PROGRESS_FORMAT", currentIndex + 1, total))
                .font(ArboreFont.scaled(size: 12, weight: .semibold))
                .foregroundColor(ArboreDesign.Colors.textSecondary)
                .tracking(1.2)
                .multilineTextAlignment(.center)
                // Un repère, pas un contenu : il grandit, mais s'arrête à la
                // première taille Accessibilité pour laisser l'écran à la
                // question (accessibilité A13).
                .dynamicTypeSize(...DynamicTypeSize.accessibility1)
            
            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(ArboreDesign.Colors.border)
                        .frame(height: 4)
                    
                    Capsule()
                        .fill(ArboreDesign.Colors.primaryGreen)
                        .frame(width: geometry.size.width * progress, height: 4)
                        .animation(.easeInOut(duration: 0.3), value: progress)
                }
            }
            .frame(height: 4)
        }
    }
}

// MARK: - Squelette d'une étape

/// Une étape du questionnaire : le titre, les choix qui défilent, les boutons
/// en bas.
///
/// Aux tailles de texte Accessibilité, le titre et les boutons prennent à eux
/// seuls toute la hauteur : la liste des choix n'avait plus de place, le titre
/// était coupé, et l'en-tête remontait sous la barre d'état (accessibilité
/// A13 et A14). Tout défile alors d'un seul bloc, boutons compris.
struct WizardStepScaffold<Header: View, Choices: View, Buttons: View>: View {
    var spacing: CGFloat = 24
    @ViewBuilder let header: () -> Header
    @ViewBuilder let choices: () -> Choices
    @ViewBuilder let buttons: () -> Buttons

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        if dynamicTypeSize.isAccessibilitySize {
            ScrollView {
                VStack(spacing: spacing) {
                    header()
                    choices()
                    buttons()
                }
            }
        } else {
            VStack(spacing: spacing) {
                header()
                ScrollView {
                    choices()
                }
                // Toute la hauteur entre le titre et les boutons.
                .frame(maxHeight: .infinity)
                buttons()
            }
        }
    }
}

// MARK: - Button Styles

struct PrimaryWizardButtonStyle: ButtonStyle {
    let isEnabled: Bool
    
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(ArboreDesign.Typography.button)
            .foregroundColor(.white)
            .multilineTextAlignment(.center)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity)
            // Hauteur minimale, pas fixe : au texte le plus grand, le
            // libellé passe à la ligne au lieu d'être coupé (accessibilité A14).
            .frame(minHeight: 52)
            .background(isEnabled ? ArboreDesign.Colors.primaryGreen : ArboreDesign.Colors.textSecondary.opacity(0.35))
            .clipShape(RoundedRectangle(cornerRadius: ArboreDesign.Radius.button, style: .continuous))
            .opacity(configuration.isPressed ? 0.8 : 1.0)
            .scaleEffect(configuration.isPressed ? 0.98 : 1.0)
            .animation(.easeInOut(duration: 0.1), value: configuration.isPressed)
    }
}

struct SecondaryWizardButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(ArboreDesign.Typography.button)
            .foregroundColor(ArboreDesign.Colors.primaryGreen)
            .multilineTextAlignment(.center)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity)
            // Hauteur minimale, pas fixe : au texte le plus grand, le
            // libellé passe à la ligne au lieu d'être coupé (accessibilité A14).
            .frame(minHeight: 50)
            .background(ArboreDesign.Colors.softSurface)
            .clipShape(RoundedRectangle(cornerRadius: ArboreDesign.Radius.button, style: .continuous))
            .opacity(configuration.isPressed ? 0.5 : 1.0)
    }
}

/// Bouton sans fond, en vert de marque : une action possible mais pas
/// principale (UI Kit, bouton « ghost »).
struct GhostWizardButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(ArboreDesign.Typography.button)
            .foregroundColor(ArboreDesign.Colors.primaryGreen)
            .multilineTextAlignment(.center)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity)
            // Hauteur minimale, pas fixe : au texte le plus grand, le
            // libellé passe à la ligne au lieu d'être coupé (accessibilité A14).
            .frame(minHeight: 48)
            .contentShape(Rectangle())
            .opacity(configuration.isPressed ? 0.5 : 1.0)
    }
}

// MARK: - Improved Selectable Card

struct ImprovedSelectableCard: View {
    let isSelected: Bool
    let systemImage: String
    let title: String
    let subtitle: String?
    let gradient: [Color]?
    let action: () -> Void
    
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    
    init(
        isSelected: Bool,
        systemImage: String,
        title: String,
        subtitle: String? = nil,
        gradient: [Color]? = nil,
        action: @escaping () -> Void
    ) {
        self.isSelected = isSelected
        self.systemImage = systemImage
        self.title = title
        self.subtitle = subtitle
        self.gradient = gradient
        self.action = action
    }
    
    private var cardBackground: Color {
        colorScheme == .dark
        ? ArboreDesign.Colors.cardDark
        : ArboreDesign.Colors.cardLight
    }
    
    private var titleColor: Color {
        colorScheme == .dark ? ArboreDesign.Colors.textPrimaryDark : ArboreDesign.Colors.textPrimaryLight
    }
    
    private var subtitleColor: Color {
        colorScheme == .dark ? ArboreDesign.Colors.textSecondaryDark : ArboreDesign.Colors.textSecondaryLight
    }
    
    private var iconBackground: Color {
        colorScheme == .dark
        ? ArboreDesign.Colors.primaryGreen.opacity(0.28)
        : ArboreDesign.Colors.softGreenBackground
    }
    
    var body: some View {
        Button(action: { ArboreFeedback.shared.play(.choix); action() }) {
            Group {
                // Aux tailles Accessibilité, l'icône et la coche passent au-dessus
                // du texte : à côté, elles ne lui laissaient qu'une colonne étroite
                // où les mots se coupaient (« Évite… », accessibilité A14 et A15).
                if dynamicTypeSize.isAccessibilitySize {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            icon
                            Spacer()
                            radio
                        }
                        texts
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    HStack(spacing: 16) {
                        icon
                        texts
                        Spacer()
                        radio
                    }
                }
            }
            .padding(20)
            .background(
                RoundedRectangle(cornerRadius: ArboreDesign.Radius.large, style: .continuous)
                    .fill(cardBackground)
            )
            .overlay(
                RoundedRectangle(cornerRadius: ArboreDesign.Radius.large, style: .continuous)
                    .stroke(isSelected ? ArboreDesign.Colors.primaryGreen : ArboreDesign.Colors.border, lineWidth: isSelected ? 2 : 1)
            )
            .shadow(
                color: isSelected
                    ? ArboreDesign.Colors.primaryGreen.opacity(0.4)
                    : Color.black.opacity(colorScheme == .dark ? 0.6 : 0.05),
                radius: isSelected ? 10 : 4,
                x: 0, y: 2
            )
        }
        .buttonStyle(.plain)
        // La coche ne se voit pas avec VoiceOver : sans ce trait, la carte
        // choisie et les autres s'annonçaient pareil (accessibilité A5).
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var icon: some View {
        ZStack {
            if let gradient = gradient {
                LinearGradient(
                    colors: gradient,
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                .frame(width: 50, height: 50)
                .cornerRadius(12)
            } else {
                iconBackground
                    .frame(width: 50, height: 50)
                    .cornerRadius(12)
            }
            
            // Les noms de la direction artistique v2 commencent par
            // leur patte (`p2-…`, `p2b-…`) ; un symbole SF, jamais.
            // On distingue là-dessus plutôt que d'ajouter un paramètre
            // à la dizaine d'appelants de cette carte.
            if systemImage.hasPrefix("p2") {
                ArboreIcon(systemImage, size: 34)
            } else {
                Image(systemName: systemImage)
                    .font(ArboreFont.scaled(size: 22, weight: .semibold))
                    .foregroundColor(gradient == nil ? ArboreDesign.Colors.primaryGreen : .white)
            }
        }
        // Décorative : le titre de la carte porte le sens. Sans ça, VoiceOver
        // lisait le nom du symbole SF (« soleil max », « feuille ») avant le
        // titre (UI Kit §9).
        .accessibilityHidden(true)
    }

    private var texts: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(ArboreFont.scaled(size: 16, weight: .semibold))
                .foregroundColor(titleColor)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
            
            if let subtitle = subtitle {
                Text(subtitle)
                    .font(ArboreFont.scaled(size: 13))
                    .foregroundColor(subtitleColor)
                    .multilineTextAlignment(.leading)
                    // Le sous-titre explique le choix : il passe à
                    // la ligne autant qu'il faut. Deux lignes au plus
                    // coupaient l'explication de la mesure au sol.
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var radio: some View {
        ZStack {
            Circle()
                // Non coché : contour des champs, 4,0 sur la carte ; le gris
                // à 30 % faisait 1,36 (A31).
                .stroke(isSelected ? ArboreDesign.Colors.primaryGreen : ArboreDesign.Colors.fieldBorder, lineWidth: 2)
                .frame(width: 24, height: 24)
            
            if isSelected {
                Circle()
                    .fill(ArboreDesign.Colors.primaryGreen)
                    .frame(width: 16, height: 16)
                
                Image(systemName: "checkmark")
                    .font(ArboreFont.scaled(size: 10, weight: .bold))
                    .foregroundColor(.white)
            }
        }
        // L'état choisi est annoncé par le trait `.isSelected` de la carte.
        .accessibilityHidden(true)
    }
}

struct StyleCard: View {
    let style: GardenStyle
    let isSelected: Bool
    let action: () -> Void

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var isNoPreference: Bool {
        style == .noPreference
    }

    /// 160 pt sur deux colonnes ; toute la largeur sur une seule aux tailles
    /// Accessibilité, où « Moderne & minimaliste » se coupait au milieu
    /// des mots (accessibilité A14 et A15).
    private var cardWidth: CGFloat? {
        dynamicTypeSize.isAccessibilitySize ? nil : 160
    }

    /// Fond pour "Sans préférence"
    private var noPrefBackground: LinearGradient {
        let top = colorScheme == .dark
            ? Color.white.opacity(0.06)
            : Color.white.opacity(0.9)

        let bottom = colorScheme == .dark
            ? Color.white.opacity(0.02)
            : Color.white

        return LinearGradient(
            colors: [top, bottom],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    private var borderColor: Color {
        if isSelected {
            // Aligné sur `ImprovedSelectableCard` : un seul état sélectionné
            // dans tout le questionnaire.
            return ArboreDesign.Colors.primaryGreen
        } else if isNoPreference {
            return Color.white.opacity(colorScheme == .dark ? 0.18 : 0.25)
        } else {
            return .clear
        }
    }

    private var borderWidth: CGFloat {
        if isSelected { return 2 }
        if isNoPreference { return 1 }
        return 0
    }

    var body: some View {
        Button(action: { ArboreFeedback.shared.play(.choix); action() }) {
            ZStack(alignment: .bottomLeading) {
                // 200 pt au réglage habituel. Aux tailles Accessibilité, la
                // carte grandit avec son titre, qui n'est plus limité en lignes :
                // l'image passe en fond et suit la taille de la carte.
                Color.clear
                    .frame(width: cardWidth, height: dynamicTypeSize.isAccessibilitySize ? nil : 200)

                // --- TEXT AREA ---
                VStack(alignment: .leading, spacing: isNoPreference ? 6 : 2) {

                    // L'étincelle n'est qu'un ornement. Aux tailles
                    // d'accessibilité, le titre occupe seul les 200 pt de la
                    // carte : l'ornement, poussé hors du cadre, n'y laissait
                    // qu'un rectangle vide.
                    if isNoPreference && !dynamicTypeSize.isAccessibilitySize {
                        Image(systemName: "sparkles")
                            .font(ArboreFont.scaled(size: 18, weight: .medium))
                            .foregroundColor(
                                colorScheme == .dark
                                ? Color.white.opacity(0.65)
                                : Color.black.opacity(0.45)
                            )
                    }

                    Text(style.title)
                        .font(ArboreFont.scaled(size: 18, weight: .bold))
                        .foregroundColor(isNoPreference ? (colorScheme == .dark ? ArboreDesign.Colors.textPrimaryDark : ArboreDesign.Colors.textPrimaryLight) : .white)
                        .multilineTextAlignment(.leading)
                        .lineLimitHorsAccessibilite(2)
                }
                .padding(14)
            }
            .frame(maxWidth: cardWidth == nil ? .infinity : nil, minHeight: 200, alignment: .bottomLeading)
            .background {
                // --- BACKGROUND ---
                Group {
                    if isNoPreference {
                        noPrefBackground
                    } else {
                        Image(style.imageName)
                            .resizable()
                            .scaledToFill()
                            .overlay(
                                // Le titre blanc occupe le bas de la carte (au-dessus
                                // de 65 % de la hauteur). Là, le voile atteint au
                                // moins 55 % de noir : 4,7:1 même sur une photo
                                // blanche, contre ~3,4:1 avant (accessibilité A10).
                                // Aux tailles Accessibilité, le titre peut monter jusqu'en
                                // haut de la carte : voile uniforme de 60 %, soit 5,7:1 au
                                // pire, sur une photo blanche.
                                LinearGradient(
                                    stops: dynamicTypeSize.isAccessibilitySize ? [
                                        .init(color: Color.black.opacity(0.6), location: 0.0),
                                        .init(color: Color.black.opacity(0.6), location: 1.0)
                                    ] : [
                                        .init(color: Color.black.opacity(0.0), location: 0.0),
                                        .init(color: Color.black.opacity(0.15), location: 0.45),
                                        .init(color: Color.black.opacity(0.55), location: 0.65),
                                        .init(color: Color.black.opacity(0.75), location: 1.0)
                                    ],
                                    startPoint: .top,
                                    endPoint: .bottom
                                )
                            )
                    }
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
            // `clipShape` coupe le dessin, pas le toucher : la photo en
            // `scaledToFill`, plus large que la carte, captait les appuis de
            // sa voisine (accessibilité A22).
            .contentShape([.interaction, .accessibility], RoundedRectangle(cornerRadius: 24, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .stroke(borderColor, lineWidth: borderWidth)
            )
            .overlay(alignment: .topTrailing) {
                if isSelected {
                    ZStack {
                        Circle()
                            .fill(ArboreDesign.Colors.primaryGreen)
                            .frame(width: 26, height: 26)
                        Image(systemName: "checkmark")
                            .foregroundColor(.white)
                            .font(ArboreFont.scaled(size: 12, weight: .bold))
                    }
                    .padding(10)
                }
            }
            .shadow(
                color: isSelected
                    ? ArboreDesign.Colors.primaryGreen.opacity(0.4)
                    : Color.black.opacity(0.12),
                radius: isSelected ? 12 : 6,
                x: 0, y: 4
            )
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

struct RecapRow: View {
    let systemImage: String
    let title: String
    let value: String
    
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: systemImage)
                .font(ArboreFont.scaled(size: 18, weight: .semibold))
                .foregroundColor(ArboreDesign.Colors.primaryGreen)
                .frame(width: 28, height: 28)
            
            Text(title)
                .font(ArboreFont.scaled(size: 14, weight: .medium))
                .foregroundColor(ArboreDesign.Colors.textSecondary)
            
            Spacer()
            
            Text(value)
                .font(ArboreFont.scaled(size: 14, weight: .semibold))
                .foregroundColor(.primary)
                .multilineTextAlignment(.trailing)
        }
    }
}

// MARK: - Preview

struct QuestionnaireView_Previews: PreviewProvider {
    static var previews: some View {
        NavigationView {
            GardenWizardView(
                uid: "TEST_UID",
                selectedPlants: [],
                onFinish: { _ in print("Wizard completed") }
            )
            .environmentObject(TabRouter()) // ✅ preview
        }
    }
}
