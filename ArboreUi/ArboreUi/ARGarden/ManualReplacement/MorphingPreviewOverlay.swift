import SwiftUI

/// Panneau du haut pendant l'aperçu du replacement : combien de plantes sont
/// replacées, lesquelles demandent un regard, et où elles se trouvent. Il se
/// place dans le HUD sous la barre du haut.
///
/// Chaque plante a son fantôme dans la scène, avec la même étiquette qu'ici.
struct MorphingPreviewHintBanner: View {
    let items: [ReplacedPlantItem]

    /// Les plantes qui demandent un regard d'abord, puis les autres.
    private var ordered: [ReplacedPlantItem] {
        items.filter(\.status.needsAttention) + items.filter { !$0.status.needsAttention }
    }

    /// Une icône dans le titre seulement quand une plante est hors du tracé :
    /// « à vérifier » n'est pas une alerte, c'est une relecture.
    private var hasOutside: Bool { items.contains { $0.status == .outsideNewOutline } }

    var body: some View {
        let displayed = Array(ordered.prefix(4))
        let extra = ordered.count - displayed.count

        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 7) {
                if hasOutside {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(Color(ArboreDesign.ARGuideStyle.statusOutside))
                        .accessibilityHidden(true)
                }
                Text(ReplacementSummary.title(for: items))
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .foregroundStyle(ArboreDesign.Colors.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Text(ReplacementSummary.subtitle(for: items))
                .font(.system(size: 13, design: .rounded))
                .foregroundStyle(ArboreDesign.Colors.textPrimary)
                .fixedSize(horizontal: false, vertical: true)

            if !displayed.isEmpty {
                Divider().padding(.top, 5)
                ForEach(displayed) { item in
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        (Text(item.name).fontWeight(.semibold)
                            + Text(" · " + item.zone.label).foregroundColor(ArboreDesign.Colors.textSecondary))
                            .font(.system(size: 12, design: .rounded))
                            .foregroundStyle(ArboreDesign.Colors.textPrimary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                        Spacer(minLength: 6)
                        Text(item.status.glyph + " " + item.status.label)
                            .font(.system(size: 12, weight: .bold, design: .rounded))
                            .foregroundStyle(Color(item.status.tint))
                            .lineLimit(1)
                            .layoutPriority(1)
                    }
                    .padding(.top, 5)
                    .accessibilityElement(children: .combine)
                }
                if extra > 0 {
                    Text(L10n.plural("AR_MORE_PLANTS_COUNT", extra))
                        .font(.system(size: 12, weight: .medium, design: .rounded))
                        .foregroundStyle(ArboreDesign.Colors.textSecondary)
                        .padding(.top, 5)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
        .arLightGlass(RoundedRectangle(cornerRadius: ArboreDesign.Radius.button, style: .continuous))
    }
}

/// Bottom action row for the morphing-preview phase. Lives inside the
/// main HUD VStack just above the safe-area bottom.
struct MorphingPreviewActionButtons: View {
    let onCancel: () -> Void
    let onConfirm: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            actionButton(
                title: L10n.t("COMMON_CANCEL"),
                icon: nil,
                isPrimary: false,
                action: onCancel
            )
            actionButton(
                title: L10n.t("AR_MORPH_CONFIRM"),
                icon: "checkmark",
                isPrimary: true,
                action: onConfirm
            )
        }
        .padding(.bottom, 16)
    }

    /// Une seule action principale, en vert de marque ; Annuler sur verre
    /// clair, plus de rouge plein hors suppression.
    @ViewBuilder
    private func actionButton(title: String, icon: String?, isPrimary: Bool, action: @escaping () -> Void) -> some View {
        let shape = RoundedRectangle(cornerRadius: ArboreDesign.Radius.button, style: .continuous)
        Button(action: action) {
            HStack(spacing: 8) {
                if let icon {
                    Image(systemName: icon)
                        .font(.system(size: 14, weight: .bold))
                        .accessibilityHidden(true)
                }
                Text(title)
                    .font(.system(size: 14, weight: .bold, design: .rounded))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .foregroundStyle(isPrimary ? ArboreDesign.Colors.cardLight : ArboreDesign.Colors.textPrimary)
            .padding(.horizontal, 10)
            .frame(maxWidth: .infinity, minHeight: 50)
            .background {
                if isPrimary {
                    shape.fill(ArboreDesign.Colors.primaryButton)
                } else {
                    shape.fill(ArboreDesign.Colors.card.opacity(0.82))
                        .background(shape.fill(.ultraThinMaterial))
                        .overlay(shape.strokeBorder(ArboreDesign.Colors.border.opacity(0.82), lineWidth: 1))
                }
            }
        }
        .buttonStyle(.plain)
    }
}
