//
//  AISuggestionStepView.swift
//  ArboreUi
//
//  AI-powered garden suggestion step in the wizard.
//  Shows recommended plants with compatibility scores after filter selection.
//

import SwiftUI

struct AISuggestionStepView: View {
    @ObservedObject var state: GardenWizardState
    let allPlants: [Plant]
    /// Dernier step du wizard : à l'activation du CTA, le parent ouvre
    /// `GardenARPlacementView` sur le jardin tout neuf créé au step
    /// `scanMethod`. La sélection de plantes est passée en `selectedPlants`.
    let onPlaceInAR: ([Plant]) -> Void
    let onBack: () -> Void

    /// Plants accepted by the user for the garden
    @Binding var selectedPlants: [Plant]

    @Environment(\.colorScheme) private var colorScheme

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Aux tailles de texte Accessibilité, les trois boutons du bas prennent
    /// plus de la moitié de l'écran : posés par-dessus la liste, ils couvraient
    /// « Tout désélectionner » et le compteur (accessibilité A12). Ils
    /// défilent alors avec la liste, à sa suite.
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    /// Lance l'animation du chargement. Elle doit CHANGER après l'affichage :
    /// liée à `isGenerating`, déjà vrai au premier rendu, elle ne démarrait
    /// jamais, et l'écran paraissait figé.
    @State private var loadingAnimates = false
    @State private var suggestion: GardenSuggestion?
    @State private var isGenerating = true
    @State private var loadingStartedAt = Date()
    @State private var acceptedPlantIds: Set<String> = []
    @State private var showAllPlants = false
    /// Avance d'un cran à chaque plante cochée à la main : c'est le déclencheur
    /// du retour haptique léger. Décocher, « Tout sélectionner » et la
    /// sélection initiale n'y touchent pas.

    // Engine — built inside the background task, so nothing of it is shared
    // across threads.
    private let targetPlantCount = 7

    /// The "AI is thinking" animation has a floor, not an added delay: the
    /// computation runs during it, and we only wait out whatever is left.
    private let generationAnimationFloor: TimeInterval = 1.2

    /// Les étapes dites pendant le chargement. Le calcul est local (aucun
    /// appel serveur) : il compare les réponses du questionnaire au catalogue.
    static let loadingStepKeys = [
        "AI_SUGGESTION_LOADING_STEP_PROFILE",
        "AI_SUGGESTION_LOADING_STEP_CATALOG",
        "AI_SUGGESTION_LOADING_STEP_RANKING"
    ]
    static let loadingStepDuration: TimeInterval = 0.7

    /// L'étape affichée à un instant donné : elle avance, puis reste sur la
    /// dernière tant que le calcul n'a pas fini.
    static func loadingStep(at date: Date, since start: Date) -> Int {
        let elapsed = max(0, date.timeIntervalSince(start))
        return min(loadingStepKeys.count - 1, Int(elapsed / loadingStepDuration))
    }

    /// La sélection de départ des plantes suggérées : AUCUNE. La personne
    /// choisit les siennes, une par une ou avec « Tout sélectionner »
    /// (UI Kit, « Jardin suggéré »).
    static func initialSelection(for suggestion: GardenSuggestion) -> Set<String> { [] }

    // MARK: - Colors

    private var cardBg: Color {
        colorScheme == .dark
            ? Color.white.opacity(0.06)
            : Color.white
    }

    // `.secondary` du système faisait 2,97 sur le fond clair (A24).
    private var subtitleColor: Color {
        ArboreDesign.Colors.textSecondary
    }

    // MARK: - Body

    var body: some View {
        ZStack {
            ArboreDesign.Colors.background.ignoresSafeArea()

            if isGenerating {
                generatingView
            } else if let suggestion = suggestion {
                suggestionResultView(suggestion)
            }
        }
        .safeAreaInset(edge: .bottom) {
            if !isGenerating && !dynamicTypeSize.isAccessibilitySize {
                bottomBar
            }
        }
        .onAppear {
            generateSuggestion()
        }
    }

    // MARK: - Generating Animation

