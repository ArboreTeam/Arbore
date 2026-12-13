import SwiftUI

/// Message bref qui confirme une action sans demander de réponse.
///
/// L'app n'avait pas de toast : le UI Kit (v0.16, écran « RA · placer une
/// plante ») en introduit un pour dire que le jardin s'est enregistré tout
/// seul. Il se pose au-dessus du contenu, ne prend pas le toucher, et
/// disparaît de lui-même : c'est à l'appelant de le montrer puis de le
/// retirer, en fondu.
struct ArboreToast: View {
    let text: String
    var systemImage: String? = "checkmark"

    var body: some View {
        HStack(spacing: 6) {
            if let systemImage {
                Image(systemName: systemImage)
                    .font(.system(size: 11, weight: .bold))
                    .accessibilityHidden(true)
            }
            Text(text)
                .font(.system(size: 12, weight: .semibold, design: .rounded))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .foregroundStyle(ArboreDesign.Colors.cardLight)
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .background(Capsule().fill(ArboreDesign.Colors.textPrimaryLight.opacity(0.78)))
        .accessibilityElement(children: .combine)
        .allowsHitTesting(false)
    }
}
