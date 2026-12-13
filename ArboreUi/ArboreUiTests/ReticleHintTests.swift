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
        supprime: Bool = false,
        selection: Bool = false,
        visee: Bool = false
    ) -> ReticleHintState {
        ReticleHintState.resolve(Input(
            isSuppressed: supprime, reticle: reticule, mode: mode, isTracing: trace, hasChosenPlant: plante,
            hasVoluntarySelection: selection, aimsAtPlant: visee))
    }

    // MARK: Plante visée, plante sélectionnée

    func testPlanteViseeToucherPourModifier() {
        XCTAssertEqual(etat(.ready, visee: true), .editPlant)
        XCTAssertEqual(etat(.ready, visee: true).text, L10n.t("AR_HINT_TAP_TO_EDIT"))
        XCTAssertEqual(etat(.ready, visee: true).symbol, .systemImage("pencil"))
    }

    func testPlanteSelectionneeToucherAilleursPourLaRelacher() {
        XCTAssertEqual(etat(.ready, selection: true), .releaseSelection)
        XCTAssertEqual(etat(.ready, selection: true).text, L10n.t("AR_HINT_TAP_ELSEWHERE_TO_RELEASE"))
    }

    func testLOrdreDePrioriteComplet() {
        // Plante sélectionnée > plante visée > surface prête sans plante
        // choisie > surface prête avec plante choisie > recherche / impossible.
        XCTAssertEqual(etat(.ready, selection: true, visee: true), .releaseSelection)
        XCTAssertEqual(etat(.ready, plante: false, visee: true), .editPlant,
                       "viser une plante prime sur la surface prête du redesign 2")
        XCTAssertEqual(etat(.ready, plante: true, visee: true), .editPlant)
        XCTAssertEqual(etat(.searching, visee: true), .editPlant)
        XCTAssertEqual(etat(.ready, plante: false), .surfaceReadyChoosePlant)
        XCTAssertEqual(etat(.ready, plante: true), .readyToPlant)
        XCTAssertEqual(etat(.searching, plante: true), .searching(.floor))
        // En mode tracé, rien d'autre ne s'affiche.
        XCTAssertEqual(etat(.ready, trace: true, selection: true, visee: true), .traceCorner)
    }

    func testViserUnePlanteNeDonneJamaisDeuxConsignes() {
        // Le défaut d'origine : « Surface prête » et « Touche pour modifier »
        // superposées en visant une plante sans plante choisie.
        let resultat = etat(.ready, plante: false, visee: true)
        XCTAssertEqual(resultat.text, L10n.t("AR_HINT_TAP_TO_EDIT"))
        XCTAssertNotEqual(resultat.text, L10n.t("AR_HINT_SURFACE_READY_TAP"))
    }

    func testApresUnePoseLaPlanteSelectionneeDOfficeNeChangePasLaConsigne() {
        // Sélection d'office = pas de sélection voulue : le toucher suivant
        // pose la plante suivante, et la consigne le dit.
        XCTAssertEqual(etat(.ready, plante: true, selection: false), .readyToPlant)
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
                            for selection in [false, true] {
                                for visee in [false, true] {
                                    let resultat = etat(reticule, plante: plante, trace: trace, mode: mode,
                                                        supprime: supprime, selection: selection, visee: visee)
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
            }
        }
        // Prête sans plante, prête avec plante, tracé, 3 recherches, 3 refus,
        // plante visée, plante sélectionnée.
        XCTAssertEqual(textes.count, 11)
    }

    func testLesDeuxConsignesDeSurfacePreteSontDistinctes() {
        // Le cas du redesign 2 et la pose ordinaire ne disent pas la même chose.
        XCTAssertNotEqual(etat(.ready).text, etat(.ready, plante: true).text)
    }
}
