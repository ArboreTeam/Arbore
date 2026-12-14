import SwiftUI
import UIKit

/// Les polices de l'app, à taille adaptable.
///
/// # Le problème que ce type résout
///
/// `Font.system(size:)` donne une taille **fixe** : le texte ne grandit jamais,
/// quel que soit le réglage « Taille du texte » d'iOS. L'app en comptait 647
/// appels, plus huit jetons de typographie — donc une interface entièrement
/// insensible à l'accessibilité.
///
/// SwiftUI n'offre pas de police système à taille libre **et** adaptable :
/// `Font.custom(_:size:relativeTo:)` exige un nom de police, et `@ScaledMetric`
/// est un property wrapper, inutilisable dans une fonction ou une constante.
/// On passe donc par `UIFontMetrics`, qui applique la même courbe que le style
/// de texte natif correspondant.
///
/// # Pourquoi rien ne bouge au réglage par défaut
///
/// `UIFontMetrics.scaledValue(for:)` rend la taille **inchangée** au réglage
/// `.large`, celui par défaut d'iOS. Chaque taille actuelle est donc conservée
/// telle quelle, et l'app s'affiche exactement comme avant ; le texte ne
/// grandit qu'au-dessus. Ce n'est pas une promesse, c'est la définition de la
/// métrique.
///
/// # Pourquoi l'appel se fait dans `body`
///
/// `scaledValue(for:)` lit `UITraitCollection.current`, que SwiftUI renseigne
/// pendant l'évaluation de `body`. Un changement de taille invalide la
/// hiérarchie et réévalue les `body` : la nouvelle valeur est donc prise.
/// C'est aussi pourquoi les huit jetons de `ArboreDesign.Typography` sont des
/// `static var` calculées et non des `static let` : une constante serait
/// évaluée une seule fois, au premier accès, et figerait la taille.
enum ArboreFont {

    /// Police système à `size` points au réglage par défaut, qui grandit
    /// au-delà en suivant le style de texte natif le plus proche.
    ///
    /// - Parameter relativeTo: le style à suivre. Laissé à `nil`, il est déduit
    ///   de `size` par ``textStyle(forSize:)`` — ce qui évite d'annoter à la
    ///   main les centaines d'appels de l'app.
    static func scaled(
        size: CGFloat,
        weight: Font.Weight = .regular,
        design: Font.Design = .default,
        relativeTo style: UIFont.TextStyle? = nil
    ) -> Font {
        let metrics = UIFontMetrics(forTextStyle: style ?? textStyle(forSize: size))
        return .system(size: metrics.scaledValue(for: size), weight: weight, design: design)
    }

    /// Le style de texte natif dont la taille par défaut est la plus proche.
    ///
    /// Les seuils suivent les tailles d'iOS au réglage `.large` : caption2 11,
    /// caption 12, footnote 13, subheadline 15, callout 16, body 17, title3 20,
    /// title2 22, title 28, largeTitle 34. Le découpage est monotone : une
    /// taille plus grande ne reçoit jamais un style plus petit.
    static func textStyle(forSize size: CGFloat) -> UIFont.TextStyle {
        switch size {
        case ..<12:    return .caption2
        case ..<13:    return .caption1
        case ..<15:    return .footnote
        case ..<16:    return .subheadline
        case ..<17:    return .callout
        case ..<20:    return .body
        case ..<22:    return .title3
        case ..<28:    return .title2
        case ..<34:    return .title1
        default:       return .largeTitle
        }
    }
}