    private var generatingView: some View {
        VStack(spacing: 28) {
            Spacer()

            // Animated plant icon
            ZStack {
                // Outer glow
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [
                                ArboreDesign.Colors.secondaryGreen.opacity(0.3),
                                ArboreDesign.Colors.secondaryGreen.opacity(0.0)
                            ],
                            center: .center,
                            startRadius: 30,
                            endRadius: 80
                        )
                    )
                    .frame(width: 160, height: 160)

                // Rotating ring
                Circle()
                    .trim(from: 0, to: 0.7)
                    .stroke(
                        AngularGradient(
                            colors: [ArboreDesign.Colors.primaryGreen, ArboreDesign.Colors.secondaryGreen, ArboreDesign.Colors.primaryGreen],
                            center: .center
                        ),
                        style: StrokeStyle(lineWidth: 3, lineCap: .round)
                    )
                    .frame(width: 100, height: 100)
                    .rotationEffect(.degrees(loadingAnimates && !reduceMotion ? 360 : 0))
                    .animation(
                        reduceMotion ? nil : .linear(duration: 1.5).repeatForever(autoreverses: false),
                        value: loadingAnimates
                    )

                // Center icon
                Image(systemName: "leaf.fill")
                    .font(ArboreFont.scaled(size: 36, weight: .medium))
                    .foregroundStyle(
                        LinearGradient(
                            colors: [ArboreDesign.Colors.primaryGreen, ArboreDesign.Colors.secondaryGreen],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .scaleEffect(loadingAnimates && !reduceMotion ? 1.1 : 0.95)
                    .animation(
                        reduceMotion ? nil : .easeInOut(duration: 0.8).repeatForever(autoreverses: true),
                        value: loadingAnimates
                    )
            }
            .accessibilityHidden(true)
            .onAppear { loadingAnimates = true }

            VStack(spacing: 10) {
                Text(L10n.t("AI_SUGGESTION_LOADING_TITLE"))
                    .font(ArboreFont.scaled(size: 24, weight: .bold))
                    .foregroundColor(colorScheme == .dark ? .white : .primary)

                Text(L10n.f("AI_SUGGESTION_LOADING_SUBTITLE_FORMAT", allPlants.count))
                    .font(ArboreFont.scaled(size: 15))
                    .foregroundColor(subtitleColor)
                    .multilineTextAlignment(.center)
                    .lineSpacing(3)

                // Ce qui se passe, étape par étape. Le texte change même quand
                // « Réduire les animations » fige l'anneau : l'écran ne paraît
                // jamais bloqué.
                TimelineView(.periodic(from: .now, by: Self.loadingStepDuration)) { context in
                    let step = Self.loadingStep(at: context.date, since: loadingStartedAt)
                    Text(L10n.t(Self.loadingStepKeys[step]))
                        .font(ArboreFont.scaled(size: 14, weight: .medium))
                        .foregroundColor(ArboreDesign.Colors.primaryGreen)
                        .multilineTextAlignment(.center)
                        .id(step)
                        .transition(.opacity)
                        .animation(.easeInOut(duration: 0.25), value: step)
                }
                .padding(.top, 4)
            }
            .accessibilityElement(children: .combine)

            Spacer()
        }
        .padding(.horizontal, 24)
    }

    // MARK: - Suggestion Result

