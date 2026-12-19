import SwiftUI

// MARK: - Vocabulaires du filtre

/// Besoin de lumière demandé par l'utilisateur, en valeur close.
///
/// C'était une `String` : le libellé localisé lui-même, qu'il fallait ensuite
/// reconnaître par sous-chaînes dans cinq langues pour savoir lequel des trois
/// boutons avait été pressé. Un libellé retouché dans un `.strings` désarmait
/// le filtre en silence.
enum PlantLightNeed: String, CaseIterable, Hashable {
    case low
    case medium
    case high

    var label: String {
        switch self {
        case .low: return L10n.t("FILTER_LIGHT_LOW")
        case .medium: return L10n.t("FILTER_LIGHT_MEDIUM")
        case .high: return L10n.t("FILTER_LIGHT_HIGH")
        }
    }
}

/// Fréquence d'arrosage demandée, en valeur close.
enum PlantWateringNeed: String, CaseIterable, Hashable {
    case low
    case medium
    case high

    var label: String {
        switch self {
        case .low: return L10n.t("FILTER_WATER_LOW")
        case .medium: return L10n.t("FILTER_WATER_MEDIUM")
        case .high: return L10n.t("FILTER_WATER_HIGH")
        }
    }
}

extension Plant.CareDifficulty {
    var filterLabel: String {
        switch self {
        case .easy: return L10n.t("FILTER_DIFFICULTY_EASY")
        case .moderate: return L10n.t("FILTER_DIFFICULTY_MEDIUM")
        case .demanding: return L10n.t("FILTER_DIFFICULTY_HARD")
        }
    }
}

// MARK: - Modèle de filtres

/// Le filtre du catalogue, sans langue (#792).
///
/// Il en avait une, et c'était un trou béant. Sa première ligne était
///
///     guard let translation = plant.translations[locale] else { return true }
///
/// — donc **une plante sans traduction dans la langue du lecteur traversait
/// TOUS les filtres**. Au 2026-11-08, 877 fiches sur 1021 n'ont que l'anglais :
/// pour un utilisateur français, chacune passait le filtre lumière et le filtre
/// arrosage sans être évaluée. Le filtre ne se trompait pas, il ne s'appliquait
/// pas, et rien ne le signalait.
///
/// Cette ligne ne se répare pas, elle disparaît : la soixantaine de lignes de
/// sous-chaînes sur les champs **traduits** `sun.lightType` et
/// `water.frequency`, sous un commentaire qui disait « correspondance
/// flexible », est remplacée par la lecture de deux faits chiffrés du profil
/// botanique. Un filtre qui lit `botanicalProfile` n'a pas de langue —
/// `directSunHours` et `wateringIntervalDays` sont les mêmes pour tous les
/// lecteurs.
struct PlantFilters: Equatable {
    var light: PlantLightNeed?
    var water: PlantWateringNeed?
    var difficulty: Plant.CareDifficulty?

    var isActive: Bool {
        light != nil || water != nil || difficulty != nil
    }

    /// **Un critère sans fait n'exclut pas.**
    ///
    /// C'est la règle de #485, et elle vaut pour les trois axes : une plante
    /// dont on ignore l'exposition n'est pas masquée. Un filtre qui cache ce
    /// qu'il ne sait pas juger ment à l'utilisateur — et c'est aussi la seule
    /// lecture qui n'invente rien, puisque l'incertitude est la nôtre et non
    /// celle de la plante.
    func matches(_ plant: Plant) -> Bool {
        if let light, !light.admits(plant.botanicalProfile?.directSunHours) {
            return false
        }

        if let water, !water.admits(plant.botanicalProfile?.wateringIntervalDays) {
            return false
        }

        // La difficulté se résout via `Plant.careDifficulty()`, partagée avec
        // le questionnaire, et `nil` y signifie « inconnu » et non « ne
        // correspond pas » (#485).
        if let difficulty, let actual = plant.careDifficulty(), actual != difficulty {
            return false
        }

        return true
    }
}

extension PlantLightNeed {
    /// Les bornes viennent de `PlantThresholds.Light` (#793) — le même
    /// jeu que l'évaluateur de compatibilité et que la pose AR, pour qu'un
    /// filtre ne puisse pas écarter ce qu'une recommandation vient de
    /// proposer.
    func admits(_ heures: PlantRangeFact?) -> Bool {
        guard let heures, heures.hasValue else { return true }
        let minimum = heures.minimum ?? 0
        let maximum = heures.maximum ?? 24

        switch self {
        case .low: return minimum <= PlantThresholds.Light.shadeMaxHours
        case .medium:
            return minimum <= PlantThresholds.Light.fullSunMinHours
                && maximum >= PlantThresholds.Light.shadeMaxHours
        case .high: return maximum >= PlantThresholds.Light.fullSunMinHours
        }
    }
}

