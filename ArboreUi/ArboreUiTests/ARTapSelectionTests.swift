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
        // La plante qu'on vient de poser n'est pas sélectionnée : elle a
        // seulement un anneau de confirmation d'une seconde. Le toucher
        // suivant sur une surface pose donc la plante suivante, un toucher par
        // plante, file comprise.
        XCTAssertEqual(route(plante: false, selection: false), .passThrough)
    }

    func testToucherLaPlanteQuOnVientDePoserLaSelectionneVolontairement() {
        // Rien n'est sélectionné après la pose : toucher la plante la
        // sélectionne, c'est une sélection voulue qui ouvre le dock d'édition.
        XCTAssertEqual(route(plante: true, dejaSelectionnee: false, selection: false), .select)
    }

    func testToucherLaPlanteDejaSelectionneeLaGarde() {
        XCTAssertEqual(route(plante: true, dejaSelectionnee: true, selection: true), .keep)
    }

    func testToucherACoteSansSelectionGardeLeComportementHabituel() {
        // La pose, ou le choix de la plante, suivent leur cours.
        XCTAssertEqual(route(plante: false, selection: false), .passThrough)
    }
}
