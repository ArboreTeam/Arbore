import XCTest
@testable import ArboreUi

// WateringIntervalSuggestionTests
//
// L'intervalle proposé à la création d'un rappel d'arrosage vient de
// `botanicalProfile.wateringIntervalDays`, jamais du texte traduit. Sans
// donnée : 7 jours, ou le réglage de l'utilisateur.

final class WateringIntervalSuggestionTests: XCTestCase {

    private typealias S = WateringIntervalSuggestion

    private func plage(_ min: Double?, _ max: Double?) -> PlantRangeFact {
        PlantRangeFact(minimum: min, maximum: max, unit: "d", evidence: nil)
    }

    private func fiche(_ json: String) throws -> Plant {
        try JSONDecoder().decode(Plant.self, from: Data(json.utf8))
    }

    func testTousLesDeuxATroisJoursDonneDeuxJoursEtPlusTousLesJours() throws {
        // L'ancienne lecture par mots-clés voyait « jour » et proposait
        // « tous les jours ». La donnée structurée dit 2 à 3 jours.
        let p = try fiche("""
        {"_id":"p1","name":"Basilic","translations":{"fr":{"water":{"frequency":"Tous les 2–3 jours"}}},
         "botanicalProfile":{"wateringIntervalDays":{"minimum":2,"maximum":3,"unit":"d"}}}
        """)
        let jours = S.days(from: p.botanicalProfile?.wateringIntervalDays)
        XCTAssertEqual(jours, 2)
        XCTAssertEqual(S.frequency(for: jours).frequency, .custom)
        XCTAssertEqual(S.frequency(for: jours).customDays, 2)
    }

    func testUneFicheEnEspagnolDonneSonIntervalleStructure() throws {
        // « Cada 7 a 10 días » : aucun mot-clé français ou anglais, l'ancienne
        // lecture ne proposait rien. La donnée structurée suffit.
        let p = try fiche("""
        {"_id":"p2","name":"Ficus","translations":{"es":{"water":{"frequency":"Cada 7 a 10 días"}}},
         "botanicalProfile":{"wateringIntervalDays":{"minimum":7,"maximum":10,"unit":"d"}}}
        """)
        let jours = S.days(from: p.botanicalProfile?.wateringIntervalDays)
        XCTAssertEqual(jours, 7)
        XCTAssertEqual(S.frequency(for: jours).frequency, .weekly)
    }

    func testSansDonneeLeTexteNeCompteJamaisEtOnProposeSeptJours() throws {
        let p = try fiche("""
        {"_id":"p3","name":"Cactus","translations":{"fr":{"water":{"frequency":"Une fois par mois"}}}}
        """)
        XCTAssertNil(p.botanicalProfile?.wateringIntervalDays)
        XCTAssertEqual(S.days(from: p.botanicalProfile?.wateringIntervalDays), 7,
                       "« mois » dans le texte ne doit plus donner 30 jours")
    }

    func testSansDonneeOnProposeLeReglageDeLUtilisateur() {
        let defaults = UserDefaults(suiteName: "WateringIntervalSuggestionTests")!
        defaults.removePersistentDomain(forName: "WateringIntervalSuggestionTests")
        XCTAssertEqual(S.settingsDefault(defaults), 7, "jamais réglé : 7 jours")
        defaults.set(4.0, forKey: S.settingsKey)
        XCTAssertEqual(S.settingsDefault(defaults), 4)
        XCTAssertEqual(S.days(from: nil, fallback: S.settingsDefault(defaults)), 4)
        defaults.removePersistentDomain(forName: "WateringIntervalSuggestionTests")
    }

    func testLaBorneHauteSertQuandLaBasseManque() {
        XCTAssertEqual(S.days(from: plage(nil, 14)), 14)
        XCTAssertEqual(S.frequency(for: 14).frequency, .biweekly)
    }

    func testUneValeurAberranteEstRameneeDansLesBornes() {
        XCTAssertEqual(S.days(from: plage(0, nil)), 7, "zéro n'est pas un intervalle : repli")
        XCTAssertEqual(S.days(from: plage(1000, nil)), 365)
        XCTAssertEqual(S.days(from: plage(0.4, 1.4)), 1, "arrondi, jamais sous 1 jour")
    }

    func testLesIntervallesExactsPrennentLaFrequenceDuFormulaire() {
        XCTAssertEqual(S.frequency(for: 1).frequency, .daily)
        XCTAssertEqual(S.frequency(for: 7).frequency, .weekly)
        XCTAssertEqual(S.frequency(for: 30).frequency, .monthly)
        XCTAssertEqual(S.frequency(for: 5).frequency, .custom)
    }
}
