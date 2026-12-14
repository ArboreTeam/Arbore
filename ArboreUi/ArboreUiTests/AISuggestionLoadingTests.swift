import XCTest
@testable import ArboreUi

// AISuggestionLoadingTests
//
// L'écran de chargement avant le jardin suggéré dit ce qui se passe, étape par
// étape. L'étape avance avec le temps, puis reste sur la dernière tant que le
// calcul n'a pas fini : jamais de retour en arrière, jamais d'index hors liste.

final class AISuggestionLoadingTests: XCTestCase {

    private typealias Vue = AISuggestionStepView
    private let debut = Date(timeIntervalSince1970: 1_000_000)

    func testLEtapeAvanceAvecLeTemps() {
        XCTAssertEqual(Vue.loadingStep(at: debut, since: debut), 0)
        XCTAssertEqual(Vue.loadingStep(at: debut.addingTimeInterval(Vue.loadingStepDuration + 0.01), since: debut), 1)
        XCTAssertEqual(Vue.loadingStep(at: debut.addingTimeInterval(2 * Vue.loadingStepDuration + 0.01), since: debut), 2)
    }

    func testLEtapeResteSurLaDerniereSiLeCalculDure() {
        let derniere = Vue.loadingStepKeys.count - 1
        XCTAssertEqual(Vue.loadingStep(at: debut.addingTimeInterval(60), since: debut), derniere)
    }

    func testUneHorlogeEnArriereNeSortPasDeLaListe() {
        XCTAssertEqual(Vue.loadingStep(at: debut.addingTimeInterval(-5), since: debut), 0)
    }

    func testChaqueEtapeEstTraduite() {
        for cle in Vue.loadingStepKeys {
            XCTAssertNotEqual(L10n.t(cle), cle, "\(cle) manque dans Localizable.strings")
        }
        XCTAssertNotEqual(L10n.t("AI_SUGGESTION_SELECT_ALL"), "AI_SUGGESTION_SELECT_ALL")
    }

    func testToutesLesEtapesTiennentDansLaDureeMinimaleDuChargement() {
        // Le chargement dure au moins 1,2 s : la deuxième étape est vue à
        // chaque fois, l'écran ne reste jamais sur un seul texte.
        XCTAssertLessThan(Vue.loadingStepDuration, 1.2)
    }
}
