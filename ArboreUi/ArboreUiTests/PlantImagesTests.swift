import XCTest
@testable import ArboreUi

/// Les images de plante affichées passent toutes par `PlantImages.swift`, qui
/// construit l'adresse avec `versions.thumbnail`. `imageURLs` porte en base une
/// version figée (`?v=v22`) : un écran qui la lisait montrait l'ancienne
/// vignette (le Cactus en pot noir sur la fiche détaillée).
final class PlantImagesTests: XCTestCase {

    private func plante(_ json: String) throws -> Plant {
        try JSONDecoder().decode(Plant.self, from: Data(json.utf8))
    }

    private let cactus = """
    {"id":"6924d6f7ca5a94b498fe9951","name":"Cactus",
     "imageURLs":["https://api.arbore.app/models/thumbnails/6924d6f7ca5a94b498fe9951.png?v=v22"],
     "versions":{"thumbnail":"dd5e2409"}}
    """

    func testLaVignetteAfficheeEstLaVersionActuelleEtJamaisLaVersionFigee() throws {
        let p = try plante(cactus)
        let url = try XCTUnwrap(p.currentThumbnailURL)
        XCTAssertTrue(url.absoluteString.contains("6924d6f7ca5a94b498fe9951.png"))
        XCTAssertTrue(url.absoluteString.contains("v=dd5e2409"), "adresse : \(url)")
        XCTAssertFalse(url.absoluteString.contains("v=v22"))
    }

    func testLaGalerieRemplaceLaVignetteFigeeEtGardeLesAutresPhotos() throws {
        let p = try plante("""
        {"id":"p1","name":"Rose",
         "imageURLs":["https://api.arbore.app/models/thumbnails/p1.png?v=v22","https://example.test/photo-2.jpg"],
         "versions":{"thumbnail":"abc"}}
        """)
        let adresses = p.displayImageURLs.map(\.absoluteString)
        XCTAssertEqual(adresses.count, 2)
        XCTAssertTrue(adresses[0].contains("p1.png") && adresses[0].contains("v=abc"))
        XCTAssertEqual(adresses[1], "https://example.test/photo-2.jpg")
        XCTAssertFalse(adresses.contains { $0.contains("v=v22") })
    }

    /// Garde-fou : aucun fichier de l'app ne lit `imageURLs` pour afficher,
    /// hors du modèle (`Plant.swift`), du point unique (`PlantImages.swift`)
    /// et du jardin factice.
    func testAucunEcranNeLitImageURLsDirectement() throws {
        let tests = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        let app = tests.deletingLastPathComponent().appendingPathComponent("ArboreUi")
        let permis: Set<String> = ["Plant.swift", "PlantImages.swift"]
        guard let fichiers = FileManager.default.enumerator(at: app, includingPropertiesForKeys: nil) else {
            return XCTFail("sources de l'app introuvables : \(app.path)")
        }
        var fautifs: [String] = []
        var vus = 0
        for case let url as URL in fichiers where url.pathExtension == "swift" {
            vus += 1
            if permis.contains(url.lastPathComponent) || url.path.contains("/MockGarden/") { continue }
            let texte = try String(contentsOf: url, encoding: .utf8)
            for (n, ligne) in texte.components(separatedBy: .newlines).enumerated()
            where ligne.contains("imageURLs") && !ligne.trimmingCharacters(in: .whitespaces).hasPrefix("//") {
                fautifs.append("\(url.lastPathComponent):\(n + 1)")
            }
        }
        XCTAssertGreaterThan(vus, 100, "trop peu de sources lues : le chemin est faux")
        XCTAssertTrue(fautifs.isEmpty,
                      "imageURLs lu directement (passer par currentThumbnailURL ou displayImageURLs) : \(fautifs)")
    }
}
