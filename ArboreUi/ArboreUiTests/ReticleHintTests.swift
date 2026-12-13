import XCTest
@testable import ArboreUi

// ReticleHintTests
//
// Une seule capsule sous le réticule dans toute la RA, pilotée par un seul
// état. Quelle que soit la situation, il n'y a jamais qu'un texte.

final class ReticleHintTests: XCTestCase {

    private typealias Input = ReticleHintState.Input

    func testSurfacePreteSansPlanteChoisieToucherOuvreLeChoix() {
        let etat = ReticleHintState.resolve(Input(surfaceReady: true, hasChosenPlant: false))
        XCTAssertEqual(etat, .surfaceReadyChoosePlant)
        XCTAssertEqual(etat.text, L10n.t("AR_HINT_SURFACE_READY_TAP"))
        XCTAssertEqual(etat.symbol, .readyDot)
    }

    func testSansSurfaceRienNEstDit() {
        XCTAssertEqual(ReticleHintState.resolve(Input(surfaceReady: false)), .hidden)
        XCTAssertNil(ReticleHintState.hidden.text)
    }

    func testQuandUneAutreInterfaceOccupeLEcranLaConsigneSEfface() {
        let etat = ReticleHintState.resolve(Input(isSuppressed: true, surfaceReady: true))
        XCTAssertEqual(etat, .hidden)
    }

    func testChaqueCombinaisonDonneAuPlusUnTexte() {
        // L'état est une valeur unique : il ne peut pas porter deux consignes.
        for supprime in [false, true] {
            for surface in [false, true] {
                for plante in [false, true] {
                    let etat = ReticleHintState.resolve(
                        Input(isSuppressed: supprime, surfaceReady: surface, hasChosenPlant: plante))
                    XCTAssertEqual(etat.text == nil, etat == .hidden)
                }
            }
        }
    }
}
