import SwiftUI

struct SafetyStepView: View {
    @ObservedObject var state: GardenWizardState
    let onNext: () -> Void
    let onBack: () -> Void
    
    private func toggleSafety(_ option: SafetyOption) {
        if option == .none {
            state.safetySelections = [.none]
        } else {
            state.safetySelections.remove(.none)
            if state.safetySelections.contains(option) {
                state.safetySelections.remove(option)
            } else {
                state.safetySelections.insert(option)
            }
        }
    }
    
    var body: some View {
        ZStack {
            ArboreDesign.Colors.background
                .ignoresSafeArea()
            
            WizardStepScaffold {
                VStack(alignment: .leading, spacing: 8) {
                    Text(L10n.t("WIZARD_SAFETY_TITLE"))
                        .accessibilityAddTraits(.isHeader)
                        .font(ArboreFont.scaled(size: 26, weight: .bold))
                        .fixedSize(horizontal: false, vertical: true)
                    
                    Text(L10n.t("WIZARD_SAFETY_SUBTITLE"))
                        .font(ArboreFont.scaled(size: 15))
                        .foregroundColor(ArboreDesign.Colors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 24)
                .padding(.top, 20)
            } choices: {
                VStack(spacing: 16) {
                    ForEach(SafetyOption.allCases) { option in
                        ImprovedSelectableCard(
                            isSelected: state.safetySelections.contains(option),
                            systemImage: option.iconName,
                            title: option.title
                        ) {
                            toggleSafety(option)
                        }
                    }
                }
                .padding(.horizontal, 24)
                // L'ombre de la dernière carte ne se fait pas rogner par le
                // bord de la zone de défilement.
                .padding(.vertical, 12)
            } buttons: {
                VStack(spacing: 12) {
                    Button(action: onNext) {
                        HStack {
                            Text(L10n.t("COMMON_CONTINUE"))
                            Image(systemName: "arrow.right")
                        }
                    }
                    .buttonStyle(PrimaryWizardButtonStyle(isEnabled: true))
                    
                    Button(L10n.t("COMMON_BACK")) { onBack() }
                        .buttonStyle(SecondaryWizardButtonStyle())
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 32)
            }
        }
    }
}
