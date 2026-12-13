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

    func testLaDirectionVientDuStyleEtLaLumierePartDesValeursDeBase() throws {
        let noeud = ARSceneLighting.makeKeyLight()
        let lumiere = try XCTUnwrap(noeud.light)
        XCTAssertEqual(lumiere.intensity, Style.keyBaseIntensity)
        XCTAssertEqual(lumiere.temperature, Style.neutralTemperature)
        XCTAssertEqual(noeud.eulerAngles.x, -Style.keyElevationDegrees * .pi / 180, accuracy: 1e-5)
        XCTAssertEqual(noeud.eulerAngles.y, Style.keyAzimuthDegrees * .pi / 180, accuracy: 1e-5)
    }

    // MARK: La lumière suit la pièce

    func testDansUnePieceDeReferenceLaLumiereALesValeursDeBase() {
        let valeurs = ARSceneLighting.keyValues(
            ambientIntensity: Style.neutralAmbientIntensity, ambientColorTemperature: Style.neutralTemperature)
        XCTAssertEqual(valeurs.intensity, Style.keyBaseIntensity)
        XCTAssertEqual(valeurs.temperature, Style.neutralTemperature)
    }

    func testLIntensiteSuitLAmbianceEnProportion() {
        let sombre = ARSceneLighting.keyValues(ambientIntensity: 600, ambientColorTemperature: nil)
        XCTAssertEqual(sombre.intensity, Style.keyBaseIntensity * 0.6, accuracy: 0.01)
        let claire = ARSceneLighting.keyValues(ambientIntensity: 1200, ambientColorTemperature: nil)
        XCTAssertGreaterThan(claire.intensity, sombre.intensity)
    }

    func testLIntensiteResteEntreSesBornes() {
        XCTAssertEqual(ARSceneLighting.keyValues(ambientIntensity: 0, ambientColorTemperature: nil).intensity,
                       Style.keyMinIntensity)
        XCTAssertEqual(ARSceneLighting.keyValues(ambientIntensity: 50_000, ambientColorTemperature: nil).intensity,
                       Style.keyMaxIntensity)
    }

    func testLePlafondEstPlusBasQueLAncienneLumiereFixe() {
        // 800 lumens et 6000 K fixes rendaient le feuillage jaune et brillant.
        XCTAssertLessThan(Style.keyMaxIntensity, 800)
        XCTAssertLessThan(Style.keyBaseIntensity, Style.keyMaxIntensity)
        XCTAssertGreaterThan(Style.keyBaseIntensity, Style.keyMinIntensity)
    }

    func testLaTemperatureSuitLaPieceEntreSesBornes() {
        func temperature(_ kelvins: CGFloat) -> CGFloat {
            ARSceneLighting.keyValues(ambientIntensity: nil, ambientColorTemperature: kelvins).temperature
        }
        XCTAssertEqual(temperature(6000), 6000)
        XCTAssertEqual(temperature(2700), Style.keyMinTemperature, "une ampoule chaude ne jaunit pas la plante")
        XCTAssertEqual(temperature(12_000), Style.keyMaxTemperature)
    }

    func testSansEstimationOuAvecUneValeurAberranteCeSontLesValeursDeBase() {
        for valeur in [nil, CGFloat.nan, CGFloat.infinity, -5] as [CGFloat?] {
            let valeurs = ARSceneLighting.keyValues(ambientIntensity: valeur, ambientColorTemperature: valeur)
            XCTAssertEqual(valeurs.intensity, Style.keyBaseIntensity)
            XCTAssertEqual(valeurs.temperature, Style.neutralTemperature)
        }
    }

    func testLaLumiereGlisseVersLaValeurEstimeeSansSauter() throws {
        let vue = vue()
        ARSceneLighting.apply(.directional, to: vue)
        let scene = try XCTUnwrap(vue.scene)
        let lumiere = try XCTUnwrap(lumieres(vue).first?.light)
        let cible = ARSceneLighting.keyValues(ambientIntensity: 500, ambientColorTemperature: 5600)

        ARSceneLighting.follow(ambientIntensity: 500, ambientColorTemperature: 5600, in: scene)
        // Un pas : elle a bougé, sans atteindre la cible.
        XCTAssertLessThan(lumiere.intensity, Style.keyBaseIntensity)
        XCTAssertGreaterThan(lumiere.intensity, cible.intensity)

        for _ in 0..<300 {
            ARSceneLighting.follow(ambientIntensity: 500, ambientColorTemperature: 5600, in: scene)
        }
        XCTAssertEqual(lumiere.intensity, cible.intensity, accuracy: 0.5)
        XCTAssertEqual(lumiere.temperature, cible.temperature, accuracy: 0.5)
    }

    func testLaDirectionNeBougePasQuandLaPieceChange() throws {
        let vue = vue()
        ARSceneLighting.apply(.directional, to: vue)
        let noeud = try XCTUnwrap(lumieres(vue).first)
        let avant = noeud.simdWorldFront
        for _ in 0..<50 {
            ARSceneLighting.follow(ambientIntensity: 300, ambientColorTemperature: 4000, in: try XCTUnwrap(vue.scene))
        }
        XCTAssertEqual(noeud.simdWorldFront, avant)
    }

    func testSousLAncienEclairageLeSuiviNeFaitRien() throws {
        let vue = vue()
        ARSceneLighting.apply(.cameraHeadlight, to: vue)
        ARSceneLighting.follow(ambientIntensity: 500, ambientColorTemperature: 5000, in: try XCTUnwrap(vue.scene))
        XCTAssertTrue(lumieres(vue).isEmpty)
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
