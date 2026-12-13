import XCTest
import SceneKit
@testable import ArboreUi

// ARSceneLightingTests
//
// La scène RA est éclairée par une lumière principale venue du haut et un peu
// de côté, à la place de la lumière que SceneKit colle à la caméra : c'est ce
// qui fait ressortir le relief d'un pot ou d'un feuillage.

final class ARSceneLightingTests: XCTestCase {

    private typealias Style = ArboreDesign.ARLightingStyle

    private func vue() -> SCNView {
        let vue = SCNView(frame: CGRect(x: 0, y: 0, width: 100, height: 100))
        vue.scene = SCNScene()
        vue.autoenablesDefaultLighting = true  // l'état de départ de la vue RA
        return vue
    }

    private func lumieres(_ vue: SCNView) -> [SCNNode] {
        vue.scene?.rootNode.childNodes.filter { $0.name == ARSceneLighting.keyLightName } ?? []
    }

    func testLeNouvelEclairageRemplaceLaLumiereDeCamera() throws {
        let vue = vue()
        ARSceneLighting.apply(.directional, to: vue)
        XCTAssertFalse(vue.autoenablesDefaultLighting, "la lumière collée à la caméra doit disparaître")
        let lumiere = try XCTUnwrap(lumieres(vue).first?.light)
        XCTAssertEqual(lumieres(vue).count, 1)
        XCTAssertEqual(lumiere.type, .directional)
    }

    func testLesValeursViennentDuStyle() throws {
        let noeud = ARSceneLighting.makeKeyLight()
        let lumiere = try XCTUnwrap(noeud.light)
        XCTAssertEqual(lumiere.intensity, Style.keyIntensity)
        XCTAssertEqual(lumiere.temperature, Style.keyTemperature)
        XCTAssertEqual(noeud.eulerAngles.x, -Style.keyElevationDegrees * .pi / 180, accuracy: 1e-5)
        XCTAssertEqual(noeud.eulerAngles.y, Style.keyAzimuthDegrees * .pi / 180, accuracy: 1e-5)
    }

    func testLaLumiereVientDuHautEtDUnCote() {
        // Elle descend (direction vers le bas) sans être à la verticale, et
        // elle a une composante latérale : c'est ce qui modèle les reliefs.
        let noeud = ARSceneLighting.makeKeyLight()
        let direction = noeud.simdWorldFront
        XCTAssertLessThan(direction.y, -0.5, "la lumière doit venir du haut")
        XCTAssertGreaterThan(abs(direction.x), 0.2, "et un peu de côté")
        XCTAssertGreaterThan(direction.y, -0.999, "pas à la verticale")
    }

    func testPasDOmbresPortees() throws {
        // Une passe de rendu de moins : l'éclairage ne doit pas coûter.
        XCTAssertFalse(try XCTUnwrap(ARSceneLighting.makeKeyLight().light).castsShadow)
    }

    func testAppliquerDeuxFoisNeDoublePasLaLumiere() {
        let vue = vue()
        ARSceneLighting.apply(.directional, to: vue)
        ARSceneLighting.apply(.directional, to: vue)
        ARSceneLighting.apply(.directional, to: vue)
        XCTAssertEqual(lumieres(vue).count, 1)
    }

    func testLAncienEclairageRetireLaLumierePrincipale() {
        let vue = vue()
        ARSceneLighting.apply(.directional, to: vue)
        ARSceneLighting.apply(.cameraHeadlight, to: vue)
        XCTAssertTrue(lumieres(vue).isEmpty)
        XCTAssertTrue(vue.autoenablesDefaultLighting)
        // Et l'on peut revenir : la comparaison se fait en direct.
        ARSceneLighting.apply(.directional, to: vue)
        XCTAssertEqual(lumieres(vue).count, 1)
        XCTAssertFalse(vue.autoenablesDefaultLighting)
    }

    func testSansReglageLEclairageEstLeNouveau() {
        let suite = "ARSceneLightingTests"
        UserDefaults().removePersistentDomain(forName: suite)
        let reglages = UserDefaults(suiteName: suite)!
        XCTAssertEqual(ARSceneLighting.currentMode(defaults: reglages), .directional)
        UserDefaults().removePersistentDomain(forName: suite)
    }

    func testLeControleurAppliqueLEclairageCourant() {
        let vue = vue()
        let controleur = ARSceneLightingController()
        controleur.attach(to: vue)
        let attendu = ARSceneLighting.currentMode() == .directional ? 1 : 0
        XCTAssertEqual(lumieres(vue).count, attendu)
    }
}
