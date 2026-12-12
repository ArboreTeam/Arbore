import XCTest
@testable import ArboreUi

// GardenSaveConfirmationTests
//
// « Ton jardin est prêt ! » ne doit jamais s'afficher pour un jardin qui n'est
// gardé que sur l'appareil. La vue de placement rend la main de la même façon
// que l'envoi ait réussi ou non : c'est la relecture du serveur, testée ici,
// qui tranche.

final class GardenSaveConfirmationTests: XCTestCase {

    private typealias ServerState = GardenSaveConfirmation.ServerState

    private struct Injoignable: Error {}

    private let avant = Date(timeIntervalSince1970: 1_800_000_000)
    private var apres: Date { avant.addingTimeInterval(30) }

    /// Une scène locale, encodée comme le placement l'écrit sur disque.
    private func scene(plantes ids: [String]) throws -> Data {
        let plants = ids.map { id in
            PersistedPlant(
                plantID: id,
                plantName: "Plante",
                modelURLString: "plante.usdz",
                position: [0, 0, 0],
                rotation: [0, 0, 0],
                scale: [1, 1, 1],
                transform: [1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1]
            )
        }
        let data = try JSONEncoder().encode(PersistedARScene(savedAt: avant, plants: plants))
        XCTAssertEqual(GardenSaveConfirmation.localPlantIDs(sceneData: data), ids)
        return data
    }

    // MARK: Enregistré : célébration

    func testJardinEnregistreEstConfirme() async throws {
        let confirme = await GardenSaveConfirmation.confirm(
            gardenId: "g1",
            sceneData: try scene(plantes: ["monstera", "ficus"]),
            baselineUpdatedAt: avant,
            fetch: { _ in ServerState(plantIDs: ["ficus", "monstera"], updatedAt: self.apres) }
        )
        XCTAssertTrue(confirme)
    }

    func testDeuxFoisLaMemePlanteCompteDeuxFois() {
        XCTAssertTrue(GardenSaveConfirmation.isSaved(
            server: ServerState(plantIDs: ["ficus", "ficus"], updatedAt: apres),
            localPlantIDs: ["ficus", "ficus"],
            baselineUpdatedAt: nil
        ))
        XCTAssertFalse(GardenSaveConfirmation.isSaved(
            server: ServerState(plantIDs: ["ficus"], updatedAt: apres),
            localPlantIDs: ["ficus", "ficus"],
            baselineUpdatedAt: nil
        ))
    }

    func testJardinSansPlanteEstConfirmeSiLeServeurABouge() {
        XCTAssertTrue(GardenSaveConfirmation.isSaved(
            server: ServerState(plantIDs: [], updatedAt: apres),
            localPlantIDs: [],
            baselineUpdatedAt: avant
        ))
    }

    // MARK: Local seulement : pas de célébration

    func testJardinGardeEnLocalSeulementNestPasConfirme() async throws {
        // L'envoi final a échoué : le serveur a toujours le jardin créé au
        // tracé, sans plantes, alors que la scène locale en porte deux.
        let confirme = await GardenSaveConfirmation.confirm(
            gardenId: "g1",
            sceneData: try scene(plantes: ["monstera", "ficus"]),
            baselineUpdatedAt: avant,
            fetch: { _ in ServerState(plantIDs: [], updatedAt: self.avant) }
        )
        XCTAssertFalse(confirme)
    }

    func testServeurInjoignableNestPasConfirme() async throws {
        let confirme = await GardenSaveConfirmation.confirm(
            gardenId: "g1",
            sceneData: try scene(plantes: ["monstera"]),
            baselineUpdatedAt: avant,
            fetch: { _ in throw Injoignable() }
        )
        XCTAssertFalse(confirme)
    }

    func testReponseTropLenteNestPasConfirmee() async throws {
        let confirme = await GardenSaveConfirmation.confirm(
            gardenId: "g1",
            sceneData: try scene(plantes: ["monstera"]),
            baselineUpdatedAt: avant,
            timeout: 0.05,
            fetch: { _ in
                try await Task.sleep(nanoseconds: 2_000_000_000)
                return ServerState(plantIDs: ["monstera"], updatedAt: self.apres)
            }
        )
        XCTAssertFalse(confirme)
    }

    func testSceneLocaleIllisibleNestPasConfirmee() async {
        let confirme = await GardenSaveConfirmation.confirm(
            gardenId: "g1",
            sceneData: nil,
            baselineUpdatedAt: avant,
            fetch: { _ in ServerState(plantIDs: [], updatedAt: self.apres) }
        )
        XCTAssertFalse(confirme)
    }

    func testJardinSansPlanteNestPasConfirmeSansPreuve() {
        // Rien à comparer et la date n'a pas avancé : l'envoi a pu échouer.
        XCTAssertFalse(GardenSaveConfirmation.isSaved(
            server: ServerState(plantIDs: [], updatedAt: avant),
            localPlantIDs: [],
            baselineUpdatedAt: avant
        ))
        // Pas de relevé avant le placement : on ne peut rien affirmer.
        XCTAssertFalse(GardenSaveConfirmation.isSaved(
            server: ServerState(plantIDs: [], updatedAt: apres),
            localPlantIDs: [],
            baselineUpdatedAt: nil
        ))
    }
}
