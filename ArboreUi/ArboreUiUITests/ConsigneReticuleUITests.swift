import XCTest

/// Une seule consigne sous le réticule, quelle que soit la situation.
///
/// Ouvre la vue RA du jardin factice dans chacune de ses situations
/// (`-mockScreen ra-consigne-<cas>`, cf. `MockGardenRA.swift`) et vérifie deux
/// choses : il n'y a jamais plus d'une capsule à l'écran, et elle dit le bon
/// texte. Le défaut d'origine : en visant une plante, « Surface prête · touche
/// pour planter » et « Touche pour modifier » se superposaient.
///
/// Comme les autres vérifications d'affichage, ce test ne tourne que sur
/// demande : sans `ARBORE_VERIFY_DISPLAY=1` (préfixe `TEST_RUNNER_` côté
/// `xcodebuild`), il rend un `XCTSkip`. `ARBORE_VERIFY_OUT`, facultatif, reçoit
/// une capture par situation.
final class ConsigneReticuleUITests: XCTestCase {

    /// Situation, et texte attendu en français.
    private let situations: [(ecran: String, texte: String)] = [
        ("recherche", "Balaye lentement le sol"),
        ("impossible", "Surface trop inclinée"),
        ("surface-prete", "Surface prête · touche pour planter"),
        ("pret-a-planter", "Touche pour planter"),
        ("plante-visee", "Touche pour modifier"),
        ("plante-visee-sans-choix", "Touche pour modifier"),
        ("plante-selectionnee", "Touche ailleurs pour la relâcher"),
        ("trace", "Touche le sol pour ajouter un coin")
    ]

    override func setUpWithError() throws {
        continueAfterFailure = true
    }

    @MainActor
    func test_uneSeuleConsigneSousLeReticule() throws {
        let environnement = ProcessInfo.processInfo.environment
        guard environnement["ARBORE_VERIFY_DISPLAY"] == "1" else {
            throw XCTSkip("Vérification d'affichage réservée (ARBORE_VERIFY_DISPLAY=1).")
        }
        let sortie = environnement["ARBORE_VERIFY_OUT"].flatMap { $0.isEmpty ? nil : URL(fileURLWithPath: $0) }
        if let sortie {
            try FileManager.default.createDirectory(at: sortie, withIntermediateDirectories: true)
        }

        for situation in situations {
            let app = XCUIApplication()
            app.launchArguments = [
                "-mockGarden", "-mockScreen", "ra-consigne-\(situation.ecran)",
                "-AppleLanguages", "(fr)", "-AppleLocale", "fr_FR"
            ]
            app.launch()

            let capsules = app.descendants(matching: .any).matching(identifier: "ar.reticleHint")
            XCTAssertTrue(capsules.firstMatch.waitForExistence(timeout: 30),
                          "\(situation.ecran) : aucune consigne sous le réticule")
            // Laisser passer les fondus : une seconde capsule aurait le temps
            // d'apparaître.
            Thread.sleep(forTimeInterval: 1.5)

            XCTAssertEqual(capsules.count, 1, "\(situation.ecran) : \(capsules.count) capsules à l'écran")
            XCTAssertEqual(capsules.firstMatch.label, situation.texte, "\(situation.ecran)")

            // Aucune AUTRE consigne ne traîne ailleurs à l'écran, sous un
            // autre identifiant : on cherche les textes eux-mêmes.
            for autre in Set(situations.map(\.texte)) where autre != situation.texte {
                let intrus = app.staticTexts.matching(NSPredicate(format: "label == %@", autre))
                XCTAssertEqual(intrus.count, 0, "\(situation.ecran) : « \(autre) » est aussi à l'écran")
            }

            if let sortie {
                let image = XCUIScreen.main.screenshot().pngRepresentation
                try image.write(to: sortie.appendingPathComponent("consigne-\(situation.ecran).png"))
            }
            app.terminate()
        }
    }
}
