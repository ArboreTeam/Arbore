import XCTest

/// Le plan du jardin (UI Kit v0.21), sur le jardin factice « Mon balcon » :
///
///   1. « Voir détails » de la fiche courte ouvre la fiche complète de la
///      plante, la même que depuis le catalogue ;
///   2. « Recentrer » n'apparaît qu'après un pincement, et ramène au cadrage
///      ajusté, puis disparaît ;
///   3. l'alerte « plantes trop proches » ne recouvre ni le plan ni ses
///      plantes (#999).
///
/// Le jardin factice ne demande ni compte ni réseau : ces tests tournent
/// sans variable d'environnement.
final class PlanJardinUITests: XCTestCase {

    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = [
            "-mockGarden", "-mockScreen", "jardin-plan",
            "-AppleLanguages", "(fr)", "-AppleLocale", "fr_FR"
        ]
        app.launch()
    }

    override func tearDownWithError() throws {
        app.terminate()
    }

    private var plan: XCUIElement { app.descendants(matching: .any)["plan.map"] }

    @MainActor
    func test_voirDetailsOuvreLaFicheComplete() throws {
        XCTAssertTrue(plan.waitForExistence(timeout: 30), "le plan du jardin factice ne s'affiche pas")

        // Une plante du plan, par le nom que porte son bouton photo.
        let romarin = app.buttons["Romarin"]
        XCTAssertTrue(romarin.waitForExistence(timeout: 10), "le romarin n'est pas sur le plan")
        romarin.tap()

        let details = app.buttons["plan.sheet.details"]
        XCTAssertTrue(details.waitForExistence(timeout: 15), "la fiche courte ne s'ouvre pas")
        details.tap()

        // La fiche complète remplace l'écran Jardin : le plan n'est plus là,
        // le nom de la plante l'est.
        let planParti = NSPredicate(format: "exists == false")
        expectation(for: planParti, evaluatedWith: plan)
        waitForExpectations(timeout: 10)
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS[c] %@", "Romarin"))
                        .firstMatch.waitForExistence(timeout: 10),
                      "la fiche complète du romarin ne s'affiche pas")
    }

    @MainActor
    func test_recentrerSeulementApresUnPincement() throws {
        XCTAssertTrue(plan.waitForExistence(timeout: 30), "le plan du jardin factice ne s'affiche pas")
        let recentrer = app.buttons["plan.recenter"]

        // À l'ouverture, le plan est déjà cadré : le bouton n'a rien à faire.
        XCTAssertFalse(recentrer.exists, "« Recentrer » affiché alors que le plan est déjà cadré")

        plan.pinch(withScale: 2.5, velocity: 2)
        XCTAssertTrue(recentrer.waitForExistence(timeout: 5), "« Recentrer » n'apparaît pas après un pincement")
        XCTAssertTrue(plan.frame.contains(recentrer.frame), "« Recentrer » sort du cadre du plan")
        XCTAssertTrue(recentrer.isHittable)

        recentrer.tap()
        let disparu = NSPredicate(format: "exists == false")
        expectation(for: disparu, evaluatedWith: recentrer)
        waitForExpectations(timeout: 5)
    }

    @MainActor
    func test_alertePlantesTropProchesHorsDuPlan() throws {
        XCTAssertTrue(plan.waitForExistence(timeout: 30), "le plan du jardin factice ne s'affiche pas")
        // Le jardin factice a des plantes trop serrées : l'alerte est là.
        let alerte = app.descendants(matching: .any)["plan.crowded"]
        XCTAssertTrue(alerte.waitForExistence(timeout: 10), "l'alerte « plantes trop proches » ne s'affiche pas")
        XCTAssertTrue(app.buttons["plan.crowded.adjust"].exists, "« Ajuster en RA » manque à l'alerte")

        XCTAssertFalse(alerte.frame.intersects(plan.frame),
                       "l'alerte \(alerte.frame) recouvre le plan \(plan.frame)")
        for nom in ["Romarin", "Lavande vraie", "Géranium-lierre"] {
            let plante = app.buttons[nom]
            guard plante.exists else { continue }
            XCTAssertFalse(alerte.frame.intersects(plante.frame), "l'alerte recouvre \(nom)")
        }
        // Sous le plan, pas au-dessus.
        XCTAssertGreaterThanOrEqual(alerte.frame.minY, plan.frame.maxY)
    }
}