    private func suggestionResultView(_ suggestion: GardenSuggestion) -> some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 20) {

                // Header
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 10) {
                        Image(systemName: "sparkles")
                            .font(ArboreFont.scaled(size: 22, weight: .semibold))
                            .foregroundColor(ArboreDesign.Colors.secondaryGreen)
                            .accessibilityHidden(true)

                        Text(L10n.t("AI_SUGGESTION_RESULT_TITLE"))
                            .accessibilityAddTraits(.isHeader)
                            .font(ArboreFont.scaled(size: 28, weight: .bold))
                            .foregroundColor(colorScheme == .dark ? .white : .primary)
                    }

                    Text(suggestion.summary.components(separatedBy: "\n").first ?? "")
                        .font(ArboreFont.scaled(size: 15))
                        .foregroundColor(subtitleColor)
                        .lineSpacing(3)
                }
                .padding(.top, 12)

                // « Tout sélectionner » sous le texte, avant les plantes (UI Kit
                // v0.19, « Jardin suggéré »).
                AccessibleHStack(spacing: 12, stackedSpacing: 8) {
                    Button {
                        withAnimation(.easeInOut(duration: 0.3)) {
                            if acceptedPlantIds.count == suggestion.plants.count {
                                acceptedPlantIds.removeAll()
                            } else {
                                acceptedPlantIds = Set(suggestion.plants.map(\.plant.id))
                            }
                        }
                    } label: {
                        let allSelected = acceptedPlantIds.count == suggestion.plants.count
                        HStack(spacing: 6) {
                            Image(systemName: allSelected ? "checkmark.circle.fill" : "circle")
                                .font(ArboreFont.scaled(size: 16))
                            Text(L10n.t(allSelected ? "AI_SUGGESTION_DESELECT_ALL" : "AI_SUGGESTION_SELECT_ALL"))
                                .font(ArboreFont.scaled(size: 14, weight: .medium))
                        }
                        .foregroundColor(ArboreDesign.Colors.primaryGreen)
                        // 44 pt de haut au moins (A32).
                        .zoneDeToucherMinimale()
                    }

                    if !dynamicTypeSize.isAccessibilitySize {
                        Spacer()
                    }

                    Text(L10n.f("AI_SUGGESTION_SELECTED_COUNT_FORMAT", acceptedPlantIds.count))
                        .font(ArboreFont.scaled(size: 13, weight: .medium))
                        .foregroundColor(subtitleColor)
                }
                .padding(.horizontal, 4)

                // Confidence badge
                confidenceBadge(score: suggestion.confidenceScore)

                // Plant cards
                VStack(spacing: 12) {
                    let plantsToShow = showAllPlants ? suggestion.plants : Array(suggestion.plants.prefix(5))

                    ForEach(Array(plantsToShow.enumerated()), id: \.element.id) { index, suggested in
                        SuggestedPlantCard(
                            suggested: suggested,
                            isAccepted: acceptedPlantIds.contains(suggested.plant.id),
                            index: index
                        ) {
                            togglePlant(suggested.plant)
                        }
                        .transition(.asymmetric(
                            insertion: .move(edge: .bottom).combined(with: .opacity),
                            removal: .opacity
                        ))
                    }

                    if suggestion.plants.count > 5 && !showAllPlants {
                        Button {
                            withAnimation(.spring(response: 0.4, dampingFraction: 0.85)) {
                                showAllPlants = true
                            }
                        } label: {
                            HStack(spacing: 8) {
                            Text(L10n.f("AI_SUGGESTION_SEE_OTHERS_FORMAT", suggestion.plants.count - 5))
                                    .font(ArboreFont.scaled(size: 15, weight: .semibold))
                                Image(systemName: "chevron.down")
                                    .font(ArboreFont.scaled(size: 12, weight: .bold))
                            }
                            .foregroundColor(ArboreDesign.Colors.primaryGreen)
                            .padding(.vertical, 14)
                            .frame(maxWidth: .infinity)
                            .background(
                                RoundedRectangle(cornerRadius: 16, style: .continuous)
                                    .stroke(ArboreDesign.Colors.primaryGreen.opacity(0.3), lineWidth: 1.5)
                            )
                        }
                    }
                }

                // Aux tailles Accessibilité, les boutons défilent à la suite
                // des plantes, sans fond ni fondu : la liste est déjà dans la
                // marge de 24 pt, rien à compenser.
                if dynamicTypeSize.isAccessibilitySize {
                    bottomBarButtons
                        .padding(.top, 12)
                        .padding(.bottom, 32)
                } else {
                    Spacer(minLength: 120)
                }
            }
            .padding(.horizontal, 24)
        }
    }

    /// Couleur d'un score de compatibilité, chiffre et anneau. Des couleurs
    /// de texte : clair 5,34 / 5,22 / 5,51 sur une carte, contre 2,42 / 2,20 /
    /// 3,55 avec `secondaryGreen`, l'orange et le rouge du système (A24).
    static func couleurDuScore(_ score: Double) -> Color {
        if score > 0.75 { return ArboreDesign.Colors.successText }
        if score > 0.5 { return ArboreDesign.Colors.warningText }
        return ArboreDesign.Colors.dangerText
    }

    // MARK: - Confidence Badge

    private func confidenceBadge(score: Double) -> some View {
        let percentage = Int(score * 100)
        let niveau = score > 0.75 ? L10n.t("AI_SUGGESTION_COMPATIBILITY_EXCELLENT")
            : score > 0.5 ? L10n.t("AI_SUGGESTION_COMPATIBILITY_GOOD")
            : L10n.t("AI_SUGGESTION_COMPATIBILITY_MODERATE")
        let color = Self.couleurDuScore(score)

        return HStack(spacing: 10) {
            ZStack {
                Circle()
                    .stroke(color.opacity(0.2), lineWidth: 3)
                    .frame(width: 36, height: 36)

                Circle()
                    .trim(from: 0, to: score)
                    .stroke(color, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                    .frame(width: 36, height: 36)
                    .rotationEffect(.degrees(-90))

                Text("\(percentage)")
                    .font(ArboreFont.scaled(size: 11, weight: .bold, design: .rounded))
                    .foregroundColor(color)
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(L10n.t("AI_SUGGESTION_COMPATIBILITY_TITLE"))
                    .font(ArboreFont.scaled(size: 13, weight: .semibold))
                    .foregroundColor(colorScheme == .dark ? .white : .primary)

                Text(niveau)
                    .font(ArboreFont.scaled(size: 12))
                    .foregroundColor(subtitleColor)
            }
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(cardBg)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(color.opacity(0.2), lineWidth: 1)
        )
        // Une seule lecture : « Compatibilité globale, 0 %, Compatibilité
        // modérée ». VoiceOver lisait le titre, le chiffre seul, puis le
        // niveau, en trois arrêts (A30).
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L10n.t("AI_SUGGESTION_COMPATIBILITY_TITLE"))
        .accessibilityValue(Self.valeurDeCompatibilite(pourcentage: percentage, niveau: niveau))
    }

    /// « 72 %, Bonne compatibilité », dans la langue de l'app.
    static func valeurDeCompatibilite(pourcentage: Int, niveau: String, locale: Locale = AppLocale.current) -> String {
        let taux = (Double(pourcentage) / 100).formatted(.percent.precision(.fractionLength(0)).locale(locale))
        return "\(taux), \(niveau)"
    }

    // MARK: - Bottom Bar

    /// Les boutons seuls : posés en barre fixe (`bottomBar`) au réglage
    /// habituel, à la fin du défilement aux tailles Accessibilité.
    private var bottomBarButtons: some View {
        VStack(spacing: 12) {
            // Le bouton principal compte les plantes cochées. Sans plante
            // cochée, il disparaît : « Continuer sans plantes » reste seul
            // (UI Kit v0.19, « Jardin suggéré »).
            if !acceptedPlantIds.isEmpty {
                Button(action: { continueToAR(with: acceptedPlantsForPlacement()) }) {
                    HStack {
                        Text(L10n.plural("AI_SUGGESTION_PLACE_PLANTS", acceptedPlantIds.count))
                        Image(systemName: "arkit")
                    }
                }
                .buttonStyle(PrimaryWizardButtonStyle(isEnabled: true))
                .transition(.opacity)
            }

            Button(L10n.t("AI_SUGGESTION_CONTINUE_WITHOUT_PLANTS")) { continueToAR(with: []) }
                .buttonStyle(GhostWizardButtonStyle())

            Button(L10n.t("COMMON_BACK")) { onBack() }
                .buttonStyle(SecondaryWizardButtonStyle())
        }
        .animation(.easeInOut(duration: 0.2), value: acceptedPlantIds.isEmpty)
    }

    private var bottomBar: some View {
        bottomBarButtons
        .padding(.horizontal, 24)
        .padding(.top, 12)
        .padding(.bottom, 32)
        // Fond de la barre, aligné sur `.fadebar` du UI Kit (« Jardin
        // suggéré ») : la zone des boutons est OPAQUE, et seul un fondu de
        // 40 pt au-dessus d'elle laisse deviner les cartes qui défilent.
        // L'ancien dégradé, figé à 180 pt et centré, restait presque
        // transparent derrière « Continuer sans plantes » dès que la barre
        // comptait trois boutons : le texte se superposait aux cartes.
        .background {
            ArboreDesign.Colors.background
                .ignoresSafeArea(edges: .bottom)
        }
        .overlay(alignment: .top) {
            LinearGradient(
                colors: [ArboreDesign.Colors.background.opacity(0), ArboreDesign.Colors.background],
                startPoint: .top,
                endPoint: .bottom
            )
            .frame(height: Self.fondBarreHauteur)
            .offset(y: -Self.fondBarreHauteur)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }

    /// Hauteur du fondu au-dessus de la barre (`.fadebar` : padding-top 40px).
    static let fondBarreHauteur: CGFloat = 40

    // MARK: - Actions

    /// Explicitly main-actor bound so the `Task` below inherits that context:
    /// the detached work is the only part that leaves the main thread, and the
    /// `@State` mutations that follow are guaranteed to come back to it.
    @MainActor
    private func generateSuggestion() {
        isGenerating = true
        loadingStartedAt = Date()

        // Build the wizard DTO from current state
        let dto = GardenSiteProfileResolver.wizardByPersistingResolvedProfile(GardenWizardDTO(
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
        ))

        // This used to run on the main thread behind a 1.2 s delay, under a
        // comment claiming the computation took under 50 ms. The first real
        // Sentry event measured 2 000 ms on an iPhone 17 Pro (#499): ranking
        // the whole catalog is not view work, and older hardware fares worse.
        let plants = allPlants
        let locale = Locale.current.language.languageCode?.identifier ?? "fr"
        let count = targetPlantCount
        let floor = generationAnimationFloor

        Task {
            let startedAt = Date()

            let result = await Task.detached(priority: .userInitiated) {
                GardenSuggestionEngine(targetPlantCount: count)
                    .suggest(from: dto, plants: plants, locale: locale)
            }.value

            let remaining = floor - Date().timeIntervalSince(startedAt)
            if remaining > 0 {
                try? await Task.sleep(nanoseconds: UInt64(remaining * 1_000_000_000))
            }

            withAnimation(.spring(response: 0.5, dampingFraction: 0.85)) {
                self.suggestion = result
                // Rien n'est coché d'office : c'est à la personne de choisir.
                self.acceptedPlantIds = Self.initialSelection(for: result)
                self.isGenerating = false
            }
        }
    }

    private func togglePlant(_ plant: Plant) {
        withAnimation(.easeInOut(duration: 0.2)) {
            if acceptedPlantIds.contains(plant.id) {
                acceptedPlantIds.remove(plant.id)
            } else {
                acceptedPlantIds.insert(plant.id)
                ArboreFeedback.shared.play(.suggestionCochee)
            }
        }
    }

    private func continueToAR(with plants: [Plant]) {
        selectedPlants = plants
        onPlaceInAR(plants)
    }

    private func acceptedPlantsForPlacement() -> [Plant] {
        guard let suggestion else { return [] }
        return suggestion.plants
            .filter { acceptedPlantIds.contains($0.plant.id) }
            .map(\.plant)
    }
}

