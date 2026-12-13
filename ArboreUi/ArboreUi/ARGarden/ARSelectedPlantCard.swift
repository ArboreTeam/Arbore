import SwiftUI

/// Carte de la plante sélectionnée en RA : son nom, « type · exposition », et
/// les trois actions (UI Kit v0.16, « RA · plante sélectionnée »).
///
/// Le rouge plein est réservé à la corbeille. La ligne « type · exposition »
/// vient de la fiche de la plante, chargée à la sélection : tant qu'elle
/// manque, la carte n'affiche que le nom, jamais une valeur supposée ni un
/// bout de description.
struct ARSelectedPlantCard: View {
    let name: String
    let plantId: String?
    let onDeselect: () -> Void
    let onRotate: () -> Void
    let onDelete: () -> Void

    @State private var subtitle: String?

    var body: some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(name)
                    .font(.system(size: 14, weight: .bold, design: .rounded))
                    .foregroundStyle(ArboreDesign.Colors.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.72)
                if let subtitle {
                    Text(subtitle)
                        .font(.system(size: 11, weight: .medium, design: .rounded))
                        .foregroundStyle(ArboreDesign.Colors.textSecondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.leading, 4)
            .accessibilityElement(children: .combine)
            .accessibilityLabel(L10n.f("AR_SELECTED_PLANT_ACCESSIBILITY_FORMAT", name))
            .accessibilityValue(subtitle ?? "")

            HStack(spacing: 6) {
                tool("xmark", label: L10n.t("AR_EDIT_EXIT"), action: onDeselect)
                tool("rotate.right", label: L10n.t("AR_EDIT_ROTATE"), action: onRotate)
                tool("trash", label: L10n.t("COMMON_DELETE"), isDestructive: true, action: onDelete)
            }
        }
        .task(id: plantId) {
            subtitle = nil
            guard let plantId, !plantId.isEmpty else { return }
            subtitle = await Self.loadSubtitle(plantId: plantId)
        }
    }

    private func tool(
        _ systemImage: String,
        label: String,
        isDestructive: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 18, weight: .bold))
                .foregroundStyle(isDestructive ? ArboreDesign.Colors.cardLight : ArboreDesign.Colors.textPrimary)
                .frame(width: 44, height: 44)
                .background(isDestructive ? ArboreDesign.Colors.danger : ArboreDesign.Colors.softSurface.opacity(0.78))
                .clipShape(RoundedRectangle(cornerRadius: ArboreDesign.Radius.button, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: ArboreDesign.Radius.button, style: .continuous)
                        .stroke(ArboreDesign.Colors.border.opacity(isDestructive ? 0 : 0.85), lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    /// Le nom à montrer pour une plante posée.
    ///
    /// Le catalogue porte parfois le nom du produit tel qu'il est vendu, en
    /// capitales et suivi du code du conteneur : « ABELIA EDWARD GOUCHER.C 5 »
    /// (C 5 = pot de 5 litres). Ce code ne dit rien de la plante. On le retire,
    /// et un nom tout en capitales reprend une casse de nom propre. Un nom déjà
    /// propre n'est pas touché.
    static func displayName(_ raw: String) -> String {
        var name = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        // Code de conteneur en fin de nom : « .C 5 », « C5 », « C 7,5L », « P 12 ».
        let code = #"[\s.,;-]+(?:C|P)\.?\s?\d+(?:[.,]\d+)?\s?(?:L|CM)?\s*$"#
        if let range = name.range(of: code, options: [.regularExpression, .caseInsensitive]),
           range.lowerBound > name.startIndex {
            name.removeSubrange(range)
        }
        name = name.trimmingCharacters(in: CharacterSet(charactersIn: " .,;-"))
        guard !name.isEmpty else { return raw }
        let hasLowercase = name.contains { $0.isLetter && $0.isLowercase }
        return hasLowercase ? name : name.capitalized(with: Locale.current)
    }

    /// Ordre de préférence quand une plante a plusieurs natures : la plus
    /// structurante d'abord (« Arbuste » dit plus que « Plante fleurie »).
    static let kindPriority: [PlantCatalogKind] = [
        .tree, .conifer, .palm, .shrub, .climbing, .fern, .orchid, .cactusSucculent,
        .grass, .groundcover, .perennial, .annual, .aromaticEdible, .floweringPlant, .greenPlant
    ]

    /// « Arbuste · plein soleil », dans la langue de l'app.
    ///
    /// Les deux moitiés viennent de valeurs CLOSES de la fiche (nature
    /// botanique, tolérances d'exposition), traduites par l'app. Jamais de la
    /// prose du catalogue : son champ « type » est une phrase descriptive, et
    /// la couper donnait un bout de description à la place du type. Si l'une
    /// des deux manque, l'autre s'affiche seule ; sans aucune, pas de ligne.
    static func subtitle(
        kinds: Set<PlantCatalogKind>,
        sun: PlantCatalogTraits.SunlightTolerances
    ) -> String? {
        let type = kindPriority.first(where: kinds.contains).map { L10n.t($0.titleKey) }
        let exposure: String?
        switch (sun.fullSun, sun.shade) {
        case (true, true): exposure = L10n.t("AR_PLANT_EXPOSURE_SUN_OR_SHADE")
        case (true, false): exposure = L10n.t("AR_PLANT_EXPOSURE_FULL_SUN")
        case (false, true): exposure = L10n.t("AR_PLANT_EXPOSURE_SHADE")
        case (false, false): exposure = nil
        }
        switch (type, exposure) {
        case let (type?, exposure?): return type + " · " + exposure
        case let (type?, nil): return type
        case let (nil, exposure?): return exposure.prefix(1).uppercased() + exposure.dropFirst()
        case (nil, nil): return nil
        }
    }

    static func subtitle(for plant: Plant) -> String? {
        subtitle(
            kinds: PlantCatalogTraits.kinds(for: plant),
            sun: PlantCatalogTraits.sunlightTolerances(for: plant)
        )
    }

    private static func loadSubtitle(plantId: String) async -> String? {
        do {
            let plant: Plant = try await NetworkManager.shared.request(
                endpoint: "/plants/\(plantId)",
                method: .GET
            )
            return subtitle(for: plant)
        } catch {
            return nil
        }
    }
}
