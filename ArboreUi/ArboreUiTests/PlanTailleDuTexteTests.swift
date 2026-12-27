import SwiftUI
import XCTest
@testable import ArboreUi

/// Le plan suit la taille du texte (accessibilité A29) : les noms et l'échelle
/// grandissent jusqu'au plafond `xxxLarge` ; aux tailles Accessibilité, un
/// numéro par plante et une légende sous le plan les remplacent. L'alerte « plantes trop serrées »,
/// sous le plan depuis #999, grandit sans plafond (`PlanTailleDuTexteUITests`).
final class PlanTailleDuTexteTests: XCTestCase {
    func test_lesEtiquettesGardentLeurTailleAuReglageParDefaut() {
        XCTAssertEqual(GardenPlanMap.tailleEtiquette(10, pour: .large), 10, accuracy: 0.01)
    }

    func test_lesEtiquettesGrandissentAvecLeTexte() {
        let defaut = GardenPlanMap.tailleEtiquette(10, pour: .large)
        let grand = GardenPlanMap.tailleEtiquette(10, pour: .xxLarge)
        let plafond = GardenPlanMap.tailleEtiquette(10, pour: .xxxLarge)
        XCTAssertGreaterThan(grand, defaut)
        XCTAssertGreaterThan(plafond, grand)
    }

    func test_lesEtiquettesSArretentAuPlafond() {
        let plafond = GardenPlanMap.tailleEtiquette(10, pour: GardenPlanMap.plafondEtiquettes)
        for taille in [DynamicTypeSize.accessibility1, .accessibility3, .accessibility5] {
            XCTAssertEqual(GardenPlanMap.tailleEtiquette(10, pour: taille), plafond, accuracy: 0.01, "\(taille)")
        }
    }

    func test_numerosEtLegendeSeulementAuxTaillesAccessibilite() {
        XCTAssertFalse(GardenPlanMap.numerosEtLegende(.large))
        XCTAssertFalse(GardenPlanMap.numerosEtLegende(.xxxLarge))
        XCTAssertTrue(GardenPlanMap.numerosEtLegende(.accessibility1))
        XCTAssertTrue(GardenPlanMap.numerosEtLegende(.accessibility5))
    }

    func test_lesNumerosSuiventLOrdreDeLecture() {
        func plante(_ id: String, x: Double, z: Double) -> GardenPlanLayout.Plant {
            GardenPlanLayout.Plant(id: id, name: id, x: x, z: z, adultDiameter: nil, estimatedDiameter: nil)
        }
        let numeros = GardenPlanMap.numeros([
            plante("bas", x: 0, z: 2),
            plante("haut-droite", x: 1, z: 0),
            plante("haut-gauche", x: -1, z: 0),
        ])
        XCTAssertEqual(numeros.map(\.numero), [1, 2, 3])
        XCTAssertEqual(numeros.map(\.plante.id), ["haut-gauche", "haut-droite", "bas"])
    }
}
