import XCTest

/// Appuis répétés sur « Continuer » dans le questionnaire de création, sur le
/// jardin factice (ni compte ni réseau). Accessibilité A34, constaté sur iPhone
/// avec VoiceOver : pendant le glissement, l'écran qui part gardait son bouton
/// actif, et chaque appui de plus sautait une étape, scan compris.
final class QuestionnaireEtapesUITests: XCTestCase {

    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
    }

    override func tearDownWithError() throws {
        app.terminate()
    }

    @MainActor
    private func ouvrir(_ ecran: String) {
        app.launchArguments = [
            "-mockGarden", "-mockScreen", ecran,
            "-AppleLanguages", "(fr)", "-AppleLocale", "fr_FR"
        ]
        app.launch()
    }

    /// Vérifie l'étape affichée, une fois tous les glissements finis.
    @MainActor
    private func verifierEtape(_ numero: Int, _ message: String) {
        // Un saut se produit dans la seconde : la laisser passer avant de lire.
        Thread.sleep(forTimeInterval: 1.5)
        let repere = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'ÉTAPE '")).firstMatch
        XCTAssertTrue(repere.waitForExistence(timeout: 5))
        XCTAssertEqual(repere.label, "ÉTAPE \(numero) SUR 7", message)
    }

    /// L'étape avant le scan est la seule à mener droit à la suggestion quand
    /// un appui est compté deux fois : le jardin n'existerait pas.
    @MainActor
    func test_appuisRepetesNeSautentPasLeScan() throws {
        ouvrir("questionnaire-safety")
        let continuer = app.buttons["Continuer"]
        XCTAssertTrue(continuer.waitForExistence(timeout: 30))

        continuer.tap(withNumberOfTaps: 5, numberOfTouches: 1)

        verifierEtape(6, "les appuis répétés ont sauté le scan")
        XCTAssertTrue(app.buttons["Démarrer le scan"].exists)
    }

    /// Entre deux étapes déjà remplies, le bouton suivant est actif sous le
    /// doigt : des appuis répétés n'avancent quand même que d'une étape.
    @MainActor
    func test_appuisRepetesNAvancentQueDUneEtape() throws {
        ouvrir("questionnaire-safety")
        let retour = app.buttons["Retour"]
        XCTAssertTrue(retour.waitForExistence(timeout: 30))
        retour.tap()
        verifierEtape(4, "« Retour » n'a pas reculé d'une étape")

        app.buttons["Continuer"].tap(withNumberOfTaps: 3, numberOfTouches: 1)

        verifierEtape(5, "les appuis répétés ont sauté une étape")
    }

    @MainActor
    func test_appuisRepetesSurRetourNeReculentQueDUneEtape() throws {
        ouvrir("questionnaire-safety")
        let retour = app.buttons["Retour"]
        XCTAssertTrue(retour.waitForExistence(timeout: 30))

        retour.tap(withNumberOfTaps: 3, numberOfTouches: 1)

        verifierEtape(4, "les appuis répétés sur « Retour » ont reculé de plusieurs étapes")
    }
}
