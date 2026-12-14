import XCTest
@testable import ArboreUi

// GardenPlanLayoutTests
//
// Le plan du jardin avec plusieurs plantes (UI Kit v0.20) : cadrage ajusté au
// contour avec 12 pt de marge, cercles à la taille adulte (40 cm sans donnée),
// plantes trop serrées au-delà de 10 cm de recouvrement, étiquettes masquées
// quand elles se gênent, barre d'échelle.

final class GardenPlanLayoutTests: XCTestCase {

    private typealias L = GardenPlanLayout

    private func plante(_ id: String, _ x: Double, _ z: Double, _ d: Double? = nil) -> L.Plant {
        L.Plant(id: id, name: id, x: x, z: z, adultDiameter: d)
    }

    private let carre: [(x: Double, z: Double)] = [(0, 0), (4, 0), (4, 2), (0, 2)]

    // MARK: Cadrage

    func testLeContourRemplitLeCadreAvecDouzePointsDeMarge() throws {
        let taille = CGSize(width: 324, height: 224)
        let c = try XCTUnwrap(L.fit(boundary: carre, plants: [], in: taille))
        // 4 m dans 300 pt, 2 m dans 200 pt : 75 et 100 pt/m, on garde 75.
        XCTAssertEqual(c.scale, 75, accuracy: 0.001)
        let gauche = c.project(x: 0, z: 1, in: taille), droite = c.project(x: 4, z: 1, in: taille)
        XCTAssertEqual(gauche.x, 12, accuracy: 0.001, "marge de 12 pt à gauche")
        XCTAssertEqual(droite.x, 312, accuracy: 0.001, "et à droite")
    }

    func testLeCadrageCentreLeJardinMemeLoinDeLOrigine() throws {
        let loin = carre.map { (x: $0.x + 50, z: $0.z - 30) }
        let taille = CGSize(width: 324, height: 224)
        let c = try XCTUnwrap(L.fit(boundary: loin, plants: [], in: taille))
        let centre = c.project(x: 52, z: -29, in: taille)
        XCTAssertEqual(centre.x, 162, accuracy: 0.001)
        XCTAssertEqual(centre.y, 112, accuracy: 0.001)
    }

    func testUnCercleAdulteQuiDepasseDuContourResteDansLeCadre() throws {
        let taille = CGSize(width: 324, height: 224)
        let grande = plante("erable", 4, 1, 2.0)  // déborde d'un mètre à droite
        let c = try XCTUnwrap(L.fit(boundary: carre, plants: [grande], in: taille))
        let bord = c.project(x: 5, z: 1, in: taille)
        XCTAssertLessThanOrEqual(bord.x, 312 + 0.001)
    }

    func testSansContourNiPlanteIlNYAPasDeCadrage() {
        XCTAssertNil(L.fit(boundary: [], plants: [], in: CGSize(width: 300, height: 200)))
    }

    // MARK: Taille adulte

    func testSansDiametreConnuLeCercleFaitQuaranteCentimetres() {
        let p = plante("sauge", 0, 0)
        XCTAssertEqual(p.drawnDiameter, 0.40, accuracy: 1e-9)
        XCTAssertFalse(p.isDiameterKnown, "dessiné en pointillés")
    }

    // MARK: Plantes trop serrées

    func testDeuxCerclesQuiSeRecouvrentDePlusDeDixCentimetresSontTropSerres() throws {
        // Ø 1,2 m et Ø 1 m à 80 cm : recouvrement de 30 cm.
        let paires = L.crowding([plante("erable", 0, 0, 1.2), plante("palmier", 0.8, 0, 1.0)])
        let paire = try XCTUnwrap(paires.first)
        XCTAssertEqual(paire.overlap, 0.30, accuracy: 1e-9)
        XCTAssertEqual(paire.suggestedSpacingCm, 30, "« Écarte-les d'environ 30 cm »")
    }

    func testUnRecouvrementDeDixCentimetresOuMoinsNEstPasUneAlerte() {
        XCTAssertTrue(L.crowding([plante("a", 0, 0, 1.0), plante("b", 0.95, 0, 1.0)]).isEmpty, "5 cm")
        XCTAssertTrue(L.crowding([plante("a", 0, 0, 1.0), plante("b", 0.9, 0, 1.0)]).isEmpty, "10 cm pile")
    }

    func testUnCercleParDefautNeDeclenchePasDAlerte() {
        // 40 cm par défaut : rien ne permet de dire que les plantes se toucheront.
        XCTAssertTrue(L.crowding([plante("a", 0, 0), plante("b", 0.1, 0, 1.0)]).isEmpty)
    }

    func testLesPairesVontDeLaPlusSerreeALaMoinsSerree() {
        let paires = L.crowding([plante("a", 0, 0, 1), plante("b", 0.5, 0, 1), plante("c", 3, 0, 1), plante("d", 3.8, 0, 1)])
        XCTAssertEqual(paires.map(\.first.id), ["a", "c"])
    }

    func testLaDistanceAEcarterEstArrondieAuxDixCentimetresDuDessus() {
        XCTAssertEqual(L.Crowding(first: plante("a", 0, 0), second: plante("b", 0, 0), overlap: 0.11).suggestedSpacingCm, 20)
    }

    // MARK: Étiquettes

    func testUneEtiquetteQuiEnChevaucheUneAutreEstMasquee() {
        let visibles = L.visibleLabels([
            ("erable", CGRect(x: 0, y: 0, width: 60, height: 18)),
            ("sauge", CGRect(x: 30, y: 5, width: 60, height: 18)),
            ("lavande", CGRect(x: 0, y: 40, width: 60, height: 18))
        ])
        XCTAssertEqual(visibles, ["erable", "lavande"], "la première dans l'ordre de priorité l'emporte")
    }

    // MARK: Échelle

    func testLaBarreDEchelleEstUneLongueurRonde() {
        XCTAssertEqual(L.scaleBar(scale: 75).meters, 1, "75 pt/m : 1 m tient dans 90 pt")
        XCTAssertEqual(L.scaleBar(scale: 30).meters, 2)
        XCTAssertEqual(L.scaleBar(scale: 400).meters, 0.5, "jamais moins de 50 cm")
        XCTAssertEqual(L.scaleBar(scale: 75).width, 75, accuracy: 0.001)
    }

    func testLesMetresSEcriventSansDecimaleInutile() {
        XCTAssertEqual(GardenPlanMap.meters(0.5), "50 cm")
        XCTAssertTrue(GardenPlanMap.meters(1).hasPrefix("1"))
    }
}
