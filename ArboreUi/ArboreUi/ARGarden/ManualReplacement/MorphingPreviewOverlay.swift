import SwiftUI

/// Top status banner shown after the user validated their new boundary,
/// while plants are previewed at their morphed positions in golden ghost
/// form. Lives inside the main HUD VStack under the topBar so it never
/// collides with back/undo/redo buttons.
struct MorphingPreviewHintBanner: View {
    let warnings: [DistortionWarning]

    private var severeCount: Int { warnings.filter { $0.severity == .severe }.count }
    private var moderateCount: Int { warnings.filter { $0.severity == .moderate }.count }

    var body: some View {
        VStack(spacing: 8) {
            statusBanner
            if !warnings.isEmpty {
                warningsList
            }
        }
    }

    @ViewBuilder
    private var statusBanner: some View {
        let (icon, title, subtitle, color): (String, String, String, Color) = {
            if warnings.isEmpty {
                return ("checkmark.seal.fill",
                        L10n.t("AR_MORPH_RELIABLE_TITLE"),
                        L10n.t("AR_MORPH_RELIABLE_SUBTITLE"),
                        ArboreDesign.Colors.successText)
            } else if severeCount > 0 {
                let total = severeCount + moderateCount
                // Le pluriel vit dans les fichiers de langue : l'ajout d'un « s »
                // en Swift ne vaut qu'en français et en anglais.
                return ("exclamationmark.triangle.fill",
                        L10n.f(total > 1 ? "AR_MORPH_CHECK_TITLE_PLURAL" : "AR_MORPH_CHECK_TITLE", total),
                        L10n.t("AR_MORPH_CHECK_SUBTITLE"),
                        ArboreDesign.Colors.dangerText)
            } else {
                return ("info.circle.fill",
                        L10n.f(moderateCount > 1 ? "AR_MORPH_WATCH_TITLE_PLURAL" : "AR_MORPH_WATCH_TITLE", moderateCount),
                        L10n.t("AR_MORPH_WATCH_SUBTITLE"),
                        ArboreDesign.Colors.accentGold)
            }
        }()

        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 22))
                .foregroundStyle(color)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 14, weight: .bold, design: .rounded))
                    .foregroundStyle(ArboreDesign.Colors.textPrimary)
                Text(subtitle)
                    .font(.system(size: 12, design: .rounded))
                    .foregroundStyle(ArboreDesign.Colors.textPrimary)
            }
            Spacer()
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
        .arLightGlass(RoundedRectangle(cornerRadius: ArboreDesign.Radius.button, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var warningsList: some View {
        let displayed = Array(warnings.prefix(5))
        let extra = warnings.count - displayed.count

        VStack(alignment: .leading, spacing: 6) {
            ForEach(displayed) { w in
                HStack(spacing: 8) {
                    Circle()
                        .fill(w.severity == .severe ? ArboreDesign.Colors.dangerText : ArboreDesign.Colors.accentGold)
                        .frame(width: 8, height: 8)
                    Text(w.plantName)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(ArboreDesign.Colors.textPrimary)
                    Text(w.zone)
                        .font(.system(size: 11))
                        .foregroundStyle(ArboreDesign.Colors.textSecondary)
                    Spacer()
                }
            }
            if extra > 0 {
                Text(L10n.f("AR_MORPHING_EXTRA_COUNT_FORMAT", extra))
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(ArboreDesign.Colors.textSecondary)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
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
                    .minimumScaleFactor(0.8)
            }
            .foregroundStyle(isPrimary ? ArboreDesign.Colors.cardLight : ArboreDesign.Colors.textPrimary)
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
