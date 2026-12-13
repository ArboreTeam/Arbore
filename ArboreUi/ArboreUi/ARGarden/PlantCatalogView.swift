import SwiftUI

struct PlantCatalogARView: View {
    let placementMode: ARPlacementMode
    let wizard: GardenWizardDTO
    /// Hauteur de la feuille quand le catalogue est présenté dans une feuille
    /// à deux hauteurs (vue RA). `nil` : présentation plein écran, inchangée.
    var sheetDetent: Binding<PresentationDetent>? = nil
    let onSelect: (Plant) -> Void

    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var themeManager: ThemeManager

    @State private var searchText = ""
    @State private var catalogEntries: [PlantCatalogEntry] = []
    @State private var isLoading = true
    @State private var errorMessage: String?
    @State private var detailPlant: Plant?
    @State private var suitabilityPlant: Plant?
    @State private var scope: PlantCatalogScope = .adapted
    @State private var filters = PlantCatalogFilters()
    @State private var showFilters = false
    /// Vrai dès que l'utilisateur a choisi lui-même un onglet : la feuille ne
    /// le change alors plus à sa place.
    @State private var userPickedScope = false

    /// À mi-hauteur, la feuille montre l'essentiel : la RA reste visible.
    private var isCompactSheet: Bool {
        sheetDetent?.wrappedValue == .medium
    }

    private let columns: [GridItem] = [
        GridItem(.flexible(), spacing: 16),
        GridItem(.flexible(), spacing: 16)
    ]

    private func resultsTitle(count: Int) -> String {
        let key = count == 1 ? "CATALOG_RESULTS_SINGLE" : "CATALOG_RESULTS_PLURAL"
        return String(format: NSLocalizedString(key, comment: "Catalog result count"), count)
    }

    private var evaluator: PlantSuitabilityEvaluator {
        PlantSuitabilityEvaluator(wizard: wizard)
    }

    private var filteredEntries: [PlantCatalogEntry] {
        var list = catalogEntries

        if !filters.isEmpty {
            list = list.filter { filters.matches($0.traits) }
        }

        // Politique de CETTE surface — ce que l'utilisateur parcourt.
        //
        // Le prédicat vit dans `Plant.safetyOutcome(for:)` et ne dépend
        // d'aucun écran ; ce qu'on en fait dépend de celui-ci. Ici :
        //
        //   `.conflict`     masquée. L'utilisateur vient de déclarer la
        //                   contrainte dans le questionnaire : lui proposer
        //                   l'inverse rompt une promesse, et les conséquences
        //                   ne sont pas les siennes mais celles de son animal
        //                   ou de son enfant.
        //   `.undetermined` visible, et marquée par son badge de compatibilité.
        //                   L'incertitude est la NÔTRE, pas celle de la plante :
        //                   44 fiches du catalogue sont dans ce cas. Les
        //                   masquer priverait d'autant de choix tout en cachant
        //                   notre propre trou de données.
        //
        // Jusqu'ici cette surface n'appliquait RIEN en portée « tout » : une
        // plante toxique y était listée sans que la contrainte déclarée ne
        // change quoi que ce soit (#783).
        let safetyRequirement = Plant.HouseholdSafetyRequirement(wizardSafety: wizard.safety)
        if !safetyRequirement.isEmpty {
            list = list.filter { $0.plant.isAdmitted(by: .browsable, requirement: safetyRequirement) }
        }

        if scope == .adapted {
            list = list.filter { $0.suitability.isRecommended }
        }

        if !normalizedSearch.isEmpty {
            list = list.filter { matchesSearch($0) }
        }

        // catalogEntries is sorted once when the index is built. Filtering
        // preserves that order, so sorting again during rendering is wasteful.
        return list
    }

    private var quickFilters: [PlantCatalogQuickPreference] {
        [.flowering, .compact, .easyCare]
    }

