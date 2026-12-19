import XCTest
import SceneKit
@testable import ArboreUi

// GardenOutlineRendererTests
//
// Un tracé a le même rendu à la création d'un jardin et à son retracé, parce
// que les deux écrans passent par le même composant et que ce composant ne
// tient ses valeurs que d'`ARGuideStyle`. Ces tests sont le garde-fou : mêmes
// points en entrée, mêmes nœuds, mêmes matières et mêmes rayons en sortie.

final class GardenOutlineRendererTests: XCTestCase {

    private typealias Style = ArboreDesign.ARGuideStyle
    private typealias Name = GardenOutlineRenderer.NodeName

    private let carre: [SIMD3<Float>] = [
        SIMD3(0, 0, 0), SIMD3(2, 0, 0), SIMD3(2, 0, 1.5), SIMD3(0, 0, 1.5)
    ]

    /// Ce qui se voit d'un nœud : sa forme, sa taille, sa couleur, sa place.
    private struct Trait: Equatable {
        let name: String
        let radius: CGFloat
        let length: CGFloat
        let color: UIColor
        let inverted: Bool
        let unlit: Bool
        let position: SIMD3<Float>
    }

    private func traits(_ root: SCNNode) -> [Trait] {
        root.childNodes.map { node in
            let material = node.geometry?.firstMaterial
            let radius = (node.geometry as? SCNCylinder)?.radius ?? (node.geometry as? SCNSphere)?.radius ?? -1
            return Trait(
                name: node.name ?? "",
                radius: radius,
                length: (node.geometry as? SCNCylinder)?.height ?? 0,
                color: material?.diffuse.contents as? UIColor ?? .clear,
                inverted: material?.cullMode == .front,
                unlit: material?.lightingModel == .constant,
                position: node.simdPosition
            )
        }
    }

    private func named(_ name: String, in root: SCNNode) -> [SCNNode] {
        root.childNodes.filter { $0.name == name }
    }

    // MARK: Création et retracé : le même rendu

    func testMemesPointsMemesNoeudsPourLaCreationEtLeRetrace() {
        // Les deux écrans appellent `render` avec leur propre nom de nœud, dans
        // leur propre scène. Le rendu ne doit dépendre de rien d'autre.
        let creation = SCNScene(), retrace = SCNScene()
        let a = GardenOutlineRenderer.render(
            points: carre, kind: .current, named: "arbore.measurement.boundary", in: creation)
        let b = GardenOutlineRenderer.render(
            points: carre, kind: .current, named: "manual_replacement_new_boundary_edges", in: retrace)
        XCTAssertEqual(traits(try! XCTUnwrap(a)), traits(try! XCTUnwrap(b)))
        XCTAssertFalse(traits(a!).isEmpty)
    }

    func testLeRenduEstDeterministe() {
        let un = GardenOutlineRenderer.node(points: carre, kind: .current)
        let deux = GardenOutlineRenderer.node(points: carre, kind: .current)
        XCTAssertEqual(traits(un), traits(deux))
    }

    // MARK: Tracé en cours

    func testLeTraceEnCoursEstUnTraitPleinAvecLisereEtUnPointParCoin() {
        let root = GardenOutlineRenderer.node(points: carre, kind: .current)
        // Quatre côtés (le polygone est fermé), quatre coins, chacun avec son liseré.
        XCTAssertEqual(named(Name.tube, in: root).count, 4)
        XCTAssertEqual(named(Name.tubeHalo, in: root).count, 4)
        XCTAssertEqual(named(Name.corner, in: root).count, 4)
        XCTAssertEqual(named(Name.cornerHalo, in: root).count, 4)
        XCTAssertTrue(named(Name.dash, in: root).isEmpty)
    }

    func testMatieresEtRayonsViennentDARGuideStyle() {
        for trait in traits(GardenOutlineRenderer.node(points: carre, kind: .current)) {
            XCTAssertTrue(trait.unlit, "la couleur guide ne varie pas avec la lumière de la pièce")
            switch trait.name {
            case Name.tube:
                XCTAssertEqual(trait.color, Style.guide)
                XCTAssertEqual(Float(trait.radius), Style.outlineTubeDiameter / 2, accuracy: 1e-6)
                XCTAssertFalse(trait.inverted)
            case Name.tubeHalo:
                XCTAssertEqual(trait.color, Style.halo)
                XCTAssertEqual(Float(trait.radius), Style.outlineTubeDiameter / 2 + Style.haloThickness, accuracy: 1e-6)
                XCTAssertTrue(trait.inverted, "le liseré ne garde que ses faces arrière")
            case Name.corner:
                XCTAssertEqual(trait.color, Style.guide)
                XCTAssertEqual(Float(trait.radius), Style.cornerDiameter / 2, accuracy: 1e-6)
            case Name.cornerHalo:
                XCTAssertEqual(trait.color, Style.halo)
                XCTAssertEqual(Float(trait.radius), Style.cornerDiameter / 2 + Style.haloThickness, accuracy: 1e-6)
            default:
                XCTFail("nœud inattendu : \(trait.name)")
            }
        }
    }

