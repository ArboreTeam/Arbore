import XCTest

/// F17 : parcours invité vérifiable sans réseau ni compte.
///
/// - L'écran de connexion affiche le nouveau sous-titre de l'accès invité.
/// - Depuis une session invité (`-mockInvite`, jardin factice), l'entrée
///   « Créer un compte » du profil ouvre l'inscription, qui annonce que les
///   jardins seront conservés et n'offre pas de « continuer sans compte ».
///
/// Aucun identifiant n'est saisi, aucun appel Firebase n'est fait.
final class LiaisonInviteUITests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func test_ecranDeConnexionAnnonceQueLesJardinsSontConserves() {
        let app = XCUIApplication()
        app.launchArguments = ["-isLoggedIn", "NO", "-AppleLanguages", "(fr)", "-AppleLocale", "fr_FR"]
        app.launch()
        defer { app.terminate() }

        let sousTitre = app.staticTexts["Découvre le catalogue et crée tes jardins. Tu pourras créer un compte plus tard sans les perdre."]
        XCTAssertTrue(sousTitre.waitForExistence(timeout: 30), "le sous-titre invité n'est pas affiché")
        XCTAssertFalse(app.staticTexts["Découvre le catalogue et les plantes. Tes jardins ne seront pas sauvegardés."].exists)
    }

    @MainActor
    func test_depuisUneSessionInviteLeProfilOuvreLInscription() {
        let app = XCUIApplication()
        app.launchArguments = ["-mockGarden", "-mockInvite", "-mockScreen", "profil",
                               "-AppleLanguages", "(fr)", "-AppleLocale", "fr_FR"]
        app.launch()
        defer { app.terminate() }

        let creer = app.buttons["profile.createAccount"]
        XCTAssertTrue(creer.waitForExistence(timeout: 30), "l'entrée « Créer un compte » manque au profil invité")
        creer.tap()

        let annonce = app.staticTexts["signup.guestHint"]
        XCTAssertTrue(annonce.waitForExistence(timeout: 10), "l'inscription ne s'ouvre pas")
        XCTAssertTrue(app.buttons["signup.cancel"].exists)
        XCTAssertFalse(app.buttons["Continuer sans compte"].exists, "pas d'accès invité depuis une session invité")
    }
}