    var body: some View {
        NavigationStack {
            catalogPage
                .navigationBarHidden(true)
                .sheet(item: $detailPlant) { plant in
                    PlantDetailView(plantID: plant.id, previewPlant: plant)
                }
                .sheet(item: $suitabilityPlant) { plant in
                    PlantSuitabilityDetailSheet(
                        plant: plant,
                        suitability: evaluator.evaluate(plant),
                        onPlace: { selectAndDismiss(plant) },
                        onViewDetails: { showPlantDetailsAfterSuitabilitySheet(plant) }
                    )
                    .environmentObject(themeManager)
                }
                .sheet(isPresented: $showFilters) {
                    PlantCatalogPreferenceSheet(
                        currentFilters: filters,
                        wizard: wizard,
                        placementMode: placementMode,
                        resultCount: { candidateFilters in
                            catalogEntries.filter { entry in
                                candidateFilters.matches(entry.traits)
                                    && (scope == .all || entry.suitability.isRecommended)
                                    && matchesSearch(entry)
                            }.count
                        },
                        onApply: { filters = $0 }
                    )
                    .environmentObject(themeManager)
                }
                .onAppear {
                    if catalogEntries.isEmpty {
                        fetchPlants()
                    }
                }
                .onChange(of: sheetDetent?.wrappedValue) { previous, current in
                    // Tirée en haut depuis la mi-hauteur : c'est le catalogue
                    // complet qu'on est venu chercher, sauf choix explicite.
                    if previous == .medium, current == .large, !userPickedScope {
                        scope = .all
                    }
                }
        }
    }

