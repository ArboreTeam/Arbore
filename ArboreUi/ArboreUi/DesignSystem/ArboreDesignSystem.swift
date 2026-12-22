import SwiftUI
import UIKit

enum ArboreDesign {
    enum Colors {
        static let backgroundLight = Color(hex: "#F0EEEA")
        static let backgroundDark = Color(hex: "#10100E")
        static let primaryGreen = dynamic(light: UIColor(hex: "#234632"), dark: UIColor(hex: "#2F6B46"))
        static let primaryGreenDark = Color(hex: "#2F6B46")
        static let secondaryGreen = Color(hex: "#8FAF8A")
        static let softGreenBackground = Color(hex: "#E3EBDF")
        static let accentGold = Color(hex: "#D8A85B")
        static let cardLight = Color(hex: "#FFFFFF")
        static let cardDark = Color(hex: "#1B1A17")
        static let elevatedCardDark = Color(hex: "#24231F")
        static let textPrimaryLight = Color(hex: "#1B1F1A")
        static let textSecondaryLight = Color(hex: "#565C53")
        static let textPrimaryDark = Color(hex: "#F7F4EF")
        static let textSecondaryDark = Color(hex: "#C5CBBF")
        static let textMutedDark = Color(hex: "#9EA79D")
        static let borderLight = Color(hex: "#DDD8CF")
        static let borderDark = Color(hex: "#3B3932")
        static let danger = Color(hex: "#D9534F")
        static let success = Color(hex: "#4F8F5B")

        /// Rouge et vert **de texte**, assez sombres pour être lus sur le fond
        /// de page. `danger` et `success` sont des couleurs de surface : posées
        /// sur du texte, elles passent sous le seuil de contraste.
        ///
        /// Clair : 4,62 et 4,56 dans leur pastille à 12 % sur une carte ;
        /// sombre : 5,40 et 6,22 (UI Kit §9, v0.23, accessibilité A24).
        static let dangerText = dynamic(light: UIColor(hex: "#B4433E"), dark: UIColor(hex: "#E8807C"))
        static let successText = dynamic(light: UIColor(hex: "#3D7749"), dark: UIColor(hex: "#7DBA88"))
        /// Bleu de texte des pastilles « Aujourd'hui » et « Demain » : 4,75
        /// dans sa pastille en clair, 6,13 en sombre (A24). Le #3A93B8 des
        /// icônes d'arrosage reste une couleur de surface.
        static let infoText = dynamic(light: UIColor(hex: "#2A6F8C"), dark: UIColor(hex: "#6FB3D2"))
        /// Orange de texte (score de compatibilité moyen) : 5,22 sur une
        /// carte claire, 7,68 en sombre. L'orange système tombait à 2,20 (A24).
        static let warningText = dynamic(light: UIColor(hex: "#A35A00"), dark: UIColor(hex: "#E0A040"))
        /// Fond des boutons destructifs, le même dans les deux thèmes : le
        /// blanc y fait 5,51, contre 3,96 sur `danger` (A24).
        static let dangerFill = Color(hex: "#B4433E")
        static let placeholderLight = Color(hex: "#646A61")

        static let background = dynamic(light: UIColor(hex: "#F0EEEA"), dark: UIColor(hex: "#10100E"))
        static let card = dynamic(light: UIColor(hex: "#FFFFFF"), dark: UIColor(hex: "#1B1A17"))
        static let elevatedCard = dynamic(light: UIColor(hex: "#FFFFFF"), dark: UIColor(hex: "#24231F"))
        static let textPrimary = dynamic(light: UIColor(hex: "#1B1F1A"), dark: UIColor(hex: "#F7F4EF"))
        static let textSecondary = dynamic(light: UIColor(hex: "#565C53"), dark: UIColor(hex: "#C5CBBF"))
        static let textMuted = dynamic(light: UIColor(hex: "#646A61"), dark: UIColor(hex: "#9EA79D"))
        static let border = dynamic(light: UIColor(hex: "#DDD8CF"), dark: UIColor(hex: "#3B3932"))
        /// Contour d'un champ de saisie au repos. `border` (1,4:1 sur une
        /// carte blanche) sépare des cartes, mais un champ doit se voir :
        /// WCAG 1.4.11 demande 3:1 pour le contour d'un contrôle (accessibilité A7).
        /// Clair : 4,0:1 sur la carte, 3,4:1 sur le fond. Sombre : 3,9:1 sur la
        /// carte, 4,2:1 sur le fond.
        static let fieldBorder = dynamic(light: UIColor(hex: "#857F74"), dark: UIColor(hex: "#7A776C"))
        static let softSurface = dynamic(light: UIColor(hex: "#E3EBDF"), dark: UIColor(hex: "#2A2924"))
        static let primaryButton = dynamic(light: UIColor(hex: "#234632"), dark: UIColor(hex: "#2F6B46"))
        /// Texte d'exemple des champs. Clair : la valeur de `textMuted`, 5,56
        /// sur une carte et 4,80 sur le fond ; l'ancien #9B9F98 faisait 2,69
        /// (A24). Sombre inchangé, 7,02.
        static let placeholder = dynamic(light: UIColor(hex: "#646A61"), dark: UIColor(hex: "#9EA79D"))
        static let shadow = Color.black.opacity(0.08)

