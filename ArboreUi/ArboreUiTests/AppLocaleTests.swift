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

/// Le corps de `POST /chat` porte la langue de l'app : l'assistant répond dans
/// cette langue. Les builds sans ce champ retombent sur `Accept-Language`.
final class LLMServiceLanguageTests: XCTestCase {
    func testLeCorpsPorteLaLangueDeLApp() {
        for langue in AppLanguage.supported {
            let corps = LLMService.requestBody(
                history: [MessageDTO(content: "salut", isUser: true)],
                newMessage: "bonjour",
                base64Image: nil,
                language: langue
            )
            XCTAssertEqual(corps?["language"] as? String, langue)
            XCTAssertEqual(corps?["newMessage"] as? String, "bonjour")
            XCTAssertEqual((corps?["history"] as? [[String: Any]])?.count, 1)
        }
    }
}
