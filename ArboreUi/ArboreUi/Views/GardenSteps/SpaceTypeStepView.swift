import SwiftUI

struct SpaceTypeStepView: View {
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
                    Text(L10n.t("WIZARD_SPACE_TITLE"))
                        .font(ArboreFont.scaled(size: 26, weight: .bold))
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 24)
                .padding(.top, 20)
                
                // La liste prend toute la hauteur entre le titre et les
                // boutons, et défile dès qu'elle n'y tient plus. Un `Spacer`
                // la suivait : les deux se partageaient la place à parts
                // égales, et la carte « Jardin » restait coupée en deux
                // au-dessus d'un vide, au réglage de texte par défaut.
                ScrollView {
                    VStack(spacing: 12) {
                        ForEach(GardenSpaceType.allCases) { spaceType in
                            ImprovedSelectableCard(
                                isSelected: state.spaceType == spaceType,
                                systemImage: spaceType.iconName,
                                title: spaceType.title,
                                subtitle: spaceType.subtitle
                            ) {
                                state.spaceType = spaceType
                                onChoose()
                            }
                        }
                    }
                    .padding(.horizontal, 24)
                    .padding(.top, 8)
                    // L'ombre de la dernière carte ne se fait pas rogner par
                    // le bord de la zone de défilement.
                    .padding(.bottom, 12)
                }
                .frame(maxHeight: .infinity)

                VStack(spacing: 12) {
                    Button(action: onNext) {
                        HStack {
                            Text(L10n.t("COMMON_CONTINUE"))
                            Image(systemName: "arrow.right")
                        }
                    }
                    .buttonStyle(PrimaryWizardButtonStyle(isEnabled: state.spaceType != nil))
                    .disabled(state.spaceType == nil)
                    
                    Button(L10n.t("COMMON_BACK")) { onBack() }
                        .buttonStyle(SecondaryWizardButtonStyle())
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 32)
            }
        }
    }
}
