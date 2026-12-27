import XCTest

/// Zones de toucher de 44 pt au moins (UI Kit §9), sur le jardin factice :
///
///   - A32 : liens et petits boutons relevés par l'audit du 21/12 ;
///   - A28 : l'œil du mot de passe grandit avec le texte et dit ce qu'il fait ;
///   - A37 : les boutons ronds dessinés plus petits que 44 pt (fiche du plan,
///     chat, Soins, profil, tous les jardins, réglages, mot de passe oublié)
///     réagissent sur 44 pt sans bouger, portent un nom lu par VoiceOver, et
///     leur zone n'en recouvre aucune autre.
///
/// La taille vérifiée est le cadre d'accessibilité du bouton, qui suit la
/// zone qui réagit (`contentShape`). Un appui réel sous le texte la confirme.
final class ZonesDeToucher44UITests: XCTestCase {

    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = true
        app = XCUIApplication()
    }

    override func tearDownWithError() throws {
        app.terminate()
    }

    @MainActor
    private func ouvrir(_ ecran: String?, _ autres: [String] = []) {
        app.launchArguments = ["-mockGarden", "-mockSansReperage"] + (ecran.map { ["-mockScreen", $0] } ?? []) + autres
            + ["-AppleLanguages", "(fr)", "-AppleLocale", "fr_FR"]
        app.launch()
        _ = app.buttons.firstMatch.waitForExistence(timeout: 20)
    }

    private func bouton(_ debut: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", debut)).firstMatch
    }

    @MainActor
    private func verifier44(_ libelles: [String], ecran: String, file: StaticString = #filePath, line: UInt = #line) {
        for libelle in libelles {
            let b = bouton(libelle)
            guard b.waitForExistence(timeout: 10) else {
                XCTFail("\(ecran) : « \(libelle) » introuvable", file: file, line: line); continue
            }
            XCTAssertGreaterThanOrEqual(b.frame.height.rounded(), 44, "\(ecran) : « \(libelle) » fait \(b.frame.height) pt de haut", file: file, line: line)
            XCTAssertGreaterThanOrEqual(b.frame.width.rounded(), 44, "\(ecran) : « \(libelle) » fait \(b.frame.width) pt de large", file: file, line: line)
        }
    }

    @MainActor
    func test_connexion() throws {
        ouvrir(nil, ["-mockDeconnecte"])
        verifier44(["Mot de passe oublié ?", "S'inscrire", "Afficher le mot de passe",
                    "Conditions Générales d'Utilisation", "Politique de Confidentialité"], ecran: "connexion")
    }

    @MainActor
    func test_inscriptionEtInvite() throws {
        ouvrir(nil, ["-mockDeconnecte"])
        bouton("S'inscrire").tap()
        verifier44(["J’ai lu et j’accepte les", "Conditions Générales d'Utilisation",
                    "Politique de Confidentialité", "Se connecter", "Afficher le mot de passe"], ecran: "inscription")
        app.terminate()
        ouvrir(nil, ["-mockDeconnecte"])
        let invite = bouton("Continuer sans compte")
        for _ in 0..<4 where !invite.isHittable { app.swipeUp() }
        invite.tap()
        // La feuille est mesurée posée, pas pendant son ouverture.
        Thread.sleep(forTimeInterval: 1.5)
        verifier44(["J’ai lu et j’accepte les", "Conditions Générales d'Utilisation",
                    "Politique de Confidentialité", "Retour"], ecran: "acceptation en invité")
    }

    @MainActor
    func test_ficheCatalogueSuggestionEtRA() throws {
        ouvrir("fiche")
        let tout = bouton("Tout voir")
        for _ in 0..<6 where !(tout.exists && tout.isHittable) { app.swipeUp(velocity: .slow) }
        verifier44(["Lire plus", "Tout voir"], ecran: "fiche")
        app.terminate()
        ouvrir("catalogue")
        verifier44(["Filtres"], ecran: "catalogue")
        app.terminate()
        ouvrir("questionnaire-aiSuggestion")
        verifier44(["Tout "], ecran: "jardin suggéré")
        app.terminate()
        ouvrir("ra-consigne-a-placer")
        verifier44(["Passer"], ecran: "RA · plantes à placer")
    }

    /// Un appui 15 pt sous le milieu de « Mot de passe oublié ? » (sous le
    /// texte, dans la zone de 44 pt) ouvre la réinitialisation.
    @MainActor
    func test_appuiSousLeLienMotDePasseOublie() throws {
        ouvrir(nil, ["-mockDeconnecte"])
        let lien = bouton("Mot de passe oublié ?")
        XCTAssertTrue(lien.waitForExistence(timeout: 10))
        // Le texte est centré dans la zone : 15 pt sous son milieu, on est
        // sous le texte (une ligne de note fait environ 18 pt) mais encore
        // dans les 44 pt.
        let zone = lien.frame
        XCTAssertGreaterThanOrEqual(zone.height.rounded(), 44)
        app.coordinate(withNormalizedOffset: .zero)
            .withOffset(CGVector(dx: zone.midX, dy: zone.midY + 15))
            .tap()
        let feuille = app.staticTexts.matching(NSPredicate(format: "label CONTAINS[c] %@", "réinitialis")).firstMatch
        XCTAssertTrue(feuille.waitForExistence(timeout: 5), "l'appui sous le texte ne réagit pas")
    }

    /// A28 : aux tailles Accessibilité, l'œil grandit avec le texte.
    @MainActor
    func test_oeilDuMotDePasseGranditAvecLeTexte() throws {
        ouvrir(nil, ["-mockDeconnecte"])
        let oeil = bouton("Afficher le mot de passe")
        XCTAssertTrue(oeil.waitForExistence(timeout: 10))
        let image = oeil.images.firstMatch
        let normal = (image.exists ? image : oeil).frame.height
        app.terminate()
        ouvrir(nil, ["-mockDeconnecte", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
        let grand = bouton("Afficher le mot de passe")
        XCTAssertTrue(grand.waitForExistence(timeout: 10))
        let imageGrande = grand.images.firstMatch
        let ax5 = (imageGrande.exists ? imageGrande : grand).frame.height
        XCTAssertGreaterThan(ax5, normal, "l'œil reste à \(normal) pt en AX5")
        grand.tap()
        XCTAssertTrue(bouton("Masquer le mot de passe").waitForExistence(timeout: 5))
    }

    // MARK: - A37 : boutons ronds plus petits que 44 pt

    /// Le bouton `identifiant` réagit sur 44 × 44 pt, VoiceOver le lit
    /// `libelle`, et sa zone ne recouvre celle d'aucun autre bouton ni champ
    /// de `dans` (l'écran entier par défaut). Un élément qui contient tout le
    /// bouton est un conteneur, pas un voisin.
    @MainActor
    @discardableResult
    private func verifierLeRond(_ identifiant: String, lu libelle: String, dans conteneur: XCUIElement? = nil,
                                file: StaticString = #filePath, line: UInt = #line) -> XCUIElement {
        let b = app.buttons[identifiant]
        guard b.waitForExistence(timeout: 15) else {
            XCTFail("« \(identifiant) » introuvable", file: file, line: line); return b
        }
        let zone = b.frame
        XCTAssertGreaterThanOrEqual(zone.width.rounded(), 44, "\(identifiant) : \(zone.width) pt de large", file: file, line: line)
        XCTAssertGreaterThanOrEqual(zone.height.rounded(), 44, "\(identifiant) : \(zone.height) pt de haut", file: file, line: line)
        XCTAssertEqual(b.label, libelle, "\(identifiant) : VoiceOver lit « \(b.label) »", file: file, line: line)

        let racine: XCUIElement = conteneur ?? app!
        let voisins = racine.buttons.allElementsBoundByIndex + racine.textFields.allElementsBoundByIndex
            + racine.textViews.allElementsBoundByIndex
        // Seuls comptent les éléments touchables : sous le chat plein écran,
        // la barre d'onglets reste dans l'arbre mais ne reçoit rien.
        for v in voisins where v.exists && v.isHittable && v.identifier != identifiant {
            let autre = v.frame
            guard !autre.isEmpty, autre != zone, !autre.contains(zone) else { continue }
            let commun = autre.intersection(zone)
            XCTAssertTrue(commun.isNull || commun.width < 1 || commun.height < 1,
                          "\(identifiant) recouvre « \(v.label.isEmpty ? v.identifier : v.label) » (\(Int(commun.width)) × \(Int(commun.height)) pt)",
                          file: file, line: line)
        }
        return b
    }

    /// Fiche courte du plan : la croix (24 pt dessinés) réagit sur 44 pt, et
    /// un appui 18 pt à gauche de son milieu, hors du rond dessiné, ferme la
    /// fiche.
    @MainActor
    func test_croixDeLaFicheDuPlan() throws {
        ouvrir("jardin-plan")
        let plan = app.descendants(matching: .any)["plan.map"]
        XCTAssertTrue(plan.waitForExistence(timeout: 30))
        let plante = plan.buttons.allElementsBoundByIndex.first { !$0.label.isEmpty && $0.identifier != "plan.recenter" }
        try XCTUnwrap(plante, "aucune plante sur le plan").tap()
        let fiche = app.descendants(matching: .any)["plan.sheet"]
        XCTAssertTrue(fiche.waitForExistence(timeout: 10))
        Thread.sleep(forTimeInterval: 1)  // fiche posée
        let croix = verifierLeRond("plan.sheet.close", lu: "Fermer", dans: fiche)
        let zone = croix.frame
        app.coordinate(withNormalizedOffset: .zero)
            .withOffset(CGVector(dx: zone.midX - 18, dy: zone.midY))
            .tap()
        let fermee = NSPredicate(format: "exists == false")
        expectation(for: fermee, evaluatedWith: app.buttons["plan.sheet.close"])
        waitForExpectations(timeout: 5)
    }

    @MainActor
    func test_moisDuCalendrierDesSoins() throws {
        ouvrir("jardin-soins")
        let precedent = app.buttons["care.month.previous"]
        for _ in 0..<6 where !(precedent.exists && precedent.isHittable) { app.swipeUp(velocity: .slow) }
        verifierLeRond("care.month.previous", lu: "Mois précédent")
        verifierLeRond("care.month.next", lu: "Mois suivant")
    }

    /// Profil : la photo (36 pt dessinés) réagit sur 44 pt et se nomme ; en
    /// AX5, les initiales gardent une marge dans leur rond de 90 pt.
    @MainActor
    func test_photoEtInitialesDuProfil() throws {
        ouvrir("profil")
        verifierLeRond("profile.photo", lu: "Changer la photo de profil")
        app.terminate()
        ouvrir("profil", ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
        let rond = app.descendants(matching: .any)["profile.avatar"]
        let initiales = app.staticTexts["profile.avatar.initials"]
        XCTAssertTrue(rond.waitForExistence(timeout: 15) && initiales.waitForExistence(timeout: 5))
        let r = rond.frame, t = initiales.frame
        XCTAssertGreaterThanOrEqual(t.minX - r.minX, 8, "initiales à \(t.minX - r.minX) pt du bord gauche du rond")
        XCTAssertGreaterThanOrEqual(r.maxX - t.maxX, 8, "initiales à \(r.maxX - t.maxX) pt du bord droit du rond")
    }

    @MainActor
    func test_historiqueDuChat() throws {
        // « Nouvelle discussion » n'apparaît qu'avec au moins une
        // conversation : `chat-photo` en crée une.
        ouvrir("chat-photo")
        XCTAssertTrue(app.buttons["chat.back"].waitForExistence(timeout: 15))
        app.terminate()
        ouvrir("chat")
        verifierLeRond("chat.close", lu: "Fermer le chat")
        verifierLeRond("chat.new", lu: "Nouvelle discussion")
    }

    /// Conversation avec une photo en attente : retour, photo et « retirer
    /// la photo » (28 pt dessinés), sans recouvrir le champ ni l'envoi.
    @MainActor
    func test_conversationDuChatAvecPhoto() throws {
        ouvrir("chat-photo")
        verifierLeRond("chat.back", lu: "Retour")
        verifierLeRond("chat.photo", lu: "Ajouter une photo")
        verifierLeRond("chat.photo.remove", lu: "Retirer la photo")
    }

    @MainActor
    func test_retourDeTousLesJardins() throws {
        ouvrir("jardin-plan")
        let liste = bouton("Voir mes jardins")
        XCTAssertTrue(liste.waitForExistence(timeout: 20))
        liste.tap()
        Thread.sleep(forTimeInterval: 1)
        verifierLeRond("allGardens.back", lu: "Retour")
    }

    /// Barre des pages de réglages et réinitialisation du mot de passe : la
    /// croix de 42 pt passe à 44.
    @MainActor
    func test_croixDesReglagesEtDuMotDePasseOublie() throws {
        ouvrir("profil")
        let notifications = bouton("Notifications")
        for _ in 0..<6 where !(notifications.exists && notifications.isHittable) { app.swipeUp(velocity: .slow) }
        notifications.tap()
        verifier44(["Retour"], ecran: "réglages · notifications")
        app.terminate()
        ouvrir(nil, ["-mockDeconnecte"])
        bouton("Mot de passe oublié ?").tap()
        let fermer = app.buttons.matching(NSPredicate(format: "label == %@", "Fermer")).firstMatch
        XCTAssertTrue(fermer.waitForExistence(timeout: 10), "réinitialisation : croix introuvable")
        Thread.sleep(forTimeInterval: 1)
        XCTAssertGreaterThanOrEqual(fermer.frame.width.rounded(), 44, "réinitialisation : croix de \(fermer.frame.width) pt")
        XCTAssertGreaterThanOrEqual(fermer.frame.height.rounded(), 44, "réinitialisation : croix de \(fermer.frame.height) pt")
    }
}
