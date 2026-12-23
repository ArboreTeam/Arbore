import XCTest
import SceneKit
@testable import ArboreUi

// PlantAssemblerTests
//
// Une seule façon d'assembler une plante et son pot dans la RA. La plante
// posée, son remplacement en haute définition et son fantôme dans l'aperçu du
// replacement passent par la même fonction : tous trois portent le pot.

final class PlantAssemblerTests: XCTestCase {

    /// Un maillage fait de sommets explicites, comme ceux des modèles USDZ.
    private func maillage(_ sommets: [SIMD3<Float>]) -> SCNGeometry {
        let source = SCNGeometrySource(vertices: sommets.map { SCNVector3($0.x, $0.y, $0.z) })
        let element = SCNGeometryElement(indices: sommets.indices.map { Int32($0) }, primitiveType: .point)
        return SCNGeometry(sources: [source], elements: [element])
    }

    /// Une plante recoupée : du feuillage seulement, de la terre (y = 0) à
    /// `hauteur`, décalé de l'origine comme les vrais modèles.
    private func planteRecoupee(hauteur: Float = 0.6, sommets: Int = 8) -> SCNScene {
        var points: [SIMD3<Float>] = []
        for x in [Float(-0.25), 0.3] { for y in [Float(0), hauteur] { for z in [Float(-0.2), 0.25] {
            points.append(SIMD3<Float>(x, y, z))
        } } }
        // Un modèle « haute définition » a simplement plus de sommets.
        for index in 0..<max(0, sommets - 8) {
            points.append(SIMD3<Float>(0, hauteur * Float(index) / Float(sommets), 0))
        }
        let scene = SCNScene()
        scene.rootNode.addChildNode(SCNNode(geometry: maillage(points)))
        return scene
    }

    /// Un pot : sa lèvre est en y = 0,2, son fond en y = 0.
    private func modeleDePot() -> SCNScene {
        var points: [SIMD3<Float>] = []
        for (y, rayon) in [(Float(0), Float(0.10)), (0.2, 0.14)] {
            for cran in 0..<16 {
                let angle = Float(cran) / 16 * 2 * .pi
                points.append(SIMD3<Float>(cos(angle) * rayon, y, sin(angle) * rayon))
            }
        }
        let scene = SCNScene()
        scene.rootNode.addChildNode(SCNNode(geometry: maillage(points)))
        return scene
    }

    /// Le pot choisi pour cette plante, posé hors de l'origine du modèle.
    private let pot = PersistedPot(
        potID: "pot-terre-cuite", modelURLString: "cachepot.usdz",
        scale: 1, offset: [-0.047, 0, 0.031], version: nil
    )

    private func planteAssemblee(_ scene: SCNScene? = nil) -> PlantAssembler.Assembly {
        PlantAssembler.assemble(
            scene: scene ?? planteRecoupee(), upAxis: nil, pot: pot, potScene: modeleDePot()
        )
    }

    private func potDe(_ conteneur: SCNNode) -> SCNNode? {
        conteneur.childNode(withName: PlantAssembler.potNodeName, recursively: true)
    }

    // MARK: La plante posée

    func testUnePlanteRecoupeePoseeALeNoeudDuPot() throws {
        let plante = planteAssemblee()
        XCTAssertTrue(plante.hasPot)
        let noeud = try XCTUnwrap(potDe(plante.container))
        XCTAssertTrue(noeud === plante.potNode)
        // Le pot pend sous la ligne de terre : c'est lui qui touche le sol.
        XCTAssertLessThan(plante.baseY, plante.plantMin.y)
        XCTAssertEqual(plante.baseY, -0.2, accuracy: 0.005)
        // La hauteur de la plante reste mesurée depuis la terre, sans le pot.
        XCTAssertEqual(plante.rawHeight, 0.6, accuracy: 0.005)
    }

    func testSansModeleDePotLaPlanteEstAssembleeSansPot() {
        let plante = PlantAssembler.assemble(scene: planteRecoupee(), upAxis: nil, pot: pot, potScene: nil)
        XCTAssertFalse(plante.hasPot)
        XCTAssertNil(potDe(plante.container))
        XCTAssertEqual(plante.baseY, plante.plantMin.y)
    }

    // MARK: Un pot attendu qui manque (#996)

    func testUnPotSansModeleEstSignaleCommeManquant() {
        let plante = PlantAssembler.assemble(scene: planteRecoupee(), upAxis: nil, pot: pot, potScene: nil)
        XCTAssertTrue(PlantAssembler.potAttenduManquant(plante, pot: pot),
                      "un pot prévu dont le modèle n'a pas été chargé doit se voir dans les journaux")
    }

