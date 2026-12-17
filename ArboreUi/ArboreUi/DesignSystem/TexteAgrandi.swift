import SwiftUI

// Mise en page aux tailles de texte Accessibilité (AX1 à AX5).
//
// Depuis que le texte suit le réglage d'iOS (accessibilité A2), les éléments
// posés côte à côte n'ont plus la place de grandir : à la plus grande taille,
// les mots se coupaient au milieu (« Entretie/n ») et les textes limités à une
// ou deux lignes perdaient leur fin (« Lava… »). Audit du 17/12, A14 et A15.

/// Côte à côte au réglage habituel, l'un sous l'autre aux tailles
/// Accessibilité.
struct AccessibleHStack<Content: View>: View {
    var alignment: VerticalAlignment = .center
    var spacing: CGFloat?
    @ViewBuilder let content: () -> Content

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        if dynamicTypeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: spacing) { content() }
        } else {
            HStack(alignment: alignment, spacing: spacing) { content() }
        }
    }
}

private struct LignesMaxHorsAccessibilite: ViewModifier {
    let lignes: Int

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    func body(content: Content) -> some View {
        content.lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : lignes)
    }
}

extension View {
    /// `lineLimit(lignes)` au réglage habituel, sans limite aux tailles
    /// Accessibilité : le texte passe à la ligne au lieu d'être coupé.
    func lineLimitHorsAccessibilite(_ lignes: Int) -> some View {
        modifier(LignesMaxHorsAccessibilite(lignes: lignes))
    }
}
