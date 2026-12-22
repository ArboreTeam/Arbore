import XCTest
@testable import ArboreUi

/// Libellés VoiceOver composés par l'app (A27, A30).
final class LibellesAccessibiliteTests: XCTestCase {

    private func date(_ jour: Int, _ mois: Int, _ annee: Int) -> (Date, Calendar) {
        var calendrier = Calendar(identifier: .gregorian)
        calendrier.timeZone = TimeZone(identifier: "Europe/Paris")!
        let d = calendrier.date(from: DateComponents(year: annee, month: mois, day: jour, hour: 12))!
        return (d, calendrier)
    }

    func testJourEtMoisDansLesQuatreLangues() {
        let (d, cal) = date(21, 12, 2026)
        XCTAssertEqual(L10n.jourEtMois(d, locale: Locale(identifier: "fr_FR"), calendar: cal), "21 décembre")
        XCTAssertEqual(L10n.jourEtMois(d, locale: Locale(identifier: "en_US"), calendar: cal), "December 21")
        XCTAssertEqual(L10n.jourEtMois(d, locale: Locale(identifier: "de_DE"), calendar: cal), "21. Dezember")
        XCTAssertEqual(L10n.jourEtMois(d, locale: Locale(identifier: "es_ES"), calendar: cal), "21 de diciembre")
    }

    func testLaCaseDAcceptationNommeLesDeuxDocuments() {
        let libelle = L10n.libelleAcceptationDocuments
        XCTAssertTrue(libelle.hasPrefix(L10n.t("AUTH_AGREE_CHECKBOX")))
        XCTAssertTrue(libelle.contains(L10n.t("AUTH_AGREE_TERMS")))
        XCTAssertTrue(libelle.hasSuffix(L10n.t("AUTH_AGREE_PRIVACY")))
    }

    func testValeurDeCompatibilite() {
        let fr = AISuggestionStepView.valeurDeCompatibilite(pourcentage: 72, niveau: "Bonne compatibilité",
                                                            locale: Locale(identifier: "fr_FR"))
        XCTAssertTrue(fr.hasPrefix("72"), fr)
        XCTAssertTrue(fr.contains("%"), fr)
        XCTAssertTrue(fr.hasSuffix(", Bonne compatibilité"), fr)
        let en = AISuggestionStepView.valeurDeCompatibilite(pourcentage: 0, niveau: "Moderate",
                                                            locale: Locale(identifier: "en_US"))
        XCTAssertEqual(en, "0%, Moderate")
    }
}
