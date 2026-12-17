//
//  ArboreUiUITestsLaunchTests.swift
//  ArboreUiUITests
//
//  Created by Hugo Rath on 14/03/2025.
//

import XCTest

final class ArboreUiUITestsLaunchTests: XCTestCase {

    override class var runsForEachTargetApplicationUIConfiguration: Bool {
        false
    }

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testLaunch() throws {
        let app = XCUIApplication()
        app.launch()

        XCTAssertTrue(
            app.wait(for: .runningForeground, timeout: 15),
            "The application did not reach the foreground after launch."
        )

        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = "Launch Screen"
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    /// Premier lancement tel que le fait App Review (rejet de la 1.1.0,
    /// guideline 2.1) : en anglais, sans session, l'écran de connexion
    /// s'affiche et l'app reste au premier plan, sur iPhone comme sur iPad
    /// (en mode compatibilité). Le champ mot de passe sert de repère : il ne
    /// dépend pas de la langue.
    @MainActor
    func testPremierLancementEnAnglaisAfficheLaConnexionSansPlanter() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(en-US)", "-AppleLocale", "en_US"]
        app.launch()

        XCTAssertTrue(app.secureTextFields.firstMatch.waitForExistence(timeout: 30),
                      "l'écran de connexion ne s'affiche pas au premier lancement")
        // Laisse passer le travail de démarrage différé (configuration
        // distante, SDK) : un plantage tardif ferait quitter le premier plan.
        let attente = expectation(description: "démarrage différé")
        DispatchQueue.main.asyncAfter(deadline: .now() + 10) { attente.fulfill() }
        wait(for: [attente], timeout: 15)
        XCTAssertEqual(app.state, .runningForeground, "l'app a quitté le premier plan après son lancement")

        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = "Premier lancement (\(UIDevice.current.userInterfaceIdiom == .pad ? "iPad" : "iPhone"))"
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
