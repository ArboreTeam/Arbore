import XCTest
@testable import ArboreUi

final class PlantDisplayTextTests: XCTestCase {

    private let limits = DisplayLimits(
        version: 1,
        languages: ["fr", "en", "es", "de"],
        fields: [
            "waterFrequency": .init(source: "water.frequency", maxChars: 24, lines: 2),
            "soilSubstrate": .init(source: "soilAndPot.substrate", maxChars: 50, lines: 2)
        ]
    )

    // MARK: - truncate

    func testTexteQuiTientResteIntact() {
        XCTAssertEqual(PlantDisplayText.truncate("Tous les jours", maxChars: 24), "Tous les jours")
    }

    func testPremierePhraseSiElleTient() {
        let texte = "Arroser chaque semaine. Laisser sécher la surface entre deux arrosages complets."
        XCTAssertEqual(PlantDisplayText.truncate(texte, maxChars: 30), "Arroser chaque semaine.")
    }

    func testCoupeALaDerniereFrontiereDeMot() {
        let texte = "Arroser abondamment puis laisser égoutter longuement le pot"
        let sortie = PlantDisplayText.truncate(texte, maxChars: 24)
        XCTAssertEqual(sortie, "Arroser abondamment…")
        XCTAssertLessThanOrEqual(sortie.count, 24)
    }

    func testRetirePonctuationFinaleAvantEllipse() {
        let texte = "Arroser abondamment, puis laisser égoutter longuement"
        XCTAssertEqual(PlantDisplayText.truncate(texte, maxChars: 22), "Arroser abondamment…")
    }

    func testPremierePhraseTropLongueCoupeParMot() {
        let texte = "Une première phrase bien trop longue pour la limite. Et une seconde."
        let sortie = PlantDisplayText.truncate(texte, maxChars: 30)
        XCTAssertTrue(sortie.hasSuffix("…"))
        XCTAssertLessThanOrEqual(sortie.count, 30)
        XCTAssertEqual(sortie, "Une première phrase bien trop…")
    }

    func testAbreviationNeFinitPasLaPhrase() {
        let texte = "Environ env. 2 fois par mois en été seulement"
        let sortie = PlantDisplayText.truncate(texte, maxChars: 30)
        XCTAssertNotEqual(sortie, "Environ env.")
    }

    func testMotUniqueTropLongEstCoupeNetMaisJamaisVide() {
        let sortie = PlantDisplayText.truncate("Anticonstitutionnellement", maxChars: 10)
        XCTAssertEqual(sortie, "Anticonst…")
    }

    func testJamaisDeCoupureAuMilieuDUnMot() {
        let texte = "Lumière vive indirecte toute la journée, sans soleil direct"
        for max in 8...50 {
            let sortie = PlantDisplayText.truncate(texte, maxChars: max)
            XCTAssertFalse(sortie.isEmpty)
            XCTAssertLessThanOrEqual(sortie.count, max)
            if sortie.hasSuffix("…") {
                let debut = String(sortie.dropLast())
                XCTAssertTrue(texte.hasPrefix(debut))
                let suite = texte.dropFirst(debut.count).first
                XCTAssertTrue(suite == nil || suite!.isWhitespace || ",;:.".contains(suite!), "coupe dans un mot pour max=\(max): \(sortie)")
            }
        }
    }

    // MARK: - resolve / text

    func testLeCourtL_emporte() {
        let r = PlantDisplayText.resolve(key: "waterFrequency", display: ["waterFrequency": "Presque tous les jours"],
                                         long: "Un très long texte d'arrosage", limits: limits)
        XCTAssertEqual(r, "Presque tous les jours")
    }

    /// Sans texte court, le long est affiché ENTIER (décision du 14/12) : les
    /// tuiles ne coupent plus à 22-28 caractères tant que `display` n'est pas
    /// servi.
    func testRepliSurLeLongEntier() {
        let long = "Arroser abondamment puis laisser égoutter longuement le pot"
        let r = PlantDisplayText.resolve(key: "waterFrequency", display: nil, long: long, limits: limits)
        XCTAssertEqual(r, long)
    }

