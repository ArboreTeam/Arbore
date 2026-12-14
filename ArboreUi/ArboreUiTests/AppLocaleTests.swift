import XCTest
@testable import ArboreUi

/// « Système » (le réglage par défaut) donne la locale de l'appareil, et non
/// `Locale(identifier: "system")`, qui formatait les dates en anglais.
final class AppLocaleTests: XCTestCase {

    func testSystemeDonneLaLocaleDeLAppareil() {
        XCTAssertEqual(AppLocale.resolve("system").identifier, Locale.autoupdatingCurrent.identifier)
        XCTAssertEqual(AppLocale.resolve("").identifier, Locale.autoupdatingCurrent.identifier)
        XCTAssertNotEqual(AppLocale.resolve("system").identifier, "system")
    }

    func testUneLangueChoisieEstAppliquee() {
        XCTAssertEqual(AppLocale.resolve("es").language.languageCode?.identifier, "es")
        XCTAssertEqual(AppLocale.resolve("de").language.languageCode?.identifier, "de")
    }

    func testLesMoisSuiventLaLangue() {
        let date = DateComponents(calendar: Calendar(identifier: .gregorian), year: 2026, month: 12, day: 14).date!
        for (langue, mois) in [("fr", "déc."), ("es", "dic"), ("de", "Dez."), ("en", "Dec")] {
            let texte = date.formatted(Date.FormatStyle(date: .abbreviated, time: .omitted).locale(AppLocale.resolve(langue)))
            XCTAssertTrue(texte.contains(mois), "\(langue) : « \(texte) » devrait contenir « \(mois) »")
        }
    }
}
