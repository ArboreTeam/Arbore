import XCTest

/// Le plan du jardin factice en AX5 (accessibilité A29) : l'alerte « plantes
/// trop serrées » grandit sans plafond et reste sous le plan, avec « Ajuster
/// en RA » ; une légende sous le plan donne le numéro et le nom de chaque
/// plante. Au texte par défaut, pas de légende (le reste est couvert par
/// `PlanJardinUITests`).
final class PlanTailleDuTexteUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
    }

    override func tearDownWithError() throws {
        app.terminate()
    }

    @MainActor
    private func ouvrirLePlan(_ autres: [String] = []) -> (plan: XCUIElement, alerte: XCUIElement) {
        app.launchArguments = ["-mockGarden", "-mockSansReperage", "-mockScreen", "jardin-plan"] + autres
            + ["-AppleLanguages", "(fr)", "-AppleLocale", "fr_FR"]
        app.launch()
        let plan = app.descendants(matching: .any)["plan.map"]
        XCTAssertTrue(plan.waitForExistence(timeout: 30), "le plan ne s'affiche pas")
        let alerte = app.descendants(matching: .any)["plan.crowded"]
        return (plan, alerte)
    }

    @MainActor
    func test_enAX5LAlerteEstSousLePlanEtLisible() throws {
        let (plan, alerte) = ouvrirLePlan(["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
        // La page défile : l'alerte est sous le plan, peut-être hors de l'écran.
        for _ in 0..<4 where !alerte.exists || !alerte.isHittable {
            app.swipeUp()
        }
        XCTAssertTrue(alerte.waitForExistence(timeout: 10), "l'alerte a disparu en AX5")
        XCTAssertGreaterThanOrEqual(alerte.frame.minY, plan.frame.maxY - 1, "l'alerte recouvre le plan en AX5")
        let titre = alerte.staticTexts.firstMatch
        XCTAssertGreaterThan(titre.frame.height, 30, "le titre de l'alerte ne grandit pas en AX5")
        XCTAssertTrue(app.buttons["Ajuster en RA"].exists, "« Ajuster en RA » a disparu en AX5")
    }

    @MainActor
    func test_enAX5LaLegendeDonneTousLesNoms() throws {
        let (plan, _) = ouvrirLePlan(["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
        let legende = app.descendants(matching: .any)["plan.legend"]
        XCTAssertTrue(legende.waitForExistence(timeout: 10), "pas de légende sous le plan en AX5")
        XCTAssertGreaterThanOrEqual(legende.frame.minY, plan.frame.maxY - 1, "la légende recouvre le plan")
        // Amène le haut de la légende sous les onglets, sans dépasser.
        let depart = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.85))
        let decalage = max(0, legende.frame.minY - 300)
        depart.press(forDuration: 0.05, thenDragTo: depart.withOffset(CGVector(dx: 0, dy: -decalage)))
        let capture = XCTAttachment(screenshot: app.screenshot())
        capture.name = "plan-ax5-legende"
        capture.lifetime = .keepAlways
        add(capture)
        // Les noms visibles sur le plan au texte par défaut.
        for nom in ["Lavande vraie", "Géranium-lierre", "Romarin"] {
            XCTAssertTrue(legende.staticTexts[nom].exists, "« \(nom) » manque à la légende")
        }
        for numero in 1...3 {
            XCTAssertTrue(legende.staticTexts["\(numero)"].exists, "le numéro \(numero) manque à la légende")
        }
    }

    @MainActor
    func test_auTexteParDefautPasDeLegende() throws {
        let (plan, _) = ouvrirLePlan()
        XCTAssertTrue(plan.exists)
        XCTAssertFalse(app.descendants(matching: .any)["plan.legend"].exists, "légende affichée au texte par défaut")
    }
}