    private var catalogPage: some View {
        let displayedEntries = filteredEntries

        return ZStack {
            ArboreDesign.Colors.background.ignoresSafeArea()

            VStack(spacing: 0) {
                catalogHeader
                    .padding(.horizontal, 20)
                    // En feuille, laisser la place de la poignée.
                    .padding(.top, sheetDetent == nil ? 6 : 22)
                    .padding(.bottom, 12)

                searchBar
                    .padding(.horizontal, 20)
                    .padding(.bottom, 10)

                scopePicker
                    .padding(.horizontal, 20)
                    .padding(.bottom, 10)

                if isCompactSheet {
                    // Mi-hauteur : pas de filtres rapides ni de compteur, mais
                    // la piste pour les trouver.
                    Text(L10n.t("AR_CATALOG_SHEET_PULL_UP_HINT"))
                        .font(.system(size: 12, weight: .medium, design: .rounded))
                        .foregroundColor(ArboreDesign.Colors.textSecondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 20)
                        .padding(.bottom, 10)
                } else {
                    quickFilterBar
                        .padding(.bottom, 12)

                    HStack {
                        modeBadge
                        Spacer(minLength: 10)
                        Text(resultsTitle(count: displayedEntries.count))
                            .font(.caption)
                            .fontWeight(.medium)
                            .foregroundColor(ArboreDesign.Colors.textSecondary)
                    }
                    .padding(.horizontal, 20)
                    .padding(.bottom, 16)
                }

                content(entries: displayedEntries)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }

    private var catalogHeader: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(L10n.t("AR_PLANT_CATALOG_TITLE"))
                    .font(.system(size: isCompactSheet ? 20 : 28, weight: .bold, design: .rounded))
                    .foregroundColor(ArboreDesign.Colors.textPrimary)
                    .lineLimit(2)
                    .minimumScaleFactor(0.78)
            }

            Spacer()

            Button { dismiss() } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(ArboreDesign.Colors.textPrimary)
                    .frame(width: 42, height: 42)
                    .background(ArboreDesign.Colors.card)
                    .clipShape(RoundedRectangle(cornerRadius: ArboreDesign.Radius.medium, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: ArboreDesign.Radius.medium, style: .continuous)
                            .stroke(ArboreDesign.Colors.border.opacity(0.85), lineWidth: 1)
                    )
                    .shadow(color: Color.black.opacity(0.05), radius: 10, x: 0, y: 5)
            }
            .buttonStyle(.plain)
        }
    }

    private var modeBadge: some View {
        Label(L10n.f("AR_PLANT_CATALOG_MODE_BADGE_FORMAT", placementMode.label), systemImage: placementMode.icon)
            .font(.system(size: 12, weight: .bold, design: .rounded))
            .foregroundColor(ArboreDesign.Colors.primaryGreen)
            .padding(.horizontal, 12)
            .frame(height: 34)
            .background(ArboreDesign.Colors.primaryGreen.opacity(0.10))
            .clipShape(RoundedRectangle(cornerRadius: ArboreDesign.Radius.button, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: ArboreDesign.Radius.button, style: .continuous)
                    .stroke(ArboreDesign.Colors.primaryGreen.opacity(0.22), lineWidth: 1)
            )
    }

    private var searchBar: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 18, weight: .semibold))
                .foregroundColor(ArboreDesign.Colors.textSecondary)

            TextField(L10n.t("AR_PLANT_CATALOG_SEARCH_PLACEHOLDER"), text: $searchText)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled(true)
                .foregroundColor(ArboreDesign.Colors.textPrimary)

            if !searchText.isEmpty {
                Button { searchText = "" } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundColor(ArboreDesign.Colors.textSecondary)
                }
                .buttonStyle(.plain)
            }

            Rectangle()
                .fill(ArboreDesign.Colors.border.opacity(0.8))
                .frame(width: 1, height: 24)

            Button { showFilters = true } label: {
                ZStack(alignment: .topTrailing) {
                    Image(systemName: "slider.horizontal.3")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundColor(filters.isEmpty ? ArboreDesign.Colors.textSecondary : ArboreDesign.Colors.primaryGreen)
                        .frame(width: 34, height: 34)

                    if filters.count > 0 {
                        Text("\(filters.count)")
                            .font(.system(size: 9, weight: .bold, design: .rounded))
                            .foregroundColor(.white)
                            .frame(minWidth: 16, minHeight: 16)
                            .background(ArboreDesign.Colors.primaryGreen)
                            .clipShape(Circle())
                    }
                }
            }
            .buttonStyle(.plain)
            .accessibilityLabel(L10n.t("AR_CATALOG_FILTERS_TITLE"))
        }
        .padding(.vertical, 10)
        .padding(.horizontal, 16)
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(ArboreDesign.Colors.card)
                .shadow(color: Color.black.opacity(0.05), radius: 10, x: 0, y: 5)
        )
    }

    private var scopePicker: some View {
        Picker(L10n.t("AR_CATALOG_SCOPE_ACCESSIBILITY"), selection: Binding(
            get: { scope },
            set: {
                if $0 != scope { ArboreFeedback.shared.play(.choix) }
                userPickedScope = true
                scope = $0
            }
        )) {
            Text(L10n.t("AR_CATALOG_SCOPE_ADAPTED")).tag(PlantCatalogScope.adapted)
            Text(L10n.t("AR_CATALOG_SCOPE_ALL")).tag(PlantCatalogScope.all)
        }
        .pickerStyle(.segmented)
        .tint(ArboreDesign.Colors.primaryGreen)
    }

    private var quickFilterBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(quickFilters) { filter in
                    PlantCatalogQuickChip(
                        preference: filter,
                        isSelected: isQuickPreferenceSelected(filter)
                    ) {
                        withAnimation(.easeInOut(duration: 0.18)) {
                            toggleQuickPreference(filter)
                        }
                    }
                }

                Button { showFilters = true } label: {
                    HStack(spacing: 6) {
                        Text(L10n.t("AR_CATALOG_FILTER_MORE"))
                        Image(systemName: "chevron.right")
                            .font(.system(size: 10, weight: .bold))
                    }
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundColor(ArboreDesign.Colors.textSecondary)
                    .padding(.horizontal, 13)
                    .frame(height: 36)
                    .background(ArboreDesign.Colors.card)
                    .clipShape(Capsule())
                    .overlay(Capsule().stroke(ArboreDesign.Colors.border.opacity(0.8), lineWidth: 1))
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 20)
        }
    }

    private func content(entries: [PlantCatalogEntry]) -> some View {
        Group {
            if isLoading {
                VStack(spacing: 10) {
                    Spacer()
                    ProgressView().tint(ArboreDesign.Colors.primaryGreen)
                    Text(L10n.t("COMMON_LOADING"))
                        .foregroundColor(ArboreDesign.Colors.textSecondary)
                    Spacer()
                }
            } else if let errorMessage {
                VStack(spacing: 14) {
                    Spacer()
                    Image(systemName: "wifi.exclamationmark")
                        .font(.system(size: 28, weight: .semibold))
                        .foregroundColor(ArboreDesign.Colors.textSecondary)
                    Text(errorMessage)
                        .font(.system(size: 14, weight: .medium, design: .rounded))
                        .foregroundColor(ArboreDesign.Colors.textSecondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 20)
                    Button(L10n.t("COMMON_RETRY")) { fetchPlants(forceRefresh: true) }
                        .font(.system(size: 14, weight: .bold, design: .rounded))
                        .foregroundColor(.white)
                        .padding(.horizontal, 18)
                        .frame(height: 42)
                        .background(ArboreDesign.Colors.primaryGreen)
                        .clipShape(RoundedRectangle(cornerRadius: ArboreDesign.Radius.button, style: .continuous))
                    Spacer()
                }
            } else {
                ScrollView(showsIndicators: false) {
                    if entries.isEmpty {
                        VStack(spacing: 14) {
                            Spacer(minLength: 60)
                            Image(systemName: scope == .adapted ? "leaf.circle" : placementMode.icon)
                                .font(.system(size: 28, weight: .semibold))
                                .foregroundColor(ArboreDesign.Colors.textSecondary)
                            Text(emptyStateTitle)
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundColor(ArboreDesign.Colors.textSecondary)
                                .multilineTextAlignment(.center)
                                .padding(.horizontal, 20)

                            if scope == .adapted {
                                Button(L10n.t("AR_CATALOG_SHOW_ALL_PLANTS")) {
                                    withAnimation(.easeInOut(duration: 0.18)) { scope = .all }
                                }
                                .buttonStyle(.borderedProminent)
                                .tint(ArboreDesign.Colors.primaryGreen)
                            } else if !filters.isEmpty {
                                Button(L10n.t("AR_CATALOG_RESET_FILTERS")) {
                                    withAnimation(.easeInOut(duration: 0.18)) { filters = PlantCatalogFilters() }
                                }
                                .buttonStyle(.bordered)
                                .tint(ArboreDesign.Colors.primaryGreen)
                            }
                        }
                    } else {
                        LazyVGrid(columns: columns, spacing: 20) {
                            ForEach(entries) { entry in
                                ZStack(alignment: .topLeading) {
                                    Button {
                                        choose(entry)
                                    } label: {
                                        PlantCard(plant: entry.plant)
                                    }
                                    .buttonStyle(.plain)

                                    Button {
                                        suitabilityPlant = entry.plant
                                    } label: {
                                        PlantSuitabilityBadge(suitability: entry.suitability)
                                    }
                                    .buttonStyle(.plain)
                                    .padding(10)
                                }
                                .contextMenu {
                                    Button {
                                        choose(entry)
                                    } label: {
                                        Label(L10n.t("AR_PLANT_CATALOG_PLACE"), systemImage: "plus")
                                    }

                                    Button {
                                        detailPlant = entry.plant
                                    } label: {
                                        Label(L10n.t("AR_PLANT_CATALOG_VIEW_DETAILS"), systemImage: "info.circle")
                                    }
                                }
                            }
                        }
                        .padding(.horizontal, 20)
                        .padding(.top, 10)
                        .padding(.bottom, 40)
                    }
                }
            }
        }
    }

    private var emptyStateTitle: String {
        if scope == .adapted {
            return L10n.t("AR_CATALOG_NO_ADAPTED_PLANTS")
        }
        if !filters.isEmpty || !searchText.isEmpty {
            return L10n.t("AR_CATALOG_NO_FILTER_RESULTS")
        }
        return L10n.t("AR_PLANT_CATALOG_NO_COMPATIBLE_PLANTS")
    }

    private var normalizedSearch: String {
        searchText
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .folding(options: [.diacriticInsensitive, .caseInsensitive], locale: .current)
            .lowercased()
    }

    /// La recherche par texte reste, et c'est le seul `contains` légitime de
    /// cet écran : il apparie ce que l'utilisateur TAPE, pas ce que nos
    /// propres données affirment (#792).
    private func matchesSearch(_ entry: PlantCatalogEntry) -> Bool {
        normalizedSearch.isEmpty || entry.searchText.contains(normalizedSearch)
    }

    private func isQuickPreferenceSelected(_ preference: PlantCatalogQuickPreference) -> Bool {
        switch preference {
        case .flowering:
            return filters.appearances.contains(.flowering)
        case .compact:
            return filters.scale == .compact
        case .easyCare:
            return filters.careLevel == .minimal
        }
    }

    private func toggleQuickPreference(_ preference: PlantCatalogQuickPreference) {
        switch preference {
        case .flowering:
            if filters.appearances.contains(.flowering) {
                filters.appearances.remove(.flowering)
            } else {
                filters.appearances.insert(.flowering)
            }
        case .compact:
            filters.scale = filters.scale == .compact ? nil : .compact
        case .easyCare:
            filters.careLevel = filters.careLevel == .minimal ? nil : .minimal
        }
    }

    private func choose(_ entry: PlantCatalogEntry) {
        if scope == .all && entry.suitability.level == .unsuitable {
            suitabilityPlant = entry.plant
        } else {
            selectAndDismiss(entry.plant)
        }
    }

    private func selectAndDismiss(_ plant: Plant) {
        suitabilityPlant = nil
        onSelect(plant)
        dismiss()
    }

    private func showPlantDetailsAfterSuitabilitySheet(_ plant: Plant) {
        suitabilityPlant = nil
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
            detailPlant = plant
        }
    }

    private func fetchPlants(forceRefresh: Bool = false) {
        isLoading = true
        errorMessage = nil

        Task {
            do {
                if !forceRefresh,
                   let cachedPlants = await PlantCatalogMemoryCache.shared.value() {
                    let entries = await PlantCatalogBuilder.entries(
                        from: cachedPlants,
                        wizard: wizard,
                        placementMode: placementMode
                    )
                    await MainActor.run {
                        self.catalogEntries = entries
                        self.isLoading = false
                    }
                    return
                }

                let plants: [Plant] = try await NetworkManager.shared.request(
                    endpoint: "/plants",
                    method: .GET
                )

                let indexedPlants = await PlantCatalogBuilder.index(plants)
                await PlantCatalogMemoryCache.shared.store(indexedPlants)
                let entries = await PlantCatalogBuilder.entries(
                    from: indexedPlants,
                    wizard: wizard,
                    placementMode: placementMode
                )

                await MainActor.run {
                    self.catalogEntries = entries
                    self.isLoading = false
                }
            } catch {
                await MainActor.run {
                    self.errorMessage = L10n.f("AR_PLANT_CATALOG_ERROR_FORMAT", error.localizedDescription)
                    self.isLoading = false
                }
            }
        }
    }
}

