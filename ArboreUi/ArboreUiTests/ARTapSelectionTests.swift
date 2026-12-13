import XCTest
@testable import ArboreUi

// ARTapSelectionTests
//
// Un toucher sur une plante posée la sélectionne. Ce qui se teste sans RA : la
// décision prise selon ce que le toucher rencontre et la sélection en cours.

final class ARTapSelectionTests: XCTestCase {

    private func route(plante: Bool, dejaSelectionnee: Bool = false, selection: Bool) -> ARTapSelectionRoute {
        ARTapSelectionRoute.route(
            tappedPlant: plante, tappedPlantIsSelected: dejaSelectionnee, hasSelection: selection
        )
    }

    func testToucherUnePlanteLaSelectionne() {
        XCTAssertEqual(route(plante: true, selection: false), .select)
    }

    func testToucherUneAutrePlanteChangeLaSelection() {
        XCTAssertEqual(route(plante: true, dejaSelectionnee: false, selection: true), .select)
    }

    func testToucherLaPlanteSelectionneeNeChangeRien() {
        // Ni désélection, ni pose d'une autre plante par-dessus.
        XCTAssertEqual(route(plante: true, dejaSelectionnee: true, selection: true), .keep)
    }

    func testToucherACotePendantUneSelectionDeselectionneSansPoser() {
        XCTAssertEqual(route(plante: false, selection: true), .deselect)
    }

    func testToucherACoteSansSelectionGardeLeComportementHabituel() {
        // La pose, ou le choix de la plante, suivent leur cours.
        XCTAssertEqual(route(plante: false, selection: false), .passThrough)
    }

    func testLaConsigneEstTraduite() {
        let texte = L10n.t("AR_HINT_TAP_PLANT_TO_EDIT")
        XCTAssertFalse(texte.isEmpty)
        XCTAssertNotEqual(texte, "AR_HINT_TAP_PLANT_TO_EDIT")
    }
}
