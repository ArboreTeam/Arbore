import XCTest

/// Les dates du formulaire de rappel suivent la langue de l'app, dans les 4
/// langues : « Commencer le » (date) et l'heure du rappel. Avant : la date
/// s'affichait « Dec 14, 2026 » dans une app en français, parce que le réglage
/// de langue par défaut (« système ») n'était pas une locale.
/// Une capture par langue, sur le jardin factice.
final class DatesRappelUITests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = true
    }

    private func ouvrirFormulaire(langue: String, region: String, autres: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-mockGarden", "-mockScreen", "guide-eau", "-mockFicheRang", "2",
                               "-AppleLanguages", "(\(langue))", "-AppleLocale", region] + autres
        app.launch()
        let creer = app.buttons["water.createRoutine"]
        XCTAssertTrue(creer.waitForExistence(timeout: 30), "la page Eau factice ne s'affiche pas")
        if !creer.isHittable { app.swipeUp() }
        creer.tap()
        let date = app.datePickers["routine.firstDate"]
        XCTAssertTrue(date.waitForExistence(timeout: 10), "le sélecteur de date est introuvable")
        for _ in 0..<4 where !date.isHittable { app.swipeUp() }
        return app
    }

    /// Le texte de la date affichée par le sélecteur compact : l'élément qui
    /// porte l'année en cours (le libellé du sélecteur lui-même n'est que
    /// « Sélecteur de date »).
    private func texteDeLaDate(_ app: XCUIApplication) -> String {
        let annee = String(Calendar(identifier: .gregorian).component(.year, from: Date()))
        let sel = app.datePickers["routine.firstDate"]
        let candidats = sel.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS %@ OR value CONTAINS %@", annee, annee))
            .allElementsBoundByIndex
            .map { e -> String in
                let v = (e.value as? String) ?? ""
                return v.contains(annee) ? v : e.label
            }
        return candidats.first ?? "(date introuvable)"
    }

    private func capture(_ app: XCUIApplication, _ nom: String) {
        let piece = XCTAttachment(screenshot: app.screenshot())
        piece.name = nom
        piece.lifetime = .keepAlways
        add(piece)
    }

    private func verifier(langue: String, region: String, mois: [String], interdits: [String], autres: [String] = [],
                          formatNumerique: Bool = false, nom: String) {
        let app = ouvrirFormulaire(langue: langue, region: region, autres: autres)
        let texte = texteDeLaDate(app)
        // L'allemand affiche la date courte en chiffres : « 14.12.2026 ».
        let numerique = formatNumerique && texte.range(of: #"^\d{1,2}\.\d{1,2}\.\d{4}$"#, options: .regularExpression) != nil
        XCTAssertTrue(numerique || mois.contains { texte.localizedCaseInsensitiveContains($0) },
                      "\(nom) : « \(texte) » n'est pas dans la langue attendue")
        for mot in interdits {
            XCTAssertFalse(texte.contains(mot), "\(nom) : « \(texte) » contient « \(mot) »")
        }
        capture(app, "date-\(nom)")
        // Le calendrier ouvert : noms de mois et de jours dans la langue.
        app.datePickers["routine.firstDate"].buttons.firstMatch.tap()
        Thread.sleep(forTimeInterval: 1.2)
        capture(app, "calendrier-\(nom)")
    }

    // Tous les mois abrégés sont acceptés : le test ne dépend pas du jour où il tourne.
    private let moisFR = ["janv.", "févr.", "mars", "avr.", "mai", "juin", "juil.", "août", "sept.", "oct.", "nov.", "déc."]
    private let moisES = ["ene", "feb", "mar", "abr", "may", "jun", "jul", "ago", "sept", "oct", "nov", "dic"]
    private let moisDE = ["Jan.", "Feb.", "März", "Apr.", "Mai", "Juni", "Juli", "Aug.", "Sept.", "Okt.", "Nov.", "Dez."]
    private let moisEN = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]

    func test_francais() {
        verifier(langue: "fr", region: "fr_FR", mois: moisFR, interdits: ["Dec ", "Jan ", "Feb "], nom: "fr")
    }

    func test_espagnol() {
        verifier(langue: "es", region: "es_ES", mois: moisES, interdits: ["Dec ", "Jan "], nom: "es")
    }

    func test_allemand() {
        verifier(langue: "de", region: "de_DE", mois: moisDE, interdits: ["Dec ", "Jan "], formatNumerique: true, nom: "de")
    }

    func test_anglais() {
        verifier(langue: "en", region: "en_GB", mois: moisEN, interdits: [], nom: "en")
    }

    /// Une langue choisie dans l'app l'emporte sur celle de l'appareil.
    func test_langueChoisieDansLApp() {
        verifier(langue: "fr", region: "fr_FR", mois: moisES, interdits: ["Dec "],
                 autres: ["-selectedLanguage", "es"], nom: "choisie-es-sur-appareil-fr")
    }

    /// L'heure du rappel : roue en 24 h en français, espagnol et allemand.
    func test_heureEn24hHorsAnglais() {
        for (langue, region) in [("fr", "fr_FR"), ("es", "es_ES"), ("de", "de_DE")] {
            let app = ouvrirFormulaire(langue: langue, region: region)
            let roue = app.datePickers["routine.reminderTime"]
            for _ in 0..<4 where !roue.isHittable { app.swipeUp() }
            XCTAssertTrue(roue.exists, "\(langue) : roue de l'heure introuvable")
            let colonnes = roue.pickerWheels.allElementsBoundByIndex.map { $0.value as? String ?? "" }
            XCTAssertFalse(colonnes.contains { $0.contains("AM") || $0.contains("PM") }, "\(langue) : roue en 12 h : \(colonnes)")
            capture(app, "heure-\(langue)")
            app.terminate()
        }
    }
}
