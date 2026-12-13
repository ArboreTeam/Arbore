import XCTest
@testable import ArboreUi

// ARReticleStateTests
//
// Un seul réticule, trois états qui se lisent en mots. Ce qui se teste sans
// RA : quel état est annoncé selon ce que le suivi sait de la surface, que
// chaque état a une consigne dans chaque mode de pose, et la ligne « type ·
// exposition » de la carte de plante sélectionnée.

final class ARReticleStateTests: XCTestCase {

    private func resolve(
        surface: Bool = true,
        accepted: Bool = true,
        reason: PlacementReliabilityReason = .ready,
        placeable: Bool = true
    ) -> ARReticleState {
        ARReticleState.resolve(
            hasSurface: surface, surfaceAccepted: accepted, reason: reason, isPlaceable: placeable
        )
    }

    func testSansSurfaceOnCherche() {
        XCTAssertEqual(resolve(surface: false), .searching)
        // Même si le dernier relevé était bon : il n'y a plus rien sous le cercle.
        XCTAssertEqual(resolve(surface: false, accepted: true, reason: .ready, placeable: true), .searching)
    }

    func testUneSurfaceFiableEtAccepteeEstPrete() {
        XCTAssertEqual(resolve(), .ready)
    }

    func testUneSurfaceRefuseeEstImpossible() {
        XCTAssertEqual(resolve(accepted: false), .impossible)
        XCTAssertEqual(resolve(reason: .incompatibleSurface, placeable: false), .impossible)
    }

    func testUneSurfaceEncoreInstableNEstPasUnRefus() {
        // Continuer à balayer suffit : on reste en recherche, sans croix.
        for reason in [PlacementReliabilityReason.unstableSurface, .lowConfidence, .trackingLimited] {
            XCTAssertEqual(resolve(reason: reason, placeable: false), .searching, "\(reason)")
        }
    }

    func testPreteDemandeUneFiabiliteSuffisante() {
        XCTAssertEqual(resolve(reason: .ready, placeable: false), .searching)
    }

    func testChaqueEtatASaConsigneDansChaqueMode() {
        for state in [ARReticleState.searching, .ready, .impossible] {
            for mode in ARPlacementMode.allCases {
                let message = state.message(for: mode)
                XCTAssertFalse(message.isEmpty, "\(state) \(mode)")
                XCTAssertFalse(message.hasPrefix("AR_"), "clé non traduite : \(message)")
            }
        }
    }

    func testLaRechercheNommeLaSurfaceDuMode() {
        let messages = Set(ARPlacementMode.allCases.map { ARReticleState.searching.message(for: $0) })
        XCTAssertEqual(messages.count, ARPlacementMode.allCases.count)
    }

    func testLesCouleursDuCercleNeDistinguentQuePretDuReste() {
        // L'état se lit en mots : la couleur ne porte plus le type de surface.
        XCTAssertEqual(ARKitPalette.reticle(.searching), ARKitPalette.reticle(.impossible))
        XCTAssertNotEqual(ARKitPalette.reticle(.ready), ARKitPalette.reticle(.searching))
    }
}

final class ARSelectedPlantCardTests: XCTestCase {

    private func plant(type: String?, light: String?, locale: String = "fr") throws -> Plant {
        var translation: [String: Any] = ["description": "", "plantType": type ?? ""]
        if let light { translation["sun"] = ["lightType": light] }
        let json: [String: Any] = [
            "id": "p1", "name": "Abélia", "type": "shrub", "imageURLs": [], "description": "",
            "translations": [locale: translation]
        ]
        return try JSONDecoder().decode(Plant.self, from: JSONSerialization.data(withJSONObject: json))
    }

    func testTypeEtExposition() throws {
        let p = try plant(type: "Arbuste", light: "Plein soleil")
        XCTAssertEqual(ARSelectedPlantCard.subtitle(for: p, locale: "fr"), "Arbuste · plein soleil")
    }

    func testSansExpositionLeTypeSeul() throws {
        let p = try plant(type: "Arbuste", light: nil)
        XCTAssertEqual(ARSelectedPlantCard.subtitle(for: p, locale: "fr"), "Arbuste")
    }

    func testSansDonneeAucuneLigne() throws {
        // Jamais une valeur supposée : la carte n'affiche alors que le nom.
        let p = try plant(type: " ", light: nil)
        XCTAssertNil(ARSelectedPlantCard.subtitle(for: p, locale: "fr"))
    }

    func testLangueAbsenteRetombeSurLeFrancais() throws {
        let p = try plant(type: "Arbuste", light: "Mi-ombre")
        XCTAssertEqual(ARSelectedPlantCard.subtitle(for: p, locale: "de"), "Arbuste · mi-ombre")
    }
}
