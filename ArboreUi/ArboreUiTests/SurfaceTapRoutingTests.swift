import XCTest
@testable import ArboreUi

// SurfaceTapRoutingTests
//
// Toucher une surface sans plante sélectionnée ouvre le choix de la plante, et
// la plante choisie est posée à l'endroit visé au moment du toucher. La
// décision et la mémoire de la surface se testent ici, sans RA.

final class SurfaceTapRoutingTests: XCTestCase {

    private func route(surface: Bool, plant: Bool, editing: Bool = false) -> SurfaceTapRoute {
        SurfaceTapRouting.route(
            hasSurfaceUnderReticle: surface,
            hasSelectedPlant: plant,
            isEditingPlacedPlant: editing
        )
    }

    // MARK: Le changement

    func testToucherUneSurfaceSansPlanteOuvreLeSelecteur() {
        XCTAssertEqual(route(surface: true, plant: false), .openPicker)
    }

    // MARK: Ce qui ne change pas

    func testSansSurfaceRienDeNouveau() {
        // Pas de surface sous le cercle : le sélecteur ne s'ouvre pas, que
        // l'on ait une plante en main ou non.
        XCTAssertEqual(route(surface: false, plant: false), .noSurface)
        XCTAssertEqual(route(surface: false, plant: true), .noSurface)
        XCTAssertEqual(route(surface: false, plant: false, editing: true), .noSurface)
    }

    func testAvecUnePlanteSelectionneeLeToucherPoseCommeAvant() {
        XCTAssertEqual(route(surface: true, plant: true), .place)
        // Même pendant la manipulation d'une autre plante.
        XCTAssertEqual(route(surface: true, plant: true, editing: true), .place)
    }

    func testPendantLaManipulationDUnePlantePoseeLeToucherLaRelache() {
        // Toucher à côté d'une plante en cours de manipulation la relâche,
        // comme avant : le sélecteur ne doit pas surgir à ce moment-là.
        XCTAssertEqual(route(surface: true, plant: false, editing: true), .releaseSelection)
    }
}

final class TouchedSurfaceMemoryTests: XCTestCase {

    func testLaSurfaceToucheeNeSertQuUneFois() {
        var memory = TouchedSurfaceMemory<String>()
        XCTAssertFalse(memory.isArmed)
        memory.arm("sol")
        XCTAssertTrue(memory.isArmed)
        XCTAssertEqual(memory.consume(), "sol")
        XCTAssertNil(memory.consume(), "la plante suivante ne doit pas se poser au même endroit")
        XCTAssertFalse(memory.isArmed)
    }

    func testUnNouveauToucherRemplaceLePrecedent() {
        var memory = TouchedSurfaceMemory<String>()
        memory.arm("sol")
        memory.arm("table")
        XCTAssertEqual(memory.consume(), "table")
    }

    func testFermerLeSelecteurSansChoisirNePoseRien() {
        var memory = TouchedSurfaceMemory<String>()
        memory.arm("sol")
        memory.cancel()
        XCTAssertNil(memory.consume())
    }

    func testSansToucherPrealableIlNYARienAPoser() {
        // Le bouton « + » ouvre le sélecteur sans surface retenue : la plante
        // choisie attend le prochain toucher, comme avant.
        var memory = TouchedSurfaceMemory<String>()
        XCTAssertNil(memory.consume())
    }
}
