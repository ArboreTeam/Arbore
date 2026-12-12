import SwiftUI

struct MaintenanceStepView: View {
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
                    Text(L10n.t("WIZARD_MAINTENANCE_TITLE"))
                        .font(ArboreFont.scaled(size: 26, weight: .bold))
                        .fixedSize(horizontal: false, vertical: true)
                    
                    Text(L10n.t("WIZARD_MAINTENANCE_SUBTITLE"))
                        .font(ArboreFont.scaled(size: 15))
                        .foregroundColor(ArboreDesign.Colors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 24)
                .padding(.top, 20)
                
                ScrollView {
                    VStack(spacing: 16) {
                        ForEach(MaintenanceLevel.allCases) { level in
                            ImprovedSelectableCard(
                                isSelected: state.maintenance == level,
                                systemImage: level.iconName,
                                title: level.title,
                                subtitle: level.subtitle
                            ) {
                                state.maintenance = level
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
                // la liste ne gardait qu'une bande où les cartes défilaient
                // à moitié cachées.
                .frame(maxHeight: .infinity)

                VStack(spacing: 12) {
                    Button(L10n.t("COMMON_CONTINUE")) { onNext() }
                        .buttonStyle(PrimaryWizardButtonStyle(isEnabled: state.maintenance != nil))
                        .disabled(state.maintenance == nil)
                    
                    Button(L10n.t("COMMON_BACK")) { onBack() }
                        .buttonStyle(SecondaryWizardButtonStyle())
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 32)
            }
        }
    }
}
