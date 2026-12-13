import SwiftUI

/// Fin du replacement d'un jardin rouvert (UI Kit v0.16, « RA · ajuster les
/// plantes, puis la suite »).
///
/// Valider l'ajustement fermait le jardin d'office, sans laisser ajouter une
/// plante (friction 53). Cet écran donne le choix : continuer à planter, ou
/// fermer.
struct ReplacementDoneSheet: View {
    let plantCount: Int
    let onAddPlants: () -> Void
    let onClose: () -> Void

    private var subtitle: String {
        switch plantCount {
        case 0: return L10n.t("AR_REPLACEMENT_DONE_SUBTITLE_NONE")
        case 1: return L10n.t("AR_REPLACEMENT_DONE_SUBTITLE_ONE")
        default: return L10n.f("AR_REPLACEMENT_DONE_SUBTITLE_MANY_FORMAT", plantCount)
        }
    }

    var body: some View {
        VStack(spacing: 14) {
            // Icône du preset DA v2 pour `ra-fin.ton-jardin-est-replace`.
            ArboreIcon(ArboreIcons.reglePlate, size: 56)
                .accessibilityHidden(true)

            VStack(spacing: 4) {
                Text(L10n.t("AR_REPLACEMENT_DONE_TITLE"))
                    .font(.system(size: 20, weight: .bold, design: .rounded))
                    .foregroundStyle(ArboreDesign.Colors.textPrimary)
                    .multilineTextAlignment(.center)
                Text(subtitle)
                    .font(.system(size: 14, weight: .regular, design: .rounded))
                    .foregroundStyle(ArboreDesign.Colors.textSecondary)
                    .multilineTextAlignment(.center)
            }
            .accessibilityElement(children: .combine)

            VStack(spacing: 10) {
                Button(action: onAddPlants) {
                    Label(L10n.t("AR_REPLACEMENT_DONE_ADD_PLANTS"), systemImage: "plus")
                        .font(.system(size: 16, weight: .semibold, design: .rounded))
                        .foregroundStyle(ArboreDesign.Colors.cardLight)
                        .frame(maxWidth: .infinity, minHeight: 52)
                        .background(
                            RoundedRectangle(cornerRadius: ArboreDesign.Radius.button, style: .continuous)
                                .fill(ArboreDesign.Colors.primaryButton)
                        )
                }
                .buttonStyle(.plain)

                Button(action: onClose) {
                    Text(L10n.t("AR_REPLACEMENT_DONE_CLOSE"))
                        .font(.system(size: 16, weight: .semibold, design: .rounded))
                        .foregroundStyle(ArboreDesign.Colors.textPrimary)
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .background(
                            RoundedRectangle(cornerRadius: ArboreDesign.Radius.button, style: .continuous)
                                .fill(ArboreDesign.Colors.softSurface)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: ArboreDesign.Radius.button, style: .continuous)
                                .stroke(ArboreDesign.Colors.border, lineWidth: 1)
                        )
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 24)
        .padding(.bottom, 16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(ArboreDesign.Colors.card.ignoresSafeArea())
    }
}