    func testCourtVideOuBlancEstIgnore() {
        let r = PlantDisplayText.resolve(key: "waterFrequency", display: ["waterFrequency": "  "], long: "Souvent", limits: limits)
        XCTAssertEqual(r, "Souvent")
    }

    func testCleSansLimiteNeTronquePas() {
        let long = String(repeating: "mot ", count: 40)
        let r = PlantDisplayText.resolve(key: "inconnue", display: nil, long: long, limits: limits)
        XCTAssertEqual(r, long.trimmingCharacters(in: .whitespaces))
    }

    func testRienDuTout() {
        XCTAssertNil(PlantDisplayText.resolve(key: "waterFrequency", display: nil, long: nil, limits: limits))
        XCTAssertNil(PlantDisplayText.resolve(key: "waterFrequency", display: [:], long: "  ", limits: limits))
        let t = PlantDisplayText.text(display: nil, fields: [("waterFrequency", nil), ("waterAmount", "")],
                                      limits: limits, unavailable: "Non renseigné")
        XCTAssertEqual(t, "Non renseigné")
    }

    func testChaineDeRepliPrendLePremierRenseigne() {
        let t = PlantDisplayText.text(display: ["waterAmount": "Un verre"],
                                      fields: [("waterFrequency", nil), ("waterAmount", "long")],
                                      limits: limits, unavailable: "x")
        XCTAssertEqual(t, "Un verre")
    }

    // MARK: - limites embarquées

    func testLeFichierDeLimitesEstDansLeBundle() throws {
        let url = try XCTUnwrap(Bundle.main.url(forResource: "display-limits", withExtension: "json"))
        let limites = try DisplayLimits(data: Data(contentsOf: url))
        XCTAssertEqual(limites.version, 1)
        XCTAssertEqual(limites.languages, ["fr", "en", "es", "de"])
        XCTAssertEqual(limites.fields.count, 13)
        XCTAssertNil(limites.fields["name"])
        for (cle, champ) in limites.fields {
            XCTAssertFalse(cle.contains("."), cle)
            XCTAssertGreaterThan(champ.maxChars, 0, cle)
            XCTAssertGreaterThan(champ.lines, 0, cle)
            XCTAssertFalse(champ.source.isEmpty, cle)
        }
        XCTAssertEqual(DisplayLimits.shared, limites)
    }

    // MARK: - décodage

    private func decoder(_ json: String) throws -> Plant {
        try JSONDecoder().decode(Plant.self, from: Data(json.utf8))
    }

    func testDecodageDuBlocDisplay() throws {
        let p = try decoder(#"{"id":"1","name":"Ficus","display":{"waterFrequency":"Presque tous les jours","sunLightType":"Vive mais indirecte"}}"#)
        XCTAssertEqual(p.display?["waterFrequency"], "Presque tous les jours")
        XCTAssertEqual(p.display?.count, 2)
    }

    func testSansDisplayLaFicheSeDecodeEncore() throws {
        XCTAssertNil(try decoder(#"{"id":"1","name":"Ficus"}"#).display)
    }

    func testDisplayIllisibleNeFaitPasPerdreLaFiche() throws {
        let p = try decoder(#"{"id":"1","name":"Ficus","display":{"waterFrequency":{"fr":"x"}}}"#)
        XCTAssertEqual(p.name, "Ficus")
        XCTAssertNil(p.display)
    }

    func testValeursVidesDuDisplayEcartees() throws {
        let p = try decoder(#"{"id":"1","display":{"a":" ","b":"Ok"}}"#)
        XCTAssertEqual(p.display, ["b": "Ok"])
    }

    // MARK: - langue demandée

    func testLangueDemandee() {
        XCTAssertEqual(AppLanguage.code(selected: "de", preferred: "fr"), "de")
        XCTAssertEqual(AppLanguage.code(selected: "system", preferred: "fr-FR"), "fr")
        XCTAssertEqual(AppLanguage.code(selected: "", preferred: "es_ES"), "es")
        XCTAssertEqual(AppLanguage.queryValue(for: "it"), "en")
        XCTAssertEqual(AppLanguage.plantsEndpoint("/plants", code: "de"), "/plants?lang=de")
        XCTAssertEqual(AppLanguage.plantsEndpoint("/plants/abc", code: "pt"), "/plants/abc?lang=en")
    }
}
