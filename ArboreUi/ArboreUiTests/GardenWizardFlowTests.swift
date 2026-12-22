import XCTest
@testable import ArboreUi

// GardenWizardFlowTests : l'ordre des étapes du questionnaire de création.
//
// Le parcours commence par le type d'espace, sans écran d'introduction. Deux
// choses se cassent en silence si l'ordre bouge : l'étape `soil`, qui n'existe
// que pour un jardin, et le « Retour » de la première étape, qui n'a aucune
// étape où revenir et doit donc fermer le questionnaire.

final class GardenWizardFlowTests: XCTestCase {

    func testLeParcoursCommenceParLeTypeDEspace() {
        XCTAssertEqual(GardenWizardStep.first, .spaceType)

        // Avant toute réponse comme après : la première étape ne dépend pas
        // du type d'espace choisi.
        XCTAssertEqual(GardenWizardStep.flow(for: nil).first, .spaceType)
        for spaceType in GardenSpaceType.allCases {
            XCTAssertEqual(GardenWizardStep.flow(for: spaceType).first, GardenWizardStep.first)
        }
    }

    func testOrdreDesEtapesHorsJardin() {
        let attendu: [GardenWizardStep] = [
            .spaceType, .style, .exposure, .maintenance, .safety, .scanMethod, .aiSuggestion
        ]

        XCTAssertEqual(GardenWizardStep.flow(for: nil), attendu)
        XCTAssertEqual(GardenWizardStep.flow(for: .interior), attendu)
        XCTAssertEqual(GardenWizardStep.flow(for: .balcony), attendu)
        XCTAssertEqual(GardenWizardStep.flow(for: .terrace), attendu)
    }

    func testLeJardinAjouteLEtapeSolAvantLeScan() {
        XCTAssertEqual(
            GardenWizardStep.flow(for: .garden),
            [.spaceType, .style, .exposure, .maintenance, .safety, .soil, .scanMethod, .aiSuggestion]
        )
    }

    /// Toutes les étapes de l'énumération restent atteignables : aucune n'est
    /// orpheline depuis le retrait de l'introduction.
    func testToutesLesEtapesSontDansLeParcoursJardin() {
        XCTAssertEqual(
            Set(GardenWizardStep.flow(for: .garden)),
            Set(GardenWizardStep.allCases)
        )
    }

    /// `nil` est le signal que lit `goToPrevious()` pour fermer le
    /// questionnaire : sans lui, « Retour » serait un bouton mort.
    func testLaPremiereEtapeNAPasDePrecedente() {
        for spaceType in GardenSpaceType.allCases {
            let etapes = GardenWizardStep.flow(for: spaceType)
            XCTAssertNil(GardenWizardStep.previous(of: .first, in: etapes))
        }
        XCTAssertNil(GardenWizardStep.previous(of: .first, in: GardenWizardStep.flow(for: nil)))
    }

    func testRetourRemonteLEtapePrecedente() {
        let horsJardin = GardenWizardStep.flow(for: .balcony)
        XCTAssertEqual(GardenWizardStep.previous(of: .style, in: horsJardin), .spaceType)
        XCTAssertEqual(GardenWizardStep.previous(of: .scanMethod, in: horsJardin), .safety)
        XCTAssertEqual(GardenWizardStep.previous(of: .aiSuggestion, in: horsJardin), .scanMethod)

        let jardin = GardenWizardStep.flow(for: .garden)
        XCTAssertEqual(GardenWizardStep.previous(of: .scanMethod, in: jardin), .soil)
        XCTAssertEqual(GardenWizardStep.previous(of: .soil, in: jardin), .safety)
    }

    /// Une étape absente du parcours (`soil` hors jardin) n'a pas de
    /// précédente : elle ne peut pas servir de point de retour.
    func testUneEtapeHorsParcoursNAPasDePrecedente() {
        XCTAssertNil(GardenWizardStep.previous(of: .soil, in: GardenWizardStep.flow(for: .interior)))
    }

    // MARK: - Une étape à la fois (accessibilité A34)

    func testContinuerMeneALEtapeSuivante() {
        for spaceType in GardenSpaceType.allCases {
            let etapes = GardenWizardStep.flow(for: spaceType)
            for (etape, suivante) in zip(etapes, etapes.dropFirst()) {
                XCTAssertEqual(GardenWizardStep.next(after: etape, in: etapes, gardenCreated: true), suivante)
            }
            XCTAssertNil(GardenWizardStep.next(after: .aiSuggestion, in: etapes, gardenCreated: true))
        }
    }

    /// Sans jardin créé, le scan est un mur : la suggestion n'a ni mesures ni
    /// identifiant sur lesquels s'appuyer.
    func testLeScanNeSePassePasSansJardin() {
        for spaceType in GardenSpaceType.allCases {
            let etapes = GardenWizardStep.flow(for: spaceType)
            XCTAssertNil(GardenWizardStep.next(after: .scanMethod, in: etapes, gardenCreated: false))
            XCTAssertEqual(GardenWizardStep.next(after: .safety, in: etapes, gardenCreated: false),
                           spaceType == .garden ? .soil : .scanMethod)
        }
    }

    func testUnAppuiSurLEtapeQuiPartNeComptePas() {
        let garde = GardenWizardTapGuard()
        XCTAssertTrue(garde.accepts(from: .style, current: .style, now: 10))
        XCTAssertFalse(garde.accepts(from: .style, current: .exposure, now: 10))
    }

    func testUnAppuiPendantLeGlissementNeComptePas() {
        var garde = GardenWizardTapGuard()
        garde.stepChanged(at: 10)
        XCTAssertFalse(garde.accepts(from: .style, current: .style, now: 10.3))
        XCTAssertTrue(garde.accepts(from: .style, current: .style, now: 10.1 + GardenWizardTapGuard.delay))
    }
}