    func testLesDimensionsSontCellesDuKit() {
        // Tube d'environ 1 cm, coins d'environ 2,5 cm : de petits points, pas
        // les sphères de 7 à 9 cm d'avant.
        XCTAssertEqual(Style.outlineTubeDiameter, 0.010, accuracy: 0.002)
        XCTAssertEqual(Style.cornerDiameter, 0.025, accuracy: 0.003)
        XCTAssertEqual(Style.guide, UIColor(hex: "#3D7749"))
    }

    func testAucunCoinNEstPlusGrosQueLesAutres() {
        // Plus de grosse sphère blanche pour le premier point ni pour le point
        // en cours : le réticule suffit.
        let rayons = Set(named(Name.corner, in: GardenOutlineRenderer.node(points: carre, kind: .current))
            .compactMap { ($0.geometry as? SCNSphere)?.radius })
        XCTAssertEqual(rayons.count, 1)
    }

    func testLeContourSeFermeAPartirDeTroisPoints() {
        XCTAssertEqual(GardenOutlineRenderer.segments(of: Array(carre.prefix(1))).count, 0)
        XCTAssertEqual(GardenOutlineRenderer.segments(of: Array(carre.prefix(2))).count, 1)
        XCTAssertEqual(GardenOutlineRenderer.segments(of: Array(carre.prefix(3))).count, 3)
        XCTAssertEqual(GardenOutlineRenderer.segments(of: carre).count, 4)
    }

    func testUnSeulPointDonneUnCoinSansTrait() {
        let root = GardenOutlineRenderer.node(points: [carre[0]], kind: .current)
        XCTAssertEqual(named(Name.corner, in: root).count, 1)
        XCTAssertTrue(named(Name.tube, in: root).isEmpty)
    }

    // MARK: Ancien tracé

    func testLAncienTraceEstEnPointillesSansCoins() {
        let root = GardenOutlineRenderer.node(points: carre, kind: .former)
        let tirets = named(Name.dash, in: root)
        XCTAssertGreaterThan(tirets.count, 20)
        XCTAssertTrue(named(Name.corner, in: root).isEmpty)
        XCTAssertTrue(named(Name.tube, in: root).isEmpty)
        for tiret in tirets {
            let cylindre = tiret.geometry as? SCNCylinder
            XCTAssertEqual(Float(cylindre?.radius ?? 0), Style.formerTubeDiameter / 2, accuracy: 1e-6)
            XCTAssertLessThanOrEqual(Float(cylindre?.height ?? 1), Style.dashLength + 1e-4)
            XCTAssertEqual(tiret.geometry?.firstMaterial?.diffuse.contents as? UIColor, Style.formerOutline)
        }
    }

    func testLesTiretsLaissentDuVideEntreEux() {
        let tirets = GardenOutlineRenderer.dashes(from: SIMD3(0, 0, 0), to: SIMD3(1, 0, 0))
        XCTAssertGreaterThan(tirets.count, 5)
        XCTAssertEqual(tirets[1].0.x - tirets[0].1.x, Style.dashGap, accuracy: 1e-4)
        XCTAssertTrue(GardenOutlineRenderer.dashes(from: SIMD3(0, 0, 0), to: SIMD3(0, 0, 0)).isEmpty)
    }

    func testSeulLAncienTraceDistingueLesDeuxRendus() {
        let enCours = Set(traits(GardenOutlineRenderer.node(points: carre, kind: .current)).map(\.name))
        let ancien = Set(traits(GardenOutlineRenderer.node(points: carre, kind: .former)).map(\.name))
        XCTAssertTrue(enCours.isDisjoint(with: ancien))
    }

    // MARK: Dans la scène

    func testRedessinerRemplaceLeContourPrecedent() {
        let scene = SCNScene()
        GardenOutlineRenderer.render(points: carre, kind: .current, named: "contour", in: scene)
        GardenOutlineRenderer.render(points: Array(carre.prefix(2)), kind: .current, named: "contour", in: scene)
        let contours = scene.rootNode.childNodes.filter { $0.name == "contour" }
        XCTAssertEqual(contours.count, 1)
        XCTAssertEqual(named(Name.corner, in: contours[0]).count, 2)
    }

    func testSansPointLeContourEstRetire() {
        let scene = SCNScene()
        GardenOutlineRenderer.render(points: carre, kind: .current, named: "contour", in: scene)
        XCTAssertNil(GardenOutlineRenderer.render(points: [], kind: .current, named: "contour", in: scene))
        XCTAssertTrue(scene.rootNode.childNodes.isEmpty)
    }
}
