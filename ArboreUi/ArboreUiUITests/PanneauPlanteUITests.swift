import XCTest

/// Vérification rapide du panneau de plante du plan, sur le jardin factice.
///
/// Touche une plante du plan de « Mon balcon », photographie le panneau qui
/// s'ouvre et contrôle trois choses : le panneau est là, il n'affiche pas
/// d'état de santé que l'app ne connaît pas, et les boutons de zoom restent
/// atteignables au-dessus de lui.
///
/// Comme `VerificationAffichageUITests`, ce test ne tourne que sur demande :
/// sans `ARBORE_VERIFY_DISPLAY=1`, il rend un `XCTSkip`. Variables lues
/// (préfixe `TEST_RUNNER_` côté `xcodebuild`) :
///
///   - `ARBORE_VERIFY_DISPLAY`  : `1` pour exécuter ;
///   - `ARBORE_VERIFY_OUT`      : dossier de sortie, sur la machine hôte ;
///   - `ARBORE_VERIFY_VARIANTE` : nom de la variante, par exemple `clair-defaut` ;
///   - `ARBORE_VERIFY_LANGUE`   : langue de l'app, `fr` par défaut.
///
/// L'apparence et la taille du texte se règlent avant, par `xcrun simctl ui`.
final class PanneauPlanteUITests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = true
    }

    @MainActor
    func test_panneauDePlanteDuPlan() throws {
        let environnement = ProcessInfo.processInfo.environment
        guard environnement["ARBORE_VERIFY_DISPLAY"] == "1" else {
            throw XCTSkip("Capture réservée à la vérification d'affichage (ARBORE_VERIFY_DISPLAY=1).")
        }
        guard let chemin = environnement["ARBORE_VERIFY_OUT"], !chemin.isEmpty else {
            return XCTFail("ARBORE_VERIFY_OUT manquant")
        }
        let variante = environnement["ARBORE_VERIFY_VARIANTE"] ?? "variante"
        let langue = environnement["ARBORE_VERIFY_LANGUE"] ?? "fr"
        let region = langue == "fr" ? "fr_FR" : "\(langue)_\(langue.uppercased())"
        let dossier = URL(fileURLWithPath: chemin).appendingPathComponent(variante, isDirectory: true)
        try FileManager.default.createDirectory(at: dossier, withIntermediateDirectories: true)

        let app = XCUIApplication()
        app.launchArguments = [
            "-mockGarden", "-mockScreen", "jardin-plan",
            "-AppleLanguages", "(\(langue))", "-AppleLocale", region
        ]
        app.launch()
        defer { app.terminate() }

        let zoom = app.buttons["plan.zoom.fit"]
        XCTAssertTrue(zoom.waitForExistence(timeout: 30), "le plan du jardin factice ne s'affiche pas")
        Thread.sleep(forTimeInterval: 1.5)

        // Les plantes du jardin factice, par leur étiquette sur le plan.
        var touchee: String?
        for nom in ["Romarin", "Lavande vraie", "Basilic grand vert", "Géranium-lierre"] {
            let marqueur = app.descendants(matching: .any)
                .matching(NSPredicate(format: "label == %@", nom)).firstMatch
            if marqueur.exists && marqueur.isHittable {
                marqueur.tap()
                touchee = nom
                break
            }
        }
        guard let plante = touchee else {
            return XCTFail("aucune plante touchable sur le plan")
        }

        // Le panneau charge la fiche puis montre son seul bouton.
        let details = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", libelleVoirDetails(langue))).firstMatch
        XCTAssertTrue(details.waitForExistence(timeout: 15), "le panneau de « \(plante) » ne s'ouvre pas")
        Thread.sleep(forTimeInterval: 1.0)

        try XCUIScreen.main.screenshot().pngRepresentation
            .write(to: dossier.appendingPathComponent("panneau-plante.png"))

        // L'app ne connaît pas l'état d'une plante posée : elle ne l'affiche pas.
        for etat in ["En bonne santé", "Healthy", "En buen estado", "Gesund"] {
            XCTAssertFalse(app.staticTexts[etat].exists, "« \(etat) » affiché sans état connu")
        }

        // Les boutons de zoom ne passent pas sous le panneau.
        // Le plan n'a plus que « ⤢ » (UI Kit v0.20) : le zoom se fait au pincement.
        for identifiant in ["plan.zoom.fit"] {
            let bouton = app.buttons[identifiant]
            XCTAssertTrue(bouton.exists && bouton.isHittable, "\(identifiant) inatteignable, panneau ouvert")
            XCTAssertLessThanOrEqual(bouton.frame.maxY, details.frame.minY,
                                     "\(identifiant) reste à la hauteur du panneau")
        }
    }

    private func libelleVoirDetails(_ langue: String) -> String {
        switch langue {
        case "en": return "See details"
        case "es": return "Ver detalles"
        case "de": return "Details anzeigen"
        default: return "Voir détails"
        }
    }
}
