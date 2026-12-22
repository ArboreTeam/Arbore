import XCTest

/// Le plan du jardin factice en AX5 (accessibilité A29) : l'alerte « plantes
/// trop serrées » grandit sans plafond et reste sous le plan, avec « Ajuster
/// en RA ». Le texte par défaut est couvert par `PlanJardinUITests`.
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
}
