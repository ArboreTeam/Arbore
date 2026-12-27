import SwiftUI
import UIKit
import XCTest
@testable import ArboreUi

/// Accessibilité A35 (trouvé le 27/12/2026 sur les captures d'A29) : un
/// symbole SF en taille de texte adaptable, posé dans un rond ou une pastille
/// de taille fixe, grandissait sans plafond et se faisait rogner en AX5
/// (« ≡ » et « ••• » de l'en-tête du jardin, entre autres).
///
/// `ArboreFont.icon(_:size:weight:design:inside:)` le plafonne : chaque site
/// corrigé est rejoué ici en AX5, avec son symbole, sa taille, sa graisse et
/// son cadre, et son dessin doit tenir dans le cadre. Au réglage par défaut,
/// la taille ne change pas.
final class IconesDansUnCadreTests: XCTestCase {

    private struct Site {
        let ou: String
        let symbole: String
        let taille: CGFloat
        let graisse: Font.Weight
        let cadre: CGFloat
    }

    /// Les sites coupés en AX5, relevés le 27/12/2026. Pour un symbole choisi
    /// à l'appel, les symboles réellement passés.
    private let sites: [Site] = [
        Site(ou: "en-tête du jardin, ≡", symbole: "line.3.horizontal", taille: 16, graisse: .bold, cadre: 42),
        Site(ou: "en-tête du jardin, •••", symbole: "ellipsis", taille: 16, graisse: .bold, cadre: 42),
        Site(ou: "en-tête du jardin, retour", symbole: "arrow.left", taille: 16, graisse: .bold, cadre: 42),
        Site(ou: "SettingsRow (confidentialité)", symbole: "doc.text", taille: 18, graisse: .semibold, cadre: 42),
        Site(ou: "EmptyStateView (jardin)", symbole: "leaf", taille: 34, graisse: .semibold, cadre: 64),
        Site(ou: "SettingsTopBar, fermer", symbole: "xmark", taille: 16, graisse: .bold, cadre: 42),
        Site(ou: "SettingsTopBar, retour", symbole: "chevron.left", taille: 16, graisse: .bold, cadre: 42),
        Site(ou: "ResetPasswordView, fermer", symbole: "xmark", taille: 16, graisse: .bold, cadre: 42),
        Site(ou: "AllGardensView, retour", symbole: "chevron.left", taille: 16, graisse: .semibold, cadre: 40),
        Site(ou: "ChatBotView, fermer", symbole: "xmark", taille: 15, graisse: .semibold, cadre: 42),
        Site(ou: "ChatBotView, nouvelle conversation", symbole: "plus", taille: 18, graisse: .semibold, cadre: 42),
        Site(ou: "ChatBotView, accueil", symbole: "bubble.left.and.text.bubble.right", taille: 34, graisse: .semibold, cadre: 64),
        Site(ou: "ChatBotView, conversation", symbole: "bubble.left.fill", taille: 15, graisse: .semibold, cadre: 42),
        Site(ou: "ChatBotView, retour", symbole: "chevron.left", taille: 14, graisse: .bold, cadre: 38),
        Site(ou: "ChatBotView, avatar", symbole: "leaf.fill", taille: 28, graisse: .semibold, cadre: 56),
        Site(ou: "ChatBotView, retirer la photo", symbole: "xmark", taille: 12, graisse: .bold, cadre: 28),
        Site(ou: "ChatBotView, photo", symbole: "camera.fill", taille: 16, graisse: .semibold, cadre: 40),
        Site(ou: "ChatBotView, bulle", symbole: "leaf.fill", taille: 12, graisse: .semibold, cadre: 28),
        Site(ou: "CreateWateringRoutineView, choix", symbole: "drop.fill", taille: 18, graisse: .semibold, cadre: 44),
        Site(ou: "GardenSpaceProfileView, réglages", symbole: "slider.horizontal.3", taille: 15, graisse: .bold, cadre: 38),
        Site(ou: "GardenProfileRow", symbole: "square.dashed", taille: 14, graisse: .semibold, cadre: 32),
        Site(ou: "ProfileView, photo", symbole: "camera.fill", taille: 15, graisse: .bold, cadre: 36),
        Site(ou: "Jardin, achats", symbole: "bag.fill", taille: 19, graisse: .bold, cadre: 44),
        Site(ou: "Jardin, panier", symbole: "cart.fill", taille: 19, graisse: .bold, cadre: 44),
        Site(ou: "GardenCartEntryRow", symbole: "scissors", taille: 13, graisse: .bold, cadre: 30),
        Site(ou: "GardenShopItemRow", symbole: "scissors", taille: 20, graisse: .semibold, cadre: 56),
        Site(ou: "Jardin, ajouter au panier", symbole: "cart.badge.plus", taille: 13, graisse: .bold, cadre: 40),
        Site(ou: "GardenInlineMessage", symbole: "magnifyingglass", taille: 13, graisse: .semibold, cadre: 28),
        Site(ou: "Soins, mois précédent", symbole: "chevron.left", taille: 13, graisse: .bold, cadre: 34),
        Site(ou: "Soins, mois suivant", symbole: "chevron.right", taille: 13, graisse: .bold, cadre: 34),
        Site(ou: "CareCalendarAgendaRow", symbole: "drop.fill", taille: 13, graisse: .bold, cadre: 32),
        Site(ou: "CareUpcomingRow", symbole: "drop.fill", taille: 14, graisse: .semibold, cadre: 34),
        Site(ou: "Soins, plante", symbole: "leaf", taille: 13, graisse: .semibold, cadre: 30),
        Site(ou: "IconBtn", symbole: "scope", taille: 15, graisse: .semibold, cadre: 42),
        Site(ou: "fiche courte du plan, fermer", symbole: "xmark", taille: 11, graisse: .bold, cadre: 24),
        Site(ou: "SettingsIconBadge, carte « Arroser » de Soins", symbole: "drop.fill", taille: 18, graisse: .semibold, cadre: 44),
        Site(ou: "SettingsIconBadge, ligne d'information", symbole: "leaf.fill", taille: 15, graisse: .semibold, cadre: 38),
    ]

