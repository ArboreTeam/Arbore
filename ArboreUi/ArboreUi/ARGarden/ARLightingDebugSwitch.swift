#if DEBUG && SHOW_DEBUG_TOOLS
import SwiftUI

/// Debug Tools : interrupteur posé dans la vue RA pour comparer, en direct,
/// l'ancien éclairage (lumière collée à la caméra) et le nouveau (lumière
/// directionnelle). N'existe pas dans les builds livrés.
struct ARLightingDebugSwitch: View {
    @AppStorage(ARSceneLighting.debugLegacyKey) private var usesLegacyLighting = false
    /// Appui long : affiche ou masque les images par seconde de SceneKit.
    @AppStorage(ARSceneLighting.debugStatisticsKey) private var showsStatistics = false

    var body: some View {
        Button {
            usesLegacyLighting.toggle()
        } label: {
            Label(
                usesLegacyLighting ? "Éclairage : ancien (caméra)" : "Éclairage : nouveau (directionnel)",
                systemImage: usesLegacyLighting ? "flashlight.on.fill" : "sun.max.fill"
            )
            .font(.system(size: 11, weight: .bold, design: .rounded))
            .foregroundStyle(ArboreDesign.Colors.textPrimary)
            .padding(.horizontal, 10)
            .frame(height: 28)
            .background(Capsule().fill(ArboreDesign.Colors.accentGold.opacity(0.9)))
        }
        .buttonStyle(.plain)
        .simultaneousGesture(LongPressGesture(minimumDuration: 0.6).onEnded { _ in showsStatistics.toggle() })
        .accessibilityIdentifier("ar.debug.lighting")
    }
}
#endif