    func testUnPotPoseNEstPasSignale() {
        XCTAssertFalse(PlantAssembler.potAttenduManquant(planteAssemblee(), pot: pot))
    }

    func testUnePlanteSansPotNEstPasSignalee() {
        let plante = PlantAssembler.assemble(scene: planteRecoupee(), upAxis: nil, pot: nil, potScene: nil)
        XCTAssertFalse(PlantAssembler.potAttenduManquant(plante, pot: nil))
    }

    // MARK: Le fantôme : la même plante, habillée

    func testLeFantomeDUnePlanteRecoupeeALeNoeudDuPotCommeLaPlantePosee() throws {
        let posee = planteAssemblee()
        let fantome = GhostRenderer.makeGhost(from: planteAssemblee(), scale: SCNVector3(1, 1, 1))

        let potPose = try XCTUnwrap(potDe(posee.container))
        let potFantome = try XCTUnwrap(potDe(fantome), "le fantôme a perdu son pot")
        // Le même pot, au même endroit, à la même taille.
        XCTAssertEqual(potFantome.simdPosition, potPose.simdPosition)
        XCTAssertEqual(potFantome.simdScale, potPose.simdScale)
        XCTAssertNotNil(fantome.childNode(withName: PlantAssembler.soilNodeName, recursively: true))
    }

    func testLeFantomeNAjouteQueLaTransparenceEtLAnneau() throws {
        let posee = planteAssemblee()
        posee.place(scale: SCNVector3(1, 1, 1))
        let fantome = GhostRenderer.makeGhost(from: planteAssemblee(), scale: SCNVector3(1, 1, 1))

        func noms(_ racine: SCNNode) -> [String] {
            var liste: [String] = []
            racine.enumerateHierarchy { noeud, _ in if let nom = noeud.name { liste.append(nom) } }
            return liste.sorted()
        }
        // Seuls le nom du fantôme et son anneau s'ajoutent à l'assemblage.
        let ajoutes = Set(noms(fantome)).subtracting(noms(posee.container))
        XCTAssertEqual(ajoutes, [GhostRenderer.ghostModelName, GhostRenderer.ghostRingName])

        let porteur = try XCTUnwrap(fantome.childNodes.first { $0.childNode(withName: PlantAssembler.potNodeName, recursively: false) != nil })
        XCTAssertEqual(porteur.opacity, ArboreDesign.ARGuideStyle.ghostOpacity, accuracy: 0.001,
                       "plante et pot sont translucides ensemble")
        let anneau = try XCTUnwrap(fantome.childNode(withName: GhostRenderer.ghostRingName, recursively: false))
        XCTAssertEqual(anneau.opacity, 1, "l'anneau reste net")
    }

    func testLAnneauDuFantomeEstSousLePot() throws {
        let fantome = GhostRenderer.makeGhost(from: planteAssemblee(), scale: SCNVector3(1, 1, 1))
        let anneau = try XCTUnwrap(fantome.childNode(withName: GhostRenderer.ghostRingName, recursively: false))
        XCTAssertEqual(anneau.simdPosition.x, -0.047, accuracy: 0.003)
        XCTAssertEqual(anneau.simdPosition.z, 0.031, accuracy: 0.003)
    }

    func testLeFantomeSePoseParLeFondDuPot() {
        let assemblage = planteAssemblee()
        let fantome = GhostRenderer.makeGhost(from: assemblage, scale: SCNVector3(0.5, 0.5, 0.5))
        // Le pivot ramène le fond du pot à l'origine du conteneur, à l'échelle.
        XCTAssertEqual(fantome.pivot.m42, 0.5 * assemblage.baseY, accuracy: 0.001)
    }

    // MARK: Le passage en haute définition

    func testLePotResteApresLePassageEnHauteDefinition() throws {
        // Le remplacement d'un modèle par sa version détaillée repasse par le
        // même assemblage, avec le même pot : la plante ne le perd pas.
        let leger = planteAssemblee(planteRecoupee(sommets: 8))
        let detaille = planteAssemblee(planteRecoupee(sommets: 400))

        let potLeger = try XCTUnwrap(potDe(leger.container))
        let potDetaille = try XCTUnwrap(potDe(detaille.container), "le pot a disparu en haute définition")
        XCTAssertEqual(potDetaille.simdPosition, potLeger.simdPosition)
        XCTAssertEqual(detaille.baseY, leger.baseY, accuracy: 0.001, "la plante ne bouge pas du sol")
    }

