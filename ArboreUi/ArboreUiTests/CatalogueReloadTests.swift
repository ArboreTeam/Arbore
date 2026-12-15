import XCTest
@testable import ArboreUi

/// Friction 30 : sortir d'une fiche renvoyait en haut du catalogue, parce que
/// chaque retour relisait les 274 plantes et recréait la grille.
final class CatalogueReloadTests: XCTestCase {

    private let fr = "/plants?lang=fr"

    func testPremierAffichageLitLeCatalogue() {
        XCTAssertTrue(CatalogueReload.shouldFetch(hasPlants: false, loadedEndpoint: nil, endpoint: fr))
    }

    func testRetourDUneFicheNeRelitPasLeCatalogue() {
        XCTAssertFalse(CatalogueReload.shouldFetch(hasPlants: true, loadedEndpoint: fr, endpoint: fr))
    }

    func testUnChangementDeLangueRelitLeCatalogue() {
        XCTAssertTrue(CatalogueReload.shouldFetch(hasPlants: true, loadedEndpoint: fr, endpoint: "/plants?lang=en"))
    }

    func testUneListeVideApresUneErreurEstRelue() {
        XCTAssertTrue(CatalogueReload.shouldFetch(hasPlants: false, loadedEndpoint: fr, endpoint: fr))
    }
}