private enum PlantCatalogScope: String, CaseIterable, Identifiable {
    case adapted
    case all

    var id: String { rawValue }
}

private struct PlantCatalogEntry: Identifiable {
    let plant: Plant
    let suitability: PlantSuitability
    let traits: PlantCatalogTraitsSnapshot
    /// Texte normalisé pour la barre de recherche, et pour elle seule.
    /// C'est le seul usage légitime de la prose dans cet écran (#792).
    let searchText: String

    var id: String { plant.id }
}

private struct PlantCatalogIndexedPlant {
    let plant: Plant
    let traits: PlantCatalogTraitsSnapshot
    let searchText: String
    let supportedModes: Set<ARPlacementMode>
}

/// Short-lived in-memory cache: reopening the AR catalog no longer downloads
/// and re-indexes the same payload. The backend remains the source of truth on
/// the next app launch or after the cache expires.
private actor PlantCatalogMemoryCache {
    static let shared = PlantCatalogMemoryCache()

    private var indexedPlants: [PlantCatalogIndexedPlant]?
    private var storedAt: Date?
    private let lifetime: TimeInterval = 15 * 60

    func value() -> [PlantCatalogIndexedPlant]? {
        guard let indexedPlants, let storedAt,
              Date().timeIntervalSince(storedAt) < lifetime else {
            self.indexedPlants = nil
            self.storedAt = nil
            return nil
        }
        return indexedPlants
    }

    func store(_ plants: [PlantCatalogIndexedPlant]) {
        indexedPlants = plants
        storedAt = Date()
    }
}

