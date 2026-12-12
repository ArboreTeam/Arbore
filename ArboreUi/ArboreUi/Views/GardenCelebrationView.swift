import SwiftUI

/// La ligne de résumé de l'écran « Ton jardin est prêt ! » : combien de
/// plantes, et dans quel type d'espace.
///
/// Logique pure, séparée de la vue pour être testée sans interface.
///
/// La phrase est entière dans chaque langue plutôt qu'assemblée à partir du
/// libellé du type d'espace : la préposition et l'article changent avec le lieu
/// (« dans ta pièce », « sur ton balcon », « auf deiner Terrasse »), et une
/// phrase recollée serait fausse dans au moins une des quatre langues. Les noms
/// de lieux sont ceux de l'étape « Type d'espace » du questionnaire.
enum GardenCelebrationSummary {

    /// Clé de traduction de la ligne de résumé.
    ///
    /// Le singulier ne vaut que pour une plante exactement. Zéro a sa propre
    /// phrase, ce qui évite la seule divergence entre les quatre langues : le
    /// français écrit « 0 plante », les trois autres mettent zéro au pluriel.
    static func key(plantCount: Int, spaceType: GardenSpaceType?) -> String {
        guard plantCount > 0 else { return "CELEBRATION_SUMMARY_EMPTY" }

        let place: String
        switch spaceType {
        case .interior: place = "INTERIOR"
        case .balcony: place = "BALCONY"
        case .terrace: place = "TERRACE"
        case .garden: place = "GARDEN"
        case nil: place = "GENERIC"
        }
        let number = plantCount == 1 ? "SINGULAR" : "PLURAL"
        return "CELEBRATION_SUMMARY_\(place)_\(number)"
    }

    /// La ligne prête à afficher. `localize` est injectable pour les tests.
    static func text(
        plantCount: Int,
        spaceType: GardenSpaceType?,
        localize: (String) -> String = { L10n.t($0) }
    ) -> String {
        let count = max(plantCount, 0)
        let format = localize(key(plantCount: count, spaceType: spaceType))
        return String(format: format, locale: Locale.current, count)
    }

    /// Nombre de plantes réellement posées, lu dans la scène que le placement
    /// vient d'enregistrer sur disque.
    ///
    /// La sélection faite à l'étape des suggestions n'est qu'une intention :
    /// on peut ajouter ou retirer des plantes pendant le placement. `fallback`
    /// sert quand la scène est absente ou illisible.
    static func placedPlantCount(sceneData: Data?, fallback: Int) -> Int {
        guard let sceneData,
              let scene = try? JSONDecoder().decode(PersistedARScene.self, from: sceneData)
        else { return fallback }
        return scene.plants.count
    }
}

/// Écran « Ton jardin est prêt ! », affiché une fois le jardin enregistré, à
/// la fin de la création (écran « Jardin créé · célébration » du kit).
///
/// La vue ne dépend ni du réseau ni de la caméra : elle reçoit ses deux
/// valeurs et rend la main par `onViewGarden`. Un seul bouton, un seul appui :
/// une célébration ne bloque jamais la suite.
struct GardenCelebrationView: View {
    let plantCount: Int
    let spaceType: GardenSpaceType?
    let onViewGarden: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var iconAppeared = false

    /// Taille de la cocarde dans le kit.
    private let iconSize: CGFloat = 96

    init(plantCount: Int, spaceType: GardenSpaceType?, onViewGarden: @escaping () -> Void) {
        self.plantCount = plantCount
        self.spaceType = spaceType
        self.onViewGarden = onViewGarden
    }

    var body: some View {
        AppBackground {
            GeometryReader { proxy in
                // Le contenu est centré tant qu'il tient, et défile dès qu'il
                // ne tient plus (grandes tailles de texte) : le bouton reste
                // toujours atteignable, dans la zone sûre.
                ScrollView {
                    content
                        .padding(.horizontal, ArboreDesign.Spacing.screenHorizontal)
                        .padding(.vertical, ArboreDesign.Spacing.xl)
                        .frame(maxWidth: .infinity)
                        .frame(minHeight: proxy.size.height)
                }
                .scrollBounceBehavior(.basedOnSize)
            }
        }
        // Retour de succès, une seule fois, à l'apparition : `iconAppeared` ne
        // bascule qu'une fois. `sensoryFeedback` passe par les générateurs de
        // retour du système, qui se taisent d'eux-mêmes quand l'utilisateur a
        // coupé les retours haptiques dans les réglages d'iOS. Aucun son.
        .sensoryFeedback(.success, trigger: iconAppeared)
        .onAppear {
            guard !iconAppeared else { return }
            if reduceMotion {
                iconAppeared = true
            } else {
                withAnimation(.spring(response: 0.45, dampingFraction: 0.6)) {
                    iconAppeared = true
                }
            }
        }
    }

    private var content: some View {
        VStack(spacing: 0) {
            ArboreIcon(ArboreIcons.cocarde, size: iconSize)
                .scaleEffect(iconAppeared ? 1 : 0.6)
                .opacity(iconAppeared ? 1 : 0)

            Text(L10n.t("CELEBRATION_TITLE"))
                .font(ArboreDesign.Typography.sectionTitle)
                .foregroundColor(ArboreDesign.Colors.textPrimary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, ArboreDesign.Spacing.sm)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("celebration.title")

            Text(GardenCelebrationSummary.text(plantCount: plantCount, spaceType: spaceType))
                .font(ArboreDesign.Typography.bodySmall)
                .foregroundColor(ArboreDesign.Colors.textSecondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, ArboreDesign.Spacing.xxs)
                .accessibilityIdentifier("celebration.summary")

            Button(action: onViewGarden) {
                Text(L10n.t("CELEBRATION_VIEW_GARDEN"))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .padding(.horizontal, ArboreDesign.Spacing.sm)
            }
            .buttonStyle(.arborePrimary)
            .padding(.top, ArboreDesign.Spacing.lg)
            .accessibilityIdentifier("celebration.viewGarden")
        }
    }
}

#Preview("Terrasse, 2 plantes") {
    GardenCelebrationView(plantCount: 2, spaceType: .terrace, onViewGarden: {})
}

#Preview("Sombre, 1 plante") {
    GardenCelebrationView(plantCount: 1, spaceType: .balcony, onViewGarden: {})
        .preferredColorScheme(.dark)
}

#Preview("Accessibilité 3") {
    GardenCelebrationView(plantCount: 12, spaceType: .interior, onViewGarden: {})
        .environment(\.dynamicTypeSize, .accessibility3)
}