extension PlantWateringNeed {
    /// Les bornes viennent de `PlantThresholds.Watering` (#793).
    ///
    /// Elles y vivaient auparavant en dur, et l'évaluateur de compatibilité
    /// en portait d'AUTRES : il se satisfaisait de 7 jours là où ce filtre
    /// exigeait 10. Une plante à 7–8 jours était donc un bon choix pour
    /// l'évaluateur et invisible pour le filtre.
    func admits(_ intervalle: PlantRangeFact?) -> Bool {
        guard let intervalle, intervalle.hasValue else { return true }
        let minimum = intervalle.minimum ?? 0
        let maximum = intervalle.maximum ?? .greatestFiniteMagnitude

        switch self {
        case .high: return minimum <= PlantThresholds.Watering.frequentMaxDays
        case .medium:
            return minimum <= PlantThresholds.Watering.moderateMaxDays
                && maximum >= PlantThresholds.Watering.moderateMinDays
        case .low: return maximum >= PlantThresholds.Watering.sparseMinDays
        }
    }
}

struct FilterView: View {
    @Environment(\.dismiss) var dismiss
    @EnvironmentObject var themeManager: ThemeManager
    
    @Binding var filters: PlantFilters
    
    @State private var tempFilters: PlantFilters

    /// Filtres à l'ouverture de la feuille : seul « Annuler » y revient.
    ///
    /// Chaque choix s'applique dès qu'il est fait (friction F8 : en séance, un
    /// filtre choisi puis la feuille fermée sans « Appliquer » était perdu). La
    /// croix et le glissement vers le bas ferment donc en gardant les choix.
    ///
    /// En `@State` et pas en `let` : chaque choix écrit dans `filters`, le parent
    /// reconstruit alors cette vue et rappelle `init`. Un `let` y prendrait la
    /// valeur courante, et « Annuler » ne reviendrait plus à rien.
    @State private var initialFilters: PlantFilters

    /// Catalogue affiché, pour n'offrir que les niveaux d'entretien auxquels les
    /// données peuvent répondre (#485).
    private let plants: [Plant]

    init(filters: Binding<PlantFilters>, plants: [Plant] = []) {
        self._filters = filters
        self._tempFilters = State(initialValue: filters.wrappedValue)
        self._initialFilters = State(initialValue: filters.wrappedValue)
        self.plants = plants
    }
    
    let lightOptions = PlantLightNeed.allCases

    let waterOptions = PlantWateringNeed.allCases


    /// Niveaux d'entretien réellement proposables, mesurés sur le catalogue (#485).
    ///
    /// Proposer un choix auquel aucune donnée ne peut répondre est pire que ne
    /// pas le proposer : « Intermédiaire » ne renverrait ni les faciles ni les
    /// exigeantes, mais exactement les fiches SANS donnée — un sous-ensemble
    /// arbitraire présenté comme une réponse.
    ///
    /// Ce jour est arrivé : les 123 fiches portent une difficulté depuis #485,
    /// dont 21 intermédiaires. Le niveau apparaît donc de lui-même, sans qu'une
    /// ligne ait changé ici — c'était l'intérêt de dériver les options de la
    /// donnée plutôt que de les coder en dur.
    var difficultyOptions: [Plant.CareDifficulty] {
        let niveaux = Set(plants.compactMap { $0.careDifficulty() })

        var options: [Plant.CareDifficulty] = [.easy]
        if niveaux.contains(.moderate) {
            options.append(.moderate)
        }
        options.append(.demanding)
        return options
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 32) {
                    FilterSection(
                        title: L10n.t("FILTER_LIGHT_TITLE"),
                        icon: "sun.max.fill",
                        options: lightOptions,
                        label: \.label,
                        selectedOption: $tempFilters.light
                    )

                    FilterSection(
                        title: L10n.t("FILTER_WATER_TITLE"),
                        icon: "drop.fill",
                        options: waterOptions,
                        label: \.label,
                        selectedOption: $tempFilters.water
                    )

                    FilterSection(
                        title: L10n.t("FILTER_DIFFICULTY_TITLE"),
                        icon: "star.fill",
                        options: difficultyOptions,
                        label: \.filterLabel,
                        selectedOption: $tempFilters.difficulty
                    )
                    
                    Spacer(minLength: 80)
                }
                .padding(20)
            }
            .background(ArboreDesign.Colors.background.ignoresSafeArea())
            .navigationTitle(L10n.t("FILTER_TITLE"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button(action: { dismiss() }) {
                        Image(systemName: "xmark")
                            .foregroundColor(ArboreDesign.Colors.textPrimary)
                    }
                }
                
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(action: resetFilters) {
                        Text(L10n.t("FILTER_RESET"))
                            .font(ArboreDesign.Typography.bodySmall.weight(.semibold))
                            .foregroundColor(ArboreDesign.Colors.primaryGreen)
                    }
                }
            }
            .safeAreaInset(edge: .bottom) {
                bottomActionBar
            }
        }
        .onChange(of: tempFilters) { _, newFilters in
            filters = newFilters
        }
    }
    
    // MARK: - Barre d'action en bas
    
    var bottomActionBar: some View {
        VStack(spacing: 0) {
            Divider()
            
            HStack(spacing: 12) {
                Button(action: cancelFilters) {
                    Text(L10n.t("FILTER_CANCEL"))
                        .font(ArboreDesign.Typography.button)
                        .foregroundColor(ArboreDesign.Colors.textPrimary)
                        .frame(maxWidth: .infinity)
                        .frame(height: 50)
                        .background(
                            RoundedRectangle(cornerRadius: ArboreDesign.Radius.medium, style: .continuous)
                                .fill(ArboreDesign.Colors.card)
                                .overlay(
                                    RoundedRectangle(cornerRadius: ArboreDesign.Radius.medium, style: .continuous)
                                        .stroke(ArboreDesign.Colors.primaryGreen, lineWidth: 1.4)
                                )
                        )
                }
                
                Button(action: closeFilters) {
                    HStack(spacing: 8) {
                        Image(systemName: "checkmark")
                        Text(L10n.t("FILTER_DONE"))
                    }
                    .font(ArboreDesign.Typography.button)
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 50)
                    .background(
                        RoundedRectangle(cornerRadius: ArboreDesign.Radius.medium, style: .continuous)
                            .fill(ArboreDesign.Colors.primaryGreen)
                    )
                    .shadow(color: ArboreDesign.Colors.shadow, radius: 8, x: 0, y: 4)
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 16)
            .background(ArboreDesign.Colors.background)
        }
    }
    
    // MARK: - Actions
    
    /// Friction F8 : depuis que chaque choix s'applique seul par `onChange`,
    /// ce bouton n'applique plus rien — il ferme. Le réaffecter ici laissait
    /// croire que la feuille gardait un état à valider, alors que « Annuler »
    /// est la seule action qui écrit encore dans `filters`.
    func closeFilters() {
        dismiss()
    }

    func cancelFilters() {
        filters = initialFilters
        dismiss()
    }
    
    func resetFilters() {
        tempFilters = PlantFilters()
    }
}

