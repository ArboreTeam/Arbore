import XCTest
@testable import ArboreUi

// ArboreFeedbackTests
//
// Le point central des retours haptiques (UI Kit v0.18, section 8). Ce qui se
// teste sans téléphone : chaque jeton donne le retour du barème, les délais
// minimums tiennent, le réglage coupé ne joue rien, et le jardin créé ne vibre
// qu'une fois par jardin.

final class ArboreFeedbackTests: XCTestCase {

    /// Lecteur factice : compte ce qu'on lui demande de jouer.
    private final class Lecteur: ArboreHapticPlayer {
        var joues: [ArboreFeedbackKind] = []
        var prepares: [ArboreFeedbackKind] = []
        func prepare(_ kind: ArboreFeedbackKind) { prepares.append(kind) }
        func play(_ kind: ArboreFeedbackKind) { joues.append(kind) }
    }

    /// Horloge réglable à la main.
    private final class Horloge {
        var instant = Date(timeIntervalSince1970: 1_000_000)
        func avance(_ secondes: TimeInterval) { instant = instant.addingTimeInterval(secondes) }
    }

    private var reglages: UserDefaults!
    private let suite = "ArboreFeedbackTests"

    override func setUp() {
        super.setUp()
        UserDefaults().removePersistentDomain(forName: suite)
        reglages = UserDefaults(suiteName: suite)
    }

    override func tearDown() {
        UserDefaults().removePersistentDomain(forName: suite)
        super.tearDown()
    }

    private func retours(_ lecteur: Lecteur, _ horloge: Horloge) -> ArboreFeedback {
        ArboreFeedback(player: lecteur, defaults: reglages, now: { horloge.instant })
    }

    // MARK: Le barème

    func testChaqueJetonDonneLeRetourDuBareme() {
        let attendu: [ArboreFeedbackToken: ArboreFeedbackKind] = [
            .choix: .selection,
            .suggestionCochee: .selection,
            .planteSelectionnee: .selection,
            .planteDeplacee: .impact(.light),
            .coinAjoute: .impact(.light),
            .plantePosee: .impact(.medium),
            .traceValide: .notification(.success),
            .exposition: .notification(.success),
            .enregistre: .notification(.success),
            .rappelActive: .notification(.success),
            .refus: .notification(.warning),
            .echec: .notification(.error),
            .jardinCree: .pattern
        ]
        XCTAssertEqual(Set(attendu.keys), Set(ArboreFeedbackToken.allCases), "le barème couvre tous les jetons, et rien de plus")
        for (jeton, retour) in attendu {
            XCTAssertEqual(jeton.kind, retour, jeton.rawValue)
        }
    }

    func testLesNiveauxDuBareme() {
        XCTAssertEqual(ArboreFeedbackToken.allCases.filter { $0.level == 1 }.count, 6)
        XCTAssertEqual(ArboreFeedbackToken.allCases.filter { $0.level == 2 }.count, 4)
        XCTAssertEqual(ArboreFeedbackToken.allCases.filter { $0.level == 3 }.count, 2)
        XCTAssertEqual(ArboreFeedbackToken.jardinCree.level, 4)
    }

    func testAucunJetonNAEncoreDeSon() {
        // La place est prévue ; aucun fichier n'existe pour l'instant.
        for jeton in ArboreFeedbackToken.allCases { XCTAssertNil(jeton.soundName, jeton.rawValue) }
        XCTAssertEqual(ArboreFeedbackSound.category, .ambient)
    }

    func testChaqueJetonJoueSonRetour() {
        let lecteur = Lecteur(), horloge = Horloge()
        let retours = retours(lecteur, horloge)
        for jeton in ArboreFeedbackToken.allCases {
            horloge.avance(5)
            XCTAssertEqual(retours.play(jeton, key: "jardin-\(jeton.rawValue)"), .played, jeton.rawValue)
        }
        XCTAssertEqual(lecteur.joues, ArboreFeedbackToken.allCases.map(\.kind))
    }

    // MARK: Délais minimums

    func testUnChoixNeVibrePasDeuxFoisEnMoinsDe50ms() {
        let lecteur = Lecteur(), horloge = Horloge()
        let retours = retours(lecteur, horloge)
        XCTAssertEqual(retours.play(.choix), .played)
        horloge.avance(0.03)
        XCTAssertEqual(retours.play(.choix), .skippedInterval)
        horloge.avance(0.03)
        XCTAssertEqual(retours.play(.choix), .played, "60 ms après le premier retour joué")
        XCTAssertEqual(lecteur.joues.count, 2)
    }