    private func tailleAgrandie(_ taille: CGFloat, _ categorie: UIContentSizeCategory) -> CGFloat {
        UIFontMetrics(forTextStyle: ArboreFont.textStyle(forSize: taille))
            .scaledValue(for: taille, compatibleWith: UITraitCollection(preferredContentSizeCategory: categorie))
    }

    func test_enAX5ChaqueSymboleTientDansSonCadre() throws {
        for site in sites {
            let agrandie = tailleAgrandie(site.taille, .accessibilityExtraExtraExtraLarge)
            let taille = ArboreFont.iconPointSize(site.symbole, size: site.taille, scaledSize: agrandie,
                                                  weight: site.graisse, inside: site.cadre)
            let dessin = try XCTUnwrap(ArboreFont.glyphSize(site.symbole, pointSize: taille, weight: site.graisse),
                                       "symbole inconnu : \(site.symbole)")
            XCTAssertLessThanOrEqual(max(dessin.width, dessin.height), site.cadre,
                                     "\(site.ou) : « \(site.symbole) » à \(Int(taille)) pt fait \(Int(dessin.width))×\(Int(dessin.height)) pt, cadre de \(Int(site.cadre)) pt")
        }
    }

    /// Le défaut lui-même : sans plafond, ces symboles débordent tous de leur
    /// cadre en AX5. Si ce test échoue, un site n'a plus besoin du plafond.
    func test_sansPlafondCesSymbolesDebordaientEnAX5() throws {
        for site in sites {
            let agrandie = tailleAgrandie(site.taille, .accessibilityExtraExtraExtraLarge)
            let dessin = try XCTUnwrap(ArboreFont.glyphSize(site.symbole, pointSize: agrandie, weight: site.graisse))
            XCTAssertGreaterThan(max(dessin.width, dessin.height), site.cadre,
                                 "\(site.ou) : « \(site.symbole) » tient déjà sans plafond")
        }
    }

    func test_auReglageParDefautRienNeChange() {
        for site in sites {
            let parDefaut = tailleAgrandie(site.taille, .large)
            XCTAssertEqual(parDefaut, site.taille, accuracy: 0.01)
            XCTAssertEqual(ArboreFont.iconPointSize(site.symbole, size: site.taille, scaledSize: parDefaut,
                                                    weight: site.graisse, inside: site.cadre),
                           site.taille, accuracy: 0.01, site.ou)
        }
    }

    func test_leSymboleGranditTantQuIlTient() {
        // « ‹ » est étroit : il grandit bien au-delà de « ≡ » dans le même rond.
        let agrandie = tailleAgrandie(16, .accessibilityExtraExtraExtraLarge)
        let chevron = ArboreFont.iconPointSize("chevron.left", size: 16, scaledSize: agrandie, weight: .bold, inside: 42)
        let menu = ArboreFont.iconPointSize("line.3.horizontal", size: 16, scaledSize: agrandie, weight: .bold, inside: 42)
        XCTAssertGreaterThan(menu, 16, "« ≡ » doit grandir un peu avec le texte")
        XCTAssertGreaterThan(chevron, menu)
        XCTAssertLessThanOrEqual(chevron, agrandie)
    }

    func test_symboleInconnuSuitLeTexte() {
        XCTAssertEqual(ArboreFont.iconPointSize("pas.un.symbole", size: 16, scaledSize: 51, inside: 42), 51)
    }
}
