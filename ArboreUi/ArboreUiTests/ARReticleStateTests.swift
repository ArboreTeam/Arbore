import XCTest
import SceneKit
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

    private typealias Sun = PlantCatalogTraits.SunlightTolerances

    private func subtitle(_ kinds: Set<PlantCatalogKind>, sun: Bool = false, shade: Bool = false) -> String? {
        ARSelectedPlantCard.subtitle(kinds: kinds, sun: Sun(shade: shade, fullSun: sun))
    }

    func testTypeEtExposition() {
        let attendu = L10n.t("AR_CATALOG_KIND_SHRUB") + " · " + L10n.t("AR_PLANT_EXPOSURE_FULL_SUN")
        XCTAssertEqual(subtitle([.shrub], sun: true), attendu)
    }

    func testSansExpositionLeTypeSeul() {
        XCTAssertEqual(subtitle([.shrub]), L10n.t("AR_CATALOG_KIND_SHRUB"))
    }

    func testSansTypeLExpositionSeuleAvecSaMajuscule() {
        let exposition = L10n.t("AR_PLANT_EXPOSURE_SHADE")
        XCTAssertEqual(subtitle([], shade: true), exposition.prefix(1).uppercased() + exposition.dropFirst())
    }

    func testSansDonneeAucuneLigne() {
        // Jamais une valeur supposée, ni un bout de description : la carte
        // n'affiche alors que le nom.
        XCTAssertNil(subtitle([]))
    }

    func testLaNatureLaPlusStructuranteLEmporte() {
        XCTAssertEqual(subtitle([.floweringPlant, .shrub]), L10n.t("AR_CATALOG_KIND_SHRUB"))
        XCTAssertEqual(subtitle([.greenPlant, .palm]), L10n.t("AR_CATALOG_KIND_PALM"))
    }

    func testToutesLesNaturesOntUnRang() {
        XCTAssertEqual(Set(ARSelectedPlantCard.kindPriority), Set(PlantCatalogKind.allCases))
    }

    func testLesTroisExpositionsSontDistinctes() {
        let textes = Set([subtitle([], sun: true), subtitle([], shade: true), subtitle([], sun: true, shade: true)])
        XCTAssertEqual(textes.count, 3)
    }

    func testLaLigneNeVientJamaisDeLaProseDuCatalogue() throws {
        // Le champ « type » du catalogue est une phrase : elle ne doit pas
        // ressortir, même tronquée.
        let prose = "Semi-evergreen to deciduous variegated shrub with arching stems"
        let json: [String: Any] = [
            "id": "p1", "name": "Abélia", "type": prose, "imageURLs": [], "description": prose,
            "translations": ["en": ["description": prose, "plantType": prose, "sun": ["lightType": prose]]]
        ]
        let plant = try JSONDecoder().decode(Plant.self, from: JSONSerialization.data(withJSONObject: json))
        XCTAssertNil(ARSelectedPlantCard.subtitle(for: plant))
    }
}

final class ARPlantDisplayNameTests: XCTestCase {

    func testLeCodeDuConteneurEstRetireEtLaCasseRetablie() {
        XCTAssertEqual(ARSelectedPlantCard.displayName("ABELIA EDWARD GOUCHER.C 5"), "Abelia Edward Goucher")
        XCTAssertEqual(ARSelectedPlantCard.displayName("LAVANDULA ANGUSTIFOLIA C3"), "Lavandula Angustifolia")
        XCTAssertEqual(ARSelectedPlantCard.displayName("PHOTINIA RED ROBIN C 7,5L"), "Photinia Red Robin")
    }

    func testUnNomDejaPropreNEstPasTouche() {
        for nom in ["Lavande vraie", "Abelia Panaché", "Érable du Japon", "Aloe vera"] {
            XCTAssertEqual(ARSelectedPlantCard.displayName(nom), nom)
        }
    }

    func testUnNomEnCapitalesSansCodeReprendUneCasseDeNomPropre() {
        XCTAssertEqual(ARSelectedPlantCard.displayName("AGAPANTHE"), "Agapanthe")
    }

    func testOnNeRendJamaisUnNomVide() {
        XCTAssertEqual(ARSelectedPlantCard.displayName("C 5"), "C 5")
        XCTAssertEqual(ARSelectedPlantCard.displayName("  Romarin  "), "Romarin")
    }

    func testUneLettreSuivieDUnChiffreAuMilieuDuNomReste() {
        // Seul un code en FIN de nom est un conteneur.
        XCTAssertEqual(ARSelectedPlantCard.displayName("Rosier P 12 grimpant"), "Rosier P 12 grimpant")
    }
}

final class ARRetraceTextTests: XCTestCase {

