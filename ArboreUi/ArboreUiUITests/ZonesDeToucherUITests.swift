import XCTest

/// Zones de toucher, sur le jardin factice (ni compte ni réseau) :
///
///   1. A22 : toucher le bord d'une carte de style choisit cette carte, pas sa
///      voisine ;
///   2. A20 : les onglets Plan et Soins et les jours du calendrier réagissent
///      sur toute leur surface, et annoncent lequel est choisi.
///
/// Les appuis visent des points du dessin, jamais le cadre de l'élément : un
/// cadre trop grand ou trop petit est justement le défaut recherché.
final class ZonesDeToucherUITests: XCTestCase {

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

    /// Touche un point de l'écran, en points depuis le coin haut gauche.
    @MainActor
    private func toucher(x: CGFloat, y: CGFloat) {
        app.coordinate(withNormalizedOffset: .zero)
            .withOffset(CGVector(dx: x, dy: y))
            .tap()
    }

    @MainActor
    private func attendreSelection(_ element: XCUIElement, _ message: String) {
        let choisi = XCTNSPredicateExpectation(predicate: NSPredicate(format: "isSelected == true"), object: element)
        XCTAssertEqual(XCTWaiter().wait(for: [choisi], timeout: 5), .completed, message)
    }

    // MARK: - A22

    @MainActor
    func test_bordDUneCarteDeStyleChoisitCetteCarte() throws {
        // Colonne de gauche puis colonne de droite, chacune sur le bord qui
        // touche sa voisine. `colonne` donne les limites dessinées : sa photo
        // ne déborde pas en largeur.
        let cas: [(carte: String, colonne: String, bordDroit: Bool)] = [
            ("Champêtre & sauvage", "Moderne & minimaliste", true),
            ("Zen & japonais", "Fleuri & coloré", false)
        ]
        for (nom, nomColonne, bordDroit) in cas {
            ouvrir("questionnaire-style")
            let carte = app.buttons[nom]
            let colonne = app.buttons[nomColonne]
            XCTAssertTrue(carte.waitForExistence(timeout: 30), "la carte « \(nom) » ne s'affiche pas")

            let x = bordDroit ? colonne.frame.maxX - 10 : colonne.frame.minX + 10
            toucher(x: x, y: colonne.frame.maxY + 60)

            // Un choix fait avancer d'une étape : « Retour » ramène au style,
            // où la carte choisie porte l'état sélectionné.
            XCTAssertTrue(app.staticTexts["ÉTAPE 3 SUR 7"].waitForExistence(timeout: 10), "aucune carte n'a réagi")
            app.buttons["Retour"].tap()
            XCTAssertTrue(carte.waitForExistence(timeout: 10))
            attendreSelection(carte, "le bord de « \(nom) » a choisi une autre carte")
        }
    }

    @MainActor
    func test_lesCartesDeStyleNeSeChevauchentPas() throws {
        ouvrir("questionnaire-style")
        let gauche = app.buttons["Champêtre & sauvage"]
        let droite = app.buttons["Zen & japonais"]
        XCTAssertTrue(gauche.waitForExistence(timeout: 30))
        XCTAssertLessThanOrEqual(gauche.frame.maxX, droite.frame.minX, "les zones des deux cartes se chevauchent")
    }

    // MARK: - A20

    @MainActor
    func test_ongletsReagissentHorsDuTexteEtAnnoncentLeChoix() throws {
        ouvrir("jardin-plan")
        let plan = app.buttons["Plan"]
        let soins = app.buttons["Soins"]
        XCTAssertTrue(plan.waitForExistence(timeout: 30))
        attendreSelection(plan, "l'onglet ouvert n'est pas annoncé comme choisi")
        XCTAssertFalse(soins.isSelected)

        // Les onglets se partagent la largeur : 56 % est le début du second,
        // loin de son texte.
        let largeur = app.windows.firstMatch.frame.width
        let y = plan.frame.midY
        toucher(x: largeur * 0.56, y: y)
        attendreSelection(soins, "l'onglet Soins ne réagit pas en dehors de son texte")
        XCTAssertFalse(plan.isSelected)

        toucher(x: largeur * 0.12, y: y)
        attendreSelection(plan, "l'onglet Plan ne réagit pas en dehors de son texte")
    }

    @MainActor
    func test_joursDuCalendrierReagissentHorsDuChiffreEtAnnoncentLeChoix() throws {
        ouvrir("jardin-soins")
        // Le 15 ou le 16 : un jour qui n'est pas aujourd'hui, et que les mois
        // voisins affichés dans la grille ne répètent jamais.
        let aujourdHui = Calendar.current.component(.day, from: Date())
        let numero = aujourdHui == 15 ? 16 : 15
        // Annoncé avec son mois depuis A27 : « 15 décembre, 1 action ».
        let jour = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "\(numero) ")).firstMatch
        XCTAssertTrue(jour.waitForExistence(timeout: 30), "le calendrier ne s'affiche pas")

        // Sous le sélecteur d'onglets et au-dessus de la barre du bas.
        let hauteur = app.windows.firstMatch.frame.height
        for _ in 0..<8 where jour.frame.maxY > hauteur - 180 {
            app.swipeUp(velocity: .slow)
        }
        XCTAssertFalse(jour.isSelected)

        // 17 pt à gauche du centre : dans la case, hors du chiffre.
        toucher(x: jour.frame.midX - 17, y: jour.frame.midY)
        attendreSelection(jour, "le \(numero) ne réagit pas en dehors de son chiffre")
    }
}