        static func dynamic(light: UIColor, dark: UIColor) -> Color {
            Color(UIColor { trait in
                trait.userInterfaceStyle == .dark ? dark : light
            })
        }

        // MARK: - Daltonisme — INACTIF, en attente d'une décision

        /// Ajustement des couleurs pour les trois dichromatismes.
        ///
        /// ⚠️ **Ce code ne s'exécute jamais.** `selectedColorScheme` vaut
        /// toujours `"Default"` : aucune interface de l'application ne l'écrit,
        /// il n'existe ni réglage dans `AccessibilityView`, ni clé de
        /// traduction. `adjust(_:)` sort donc immédiatement par son `guard` et
        /// se comporte comme la fonction identité, pour tout le monde.
        ///
        /// Déplacé ici depuis `ThemeManager` pour qu'il n'y ait qu'un seul
        /// vocabulaire de couleurs, **sans être branché** : le rattacher à
        /// `dynamic(light:dark:)` rendrait tous les jetons sensibles au
        /// réglage, ce qui est sans doute souhaitable mais dépasse ce lot.
        ///
        /// Deux issues possibles, à trancher :
        ///   - le **brancher**, avec un réglage dans `AccessibilityView` et une
        ///     propagation du changement aux vues ;
        ///   - le **retirer**, avec `ColorBlindnessFilterManager.swift`, qui
        ///     n'est lui non plus appelé par personne.
        ///
        /// En l'état c'est une dette, pas une fonctionnalité.
        static var selectedColorScheme: String {
            UserDefaults.standard.string(forKey: "selectedColorScheme") ?? "Default"
        }

        private static func adjustForColorBlindness(r: CGFloat, g: CGFloat, b: CGFloat) -> (CGFloat, CGFloat, CGFloat) {
            switch selectedColorScheme {
            case "Protanopia":
                // Perte de sensibilité au rouge
                return (0.567*r + 0.433*g, 0.558*r + 0.442*g, b)
            case "Deuteranopia":
                // Perte de sensibilité au vert
                return (0.625*r + 0.375*g, 0.7*r + 0.3*g, b)
            case "Tritanopia":
                // Perte de sensibilité au bleu
                return (r, 0.95*g + 0.05*b, 0.43*g + 0.57*b)
            default:
                return (r, g, b)
            }
        }

        private static func adjustedUIColor(_ uiColor: UIColor) -> UIColor {
            guard selectedColorScheme != "Default" else { return uiColor }
            var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
            uiColor.getRed(&r, green: &g, blue: &b, alpha: &a)
            let (nr, ng, nb) = adjustForColorBlindness(r: r, g: g, b: b)
            return UIColor(red: min(max(nr, 0), 1), green: min(max(ng, 0), 1), blue: min(max(nb, 0), 1), alpha: a)
        }

        static func adjust(_ color: Color) -> Color { Color(adjustedUIColor(UIColor(color))) }
    }

    enum Typography {
        // `var` et non `let` : une constante serait évaluée une seule fois, au
        // premier accès, et figerait la taille obtenue ce jour-là. Calculées,
        // elles relisent la taille du texte à chaque évaluation de `body`.
        // Voir `ArboreFont` pour le détail.
        static var largeTitle: Font { ArboreFont.scaled(size: 32, weight: .bold) }
        static var pageTitle: Font { ArboreFont.scaled(size: 26, weight: .bold) }
        static var sectionTitle: Font { ArboreFont.scaled(size: 20, weight: .semibold) }
        static var cardTitle: Font { ArboreFont.scaled(size: 17, weight: .semibold) }
        static var body: Font { ArboreFont.scaled(size: 16, weight: .regular) }
        static var bodySmall: Font { ArboreFont.scaled(size: 14, weight: .regular) }
        static var caption: Font { ArboreFont.scaled(size: 12, weight: .regular) }
        static var button: Font { ArboreFont.scaled(size: 16, weight: .semibold) }
    }

    enum Spacing {
        static let xxs: CGFloat = 4
        static let xs: CGFloat = 8
        static let sm: CGFloat = 12
        static let md: CGFloat = 16
        static let lg: CGFloat = 20
        static let xl: CGFloat = 24
        static let xxl: CGFloat = 32
        static let screenHorizontal: CGFloat = 20
        static let cardPadding: CGFloat = 16
        /// Marge de contenu sous une page à onglets : sous iOS 26, la barre
        /// d'onglets flotte au-dessus du contenu et ne doit pas recouvrir la
        /// dernière carte (UI Kit v0.20).
        static let tabBarClearance: CGFloat = 120
    }

    enum Radius {
        static let small: CGFloat = 8
        static let medium: CGFloat = 14
        static let button: CGFloat = 16
        static let large: CGFloat = 20
        static let image: CGFloat = 22
        static let full: CGFloat = 999
    }

    enum Icons {
        static let home = "house"
        static let catalogue = "square.grid.2x2"
        static let garden = "leaf"
        static let ar = "arkit"
        static let profile = "person.crop.circle"
        static let search = "magnifyingglass"
        static let filter = "slider.horizontal.3"
        static let chevron = "chevron.right"
        static let chatbot = "bubble.left.and.text.bubble.right"
        static let empty = "leaf"
        static let loading = "leaf.circle"
    }
}