// MARK: - Suggested Plant Card

struct SuggestedPlantCard: View {
    let suggested: SuggestedPlant
    let isAccepted: Bool
    let index: Int
    let onToggle: () -> Void

    @Environment(\.colorScheme) private var colorScheme
    @State private var appeared = false

    private var cardBg: Color {
        colorScheme == .dark
            ? Color.white.opacity(0.06)
            : Color.white
    }

    private var scoreColor: Color {
        AISuggestionStepView.couleurDuScore(suggested.score)
    }

    var body: some View {
        Button(action: onToggle) {
            HStack(spacing: 14) {
                // Plant thumbnail
                plantThumbnail

                // Info
                VStack(alignment: .leading, spacing: 4) {
                    Text(suggested.plant.displayName)
                        .font(ArboreFont.scaled(size: 16, weight: .semibold))
                        .foregroundColor(colorScheme == .dark ? .white : .primary)
                        .lineLimit(1)

                    Text(suggested.plant.type)
                        .font(ArboreFont.scaled(size: 12))
                        .foregroundColor(ArboreDesign.Colors.textSecondary)
                        .lineLimit(1)

                    // Reasons (first one)
                    if let reason = suggested.reasons.first {
                        Text(reason)
                            .font(ArboreFont.scaled(size: 11, weight: .medium))
                            .foregroundColor(ArboreDesign.Colors.primaryGreen)
                            .lineLimit(1)
                    }
                }

                Spacer()

                // Score + checkbox
                VStack(spacing: 8) {
                    // Score ring
                    ZStack {
                        Circle()
                            .stroke(scoreColor.opacity(0.2), lineWidth: 2.5)
                            .frame(width: 32, height: 32)

                        Circle()
                            .trim(from: 0, to: suggested.score)
                            .stroke(scoreColor, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                            .frame(width: 32, height: 32)
                            .rotationEffect(.degrees(-90))

                        Text("\(Int(suggested.score * 100))")
                            .font(ArboreFont.scaled(size: 9, weight: .bold, design: .rounded))
                            .foregroundColor(scoreColor)
                    }

                    // Checkbox
                    ZStack {
                        Circle()
                            .stroke(
                                // Contour des champs : 4,0 sur la carte (A31).
                                isAccepted ? ArboreDesign.Colors.primaryGreen : ArboreDesign.Colors.fieldBorder,
                                lineWidth: 2
                            )
                            .frame(width: 22, height: 22)

                        if isAccepted {
                            Circle()
                                .fill(ArboreDesign.Colors.primaryGreen)
                                .frame(width: 14, height: 14)

                            Image(systemName: "checkmark")
                                .font(ArboreFont.scaled(size: 8, weight: .bold))
                                .foregroundColor(.white)
                        }
                    }
                }
            }
            .padding(14)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(cardBg)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(
                        isAccepted ? ArboreDesign.Colors.primaryGreen.opacity(0.4) : Color.clear,
                        lineWidth: 1.5
                    )
            )
            .shadow(
                color: isAccepted
                    ? ArboreDesign.Colors.primaryGreen.opacity(0.15)
                    : Color.black.opacity(colorScheme == .dark ? 0.4 : 0.05),
                radius: isAccepted ? 8 : 4,
                x: 0, y: 2
            )
        }
        .buttonStyle(.plain)
        .opacity(appeared ? 1 : 0)
        .offset(y: appeared ? 0 : 20)
        .onAppear {
            withAnimation(.spring(response: 0.5, dampingFraction: 0.85).delay(Double(index) * 0.08)) {
                appeared = true
            }
        }
    }