    func testLeFantomeGardeSonPotQuelQueSoitLeModele() {
        for sommets in [8, 400] {
            let fantome = GhostRenderer.makeGhost(
                from: planteAssemblee(planteRecoupee(sommets: sommets)), scale: SCNVector3(1, 1, 1))
            XCTAssertNotNil(potDe(fantome), "\(sommets) sommets")
        }
    }

    // MARK: Les matières du pot

    func testLeNoeudDuPotGardeLesMatieresDuFichier() throws {
        // L'assemblage ne remplace ni ne retouche la matière du pot : ses
        // cartes (relief, rugosité, métal) arrivent telles que le fichier les
        // porte. Un pot qui paraît lisse en RA ne le doit pas à l'assemblage.
        let modele = modeleDePot()
        let matiere = SCNMaterial()
        matiere.name = "ceramique"
        matiere.lightingModel = .physicallyBased
        matiere.diffuse.contents = UIColor(ArboreDesign.Colors.cardLight)
        let relief = UIGraphicsImageRenderer(size: CGSize(width: 4, height: 4)).image { contexte in
            UIColor(ArboreDesign.Colors.secondaryGreen).setFill()
            contexte.fill(CGRect(x: 0, y: 0, width: 4, height: 4))
        }
        matiere.normal.contents = relief
        matiere.roughness.contents = 0.85
        matiere.metalness.contents = 0.0
        modele.rootNode.childNodes.first?.geometry?.materials = [matiere]

        let plante = PlantAssembler.assemble(scene: planteRecoupee(), upAxis: nil, pot: pot, potScene: modele)
        let noeud = try XCTUnwrap(plante.potNode)
        var matieres: [SCNMaterial] = []
        noeud.enumerateHierarchy { enfant, _ in matieres += enfant.geometry?.materials ?? [] }

        XCTAssertEqual(matieres.count, 1)
        let lue = try XCTUnwrap(matieres.first)
        XCTAssertEqual(lue.name, "ceramique")
        XCTAssertTrue(lue.normal.contents as? UIImage === relief, "la carte de relief a été perdue ou remplacée")
        XCTAssertEqual(lue.roughness.contents as? Double, 0.85)
        XCTAssertEqual(lue.metalness.contents as? Double, 0.0)
        XCTAssertEqual(lue.lightingModel, .physicallyBased)
        XCTAssertEqual(lue.diffuse.contents as? UIColor, UIColor(ArboreDesign.Colors.cardLight))
    }

    func testLeFantomeNeToucheNonPlusAuxMatieresDuPot() throws {
        // La transparence du fantôme est une opacité de nœud, pas une matière
        // de remplacement.
        let modele = modeleDePot()
        let matiere = SCNMaterial()
        matiere.name = "ceramique"
        modele.rootNode.childNodes.first?.geometry?.materials = [matiere]
        let fantome = GhostRenderer.makeGhost(
            from: PlantAssembler.assemble(scene: planteRecoupee(), upAxis: nil, pot: pot, potScene: modele),
            scale: SCNVector3(1, 1, 1))
        var noms: [String] = []
        potDe(fantome)?.enumerateHierarchy { enfant, _ in noms += (enfant.geometry?.materials ?? []).compactMap(\.name) }
        XCTAssertEqual(noms, ["ceramique"])
    }

    // MARK: Un seul modèle de pot pour plusieurs plantes

    func testLeMemeModeleDePotSertAPlusieursPlantes() {
        // Le modèle de pot n'est pas consommé par la première plante.
        let modele = modeleDePot()
        let une = PlantAssembler.assemble(scene: planteRecoupee(), upAxis: nil, pot: pot, potScene: modele)
        let deux = PlantAssembler.assemble(scene: planteRecoupee(), upAxis: nil, pot: pot, potScene: modele)
        XCTAssertTrue(une.hasPot)
        XCTAssertTrue(deux.hasPot)
        XCTAssertEqual(deux.baseY, une.baseY, accuracy: 0.001)
    }

    // MARK: L'ombre au sol

    private func ombreDe(_ conteneur: SCNNode) -> SCNNode? {
        conteneur.childNode(withName: PlantAssembler.groundShadowNodeName, recursively: false)
    }

    func testUnePlantePoseeAUnPlanQuiNeMontreQueSonOmbre() throws {
        let plante = planteAssemblee()
        plante.place(scale: SCNVector3(1, 1, 1))
        let ombre = try XCTUnwrap(ombreDe(plante.container))
        let matiere = try XCTUnwrap(ombre.geometry?.firstMaterial)
        XCTAssertEqual(matiere.lightingModel, .shadowOnly, "le plan est invisible : il n'affiche que l'ombre")
        XCTAssertTrue(matiere.writesToDepthBuffer, "sans profondeur écrite, l'ombre différée n'apparaît pas")
        XCTAssertFalse(ombre.castsShadow, "il reçoit l'ombre, il n'en projette pas")
    }

