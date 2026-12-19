import SwiftUI

/// Panneau du haut pendant le retracé d'un jardin rouvert (UI Kit v0.16,
/// « RA · rouvrir un jardin, retracer »). Il se place dans le HUD, juste sous
/// la barre du haut, et ne recouvre donc jamais le retour.
///
/// Texte foncé sur verre clair : la consigne doit se lire devant un mur blanc
/// (friction 51).
struct BoundaryTracingHintBanner: View {
    let pointCount: Int
    let area: Float  // m²

    private var meta: String {
        let points = L10n.plural("AR_RETRACE_POINT_COUNT", pointCount)
        guard pointCount >= 3 else { return points }
        let surface = area.formatted(.number.precision(.fractionLength(1)).locale(AppLocale.current))
        return points + " · " + L10n.f("AR_RETRACE_AREA_FORMAT", surface)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(L10n.t("AR_RETRACE_TITLE"))
                .font(.system(size: 16, weight: .bold, design: .rounded))
                .foregroundStyle(ArboreDesign.Colors.textPrimary)
            Text(L10n.t("AR_RETRACE_SUBTITLE"))
                .font(.system(size: 13, weight: .regular, design: .rounded))
                .foregroundStyle(ArboreDesign.Colors.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
            Text(meta)
                .font(.system(size: 13, weight: .bold, design: .rounded))
                .foregroundStyle(ArboreDesign.Colors.primaryGreen)
                .padding(.top, 4)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
        .arLightGlass(RoundedRectangle(cornerRadius: ArboreDesign.Radius.button, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

/// Rangée d'actions du retracé. Une seule action principale, en vert de
/// marque ; Annuler et Effacer sur verre clair (friction 48).
struct BoundaryTracingActionButtons: View {
    let pointCount: Int
    let onCancel: () -> Void
    let onUndoLast: () -> Void
    let onValidate: () -> Void

    private var canValidate: Bool { pointCount >= 3 }

    var body: some View {
        HStack(spacing: 8) {
            actionButton(
                title: L10n.t("COMMON_CANCEL"),
                icon: nil,
                isPrimary: false,
                enabled: true,
                action: onCancel
            )
            actionButton(
                title: L10n.t("AR_RETRACE_ERASE"),
                icon: "arrow.uturn.backward",
                isPrimary: false,
                enabled: pointCount > 0,
                action: onUndoLast
            )
            actionButton(
                title: L10n.t("AR_RETRACE_VALIDATE"),
                icon: "checkmark",
                isPrimary: true,
                enabled: canValidate,
                action: onValidate
            )
        }
        .padding(.bottom, 16)
    }

    @ViewBuilder
    private func actionButton(
        title: String,
        icon: String?,
        isPrimary: Bool,
        enabled: Bool,
        action: @escaping () -> Void
    ) -> some View {
        let shape = RoundedRectangle(cornerRadius: ArboreDesign.Radius.button, style: .continuous)
        Button(action: { if enabled { action() } }) {
            HStack(spacing: 6) {
                if let icon {
                    Image(systemName: icon)
                        .font(.system(size: 13, weight: .bold))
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
            .opacity(enabled ? 1.0 : 0.5)
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
    }
}