// MARK: - Section de filtres

/// Section de filtre sur un vocabulaire FERMÉ.
///
/// Elle portait des `String` — les libellés localisés eux-mêmes — ce qui
/// obligeait le filtre à les reconnaître ensuite par sous-chaînes. Le libellé
/// n'est plus que de l'affichage ; la valeur qui circule est close (#792).
struct FilterSection<Option: Hashable>: View {
    @EnvironmentObject var themeManager: ThemeManager

    let title: String
    let icon: String
    let options: [Option]
    let label: KeyPath<Option, String>
    @Binding var selectedOption: Option?

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 10) {
                Image(systemName: icon)
                    .font(ArboreFont.scaled(size: 20, weight: .semibold))
                    .foregroundColor(ArboreDesign.Colors.primaryGreen)
                
                Text(title)
                    .font(ArboreDesign.Typography.sectionTitle)
                    .foregroundColor(ArboreDesign.Colors.textPrimary)
            }
            
            VStack(spacing: 12) {
                ForEach(options, id: \.self) { option in
                    FilterOptionButton(
                        title: option[keyPath: label],
                        isSelected: selectedOption == option,
                        action: {
                            if selectedOption == option {
                                selectedOption = nil
                            } else {
                                selectedOption = option
                            }
                        }
                    )
                }
            }
        }
    }
}

// MARK: - Bouton d'option de filtre

struct FilterOptionButton: View {
    @EnvironmentObject var themeManager: ThemeManager

    let title: String
    let isSelected: Bool
    let action: () -> Void
    
    var body: some View {
        Button(action: { ArboreFeedback.shared.play(.choix); action() }) {
            HStack {
                Text(title)
                    .font(ArboreDesign.Typography.body.weight(.medium))
                    .foregroundColor(isSelected ? .white : ArboreDesign.Colors.textPrimary)

                Spacer()

                if isSelected {
                    Image(systemName: "checkmark.circle.fill")
                        .font(ArboreFont.scaled(size: 20, weight: .semibold))
                        .foregroundColor(.white)
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 16)
            .background(
                RoundedRectangle(cornerRadius: ArboreDesign.Radius.medium, style: .continuous)
                    .fill(isSelected ? ArboreDesign.Colors.primaryGreen : ArboreDesign.Colors.card)
                    .overlay(
                        RoundedRectangle(cornerRadius: ArboreDesign.Radius.medium, style: .continuous)
                            .stroke(isSelected ? Color.clear : ArboreDesign.Colors.border, lineWidth: 1)
                    )
            )
            .shadow(color: isSelected ? ArboreDesign.Colors.shadow : Color.clear, radius: 8, x: 0, y: 4)
        }
        .buttonStyle(PlainButtonStyle())
    }
}