    func testLeNombreDePointsSAccorde() {
        let un = L10n.plural("AR_RETRACE_POINT_COUNT", 1)
        let trois = L10n.plural("AR_RETRACE_POINT_COUNT", 3)
        XCTAssertTrue(un.hasPrefix("1 "), un)
        XCTAssertTrue(trois.hasPrefix("3 "), trois)
        XCTAssertFalse(un.contains("("), "plus de « (s) » : \(un)")
        XCTAssertFalse(trois.contains("("), trois)
        XCTAssertNotEqual(un.dropFirst(), trois.dropFirst(), "le mot doit changer avec le nombre")
    }

    func testPendantLeRetraceLaConsigneNeParleJamaisDePlanter() {
        let planter = ARReticleState.ready.message(for: .floor)
        for mode in ARPlacementMode.allCases {
            let coin = ARReticleState.ready.message(for: mode, tracing: true)
            XCTAssertEqual(coin, L10n.t("AR_RETICLE_READY_TRACE"))
            XCTAssertNotEqual(coin, planter)
        }
    }

    func testPendantLeRetraceOnCherchToujoursLeSol() {
        // Le contour se trace au sol, quel que soit le mode de pose resté actif.
        XCTAssertEqual(ARReticleState.searching.message(for: .wall, tracing: true),
                       L10n.t("AR_RETICLE_SEARCHING_FLOOR"))
    }

    func testLAncienTraceEstDecoupeEnTirets() {
        let a = SIMD3<Float>(0, 0, 0), b = SIMD3<Float>(1, 0, 0)
        let tirets = GhostRenderer.dashes(from: a, to: b, dash: 0.06, gap: 0.05)
        XCTAssertGreaterThan(tirets.count, 5)
        for (debut, fin) in tirets {
            XCTAssertLessThanOrEqual(simd_length(fin - debut), 0.0601)
            XCTAssertLessThanOrEqual(fin.x, 1.0001)
        }
        // Les tirets ne se touchent pas : il y a bien du vide entre eux.
        XCTAssertGreaterThan(tirets[1].0.x - tirets[0].1.x, 0.04)
        XCTAssertTrue(GhostRenderer.dashes(from: a, to: a).isEmpty)
    }
}

final class PlantFootprintTests: XCTestCase {

    /// Un maillage fait de sommets explicites, comme ceux des modèles USDZ.
    /// (Les primitives paramétriques de SceneKit n'exposent pas leurs vrais
    /// sommets avant le rendu : elles ne conviennent pas à ce test.)
    private func maillage(_ sommets: [SIMD3<Float>]) -> SCNGeometry {
        let source = SCNGeometrySource(vertices: sommets.map { SCNVector3($0.x, $0.y, $0.z) })
        let indices = sommets.indices.map { Int32($0) }
        let element = SCNGeometryElement(indices: indices, primitiveType: .point)
        return SCNGeometry(sources: [source], elements: [element])
    }

    /// Un pot cylindrique, surmonté d'un feuillage décalé qui tire la boîte
    /// englobante loin du pot.
    private func plante(echelle: Float, potEn pot: SIMD3<Float>) -> (conteneur: SCNNode, modele: SCNNode) {
        let conteneur = SCNNode(), modele = SCNNode()

        var sommetsDuPot: [SIMD3<Float>] = []
        for hauteur in [Float(0), 0.2 * echelle] {
            for cran in 0..<24 {
                let angle = Float(cran) / 24 * 2 * .pi
                sommetsDuPot.append(SIMD3<Float>(cos(angle) * 0.12 * echelle, hauteur, sin(angle) * 0.12 * echelle))
            }
        }
        let potNode = SCNNode(geometry: maillage(sommetsDuPot))
        potNode.simdPosition = pot

        var sommetsDuFeuillage: [SIMD3<Float>] = []
        for x in [Float(-0.45), 0.45] {
            for y in [Float(0.3), 1.5] {
                for z in [Float(-0.25), 0.25] {
                    sommetsDuFeuillage.append(SIMD3<Float>(x, y, z) * echelle)
                }
            }
        }
        let feuillage = SCNNode(geometry: maillage(sommetsDuFeuillage))
        feuillage.simdPosition = pot + SIMD3<Float>(0.35 * echelle, 0, -0.2 * echelle)

        modele.addChildNode(potNode)
        modele.addChildNode(feuillage)
        conteneur.addChildNode(modele)
        return (conteneur, modele)
    }