    func testUnRefusNeVibreQuUneFoisParSeconde() {
        let lecteur = Lecteur(), horloge = Horloge()
        let retours = retours(lecteur, horloge)
        XCTAssertEqual(retours.play(.refus), .played)
        for _ in 0..<9 {
            horloge.avance(0.1)
            retours.play(.refus)
        }
        XCTAssertEqual(lecteur.joues.count, 1, "toucher sans surface en rafale : un seul avertissement")
        horloge.avance(0.15)
        XCTAssertEqual(retours.play(.refus), .played)
    }

    func testLesDelaisSontParJeton() {
        let lecteur = Lecteur(), horloge = Horloge()
        let retours = retours(lecteur, horloge)
        XCTAssertEqual(retours.play(.refus), .played)
        XCTAssertEqual(retours.play(.plantePosee), .played, "un refus ne fait pas taire la pose qui suit")
        XCTAssertEqual(retours.play(.plantePosee), .played, "la pose n'a pas de délai minimum")
    }

    // MARK: Jardin créé

    func testLeJardinCreeNeVibreQuUneFoisParJardin() {
        let lecteur = Lecteur(), horloge = Horloge()
        let retours = retours(lecteur, horloge)
        XCTAssertEqual(retours.play(.jardinCree, key: "g1"), .played)
        horloge.avance(3600)
        XCTAssertEqual(retours.play(.jardinCree, key: "g1"), .skippedAlreadyPlayed, "l'écran qui réapparaît ne revibre pas")
        XCTAssertEqual(retours.play(.jardinCree, key: "g2"), .played, "un autre jardin a son propre jalon")
        XCTAssertEqual(lecteur.joues, [.pattern, .pattern])
    }

    func testLeMotifDuJardinCreeEstDansLApp() throws {
        let url = try XCTUnwrap(ArboreHapticPattern.patternURL(), "jardinCree.ahap doit être dans le paquet de l'app")
        let objet = try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any]
        let motif = try XCTUnwrap(objet?["Pattern"] as? [[String: Any]])
        XCTAssertTrue(motif.contains { ($0["Event"] as? [String: Any])?["EventType"] as? String == "HapticContinuous" },
                      "une montée courte")
        XCTAssertTrue(motif.contains { ($0["Event"] as? [String: Any])?["EventType"] as? String == "HapticTransient" },
                      "puis un battement net")
    }

    // MARK: Réglage de l'app

    func testLesVibrationsSontActiveesParDefaut() {
        XCTAssertTrue(retours(Lecteur(), Horloge()).vibrationsEnabled)
    }

    func testReglageCoupeRienNEstJoueNiPrepare() {
        let lecteur = Lecteur(), horloge = Horloge()
        let retours = retours(lecteur, horloge)
        reglages.set(false, forKey: ArboreFeedback.vibrationsEnabledKey)
        for jeton in ArboreFeedbackToken.allCases {
            horloge.avance(5)
            retours.prepare(jeton)
            XCTAssertEqual(retours.play(jeton, key: "g"), .skippedDisabled, jeton.rawValue)
        }
        XCTAssertTrue(lecteur.joues.isEmpty)
        XCTAssertTrue(lecteur.prepares.isEmpty)
    }

    func testUnJardinCreePendantLeReglageCoupeNEstPasConsomme() {
        // Coupé puis rallumé : le jalon d'un AUTRE moment reste possible, et
        // le réglage coupé n'a rien « dépensé ».
        let lecteur = Lecteur(), horloge = Horloge()
        let retours = retours(lecteur, horloge)
        reglages.set(false, forKey: ArboreFeedback.vibrationsEnabledKey)
        XCTAssertEqual(retours.play(.jardinCree, key: "g1"), .skippedDisabled)
        reglages.set(true, forKey: ArboreFeedback.vibrationsEnabledKey)
        XCTAssertEqual(retours.play(.jardinCree, key: "g1"), .played)
    }

    // MARK: prepare

    func testPrepareReveilleLeBonGenerateur() {
        let lecteur = Lecteur()
        let retours = retours(lecteur, Horloge())
        retours.prepare(.coinAjoute)
        retours.prepare(.plantePosee)
        retours.prepare(.planteSelectionnee)
        XCTAssertEqual(lecteur.prepares, [.impact(.light), .impact(.medium), .selection])
        XCTAssertTrue(lecteur.joues.isEmpty, "préparer ne joue rien")
    }
}
