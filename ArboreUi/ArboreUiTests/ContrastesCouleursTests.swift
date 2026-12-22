import SwiftUI
import UIKit
import XCTest
@testable import ArboreUi

/// Accessibilité A24 et A31 (audit du 21/12/2026, UI Kit §9 v0.23) : les
/// couleurs qui écrivent du texte atteignent 4,5:1 (WCAG 1.4.3), et le contour
/// d'une commande 3:1 (WCAG 1.4.11), dans les deux thèmes. Les contrastes sont
/// calculés ici comme dans le UI Kit : luminance relative WCAG 2.2, et une
/// pastille est sa teinte à 12 % posée sur une carte.
final class ContrastesCouleursTests: XCTestCase {

    private typealias C = ArboreDesign.Colors
    private let themes: [UIUserInterfaceStyle] = [.light, .dark]

    // MARK: - Outils

    private func rgb(_ couleur: Color, _ theme: UIUserInterfaceStyle) -> (Double, Double, Double) {
        let resolue = UIColor(couleur).resolvedColor(with: UITraitCollection(userInterfaceStyle: theme))
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        resolue.getRed(&r, green: &g, blue: &b, alpha: &a)
        return (Double(r), Double(g), Double(b))
    }

    private func luminance(_ c: (Double, Double, Double)) -> Double {
        func canal(_ v: Double) -> Double { v <= 0.03928 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }
        return 0.2126 * canal(c.0) + 0.7152 * canal(c.1) + 0.0722 * canal(c.2)
    }

    private func contraste(_ a: (Double, Double, Double), _ b: (Double, Double, Double)) -> Double {
        let (l1, l2) = (luminance(a), luminance(b))
        return (max(l1, l2) + 0.05) / (min(l1, l2) + 0.05)
    }

    private func contraste(_ texte: Color, sur fond: Color, _ theme: UIUserInterfaceStyle) -> Double {
        contraste(rgb(texte, theme), rgb(fond, theme))
    }

    /// Teinte à 12 % posée sur une carte, comme les pastilles de Soins.
    private func pastille(_ teinte: Color, _ theme: UIUserInterfaceStyle) -> (Double, Double, Double) {
        let t = rgb(teinte, theme), f = rgb(C.card, theme)
        return (t.0 * 0.12 + f.0 * 0.88, t.1 * 0.12 + f.1 * 0.88, t.2 * 0.12 + f.2 * 0.88)
    }

    private func nom(_ theme: UIUserInterfaceStyle) -> String { theme == .dark ? "sombre" : "clair" }

    // MARK: - Texte (4,5:1)

    func testTexteDExempleDesChampsLisibleSurCarteEtSurFond() {
        for theme in themes {
            XCTAssertGreaterThanOrEqual(contraste(C.placeholder, sur: C.card, theme), 4.5, "placeholder sur carte, \(nom(theme))")
            XCTAssertGreaterThanOrEqual(contraste(C.placeholder, sur: C.background, theme), 4.5, "placeholder sur fond, \(nom(theme))")
        }
    }

    func testPastillesDeSoinsLisiblesDansLeurTeinte() {
        for theme in themes {
            for (libelle, teinte) in [("En retard", C.dangerText), ("Aujourd'hui", C.infoText), ("Dans N jours", C.successText)] {
                let ratio = contraste(rgb(teinte, theme), pastille(teinte, theme))
                XCTAssertGreaterThanOrEqual(ratio, 4.5, "\(libelle), \(nom(theme)) : \(ratio)")
            }
        }
    }

    func testScoresDeCompatibiliteLisiblesSurCarte() {
        for theme in themes {
            for score in [0.9, 0.6, 0.3] {
                let ratio = contraste(AISuggestionStepView.couleurDuScore(score), sur: C.card, theme)
                XCTAssertGreaterThanOrEqual(ratio, 4.5, "score \(score), \(nom(theme)) : \(ratio)")
            }
        }
    }

    func testScoresGardentTroisCouleursDistinctes() {
        let couleurs = [0.9, 0.6, 0.3].map { rgb(AISuggestionStepView.couleurDuScore($0), .light) }
        XCTAssertNotEqual(couleurs[0].0, couleurs[1].0)
        XCTAssertNotEqual(couleurs[1].0, couleurs[2].0)
    }

    func testJoursHorsDuMoisEtSousTitresLisibles() {
        for theme in themes {
            XCTAssertGreaterThanOrEqual(contraste(C.textMuted, sur: C.card, theme), 4.5, "textMuted sur carte, \(nom(theme))")
            XCTAssertGreaterThanOrEqual(contraste(C.textSecondary, sur: C.background, theme), 4.5, "textSecondary sur fond, \(nom(theme))")
        }
    }

    func testBlancLisibleSurLeBoutonDestructif() {
        for theme in themes {
            XCTAssertGreaterThanOrEqual(contraste(.white, sur: C.dangerFill, theme), 4.5, "Se déconnecter, \(nom(theme))")
        }
    }

    // MARK: - Contour d'une commande (3:1)

    func testCercleDeChoixNonCocheVisibleSurCarte() {
        for theme in themes {
            XCTAssertGreaterThanOrEqual(contraste(C.fieldBorder, sur: C.card, theme), 3.0, "fieldBorder sur carte, \(nom(theme))")
        }
    }
}
