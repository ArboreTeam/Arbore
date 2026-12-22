import XCTest
@testable import ArboreUi

/// Sous Soins, le bas de la liste remonte au-dessus du bouton flottant :
/// marge du bouton, sa hauteur, puis un espacement, et jamais moins que la
/// marge de la barre d'onglets.
final class MargeBoutonFlottantTests: XCTestCase {

    func testSoinsLaisseLaPlaceDuBoutonFlottant() {
        let marge = GardenDetailsPage.margeBasDuContenu(avecBoutonFlottant: true)
        let place = ArboreDesign.Spacing.md + GardenDetailsPage.tailleBoutonFlottant + ArboreDesign.Spacing.md
        XCTAssertGreaterThanOrEqual(marge, place)
        XCTAssertGreaterThanOrEqual(marge, ArboreDesign.Spacing.tabBarClearance)
    }

    func testSansBoutonLaMargeEstCelleDeLaBarreDOnglets() {
        XCTAssertEqual(GardenDetailsPage.margeBasDuContenu(avecBoutonFlottant: false),
                       ArboreDesign.Spacing.tabBarClearance)
    }
}
