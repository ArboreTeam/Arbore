import XCTest

/// Rappels d'arrosage (#919), sur le jardin factice : l'intervalle proposé
/// vient de `wateringIntervalDays` de la fiche, quelle que soit la langue ;
/// sans donnée, 7 jours ou le réglage de l'utilisateur ; une fiche qui arrive
/// après un choix de l'utilisateur ne l'écrase pas.
///
/// Fiches factices : Lavande 7 à 14 jours, Géranium-lierre 2 à 4 jours,
/// Basilic 1 à 3 jours. Une capture est jointe à chaque étape clé.
/// Ne demande ni compte ni réseau : tourne sans variable d'environnement.
final class RappelArrosageUITests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    // MARK: Outils

    private func lancer(_ arguments: [String], langue: String = "fr") -> XCUIApplication {
        let app = XCUIApplication()
        let region = langue == "fr" ? "fr_FR" : "\(langue)_\(langue.uppercased())"
        app.launchArguments = ["-mockGarden"] + arguments + ["-AppleLanguages", "(\(langue))", "-AppleLocale", region]
        app.launch()
        return app
    }

    /// Ouvre la page Eau d'une fiche, puis le formulaire de rappel.
    private func ouvrirFormulaireDepuisLaFiche(rang: Int, langue: String = "fr", autres: [String] = []) -> XCUIApplication {
        let app = lancer(["-mockScreen", "guide-eau", "-mockFicheRang", "\(rang)"] + autres, langue: langue)
        let creer = app.buttons["water.createRoutine"]
        XCTAssertTrue(creer.waitForExistence(timeout: 30), "la page Eau factice ne s'affiche pas")
        if !creer.isHittable { app.swipeUp() }
        creer.tap()
        XCTAssertTrue(frequence(app, "daily").waitForExistence(timeout: 10), "le formulaire de rappel ne s'ouvre pas")
        return app
    }

    private func frequence(_ app: XCUIApplication, _ nom: String) -> XCUIElement {
        app.buttons["routine.frequency.\(nom)"]
    }

    private func jours(_ app: XCUIApplication) -> String {
        let texte = app.staticTexts["routine.customDays"]
        return texte.waitForExistence(timeout: 5) ? texte.label : "(absent)"
    }

    private func capture(_ app: XCUIApplication, _ nom: String) {
        let piece = XCTAttachment(screenshot: app.screenshot())
        piece.name = nom
        piece.lifetime = .keepAlways
        add(piece)
    }

    private func attendreSelection(_ element: XCUIElement, _ attendu: Bool, delai: TimeInterval = 10) {
        let p = NSPredicate(format: "isSelected == %@", NSNumber(value: attendu))
        expectation(for: p, evaluatedWith: element)
        waitForExpectations(timeout: delai)
    }

    // MARK: 1. L'intervalle vient de la fiche

    func test_1_intervalleDeLaFiche_deuxAQuatreJours() {
        let app = ouvrirFormulaireDepuisLaFiche(rang: 2)   // Géranium-lierre, 2 à 4 jours
        attendreSelection(frequence(app, "custom"), true)
        XCTAssertEqual(jours(app), "2", "borne basse de la plage 2 à 4 jours")
        XCTAssertFalse(frequence(app, "daily").isSelected, "« jour » dans le texte ne doit plus donner « tous les jours »")
        capture(app, "1-fiche-geranium-2-jours")
    }

    func test_1_intervalleDeLaFiche_septAQuatorzeJours() {
        let app = ouvrirFormulaireDepuisLaFiche(rang: 0)   // Lavande, 7 à 14 jours
        attendreSelection(frequence(app, "weekly"), true)
        capture(app, "1-fiche-lavande-hebdomadaire")
    }

    // MARK: 2. Les langues

    func test_2_espagnol() {
        let app = ouvrirFormulaireDepuisLaFiche(rang: 2, langue: "es")
        attendreSelection(frequence(app, "custom"), true)
        XCTAssertEqual(jours(app), "2")
        capture(app, "2-espagnol-geranium-2-jours")
    }

    func test_2_allemand() {
        let app = ouvrirFormulaireDepuisLaFiche(rang: 3, langue: "de")  // Basilic, 1 à 3 jours
        attendreSelection(frequence(app, "daily"), true)
        capture(app, "2-allemand-basilic-1-jour")
    }

    // MARK: 3. Sans intervalle : 7 jours

    func test_3_sansIntervalleSeptJours() {
        let app = ouvrirFormulaireDepuisLaFiche(rang: 2, autres: ["-mockSansIntervalle"])
        attendreSelection(frequence(app, "weekly"), true)
        capture(app, "3-sans-intervalle-7-jours")
    }

    // MARK: 4. Le réglage par défaut est repris

    func test_4_reglageParDefautQuatreJours() {
        // Le réglage « Fréquence » des notifications vaut 4 jours.
        let app = ouvrirFormulaireDepuisLaFiche(rang: 2, autres: ["-mockSansIntervalle", "-wateringFrequency", "4"])
        attendreSelection(frequence(app, "custom"), true)
        XCTAssertEqual(jours(app), "4", "sans intervalle dans la fiche, le réglage de l'utilisateur est proposé")
        capture(app, "4-reglage-4-jours")
    }

    // MARK: 5. Le choix de l'utilisateur est gardé

    /// Dans le jardin, l'écran ne connaît que l'identifiant de la plante :
    /// la fiche est lue, ici avec 4 secondes de retard.
    private func ouvrirFormulaireDuJardin(_ autres: [String]) -> XCUIApplication {
        let app = lancer(["-mockScreen", "jardin-soins", "-mockDelaiFiche", "4"] + autres)
        let planifier = app.buttons["care.plan"]
        XCTAssertTrue(planifier.waitForExistence(timeout: 30), "le segment Soins factice ne s'affiche pas")
        planifier.tap()
        XCTAssertTrue(app.buttons["routine.plant"].waitForExistence(timeout: 10), "le formulaire du jardin ne s'ouvre pas")
        return app
    }

    /// Le menu des plantes s'ouvre avec une animation : un toucher trop tôt se
    /// perd et le menu reste ouvert sur la plante d'avant. On attend que le
    /// basilic soit touchable, puis que le choix soit pris, et on retouche une
    /// fois si besoin.
    private func choisirLeBasilic(_ app: XCUIApplication) {
        let plante = app.buttons["routine.plant"]
        let basilic = app.buttons["Basilic grand vert"]
        let estChoisi = NSPredicate(format: "label CONTAINS %@", "Basilic grand vert")
        for _ in 0..<2 {
            if !basilic.exists { plante.tap() }
            XCTAssertTrue(basilic.waitForExistence(timeout: 5), "le basilic n'est pas proposé")
            let touchable = XCTNSPredicateExpectation(predicate: NSPredicate(format: "isHittable == true"), object: basilic)
            _ = XCTWaiter().wait(for: [touchable], timeout: 5)
            basilic.tap()
            let pris = XCTNSPredicateExpectation(predicate: estChoisi, object: plante)
            if XCTWaiter().wait(for: [pris], timeout: 3) == .completed { return }
        }
        XCTFail("le basilic n'a pas été choisi")
    }

    func test_5_laFicheArriveeApresNEcrasePasLeChoix() {
        let app = ouvrirFormulaireDuJardin([])
        choisirLeBasilic(app)                       // sa fiche (1 à 3 jours) arrive dans 4 s
        let mensuel = frequence(app, "monthly")
        for _ in 0..<4 where !(mensuel.exists && mensuel.isHittable) { app.swipeUp() }
        mensuel.tap()                               // l'utilisateur choisit avant
        capture(app, "5-choix-mensuel-avant-la-fiche")
        // La fiche est arrivée : on attend son marqueur, pas un délai fixe.
        XCTAssertTrue(app.otherElements["routine.ficheLue"].waitForExistence(timeout: 20),
                      "la lecture de la fiche ne s'est pas terminée")
        // Après le défilement, les boutons peuvent être sortis de l'écran.
        let quotidien = frequence(app, "daily")
        for _ in 0..<4 where !quotidien.exists { app.swipeDown() }
        XCTAssertTrue(mensuel.waitForExistence(timeout: 5), "le bouton mensuel a disparu")
        XCTAssertTrue(quotidien.waitForExistence(timeout: 5), "le bouton quotidien est introuvable")
        XCTAssertTrue(mensuel.isSelected, "le choix de l'utilisateur doit rester")
        XCTAssertFalse(quotidien.isSelected)
        capture(app, "5-choix-garde-apres-la-fiche")
    }

    func test_5_temoin_sansChoixLaFicheSAppliqueEnArrivant() {
        let app = ouvrirFormulaireDuJardin([])
        choisirLeBasilic(app)
        capture(app, "5-temoin-avant-la-fiche")
        attendreSelection(frequence(app, "daily"), true, delai: 12)
        capture(app, "5-temoin-fiche-appliquee-1-jour")
    }

    // MARK: Le réglage, dans Profil › Notifications

    func test_4_leReglageExpliqueSonRole() {
        let app = lancer(["-mockScreen", "profil", "-wateringFrequency", "4"])
        let ligne = app.buttons.matching(NSPredicate(format: "label CONTAINS[c] %@", "notification")).firstMatch
        XCTAssertTrue(ligne.waitForExistence(timeout: 30), "la ligne Notifications du profil est introuvable")
        if !ligne.isHittable { app.swipeUp() }
        ligne.tap()
        let explication = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "Proposé à la création d'un rappel")).firstMatch
        XCTAssertTrue(explication.waitForExistence(timeout: 10), "l'explication du réglage n'est pas affichée")
        XCTAssertTrue(app.staticTexts["Tous les 4 jours"].exists, "le réglage à 4 jours n'est pas repris")
        capture(app, "4-reglage-notifications")
    }
}
