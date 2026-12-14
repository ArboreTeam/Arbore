import SwiftUI

/// Hint banner shown during the .adjusting phase. Tells the user how the
/// selection / drag / teleport gestures work. Designed to sit directly
/// under the topBar inside the main HUD VStack — not as a full-screen
/// overlay — so it never overlaps the back / undo / redo / validate row.
struct AdjustingHintBanner: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 10) {
                Image(systemName: "hand.tap.fill")
                    .font(.system(size: 14))
                    .foregroundStyle(ArboreDesign.Colors.primaryGreen)
                    .accessibilityHidden(true)
                Text(L10n.t("AR_ADJUST_PLANTS_TITLE"))
                    .font(.system(size: 14, weight: .bold, design: .rounded))
                    .foregroundStyle(ArboreDesign.Colors.textPrimary)
                Spacer()
            }
            Text(L10n.t("AR_ADJUST_PLANTS_SUBTITLE"))
                .font(.system(size: 12, weight: .regular, design: .rounded))
                .foregroundStyle(ArboreDesign.Colors.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .arLightGlass(RoundedRectangle(cornerRadius: ArboreDesign.Radius.button, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

/// Action row shown during the .adjusting phase: revert ajustments + save.
/// Stays inside the main HUD VStack below the editingHUD so the layout
/// reflows naturally.
struct AdjustingActionButtons: View {
    let onRevert: () -> Void
    let onValidate: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            actionButton(
                title: L10n.t("AR_ADJUST_REVERT"),
                icon: "arrow.uturn.backward",
                isPrimary: false,
                action: onRevert
            )
            actionButton(
                title: L10n.t("AR_ADJUST_VALIDATE_SAVE"),
                icon: "checkmark.seal.fill",
                isPrimary: true,
                action: onValidate
            )
        }
        .padding(.bottom, 16)
    }

    /// Une seule action principale, en vert de marque ; l'autre sur verre
    /// clair (UI Kit, « Vue RA · repères »).
    @ViewBuilder
    private func actionButton(title: String, icon: String, isPrimary: Bool, action: @escaping () -> Void) -> some View {
        let shape = RoundedRectangle(cornerRadius: ArboreDesign.Radius.button, style: .continuous)
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: icon)
                    .font(.system(size: 15, weight: .semibold))
                    .accessibilityHidden(true)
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
