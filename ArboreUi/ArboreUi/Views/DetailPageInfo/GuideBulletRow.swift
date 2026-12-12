import SwiftUI

private struct GuideSectionColorKey: EnvironmentKey {
    static let defaultValue: Color = ArboreDesign.Colors.primaryGreen
}

extension EnvironmentValues {
    /// Couleur de la section du guide en cours, posée par sa carte.
    ///
    /// Règle du UI Kit : la couleur de la page par défaut ; `danger` pour ce
    /// qui alerte (problèmes, signes à surveiller), `success` pour ce qu'on
    /// fait (prévention, traitements, routines), `accentGold` pour les outils
    /// et les astuces. C'est la couleur que chaque carte reçoit déjà pour son
    /// en-tête : les puces la lisent ici au lieu d'en choisir une à part.
    var guideSectionColor: Color {
        get { self[GuideSectionColorKey.self] }
        set { self[GuideSectionColorKey.self] = newValue }
    }
}

/// Une ligne de liste des pages du guide : puce à la couleur de la section,
/// texte qui passe à la ligne librement.
///
/// Une seule façon de faire une liste, à la place de quatre (puce rouge de la
/// page Santé quelle que soit la section, étoile dorée des astuces, puce verte
/// des pièces, capsules des parasites). Ce qui informe ne ressemble pas à ce
/// qui se touche : une valeur du catalogue n'a rien à faire dans une capsule.
struct GuideBulletRow: View {
    @Environment(\.guideSectionColor) private var sectionColor
    let text: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Circle()
                .fill(sectionColor)
                .frame(width: 6, height: 6)
                // Remonte la puce du bas de la ligne vers le milieu des lettres.
                .alignmentGuide(.firstTextBaseline) { $0[.bottom] + 3 }
                .accessibilityHidden(true)

            Text(text)
                .font(ArboreDesign.Typography.bodySmall)
                .foregroundColor(ArboreDesign.Colors.textSecondary)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)

            Spacer(minLength: 0)
        }
    }
}
