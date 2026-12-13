import XCTest
@testable import ArboreUi

// ARTapSelectionTests
//
// Un toucher sur une plante posée la sélectionne. Ce qui se teste sans RA : la
// décision prise selon ce que le toucher rencontre et la sélection en cours.

final class ARTapSelectionTests: XCTestCase {

    /// `selection` : une sélection VOLONTAIRE est en cours.
    private func route(plante: Bool, dejaSelectionnee: Bool = false, selection: Bool) -> ARTapSelectionRoute {
        ARTapSelectionRoute.route(
            tappedPlant: plante, tappedPlantIsSelected: dejaSelectionnee, hasVoluntarySelection: selection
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

    // MARK: Les deux cas de la pose en série

    func testApresUneSelectionVolontaireToucherACoteDeselectionneSansPoser() {
        // Toucher sur la plante ou pression longue : l'utilisateur est en
        // train de la modifier, un toucher à côté la relâche.
        XCTAssertEqual(route(plante: false, selection: true), .deselect)
    }

    func testApresUnePoseLeToucherSuivantPoseLaPlanteSuivante() {
        // La plante qu'on vient de poser est sélectionnée d'office, anneau
        // compris, mais ce n'est pas une sélection volontaire : le toucher
        // suit son cours et pose. Un toucher par plante, pas deux.
        XCTAssertEqual(route(plante: false, selection: false), .passThrough)
    }

    func testToucherLaPlanteQuOnVientDePoserLaGardeSelectionnee() {
        // Elle est déjà sélectionnée d'office : la toucher ne pose rien
        // dessus, et en fait une sélection voulue.
        XCTAssertEqual(route(plante: true, dejaSelectionnee: true, selection: false), .keep)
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
