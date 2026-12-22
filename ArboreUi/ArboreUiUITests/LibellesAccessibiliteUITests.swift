import XCTest

/// Ce que VoiceOver lit, sur le jardin factice (ni compte ni réseau) :
///
///   - A25 : aucune icône décorative n'est lue par son nom de symbole ;
///   - A26 : « Scanner la pièce en 3D », grisée sans LiDAR, est désactivée ;
///   - A27 : la case d'acceptation dit ce qu'elle fait accepter, et un jour du
///     calendrier est annoncé avec son mois ;
///   - A30 : la compatibilité du jardin suggéré se lit en une fois.
///
/// A23 (titres) n'est pas vérifiable ici : XCUITest n'expose pas le trait
/// « en-tête ». Il est relevé avec le client VoiceOver d'idb.
final class LibellesAccessibiliteUITests: XCTestCase {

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
        app.launchArguments = ["-mockGarden"] + (ecran.map { ["-mockScreen", $0] } ?? []) + autres
            + ["-AppleLanguages", "(fr)", "-AppleLocale", "fr_FR"]
        app.launch()
        _ = app.buttons.firstMatch.waitForExistence(timeout: 20)
    }

    private func element(_ format: String, _ args: CVarArg...) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: format, argumentArray: args)).firstMatch
    }

    // MARK: - A25

    @MainActor
    func test_aucuneIconeNEstLueParSonNomDeSymbole() throws {
        let cas: [(ecran: String?, autres: [String], noms: [String])] = [
            ("fiche", [], ["sparkle.magnifyingglass", "doc.text.below.ecg.fill"]),
            ("jardin-soins", [], ["leaf.arrow.circlepath", "leaf", "sparkles"]),
            ("accueil", ["-mockSansJardin"], ["leaf"]),
            ("questionnaire-aiSuggestion", [], ["Scintillement", "sparkles"]),
            ("questionnaire-lieu", [], ["Service De Localisation", "location.fill"])
        ]
        for (ecran, autres, noms) in cas {
            ouvrir(ecran, autres)
            Thread.sleep(forTimeInterval: 2)
            for nom in noms {
                // Ce que VoiceOver lit : un élément seul, ou un bouton dont le
                // nom contient le symbole. Les enfants d'un bouton restent
                // visibles de XCUITest, mais VoiceOver ne lit que le bouton.
                let egal = NSPredicate(format: "label ==[c] %@", nom)
                let partout = app.descendants(matching: .any).matching(egal).count
                let dansUnBouton = app.buttons.descendants(matching: .any).matching(egal).count
                XCTAssertEqual(partout - dansUnBouton, 0, "\(ecran ?? "accueil") : « \(nom) » est encore lu")
                let bouton = app.buttons.matching(NSPredicate(format: "label CONTAINS[c] %@", nom)).firstMatch
                XCTAssertFalse(bouton.exists, "\(ecran ?? "accueil") : un bouton se lit « \(bouton.label) »")
            }
            app.terminate()
        }
    }

    // MARK: - A26

    @MainActor
    func test_scanDeLaPieceSansLiDARAnnonceDesactive() throws {
        ouvrir("questionnaire-scanMethod")
        let carte = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Scanner la pièce en 3D")).firstMatch
        XCTAssertTrue(carte.waitForExistence(timeout: 10))
        // Le simulateur n'a pas de LiDAR : la carte doit être désactivée, et
        // VoiceOver le dit (« estompé »).
        XCTAssertFalse(carte.isEnabled, "la carte grisée reste annoncée comme active")
    }

    // MARK: - A27

    @MainActor
    func test_caseDAcceptationNommeLesDeuxDocuments() throws {
        ouvrir(nil, ["-mockDeconnecte"])
        let lien = app.buttons["S'inscrire"]
        XCTAssertTrue(lien.waitForExistence(timeout: 10))
        lien.tap()
        let caseAcceptation = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "J’ai lu et j’accepte les")).firstMatch
        XCTAssertTrue(caseAcceptation.waitForExistence(timeout: 10))
        XCTAssertTrue(caseAcceptation.label.contains("Conditions Générales d'Utilisation"), caseAcceptation.label)
        XCTAssertTrue(caseAcceptation.label.contains("Politique de Confidentialité"), caseAcceptation.label)
    }

    @MainActor
    func test_jourDuCalendrierAnnonceSonMois() throws {
        ouvrir("jardin-soins")
        let mois = ["janvier", "février", "mars", "avril", "mai", "juin", "juillet",
                    "août", "septembre", "octobre", "novembre", "décembre"]
        let jour = app.buttons.matching(NSPredicate(format: "label MATCHES %@", #"^\d{1,2} \p{L}+, .*"#)).firstMatch
        XCTAssertTrue(jour.waitForExistence(timeout: 10), "aucun jour annoncé avec son mois")
        let nomDuMois = jour.label.split(separator: ",")[0].split(separator: " ").last.map(String.init) ?? ""
        XCTAssertTrue(mois.contains(nomDuMois), jour.label)
    }

    // MARK: - Bouton flottant de Soins

    @MainActor
    func test_boutonFlottantDeSoinsPorteSonNom() throws {
        ouvrir("jardin-soins")
        let bouton = app.buttons["Créer une routine"]
        XCTAssertTrue(bouton.waitForExistence(timeout: 10), "le bouton flottant n'a pas de nom")
        XCTAssertGreaterThanOrEqual(bouton.frame.width, 44)
        XCTAssertGreaterThanOrEqual(bouton.frame.height, 44)
    }

    // MARK: - A30

    @MainActor
    func test_compatibiliteSeLitEnUneFois() throws {
        ouvrir("questionnaire-aiSuggestion")
        let bloc = element("label == %@", "Compatibilité globale")
        XCTAssertTrue(bloc.waitForExistence(timeout: 10))
        let valeur = bloc.value as? String ?? ""
        XCTAssertTrue(valeur.contains("%"), "valeur : \(valeur)")
        // Le niveau est dans la valeur du même élément : un seul arrêt. Les
        // textes enfants restent visibles de XCUITest, pas de VoiceOver
        // (vérifié avec le client VoiceOver d'idb).
        XCTAssertTrue(valeur.contains("compatibilité") || valeur.contains("Compatibilité"), "valeur : \(valeur)")
    }
}
