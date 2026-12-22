import SwiftUI
import XCTest
@testable import ArboreUi

/// Le plan suit la taille du texte (accessibilité A29) : les noms et l'échelle
/// grandissent jusqu'au plafond `xxxLarge`. L'alerte « plantes trop serrées »,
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
}
