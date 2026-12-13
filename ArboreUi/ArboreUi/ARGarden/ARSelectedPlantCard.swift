import SwiftUI

/// Carte de la plante sélectionnée en RA : son nom, « type · exposition », et
/// les trois actions (UI Kit v0.16, « RA · plante sélectionnée »).
///
/// Le rouge plein est réservé à la corbeille. La ligne « type · exposition »
/// vient de la fiche de la plante, chargée à la sélection : tant qu'elle
/// manque, la carte n'affiche que le nom, jamais une valeur supposée.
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

    /// « Arbuste · plein soleil », dans la langue de l'app.
    static func subtitle(for plant: Plant, locale: String) -> String? {
        let translation = plant.translations[locale]
            ?? plant.translations["fr"]
            ?? plant.translations["en"]
            ?? plant.translations.values.first
        let parts = [translation?.plantType, translation?.sun?.lightType]
            .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        guard !parts.isEmpty else { return nil }
        let first = parts[0]
        let rest = parts.dropFirst().map { $0.prefix(1).lowercased() + $0.dropFirst() }
        return ([first] + rest).joined(separator: " · ")
    }

    private static func loadSubtitle(plantId: String) async -> String? {
        do {
            let plant: Plant = try await NetworkManager.shared.request(
                endpoint: "/plants/\(plantId)",
                method: .GET
            )
            let locale = Locale.current.language.languageCode?.identifier ?? "fr"
            return subtitle(for: plant, locale: locale)
        } catch {
            return nil
        }
    }
}