private enum PlantCatalogBuilder {
    static func index(_ plants: [Plant]) async -> [PlantCatalogIndexedPlant] {
        // Aucun cache à purger : depuis #792 un instantané de traits n'est
        // qu'une projection de valeurs closes. Les sept familles d'inférence
        // qu'il mémoïsait — `kinds` seul balayait 36 motifs dans la prose des
        // quatre langues — n'existent plus, et la prose n'est normalisée
        // qu'une fois par plante, ici, pour la recherche.
        await Task.detached(priority: .userInitiated) {
            plants.map { plant in
                PlantCatalogIndexedPlant(
                    plant: plant,
                    traits: PlantCatalogTraits.snapshot(for: plant),
                    searchText: PlantSearchIndex.text(for: plant),
                    supportedModes: PlantPlacementCompatibility.supportedModes(for: plant)
                )
            }
        }.value
    }

    static func entries(
        from indexedPlants: [PlantCatalogIndexedPlant],
        wizard: GardenWizardDTO,
        placementMode: ARPlacementMode
    ) async -> [PlantCatalogEntry] {
        await Task.detached(priority: .userInitiated) {
            let evaluator = PlantSuitabilityEvaluator(wizard: wizard)
            return indexedPlants
                .filter { $0.supportedModes.contains(placementMode) }
                .map { indexed in
                    PlantCatalogEntry(
                        plant: indexed.plant,
                        suitability: evaluator.evaluate(indexed.plant, traits: indexed.traits),
                        traits: indexed.traits,
                        searchText: indexed.searchText
                    )
                }
                .sorted(by: precedes)
        }.value
    }

