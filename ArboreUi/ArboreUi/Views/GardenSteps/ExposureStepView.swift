import SwiftUI

struct ExposureStepView: View {
    @ObservedObject var state: GardenWizardState
    let onNext: () -> Void
    /// Appelé dès qu'une réponse est choisie : le questionnaire passe seul à
    /// l'étape suivante (friction F1). « Continuer » reste pour revenir sur une
    /// étape déjà répondue.
    let onChoose: () -> Void
    let onBack: () -> Void
    
    var body: some View {
        ZStack {
            ArboreDesign.Colors.background
                .ignoresSafeArea()
            
            VStack(spacing: 24) {
                VStack(alignment: .leading, spacing: 8) {
                    Text(L10n.t("WIZARD_EXPOSURE_TITLE"))
                        .font(ArboreFont.scaled(size: 26, weight: .bold))
                        .fixedSize(horizontal: false, vertical: true)
                    
                    Text(L10n.t("WIZARD_EXPOSURE_SUBTITLE"))
                        .font(ArboreFont.scaled(size: 15))
                        .foregroundColor(ArboreDesign.Colors.textSecondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 24)
                .padding(.top, 20)
                
                ScrollView {
                    VStack(spacing: 16) {
                        ForEach(SunExposure.allCases) { exposure in
                            ImprovedSelectableCard(
                                isSelected: state.exposure == exposure,
                                systemImage: exposure.iconName,
                                title: exposure.title,
                                subtitle: exposure.subtitle
                            ) {
                                state.exposure = exposure
                                onChoose()
                            }
                        }
                    }
                    .padding(.horizontal, 24)
                    .padding(.top, 15)
                    .padding(.bottom, 12)
                }
                // Toute la hauteur entre le titre et les boutons, comme à
                // l'étape « Choisir l'espace » : partagée avec un `Spacer`,
                // la liste ne gardait que la moitié de la place et rognait
                // ses cartes au-dessus d'un vide.
                .frame(maxHeight: .infinity)

                VStack(spacing: 12) {
                    Button(action: onNext) {
                        HStack {
                            Text(L10n.t("COMMON_CONTINUE"))
                            Image(systemName: "arrow.right")
                        }
                    }
                    .buttonStyle(PrimaryWizardButtonStyle(isEnabled: state.exposure != nil))
                    .disabled(state.exposure == nil)
                    
                    Button(L10n.t("COMMON_BACK")) { onBack() }
                        .buttonStyle(SecondaryWizardButtonStyle())
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 32)
            }
        }
    }
}
