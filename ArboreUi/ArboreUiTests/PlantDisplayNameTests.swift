import XCTest
@testable import ArboreUi

// PlantDisplayNameTests
//
// Le nom d'une plante est nettoyé au moment de l'afficher : casse de nom
// propre, code de conteneur retiré. Une seule fonction pour toute l'app.

final class PlantDisplayNameTests: XCTestCase {

    func testLeCodeDuConteneurEstRetireEtLaCasseRetablie() {
        XCTAssertEqual(PlantDisplayName.clean("ABELIA EDWARD GOUCHER.C 5"), "Abelia Edward Goucher")
        XCTAssertEqual(PlantDisplayName.clean("LAVANDULA ANGUSTIFOLIA C3"), "Lavandula Angustifolia")
        XCTAssertEqual(PlantDisplayName.clean("PHOTINIA RED ROBIN C 7,5L"), "Photinia Red Robin")
        XCTAssertEqual(PlantDisplayName.clean("BUXUS SEMPERVIRENS - P 12"), "Buxus Sempervirens")
    }

    func testUnNomDejaPropreNEstPasTouche() {
        for nom in ["Lavande vraie", "Abelia Panaché", "Érable du Japon", "Aloe vera", "Ficus elastica 'Robusta'"] {
            XCTAssertEqual(PlantDisplayName.clean(nom), nom)
        }
    }

    func testUnNomEnCapitalesSansCodeReprendUneCasseDeNomPropre() {
        XCTAssertEqual(PlantDisplayName.clean("AGAPANTHE"), "Agapanthe")
        XCTAssertEqual(PlantDisplayName.clean("ÉRABLE DU JAPON"), "Érable Du Japon")
    }

    func testOnNeRendJamaisUnNomVide() {
        XCTAssertEqual(PlantDisplayName.clean("C 5"), "C 5")
        XCTAssertEqual(PlantDisplayName.clean(""), "")
        XCTAssertEqual(PlantDisplayName.clean("  Romarin  "), "Romarin")
    }

    func testSeulUnCodeEnFinDeNomEstUnConteneur() {
        XCTAssertEqual(PlantDisplayName.clean("Rosier P 12 grimpant"), "Rosier P 12 grimpant")
        XCTAssertEqual(PlantDisplayName.clean("Vitamine C 500"), "Vitamine")
    }

    func testLeNettoyageEstStable() {
        // Nettoyer un nom déjà nettoyé ne change rien.
        for brut in ["ABELIA EDWARD GOUCHER.C 5", "Lavande vraie", "AGAPANTHE"] {
            let propre = PlantDisplayName.clean(brut)
            XCTAssertEqual(PlantDisplayName.clean(propre), propre)
        }
    }

    func testLaRechercheTrouveLeNomAfficheEtLeNomDuCatalogue() {
        let brut = "ABELIA EDWARD GOUCHER.C 5"
        XCTAssertTrue(PlantDisplayName.matches(brut, query: "abelia"))
        XCTAssertTrue(PlantDisplayName.matches(brut, query: "Edward Goucher"))
        // Qui connaît le code du produit le retrouve encore.
        XCTAssertTrue(PlantDisplayName.matches(brut, query: "C 5"))
        XCTAssertFalse(PlantDisplayName.matches(brut, query: "lavande"))
        XCTAssertTrue(PlantDisplayName.matches(brut, query: "  "))
    }
}
