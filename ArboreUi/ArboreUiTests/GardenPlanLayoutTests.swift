import XCTest
@testable import ArboreUi

// GardenPlanLayoutTests
//
// Le plan du jardin avec plusieurs plantes (UI Kit v0.20 et v0.21) : cadrage
// ajusté au contour avec 12 pt de marge, cercles à la taille adulte (estimés
// d'après la catégorie de taille, 40 cm sans rien), « Recentrer » seulement
// après un pincement ou un déplacement,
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

    // MARK: Cercles estimés

    func testLaCategorieDeTailleDonneUnDiametreEstime() {
        XCTAssertEqual(L.estimatedDiameter(for: .small), 0.30)
        XCTAssertEqual(L.estimatedDiameter(for: .medium), 0.60)
        XCTAssertEqual(L.estimatedDiameter(for: .large), 1.20)
        XCTAssertNil(L.estimatedDiameter(for: .unknown))
        XCTAssertNil(L.estimatedDiameter(for: nil))
    }

    func testUnCercleEstimeSeDessineASaTailleEstimeeEtSeDitEstime() {
        let estimee = L.Plant(id: "e", name: "e", x: 0, z: 0, adultDiameter: nil, estimatedDiameter: 1.2)
        XCTAssertEqual(estimee.drawnDiameter, 1.2)
        XCTAssertTrue(estimee.isDiameterEstimated)
        XCTAssertFalse(estimee.isDiameterKnown, "une estimation n'est pas une taille connue")
        // Sans largeur ni catégorie : 40 cm, ni connu ni estimé.
        let inconnue = plante("i", 0, 0)
        XCTAssertEqual(inconnue.drawnDiameter, 0.40)
        XCTAssertFalse(inconnue.isDiameterEstimated)
        // La largeur connue l'emporte sur l'estimation.
        let connue = L.Plant(id: "c", name: "c", x: 0, z: 0, adultDiameter: 0.5, estimatedDiameter: 1.2)
        XCTAssertEqual(connue.drawnDiameter, 0.5)
        XCTAssertFalse(connue.isDiameterEstimated)
    }

    func testLAlerteNeCompareQueDesDiametresConnus() {
        // Deux grands cercles ESTIMÉS posés au même endroit : 1,2 m de
        // recouvrement dessiné, mais aucune alerte, ni entre eux ni avec une
        // plante connue.
        let a = L.Plant(id: "a", name: "a", x: 0, z: 0, adultDiameter: nil, estimatedDiameter: 1.2)
        let b = L.Plant(id: "b", name: "b", x: 0, z: 0, adultDiameter: nil, estimatedDiameter: 1.2)
        let c = plante("c", 0.1, 0, 1.0)
        XCTAssertTrue(L.crowding([a, b, c]).isEmpty)
        // Les mêmes positions avec des diamètres connus déclenchent l'alerte.
        XCTAssertEqual(L.crowding([plante("a", 0, 0, 1.2), plante("b", 0, 0, 1.2), c]).count, 3)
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

    func testUneEtiquetteQuiRecouvreLeCercleDUneAutrePlanteEstMasquee() {
        let cactus = L.ScreenCircle(id: "cactus", center: CGPoint(x: 50, y: 60), radius: 20)
        let sauge = L.ScreenCircle(id: "sauge", center: CGPoint(x: 50, y: 10), radius: 8)
        // L'étiquette de la sauge, sous son cercle, mord sur le cactus.
        let etiquettes: [(id: String, frame: CGRect)] = [("sauge", CGRect(x: 20, y: 30, width: 60, height: 18))]
        XCTAssertTrue(L.visibleLabels(etiquettes, circles: [cactus, sauge]).isEmpty)
        // Son propre cercle ne la masque pas.
        XCTAssertEqual(L.visibleLabels(etiquettes, circles: [sauge]), ["sauge"])
        // Plante touchée : son nom reste, quoi qu'il recouvre.
        XCTAssertEqual(L.visibleLabels(etiquettes, circles: [cactus, sauge], alwaysVisible: "sauge"), ["sauge"])
    }

    func testUneEtiquetteGeneeDessousSePlaceAilleursAvantDEtreMasquee() {
        // Sauge au centre (50, 50), rayon 10. Dessous, le cercle du cactus.
        let sauge = L.ScreenCircle(id: "sauge", center: CGPoint(x: 50, y: 50), radius: 10)
        let cactus = L.ScreenCircle(id: "cactus", center: CGPoint(x: 50, y: 85), radius: 15)
        let positions = L.labelCandidates(center: sauge.center, radius: sauge.radius, size: CGSize(width: 40, height: 18))
        let places = L.placeLabels([("sauge", positions)], circles: [sauge, cactus])
        XCTAssertEqual(places["sauge"], positions[1], "dessous est pris par le cactus : dessus")
        // Dessus hors du plan : à droite.
        let borne = CGRect(x: 0, y: 40, width: 200, height: 200)
        XCTAssertEqual(L.placeLabels([("sauge", positions)], circles: [sauge, cactus], bounds: borne)["sauge"], positions[2])
    }

    func testSansPositionLibreLEtiquetteEstMasquee() {
        let sauge = L.ScreenCircle(id: "sauge", center: CGPoint(x: 50, y: 50), radius: 10)
        let grand = L.ScreenCircle(id: "grand", center: CGPoint(x: 50, y: 50), radius: 200)
        let positions = L.labelCandidates(center: sauge.center, radius: sauge.radius, size: CGSize(width: 40, height: 18))
        XCTAssertNil(L.placeLabels([("sauge", positions)], circles: [sauge, grand])["sauge"])
        XCTAssertEqual(L.placeLabels([("sauge", positions)], circles: [sauge, grand], alwaysVisible: "sauge")["sauge"],
                       positions[0], "la plante touchée garde son nom")
    }

    func testUneEtiquetteAColeDUnCercleResteVisible() {
        let cercle = L.ScreenCircle(id: "x", center: CGPoint(x: 0, y: 0), radius: 10)
        // Le coin du rectangle est à plus de 10 pt du centre.
        XCTAssertFalse(L.intersects(CGRect(x: 8, y: 8, width: 20, height: 10), cercle))
        XCTAssertTrue(L.intersects(CGRect(x: 5, y: 5, width: 20, height: 10), cercle))
    }

    // MARK: Recentrer

    func testRecentrerNApparaitQuApresUnPincementOuUnDeplacement() {
        XCTAssertFalse(L.isAdjusted(zoom: 1, pan: .zero), "plan déjà cadré : rien à recentrer")
        XCTAssertTrue(L.isAdjusted(zoom: 1.5, pan: .zero))
        XCTAssertTrue(L.isAdjusted(zoom: 1, pan: CGSize(width: 30, height: 0)))
    }

    // MARK: Échelle

    func testLaBarreDEchelleEstUneLongueurRonde() {
        XCTAssertEqual(L.scaleBar(scale: 75).meters, 1, "75 pt/m : 1 m tient dans 90 pt")
        XCTAssertEqual(L.scaleBar(scale: 30).meters, 2)
        XCTAssertEqual(L.scaleBar(scale: 400).meters, 0.2, "zoomé, une longueur sous 50 cm")
        XCTAssertEqual(L.scaleBar(scale: 75).width, 75, accuracy: 0.001)
    }

    func testAFortZoomLaBarreDEchelleTientToujoursDansSaPlace() {
        // 600 pt par mètre : 50 cm feraient 300 pt et sortiraient du plan.
        let barre = L.scaleBar(scale: 600)
        XCTAssertLessThanOrEqual(barre.width, 90)
        XCTAssertEqual(barre.meters, 0.1, accuracy: 1e-9)
    }

    func testLesMetresSEcriventSansDecimaleInutile() {
        XCTAssertEqual(GardenPlanMap.meters(0.5), "50 cm")
        XCTAssertTrue(GardenPlanMap.meters(1).hasPrefix("1"))
    }

    // MARK: Données défectueuses (rejet App Review 1.1.0, guideline 2.1)

    private let cadre = CGSize(width: 324, height: 224)

    func testUnJardinVideNeDonneAucunCadrageNiAlerte() {
        XCTAssertNil(L.fit(boundary: [], plants: [], in: cadre))
        XCTAssertTrue(L.crowding([]).isEmpty)
        XCTAssertTrue(L.groundBoundary([]).isEmpty)
    }

    func testUnJardinDUnSeulPointGardeUnCadrageFini() throws {
        let c = try XCTUnwrap(L.fit(boundary: [(x: 2, z: 3)], plants: [], in: cadre))
        XCTAssertTrue(c.scale.isFinite && c.scale > 0)
        let p = c.project(x: 2, z: 3, in: cadre)
        XCTAssertEqual(p.x, cadre.width / 2, accuracy: 0.001)
        XCTAssertEqual(p.y, cadre.height / 2, accuracy: 0.001)
    }

    func testUnePlanteSansLargeurPrendLeDiametreParDefautEtNeDeclencheAucuneAlerte() throws {
        let seule = plante("a", 1, 1)
        XCTAssertEqual(seule.drawnDiameter, L.unknownDiameter)
        XCTAssertFalse(seule.isDiameterKnown)
        let c = try XCTUnwrap(L.fit(boundary: [], plants: [seule], in: cadre))
        XCTAssertTrue(c.scale.isFinite && c.scale > 0)
        XCTAssertTrue(L.crowding([seule, plante("b", 1, 1)]).isEmpty)
    }

    func testUnDiametreNulNegatifOuNaNCompteCommeAbsent() {
        for d in [0, -1, Double.nan, .infinity] {
            let p = plante("a", 0, 0, d)
            XCTAssertFalse(p.isDiameterKnown, "diamètre \(d)")
            XCTAssertEqual(p.drawnDiameter, L.unknownDiameter, "diamètre \(d)")
        }
        let estime = L.Plant(id: "e", name: "e", x: 0, z: 0, adultDiameter: nil, estimatedDiameter: .nan)
        XCTAssertFalse(estime.isDiameterEstimated)
    }

    func testDesPositionsNaNOuInfiniesSontIgnoreesDuCadrage() throws {
        let plantes = [plante("nan", .nan, 0, 1), plante("inf", 0, .infinity, 1), plante("ok", 1, 1, 0.5)]
        let c = try XCTUnwrap(L.fit(boundary: [(x: .nan, z: 0)], plants: plantes, in: cadre))
        XCTAssertTrue(c.scale.isFinite && c.center.x.isFinite && c.center.y.isFinite)
        XCTAssertNil(L.fit(boundary: [(x: .nan, z: .nan)], plants: [plante("nan", .nan, .nan)], in: cadre))
        XCTAssertTrue(L.crowding([plante("x", .nan, 0, 2), plante("y", 0, 0, 2)]).isEmpty)
    }

    func testLesPositionsIncompletesSontEcarteesSansPlanter() {
        XCTAssertNil(L.groundPoint([]))
        XCTAssertNil(L.groundPoint([1, 2]))
        XCTAssertNil(L.groundPoint([.nan, 0, 1]))
        XCTAssertNil(L.groundPoint([0, 0, .infinity]))
        let point = L.groundPoint([1, 9, 2])
        XCTAssertEqual(point?.x, 1)
        XCTAssertEqual(point?.z, 2)
        let contour = L.groundBoundary([[0, 0, 0], [1], [], [4, 0, 2], [.nan, 0, 1]])
        XCTAssertEqual(contour.count, 2)
    }

    func testLesConversionsEnEntierResistentANaNEtALInfini() {
        XCTAssertEqual(L.safeInt(.nan), 0)
        XCTAssertEqual(L.safeInt(.infinity, fallback: 7), 7)
        XCTAssertEqual(L.safeInt(-.infinity), 0)
        XCTAssertEqual(L.safeInt(1e30), Int.max)
        XCTAssertEqual(L.safeInt(-1e30), Int.min)
        XCTAssertEqual(L.safeInt(42.9), 42)
        XCTAssertEqual(GardenPlanMap.meters(.nan), "0 cm")
        let serre = L.Crowding(first: plante("a", 0, 0, 1), second: plante("b", 0, 0, 1), overlap: .nan)
        XCTAssertEqual(serre.suggestedSpacingCm, 0)
    }

    func testLaBarreDEchelleResisteAUneEchelleNulleOuNaN() {
        XCTAssertEqual(L.scaleBar(scale: 0).width, 0)
        XCTAssertEqual(L.scaleBar(scale: .nan).width, 0)
        XCTAssertEqual(L.scaleBar(scale: .infinity).width, 0)
    }
}