    // MARK: - Plant Thumbnail

    @ViewBuilder
    private var plantThumbnail: some View {
        if let url = suggested.plant.currentThumbnailURL {
            AsyncImage(url: url) { phase in
                switch phase {
                case .success(let image):
                    image
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                        .frame(width: 52, height: 52)
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))

                case .failure:
                    plantPlaceholder

                case .empty:
                    ProgressView()
                        .frame(width: 52, height: 52)

                @unknown default:
                    plantPlaceholder
                }
            }
        } else {
            plantPlaceholder
        }
    }

    private var plantPlaceholder: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(ArboreDesign.Colors.primaryGreen.opacity(0.1))
                .frame(width: 52, height: 52)

            Image(systemName: "leaf.fill")
                .font(ArboreFont.scaled(size: 20))
                .foregroundColor(ArboreDesign.Colors.primaryGreen.opacity(0.5))
        }
    }
}

// MARK: - Category Badge (unused for now, available for future use)

struct PlantCategoryBadge: View {
    let category: SuggestedPlant.PlantCategory

    var icon: String {
        switch category {
        case .tall: return "arrow.up"
        case .medium: return "arrow.left.and.right"
        case .low: return "arrow.down"
        case .groundCover: return "rectangle.fill"
        case .climbing: return "arrow.up.right"
        }
    }

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: icon)
                .font(ArboreFont.scaled(size: 9, weight: .bold))
            Text(category.displayName)
                .font(ArboreFont.scaled(size: 10, weight: .semibold))
        }
        .foregroundColor(ArboreDesign.Colors.primaryGreen)
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(
            Capsule()
                .fill(ArboreDesign.Colors.primaryGreen.opacity(0.1))
        )
    }
}