    private static func precedes(_ lhs: PlantCatalogEntry, _ rhs: PlantCatalogEntry) -> Bool {
        if lhs.suitability.level != rhs.suitability.level {
            return lhs.suitability.level > rhs.suitability.level
        }
        if lhs.suitability.score != rhs.suitability.score {
            return (lhs.suitability.score ?? -1) > (rhs.suitability.score ?? -1)
        }
        let lhsHasModel = lhs.plant.modelURL?.isEmpty == false
        let rhsHasModel = rhs.plant.modelURL?.isEmpty == false
        if lhsHasModel != rhsHasModel { return lhsHasModel }
        return lhs.plant.name.localizedCaseInsensitiveCompare(rhs.plant.name) == .orderedAscending
    }
}

private struct PlantSuitabilityBadge: View {
    let suitability: PlantSuitability

    @EnvironmentObject private var themeManager: ThemeManager

    private var level: PlantSuitabilityLevel { suitability.level }

    /// Le niveau intermédiaire a deux libellés (même icône, même couleur) :
    /// « Plutôt adaptée » ou « À confirmer », cf. `PlantSuitabilityLabel`.
    private var title: String { PlantSuitabilityLabel(suitability).title }

    private var icon: String {
        switch level {
        case .suitable: return "checkmark"
        case .needsReview: return "questionmark"
        case .unsuitable: return "exclamationmark"
        }
    }

    private var color: Color {
        switch level {
        case .suitable: return ArboreDesign.Colors.primaryGreen
        case .needsReview: return .orange
        case .unsuitable: return .red
        }
    }

    var body: some View {
        Label(title, systemImage: icon)
            .font(.system(size: 10, weight: .bold, design: .rounded))
            .foregroundColor(.white)
            .lineLimit(1)
            .padding(.horizontal, 8)
            .frame(height: 25)
            .background(color.opacity(0.94))
            .clipShape(Capsule())
            .shadow(color: .black.opacity(0.15), radius: 5, y: 2)
    }
}

private struct PlantSuitabilityDetailSheet: View {
    let plant: Plant
    let suitability: PlantSuitability
    let onPlace: () -> Void
    let onViewDetails: () -> Void

    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var themeManager: ThemeManager

