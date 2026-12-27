import UIKit
import XCTest

/// Fiche courte du plan du jardin, au texte par défaut (A36) : la ligne de
/// taille adulte (« Taille adulte estimée : Ø 30 cm · 50 cm de haut ») passe
/// à la ligne au lieu d'être tronquée, en français, anglais, allemand et
/// espagnol, pour chaque plante du jardin factice.
///
/// Un texte tronqué garde la hauteur d'une seule ligne : on compare la hauteur
/// affichée à celle qu'il faut pour écrire la ligne entière dans sa largeur,
/// avec la police de l'app (système, 12 pt, demi-gras au réglage par défaut).
final class PlanFicheCourteUITests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = true
    }

    @MainActor func test_tailleAdulteEntiere_fr() throws { try verifierLaTailleAdulte(langue: "fr") }
    @MainActor func test_tailleAdulteEntiere_en() throws { try verifierLaTailleAdulte(langue: "en") }
    @MainActor func test_tailleAdulteEntiere_de() throws { try verifierLaTailleAdulte(langue: "de") }
    @MainActor func test_tailleAdulteEntiere_es() throws { try verifierLaTailleAdulte(langue: "es") }

    // MARK: -

    @MainActor
    private func lancer(_ langue: String) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = [
            "-mockGarden", "-mockScreen", "jardin-plan",
            "-AppleLanguages", "(\(langue))", "-AppleLocale", "\(langue)_\(langue.uppercased())"
        ]
        app.launch()
        return app
    }

    @MainActor
    private func plantes(_ app: XCUIApplication) -> [XCUIElement] {
        let plan = app.descendants(matching: .any)["plan.map"]
        XCTAssertTrue(plan.waitForExistence(timeout: 30), "le plan du jardin factice ne s'affiche pas")
        return plan.buttons.allElementsBoundByIndex.filter { !$0.label.isEmpty && $0.identifier != "plan.recenter" }
    }

    @MainActor
    private func verifierLaTailleAdulte(langue: String) throws {
        var app = lancer(langue)
        let noms = plantes(app).map(\.label)
        XCTAssertFalse(noms.isEmpty, "[\(langue)] aucune plante sur le plan")
        let police = UIFont.systemFont(ofSize: 12, weight: .semibold)
        var lignesVues = 0

        for (rang, nom) in noms.enumerated() {
            if rang > 0 {
                app.terminate()
                app = lancer(langue)
            }
            guard let bouton = plantes(app).first(where: { $0.label == nom }) else {
                XCTFail("[\(langue)] « \(nom) » n'est plus sur le plan"); continue
            }
            bouton.tap()
            let ligne = app.staticTexts["plan.sheet.adult"]
            guard ligne.waitForExistence(timeout: 15) else { continue }  // catalogue sans taille adulte
            lignesVues += 1

            let texte = ligne.label as NSString
            let cadre = ligne.frame
            let besoin = texte.boundingRect(
                with: CGSize(width: cadre.width, height: .greatestFiniteMagnitude),
                options: [.usesLineFragmentOrigin, .usesFontLeading],
                attributes: [.font: police], context: nil
            ).height
            let image = XCTAttachment(screenshot: app.screenshot())
            image.name = "fiche-\(langue)-\(rang)"
            image.lifetime = .keepAlways
            add(image)
            XCTAssertGreaterThanOrEqual(
                cadre.height, besoin - 1,
                "[\(langue)] « \(nom) » : « \(texte) » tronquée (\(Int(cadre.height)) pt affichés, \(Int(besoin.rounded(.up))) pt nécessaires sur \(Int(cadre.width)) pt de large)"
            )
        }
        app.terminate()
        XCTAssertGreaterThan(lignesVues, 0, "[\(langue)] aucune ligne de taille adulte vue")
    }
}