    func testLePlanDOmbreEstAPlatAuPiedDeLEnsemblePotCompris() throws {
        let plante = planteAssemblee()
        plante.place(scale: SCNVector3(1, 1, 1))
        let ombre = try XCTUnwrap(ombreDe(plante.container))
        // Sa normale pointe vers le haut.
        XCTAssertEqual(ombre.simdConvertVector(SIMD3<Float>(0, 0, 1), to: plante.container).y, 1, accuracy: 1e-4)
        // Il est au fond du pot, soulevé d'un rien.
        XCTAssertEqual(ombre.position.y, plante.baseY + ArboreDesign.ARLightingStyle.shadowPlaneLift, accuracy: 1e-5)
        XCTAssertLessThan(plante.baseY, plante.plantMin.y, "le pot pend sous la plante : l'ombre est sous le pot")
    }

    func testLePlanCouvreLOmbreLaPlusLongue() throws {
        let style = ArboreDesign.ARLightingStyle.self
        let plante = planteAssemblee()
        let (bas, haut) = plante.container.boundingBox
        plante.place(scale: SCNVector3(1, 1, 1))
        let plan = try XCTUnwrap(ombreDe(plante.container)?.geometry as? SCNPlane)
        // L'ombre s'allonge de hauteur / tan(hauteur de la lumière).
        let portee = (haut.y - plante.baseY) / tan(style.keyElevationDegrees * .pi / 180)
        let besoin = max(haut.x - bas.x, haut.z - bas.z) / 2 + portee
        XCTAssertGreaterThan(Float(plan.width) / 2, besoin, "le bord flou de l'ombre ne doit pas être coupé par le plan")
        XCTAssertEqual(plan.width, plan.height)
    }

    func testLeFantomeALaMemeOmbreQueLaPlantePosee() throws {
        let posee = planteAssemblee()
        posee.place(scale: SCNVector3(1, 1, 1))
        let fantome = GhostRenderer.makeGhost(from: planteAssemblee(), scale: SCNVector3(1, 1, 1))
        let a = try XCTUnwrap(ombreDe(posee.container)), b = try XCTUnwrap(ombreDe(fantome))
        let pa = try XCTUnwrap(a.geometry as? SCNPlane), pb = try XCTUnwrap(b.geometry as? SCNPlane)
        XCTAssertEqual(pa.width, pb.width, accuracy: 1e-4)
        XCTAssertEqual(a.position.y, b.position.y, accuracy: 1e-5)
        XCTAssertEqual(b.opacity, 1, "la transparence du fantôme ne s'applique pas au plan d'ombre")
    }

    func testUnePlanteSuspendueNAPasDOmbreAuSol() {
        let plante = planteAssemblee()
        plante.place(scale: SCNVector3(1, 1, 1), attachByTop: true)
        XCTAssertNil(ombreDe(plante.container))
    }

    func testPoserDeuxFoisNeDoublePasLePlan() {
        let plante = planteAssemblee()
        plante.place(scale: SCNVector3(1, 1, 1))
        plante.place(scale: SCNVector3(2, 2, 2))
        let plans = plante.container.childNodes.filter { $0.name == PlantAssembler.groundShadowNodeName }
        XCTAssertEqual(plans.count, 1)
    }

    func testLePlanDOmbreNEstPasTouchable() throws {
        // Il déborde de la plante : touchable, il la ferait sélectionner en
        // touchant le sol à côté.
        let plante = planteAssemblee()
        plante.place(scale: SCNVector3(1, 1, 1))
        let ombre = try XCTUnwrap(ombreDe(plante.container))
        let masque = try XCTUnwrap(PlantAssembler.hitTestOptions[.categoryBitMask] as? Int)
        XCTAssertEqual(ombre.categoryBitMask & masque, 0, "le plan est hors des catégories testées au toucher")
        XCTAssertNotEqual(SCNNode().categoryBitMask & masque, 0, "les plantes, elles, restent touchables")
    }

    func testLePlanGardeSaHauteurReelleQuelleQueSoitLEchelle() throws {
        let plante = planteAssemblee()
        plante.place(scale: SCNVector3(3, 3, 3))
        let ombre = try XCTUnwrap(ombreDe(plante.container))
        let ecartLocal = ombre.position.y - plante.baseY
        XCTAssertEqual(ecartLocal * 3, ArboreDesign.ARLightingStyle.shadowPlaneLift, accuracy: 1e-5)
    }
}
