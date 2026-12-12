import XCTest
@testable import ArboreUi

// GardenCelebrationSummaryTests
//
// La ligne « 2 plantes posées sur ta terrasse. » de l'écran de célébration.
// Elle croise un nombre et un type d'espace dans quatre langues : c'est
// exactement le genre de phrase qui est juste en français et fausse ailleurs,
// sans que personne le voie tant que l'app est testée en français.

final class GardenCelebrationSummaryTests: XCTestCase {

    private let langues = ["fr", "en", "es", "de"]

    private let espaces: [GardenSpaceType?] = [.interior, .balcony, .terrace, .garden, nil]

    // MARK: Choix de la clé

    func testUnePlanteDonneLeSingulier() {
        XCTAssertEqual(
            GardenCelebrationSummary.key(plantCount: 1, spaceType: .terrace),
            "CELEBRATION_SUMMARY_TERRACE_SINGULAR"
        )
    }

    func testPlusieursPlantesDonnentLePluriel() {
        XCTAssertEqual(
            GardenCelebrationSummary.key(plantCount: 2, spaceType: .balcony),
            "CELEBRATION_SUMMARY_BALCONY_PLURAL"
        )
        XCTAssertEqual(
            GardenCelebrationSummary.key(plantCount: 12, spaceType: .interior),
            "CELEBRATION_SUMMARY_INTERIOR_PLURAL"
        )
        XCTAssertEqual(
            GardenCelebrationSummary.key(plantCount: 7, spaceType: .garden),
            "CELEBRATION_SUMMARY_GARDEN_PLURAL"
        )
    }

    /// Zéro n'est ni un singulier ni un pluriel : le français et les trois
    /// autres langues ne l'accordent pas de la même façon. Il a sa phrase.
    func testZeroPlanteALaPhraseSansNombre() {
        for espace in espaces {
            XCTAssertEqual(
                GardenCelebrationSummary.key(plantCount: 0, spaceType: espace),
                "CELEBRATION_SUMMARY_EMPTY"
            )
        }
        XCTAssertEqual(
            GardenCelebrationSummary.key(plantCount: -3, spaceType: .garden),
            "CELEBRATION_SUMMARY_EMPTY"
        )
    }

    func testTypeDEspaceInconnuDonneLaPhraseSansLieu() {
        XCTAssertEqual(
            GardenCelebrationSummary.key(plantCount: 3, spaceType: nil),
            "CELEBRATION_SUMMARY_GENERIC_PLURAL"
        )
    }

    // MARK: Mise en forme

    func testLeNombreEstInsereDansLaPhrase() {
        let texte = GardenCelebrationSummary.text(
            plantCount: 2,
            spaceType: .terrace,
            localize: { cle in
                XCTAssertEqual(cle, "CELEBRATION_SUMMARY_TERRACE_PLURAL")
                return "%d plantes posées sur ta terrasse."
            }
        )
        XCTAssertEqual(texte, "2 plantes posées sur ta terrasse.")
    }

    // MARK: Les quatre langues

    /// Chaque phrase existe dans chaque langue, porte le nombre quand elle
    /// doit le porter, et ne contient pas de tiret long.
    func testToutesLesPhrasesExistentDansLesQuatreLangues() throws {
        var cles = ["CELEBRATION_TITLE", "CELEBRATION_VIEW_GARDEN", "CELEBRATION_SUMMARY_EMPTY"]
        for espace in espaces {
            cles.append(GardenCelebrationSummary.key(plantCount: 1, spaceType: espace))
            cles.append(GardenCelebrationSummary.key(plantCount: 2, spaceType: espace))
        }

        for langue in langues {
            let bundle = try bundle(pour: langue)
            for cle in cles {
                let valeur = bundle.localizedString(forKey: cle, value: "\u{1}", table: nil)
                XCTAssertNotEqual(valeur, "\u{1}", "\(cle) absente en \(langue)")
                XCTAssertFalse(valeur.contains("\u{2014}"), "\(cle) contient un tiret long en \(langue)")

                let attendNombre = cle.hasSuffix("_SINGULAR") || cle.hasSuffix("_PLURAL")
                XCTAssertEqual(
                    valeur.contains("%d"), attendNombre,
                    "\(cle) en \(langue) : présence du nombre inattendue"
                )
            }
        }
    }

    /// Le singulier et le pluriel sont deux phrases différentes dans chaque
    /// langue : une copie de l'une dans l'autre passerait sinon inaperçue.
    func testSingulierEtPlurielDifferentDansChaqueLangue() throws {
        for langue in langues {
            let bundle = try bundle(pour: langue)
            for espace in espaces {
                let singulier = GardenCelebrationSummary.text(
                    plantCount: 1, spaceType: espace,
                    localize: { bundle.localizedString(forKey: $0, value: nil, table: nil) }
                )
                let pluriel = GardenCelebrationSummary.text(
                    plantCount: 1, spaceType: espace,
                    localize: { cle in
                        bundle.localizedString(
                            forKey: cle.replacingOccurrences(of: "_SINGULAR", with: "_PLURAL"),
                            value: nil, table: nil
                        )
                    }
                )
                XCTAssertTrue(singulier.hasPrefix("1 "), "\(langue) : « \(singulier) »")
                XCTAssertNotEqual(singulier, pluriel, "\(langue) : singulier et pluriel identiques")
            }
        }
    }

    // MARK: Nombre de plantes posées

    func testLeNombreVientDeLaSceneEnregistree() throws {
        let scene = PersistedARScene(savedAt: Date(), plants: [])
        let data = try JSONEncoder().encode(scene)
        XCTAssertEqual(GardenCelebrationSummary.placedPlantCount(sceneData: data, fallback: 5), 0)
    }

    func testSceneAbsenteOuIllisibleRetombeSurLaSelection() {
        XCTAssertEqual(GardenCelebrationSummary.placedPlantCount(sceneData: nil, fallback: 5), 5)
        XCTAssertEqual(
            GardenCelebrationSummary.placedPlantCount(sceneData: Data("pas du json".utf8), fallback: 3),
            3
        )
    }

    // MARK: Outils

    private func bundle(pour langue: String) throws -> Bundle {
        let chemin = try XCTUnwrap(
            Bundle(for: Self.self).path(forResource: langue, ofType: "lproj")
                ?? Bundle.main.path(forResource: langue, ofType: "lproj"),
            "dossier \(langue).lproj introuvable"
        )
        return try XCTUnwrap(Bundle(path: chemin))
    }
}
