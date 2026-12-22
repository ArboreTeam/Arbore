import XCTest

/// Zones de toucher de 44 pt au moins (UI Kit §9), sur le jardin factice :
///
///   - A32 : liens et petits boutons relevés par l'audit du 21/12 ;
///   - A28 : l'œil du mot de passe grandit avec le texte et dit ce qu'il fait.
///
/// La taille vérifiée est le cadre d'accessibilité du bouton, qui suit la
/// zone qui réagit (`contentShape`). Un appui réel sous le texte la confirme.
final class ZonesDeToucher44UITests: XCTestCase {

    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = true
        app = XCUIApplication()
    }

    override func tearDownWithError() throws {
        app.terminate()
    }

    @MainActor
    private func ouvrir(_ ecran: String?, _ autres: [String] = []) {
        app.launchArguments = ["-mockGarden", "-mockSansReperage"] + (ecran.map { ["-mockScreen", $0] } ?? []) + autres
            + ["-AppleLanguages", "(fr)", "-AppleLocale", "fr_FR"]
        app.launch()
        _ = app.buttons.firstMatch.waitForExistence(timeout: 20)
    }

    private func bouton(_ debut: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", debut)).firstMatch
    }

    @MainActor
    private func verifier44(_ libelles: [String], ecran: String, file: StaticString = #filePath, line: UInt = #line) {
        for libelle in libelles {
            let b = bouton(libelle)
            guard b.waitForExistence(timeout: 10) else {
                XCTFail("\(ecran) : « \(libelle) » introuvable", file: file, line: line); continue
            }
            XCTAssertGreaterThanOrEqual(b.frame.height.rounded(), 44, "\(ecran) : « \(libelle) » fait \(b.frame.height) pt de haut", file: file, line: line)
            XCTAssertGreaterThanOrEqual(b.frame.width.rounded(), 44, "\(ecran) : « \(libelle) » fait \(b.frame.width) pt de large", file: file, line: line)
        }
    }

    @MainActor
    func test_connexion() throws {
        ouvrir(nil, ["-mockDeconnecte"])
        verifier44(["Mot de passe oublié ?", "S'inscrire", "Afficher le mot de passe",
                    "Conditions Générales d'Utilisation", "Politique de Confidentialité"], ecran: "connexion")
    }

    @MainActor
    func test_inscriptionEtInvite() throws {
        ouvrir(nil, ["-mockDeconnecte"])
        bouton("S'inscrire").tap()
        verifier44(["J’ai lu et j’accepte les", "Conditions Générales d'Utilisation",
                    "Politique de Confidentialité", "Se connecter", "Afficher le mot de passe"], ecran: "inscription")
        app.terminate()
        ouvrir(nil, ["-mockDeconnecte"])
        let invite = bouton("Continuer sans compte")
        for _ in 0..<4 where !invite.isHittable { app.swipeUp() }
        invite.tap()
        // La feuille est mesurée posée, pas pendant son ouverture.
        Thread.sleep(forTimeInterval: 1.5)
        verifier44(["J’ai lu et j’accepte les", "Conditions Générales d'Utilisation",
                    "Politique de Confidentialité", "Retour"], ecran: "acceptation en invité")
    }

    @MainActor
    func test_ficheCatalogueSuggestionEtRA() throws {
        ouvrir("fiche")
        let tout = bouton("Tout voir")
        for _ in 0..<6 where !(tout.exists && tout.isHittable) { app.swipeUp(velocity: .slow) }
        verifier44(["Lire plus", "Tout voir"], ecran: "fiche")
        app.terminate()
        ouvrir("catalogue")
        verifier44(["Filtres"], ecran: "catalogue")
        app.terminate()
        ouvrir("questionnaire-aiSuggestion")
        verifier44(["Tout "], ecran: "jardin suggéré")
        app.terminate()
        ouvrir("ra-consigne-a-placer")
        verifier44(["Passer"], ecran: "RA · plantes à placer")
    }

    /// Un appui 15 pt sous le milieu de « Mot de passe oublié ? » (sous le
    /// texte, dans la zone de 44 pt) ouvre la réinitialisation.
    @MainActor
    func test_appuiSousLeLienMotDePasseOublie() throws {
        ouvrir(nil, ["-mockDeconnecte"])
        let lien = bouton("Mot de passe oublié ?")
        XCTAssertTrue(lien.waitForExistence(timeout: 10))
        // Le texte est centré dans la zone : 15 pt sous son milieu, on est
        // sous le texte (une ligne de note fait environ 18 pt) mais encore
        // dans les 44 pt.
        let zone = lien.frame
        XCTAssertGreaterThanOrEqual(zone.height.rounded(), 44)
        app.coordinate(withNormalizedOffset: .zero)
            .withOffset(CGVector(dx: zone.midX, dy: zone.midY + 15))
            .tap()
        let feuille = app.staticTexts.matching(NSPredicate(format: "label CONTAINS[c] %@", "réinitialis")).firstMatch
        XCTAssertTrue(feuille.waitForExistence(timeout: 5), "l'appui sous le texte ne réagit pas")
    }

    /// A28 : aux tailles Accessibilité, l'œil grandit avec le texte.
    @MainActor
    func test_oeilDuMotDePasseGranditAvecLeTexte() throws {
        ouvrir(nil, ["-mockDeconnecte"])
        let oeil = bouton("Afficher le mot de passe")
        XCTAssertTrue(oeil.waitForExistence(timeout: 10))
        let image = oeil.images.firstMatch
        let normal = (image.exists ? image : oeil).frame.height
        app.terminate()
        ouvrir(nil, ["-mockDeconnecte", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
        let grand = bouton("Afficher le mot de passe")
        XCTAssertTrue(grand.waitForExistence(timeout: 10))
        let imageGrande = grand.images.firstMatch
        let ax5 = (imageGrande.exists ? imageGrande : grand).frame.height
        XCTAssertGreaterThan(ax5, normal, "l'œil reste à \(normal) pt en AX5")
        grand.tap()
        XCTAssertTrue(bouton("Masquer le mot de passe").waitForExistence(timeout: 5))
    }
}
