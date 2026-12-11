import SwiftUI

struct IntroStepView: View {
    let onNext: () -> Void
    
    @Environment(\.colorScheme) private var colorScheme
    
    var body: some View {
        ZStack {
            ArboreDesign.Colors.background
                .ignoresSafeArea()
            
            VStack(spacing: 0) {
                Spacer()
                
                VStack(spacing: 24) {
                    Image(systemName: "leaf.circle.fill")
                        .font(ArboreFont.scaled(size: 92, weight: .semibold))
                        .foregroundColor(ArboreDesign.Colors.primaryGreen)
                        .padding(.bottom, 8)
                    
                    Text(L10n.t("WIZARD_INTRO_TITLE"))
                        .font(ArboreFont.scaled(size: 32, weight: .bold))
                        .multilineTextAlignment(.center)
                        .lineSpacing(4)
                    
                    Text(L10n.t("WIZARD_INTRO_SUBTITLE"))
                        .font(ArboreFont.scaled(size: 16))
                        .foregroundColor(ArboreDesign.Colors.textSecondary)
                        .multilineTextAlignment(.center)
                        .lineSpacing(4)
                        .padding(.horizontal, 32)
                }
                
                Spacer()
                
                Button(L10n.t("COMMON_START")) { onNext() }
                    .buttonStyle(PrimaryWizardButtonStyle(isEnabled: true))
                    .padding(.horizontal, 24)
                    .padding(.bottom, 32)
            }
        }
    }
}
