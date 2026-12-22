import SwiftUI

// Mise en page aux tailles de texte Accessibilité (AX1 à AX5).
//
// Depuis que le texte suit le réglage d'iOS (accessibilité A2), les éléments
// posés côte à côte n'ont plus la place de grandir : à la plus grande taille,
// les mots se coupaient au milieu (« Entretie/n ») et les textes limités à une
// ou deux lignes perdaient leur fin (« Lava… »). Audit du 17/12, A14 et A15.

/// Côte à côte au réglage habituel, l'un sous l'autre (alignés à gauche) aux
/// tailles Accessibilité. Le seul utilitaire de ce genre dans l'app : ne pas
/// réécrire la bascule `AnyLayout(VStackLayout…)`/`HStackLayout` à la main.
///
/// Passe par `AnyLayout` et non par un `if` : les vues gardent leur identité,
/// donc leur état (saisie, défilement, animations), quand la taille du texte
/// change en cours d'usage.
struct AccessibleHStack<Content: View>: View {
    var alignment: VerticalAlignment = .center
    /// Espacement côte à côte ; `nil` = celui du système.
    var spacing: CGFloat?
    /// Espacement une fois empilé ; `nil` = le même que `spacing`.
    var stackedSpacing: CGFloat?
    @ViewBuilder let content: () -> Content

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: stackedSpacing ?? spacing))
            : AnyLayout(HStackLayout(alignment: alignment, spacing: spacing))
        layout { content() }
    }
}

/// Un écran qui tient sans défiler au réglage habituel, et qui défile dès que
/// le texte agrandi ne tient plus.
///
/// Le contenu reçoit au moins la hauteur visible : ses `Spacer` gardent leur
/// effet. Sans défilement, iOS coupe les textes pour les faire tenir
/// (« Où se trouv… », accessibilité A21).
struct ColonneDefilante<Content: View>: View {
    @ViewBuilder let content: () -> Content

    var body: some View {
        GeometryReader { ecran in
            ScrollView {
                content()
                    .frame(maxWidth: .infinity, minHeight: ecran.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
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
