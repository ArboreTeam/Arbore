import SwiftUI

/// Consigne courte posée sous le cercle de visée.
///
/// Texte foncé sur verre clair, jamais du blanc sur gris : la consigne doit
/// rester lisible devant un mur blanc comme devant une pelouse (UI Kit v0.16,
/// « Vue RA · repères », friction 51).
struct ARGuidanceHint: View {
    let text: String
    /// Pastille pleine devant le texte : la surface est prête.
    var showsReadyDot: Bool = true

    var body: some View {
        HStack(spacing: 7) {
            if showsReadyDot {
                Circle()
                    .fill(ArboreDesign.Colors.primaryGreen)
                    .frame(width: 8, height: 8)
                    .accessibilityHidden(true)
            }
            Text(text)
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .foregroundStyle(ArboreDesign.Colors.textPrimary)
                .lineLimit(2)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(
            Capsule()
                .fill(ArboreDesign.Colors.card.opacity(0.78))
                .background(Capsule().fill(.ultraThinMaterial))
        )
        .overlay(Capsule().stroke(ArboreDesign.Colors.border.opacity(0.82), lineWidth: 1))
        .shadow(color: Color.black.opacity(0.14), radius: 8, x: 0, y: 3)
        .padding(.horizontal, 24)
        .accessibilityElement(children: .combine)
        .allowsHitTesting(false)
    }
}
