import XCTest
@testable import ArboreUi

// ReticleHintTests
//
// Une seule capsule sous le réticule dans toute la RA, pilotée par un seul
// état. Quelle que soit la situation, il n'y a jamais qu'un texte.

final class ReticleHintTests: XCTestCase {

    private typealias Input = ReticleHintState.Input

    private func etat(
        _ reticule: ARReticleState,
        plante: Bool = false,
        trace: Bool = false,
        mode: ARPlacementMode = .floor,
        supprime: Bool = false
    ) -> ReticleHintState {
        ReticleHintState.resolve(Input(
            isSuppressed: supprime, reticle: reticule, mode: mode, isTracing: trace, hasChosenPlant: plante))
    }

    // MARK: Les cas, par ordre de priorité

    func testSurfacePreteSansPlanteChoisieToucherOuvreLeChoix() {
        XCTAssertEqual(etat(.ready), .surfaceReadyChoosePlant)
        XCTAssertEqual(etat(.ready).text, L10n.t("AR_HINT_SURFACE_READY_TAP"))
    }

    func testSurfacePreteAvecPlanteChoisieToucherPose() {
        XCTAssertEqual(etat(.ready, plante: true), .readyToPlant)
        XCTAssertEqual(etat(.ready, plante: true).text, L10n.t("AR_RETICLE_READY"))
    }

    func testRechercheEtSurfaceRefusee() {
        XCTAssertEqual(etat(.searching), .searching(.floor))
        XCTAssertEqual(etat(.searching).text, L10n.t("AR_RETICLE_SEARCHING_FLOOR"))
        XCTAssertEqual(etat(.impossible), .impossible(.floor))
        XCTAssertEqual(etat(.impossible).text, L10n.t("AR_RETICLE_IMPOSSIBLE_FLOOR"))
        XCTAssertEqual(etat(.impossible).symbol, .refused)
        // La recherche nomme la surface du mode.
        XCTAssertEqual(etat(.searching, mode: .wall).text, L10n.t("AR_RETICLE_SEARCHING_WALL"))
    }

    func testPendantLeRetraceOnAjouteUnCoinJamaisUnePlante() {
        XCTAssertEqual(etat(.ready, trace: true), .traceCorner)
        XCTAssertEqual(etat(.ready, plante: true, trace: true), .traceCorner)
        XCTAssertEqual(etat(.ready, trace: true).text, L10n.t("AR_RETICLE_READY_TRACE"))
        // Le contour se trace au sol, quel que soit le mode de pose resté actif.
        XCTAssertEqual(etat(.searching, trace: true, mode: .wall), .searching(.floor))
    }

    func testQuandUneAutreInterfaceOccupeLEcranLaConsigneSEfface() {
        XCTAssertEqual(etat(.ready, supprime: true), .hidden)
        XCTAssertEqual(etat(.ready, plante: true, trace: true, supprime: true), .hidden)
        XCTAssertNil(ReticleHintState.hidden.text)
    }

    // MARK: Une seule consigne, toujours

    func testChaqueCombinaisonDonneUnSeulTexte() {
        // Toutes les situations possibles : l'état est une valeur unique, il
        // ne peut pas porter deux consignes, et seul « masqué » n'a pas de texte.
        var textes = Set<String>()
        for reticule in [ARReticleState.searching, .ready, .impossible] {
            for plante in [false, true] {
                for trace in [false, true] {
                    for mode in ARPlacementMode.allCases {
                        for supprime in [false, true] {
                            let resultat = etat(reticule, plante: plante, trace: trace, mode: mode, supprime: supprime)
                            XCTAssertEqual(resultat.text == nil, resultat == .hidden)
                            XCTAssertEqual(resultat == .hidden, supprime)
                            if let texte = resultat.text {
                                XCTAssertFalse(texte.isEmpty)
                                XCTAssertFalse(texte.hasPrefix("AR_"), "clé non traduite : \(texte)")
                                textes.insert(texte)
                            }
                        }
                    }
                }
            }
        }
        // Prête sans plante, prête avec plante, tracé, 3 recherches, 3 refus.
        XCTAssertEqual(textes.count, 9)
    }

    func testLesDeuxConsignesDeSurfacePreteSontDistinctes() {
        // Le cas du redesign 2 et la pose ordinaire ne disent pas la même chose.
        XCTAssertNotEqual(etat(.ready).text, etat(.ready, plante: true).text)
    }
}