    var body: some View {
        NavigationStack {
            ZStack {
                ArboreDesign.Colors.background.ignoresSafeArea()

                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 22) {
                        VStack(alignment: .leading, spacing: 10) {
                            PlantSuitabilityBadge(suitability: suitability)
                            Text(plant.displayName)
                                .font(.system(size: 26, weight: .bold, design: .rounded))
                                .foregroundColor(ArboreDesign.Colors.textPrimary)
                            Text(L10n.t("AR_CATALOG_SUITABILITY_EXPLANATION"))
                                .font(.system(size: 14, design: .rounded))
                                .foregroundColor(ArboreDesign.Colors.textSecondary)
                        }

                        if !suitability.positiveReasonKeys.isEmpty {
                            reasonSection(
                                titleKey: "AR_CATALOG_MATCHES_TITLE",
                                keys: suitability.positiveReasonKeys,
                                icon: "checkmark.circle.fill",
                                color: ArboreDesign.Colors.primaryGreen
                            )
                        }

                        if !suitability.warningReasonKeys.isEmpty {
                            reasonSection(
                                titleKey: "AR_CATALOG_WARNINGS_TITLE",
                                keys: suitability.warningReasonKeys,
                                icon: "exclamationmark.triangle.fill",
                                color: suitability.level == .unsuitable ? .red : .orange
                            )
                        }

                        if !suitability.missingDataKeys.isEmpty {
                            reasonSection(
                                titleKey: "AR_CATALOG_MISSING_DATA_TITLE",
                                keys: suitability.missingDataKeys,
                                icon: "questionmark.circle.fill",
                                color: .orange
                            )
                        } else if suitability.positiveReasonKeys.isEmpty && suitability.warningReasonKeys.isEmpty {
                            Text(L10n.t("AR_CATALOG_REASON_NOT_ENOUGH_DATA"))
                                .font(.system(size: 14, design: .rounded))
                                .foregroundColor(ArboreDesign.Colors.textSecondary)
                        }
                    }
                    .padding(20)
                    .padding(.bottom, 110)
                }
            }
            .navigationTitle(L10n.t("AR_CATALOG_COMPATIBILITY_TITLE"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L10n.t("COMMON_CANCEL")) { dismiss() }
                }
            }
            .safeAreaInset(edge: .bottom) {
                VStack(spacing: 10) {
                    Button {
                        onPlace()
                    } label: {
                        Text(
                            suitability.level == .unsuitable
                                ? L10n.t("AR_CATALOG_PLACE_ANYWAY")
                                : L10n.t("AR_PLANT_CATALOG_PLACE")
                        )
                        .font(.system(size: 16, weight: .bold, design: .rounded))
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 52)
                        .background(ArboreDesign.Colors.primaryGreen)
                        .clipShape(RoundedRectangle(cornerRadius: ArboreDesign.Radius.button, style: .continuous))
                    }
                    .buttonStyle(.plain)

                    Button(L10n.t("AR_PLANT_CATALOG_VIEW_DETAILS"), action: onViewDetails)
                        .font(.system(size: 14, weight: .semibold, design: .rounded))
                        .foregroundColor(ArboreDesign.Colors.primaryGreen)
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 12)
                .background(ArboreDesign.Colors.background.opacity(0.97))
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func reasonSection(titleKey: String, keys: [String], icon: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(L10n.t(titleKey))
                .font(.system(size: 15, weight: .bold, design: .rounded))
                .foregroundColor(ArboreDesign.Colors.textPrimary)

            ForEach(keys, id: \.self) { key in
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: icon)
                        .foregroundColor(color)
                    Text(L10n.t(key))
                        .font(.system(size: 14, design: .rounded))
                        .foregroundColor(ArboreDesign.Colors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(16)
        .background(ArboreDesign.Colors.card)
        .clipShape(RoundedRectangle(cornerRadius: ArboreDesign.Radius.large, style: .continuous))
    }
}

// MARK: - Notifications

extension Notification.Name {
    static let gardenARSave = Notification.Name("gardenARSave")
    static let gardenARLoad = Notification.Name("gardenARLoad")
}

// MARK: - Matrix <-> [Float]


// MARK: - Files

func documentsURL(_ fileName: String) -> URL {
    FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        .appendingPathComponent(fileName)
}

let worldMapFileURL = documentsURL("garden_worldmap.arexperience")
let sceneFileURL    = documentsURL("garden_scene.json")

// MARK: - Bundle model lookup (same logic as Plant.localModelURL)

func resourceURLFromModelURLString(_ modelURL: String) -> URL? {
    let file = modelURL.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !file.isEmpty else { return nil }

    let ext  = (file as NSString).pathExtension
    let name = (file as NSString).deletingPathExtension
    let finalExt = ext.isEmpty ? "usdz" : ext

    let url = Bundle.main.url(forResource: name, withExtension: finalExt)
    if url == nil {
        print("❌ USDZ introuvable dans le bundle: \(name).\(finalExt)")
    }
    return url
}