    func testLAnneauSeCentreSurLePotPasSurLaBoite() throws {
        // Trois gabarits : petite plante de bureau, plante moyenne, arbuste.
        for echelle in [Float(0.3), 1.0, 2.2] {
            let pot = SIMD3<Float>(0.07 * echelle, 0, -0.05 * echelle)  // pot hors de l'origine
            let (conteneur, modele) = plante(echelle: echelle, potEn: pot)
            let emprise = try XCTUnwrap(PlantFootprint.measure(modele, in: conteneur))

            XCTAssertEqual(emprise.center.x, pot.x, accuracy: 0.01 * echelle, "échelle \(echelle)")
            XCTAssertEqual(emprise.center.z, pot.z, accuracy: 0.01 * echelle, "échelle \(echelle)")
            XCTAssertEqual(emprise.center.y, 0, accuracy: 0.01 * echelle)
            XCTAssertEqual(emprise.radius, 0.12 * echelle, accuracy: 0.02 * echelle)

            // La boîte englobante, elle, est bien ailleurs : c'est le défaut corrigé.
            let (bas, haut) = conteneur.boundingBox
            let centreBoite = SIMD2<Float>(Float(bas.x + haut.x) / 2, Float(bas.z + haut.z) / 2)
            XCTAssertGreaterThan(simd_length(centreBoite - SIMD2<Float>(pot.x, pot.z)), 0.1 * echelle)
        }
    }

    func testUnModeleCoucheSurZEstRedresseAvantLaMesure() throws {
        // Les exports dont l'axe vertical est Z sont tournés par le nœud
        // parent : la mesure se fait dans le repère du conteneur, déjà droit.
        let (conteneur, modele) = plante(echelle: 1, potEn: SIMD3<Float>(0.1, 0, 0))
        let droit = try XCTUnwrap(PlantFootprint.measure(modele, in: conteneur))
        modele.eulerAngles.y = .pi / 2
        let tourne = try XCTUnwrap(PlantFootprint.measure(modele, in: conteneur))
        XCTAssertEqual(simd_length(SIMD2(droit.center.x, droit.center.z)),
                       simd_length(SIMD2(tourne.center.x, tourne.center.z)), accuracy: 0.01)
    }

    func testUnPotAttacheAPartEstMesureLuiMeme() throws {
        // Plante recoupée : sa propre base est de la terre et des feuilles
        // basses, larges et décalées. Le pot, posé à part hors de l'origine,
        // est la seule bonne référence.
        let conteneur = SCNNode(), modele = SCNNode()
        var feuilles: [SIMD3<Float>] = []
        for x in [Float(-0.5), 0.5] { for y in [Float(0), 0.9] { for z in [Float(-0.4), 0.6] {
            feuilles.append(SIMD3<Float>(x, y, z))
        } } }
        modele.addChildNode(SCNNode(geometry: maillage(feuilles)))

        var paroi: [SIMD3<Float>] = []
        for (hauteur, rayon) in [(Float(-0.25), Float(0.10)), (0, 0.14)] {  // pot évasé
            for cran in 0..<24 {
                let angle = Float(cran) / 24 * 2 * .pi
                paroi.append(SIMD3<Float>(cos(angle) * rayon, hauteur, sin(angle) * rayon))
            }
        }
        let pot = SCNNode(geometry: maillage(paroi))
        pot.name = "arbore_pot"
        pot.simdPosition = SIMD3<Float>(-0.047, 0, 0.031)
        modele.addChildNode(pot)
        conteneur.addChildNode(modele)

        let emprise = try XCTUnwrap(PlantFootprint.measurePot(pot, in: conteneur))
        XCTAssertEqual(emprise.center.x, -0.047, accuracy: 0.002)
        XCTAssertEqual(emprise.center.z, 0.031, accuracy: 0.002)
        XCTAssertEqual(emprise.center.y, -0.25, accuracy: 0.002, "l'anneau se pose sous le pot")
        XCTAssertEqual(emprise.radius, 0.14, accuracy: 0.003, "le plus grand rayon du pot")
        // À peine plus large que le pot.
        XCTAssertEqual(emprise.ringRadius / emprise.radius, 1.3, accuracy: 0.001)
    }

    func testLesFeuillesQuiRetombentNElargissentPasLAnneau() throws {
        // Pot intégré au modèle, avec quelques feuilles qui descendent à sa
        // hauteur, loin de lui : elles ne doivent ni déplacer ni grossir l'anneau.
        var points: [SIMD3<Float>] = []
        for hauteur in [Float(0), 0.02, 0.05, 0.10] {
            for cran in 0..<40 {
                let angle = Float(cran) / 40 * 2 * .pi
                points.append(SIMD3<Float>(cos(angle) * 0.12, hauteur, sin(angle) * 0.12))
            }
        }
        for decalage in [Float(0.55), 0.6, 0.7] { points.append(SIMD3<Float>(decalage, 0.08, decalage)) }
        points.append(SIMD3<Float>(0, 1.0, 0))  // sommet du feuillage
        let emprise = try XCTUnwrap(PlantFootprint.measure(points: points))
        XCTAssertEqual(emprise.center.x, 0, accuracy: 0.01)
        XCTAssertEqual(emprise.center.z, 0, accuracy: 0.01)
        XCTAssertEqual(emprise.radius, 0.12, accuracy: 0.01)
    }

    func testSansGeometriePasDEmprise() {
        XCTAssertNil(PlantFootprint.measure(SCNNode(), in: SCNNode()))
        XCTAssertNil(PlantFootprint.measure(points: []))
    }
}
