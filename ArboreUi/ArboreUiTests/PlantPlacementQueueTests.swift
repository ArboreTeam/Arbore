import XCTest
@testable import ArboreUi

// PlantPlacementQueueTests
//
// La file « à placer » (UI Kit v0.19) : les plantes cochées au jardin suggéré
// se posent une à une. Ce qui se teste sans RA : qui est en tête, ce que font
// « Passer » et une vignette touchée, le compteur, la fin de file, et la file
// enregistrée avec le jardin.

final class PlantPlacementQueueTests: XCTestCase {

    private func plante(_ id: String, _ nom: String) throws -> Plant {
        let json: [String: Any] = ["id": id, "name": nom, "type": "Plant", "imageURLs": [], "description": ""]
        return try JSONDecoder().decode(Plant.self, from: JSONSerialization.data(withJSONObject: json))
    }

    private func file(_ noms: [String], pretes: Set<String>? = nil) throws -> PlantPlacementQueue {
        var f = PlantPlacementQueue(plants: try noms.map { try plante($0, $0.capitalized) })
        for nom in pretes ?? Set(noms) { f.markModel(.ready(nil), for: nom) }
        return f
    }

    // MARK: Tête et compteur

    func testLaTeteEstLaPremierePlanteCochee() throws {
        let f = try file(["cactus", "agave", "hibiscus"])
        XCTAssertEqual(f.head?.id, "cactus")
        XCTAssertEqual(f.total, 3)
        XCTAssertEqual(f.headPosition, 1)
    }

    func testUnePlanteEnTelechargementNePeutPasEtreEnTete() throws {
        var f = try file(["cactus", "agave", "hibiscus"], pretes: ["agave"])
        XCTAssertEqual(f.head?.id, "agave", "le cactus se télécharge encore")
        f.markModel(.ready(nil), for: "cactus")
        XCTAssertEqual(f.head?.id, "cactus", "prêt, il reprend sa place")
    }

    func testSansAucunModelePretLaFileNAPasDeTete() throws {
        let f = try file(["cactus", "agave"], pretes: [])
        XCTAssertNil(f.head)
        XCTAssertFalse(f.isActive)
        XCTAssertFalse(f.isEmpty, "les plantes sont toujours là")
    }

    func testUnModeleEnEchecNeBloquePasLaFile() throws {
        var f = try file(["cactus", "agave"], pretes: [])
        f.markModel(.failed, for: "cactus")
        XCTAssertEqual(f.head?.id, "cactus", "posée avec le modèle de secours, comme depuis le sélecteur")
    }

    func testUneMemePlanteCocheeDeuxFoisNeCompteQuUneFois() throws {
        let a = try plante("cactus", "Cactus")
        let f = PlantPlacementQueue(plants: [a, a])
        XCTAssertEqual(f.total, 1)
    }

    // MARK: Pose

    func testChaquePoseFaitAvancerLaFileEtLeCompteur() throws {
        var f = try file(["cactus", "agave", "hibiscus", "lavande"])
        XCTAssertTrue(f.didPlace(plantId: "cactus"))
        XCTAssertTrue(f.didPlace(plantId: "agave"))
        XCTAssertTrue(f.didPlace(plantId: "hibiscus"))
        XCTAssertEqual(f.head?.id, "lavande")
        XCTAssertEqual(f.headPosition, 4, "« À placer · 4/4 »")
        XCTAssertEqual(f.total, 4, "le total ne bouge pas pendant la pose")
    }

    func testUnePlanteDuCatalogueNeTouchePasALaFile() throws {
        var f = try file(["cactus", "agave"])
        XCTAssertFalse(f.didPlace(plantId: "monstera"))
        XCTAssertFalse(f.didPlace(plantId: "agave"), "seule la tête sort de la file")
        XCTAssertEqual(f.pendingPlants.map(\.id), ["cactus", "agave"])
        XCTAssertEqual(f.placedCount, 0)
    }

    func testLaDernierePoseVideLaFile() throws {
        var f = try file(["cactus", "agave"])
        f.didPlace(plantId: "cactus")
        f.didPlace(plantId: "agave")
        XCTAssertTrue(f.isEmpty)
        XCTAssertNil(f.head)
        XCTAssertEqual(f.placedCount, 2, "« Tes 2 plantes sont posées »")
    }

    // MARK: Passer et vignette

    func testPasserRenvoieLaTeteEnFinDeFile() throws {
        var f = try file(["cactus", "agave", "hibiscus"])
        f.skipHead()
        XCTAssertEqual(f.pendingPlants.map(\.id), ["agave", "hibiscus", "cactus"])
        XCTAssertEqual(f.headPosition, 1, "passer ne pose rien : le compteur ne bouge pas")
    }

    func testPasserAvecUneSeulePlanteNeFaitRien() throws {
        var f = try file(["cactus"])
        f.skipHead()
        XCTAssertEqual(f.head?.id, "cactus")
    }

    func testUneVignetteToucheePasseEnTete() throws {
        var f = try file(["cactus", "agave", "hibiscus"])
        XCTAssertTrue(f.promote(plantId: "hibiscus"))
        XCTAssertEqual(f.pendingPlants.map(\.id), ["hibiscus", "cactus", "agave"])
    }

    func testUneVignetteEnTelechargementNePassePasEnTete() throws {
        var f = try file(["cactus", "agave", "hibiscus"], pretes: ["cactus", "agave"])
        XCTAssertFalse(f.promote(plantId: "hibiscus"))
        XCTAssertEqual(f.head?.id, "cactus")
    }

    // MARK: Suspension

    func testUneFileSuspendueNPoseRienMaisGardeSesPlantes() throws {
        var f = try file(["cactus", "agave"])
        f.isSuspended = true
        XCTAssertFalse(f.isActive)
        XCTAssertEqual(f.head?.id, "cactus", "suspendue, pas vidée")
        f.isSuspended = false
        XCTAssertTrue(f.isActive)
    }

    // MARK: Pose en série et sélection volontaire

    func testPoseEnSerieLaFileResteVisibleEtActive() throws {
        // Après une pose, rien n'est sélectionné : la file n'est pas suspendue,
        // le toucher suivant pose la plante suivante.
        var f = try file(["cactus", "agave", "hibiscus"])
        f.didPlace(plantId: "cactus")
        f.isSuspended = PlantPlacementQueue.isSuspended(setAside: false, hasSelection: false, selectionIsVoluntary: false)
        XCTAssertTrue(f.isActive)
        XCTAssertEqual(f.head?.id, "agave")
        f.didPlace(plantId: "agave")
        XCTAssertEqual(f.head?.id, "hibiscus", "un toucher par plante, sans toucher ailleurs entre deux")
    }

    func testUneSelectionVolontaireSuspendLaFileSansLaVider() {
        XCTAssertTrue(PlantPlacementQueue.isSuspended(setAside: false, hasSelection: true, selectionIsVoluntary: true))
    }

    func testRelacherLaPlanteRendLaFile() {
        XCTAssertFalse(PlantPlacementQueue.isSuspended(setAside: false, hasSelection: false, selectionIsVoluntary: false))
    }

    func testUneSelectionQuiNEstPasVolontaireNeSuspendPas() {
        // Une sélection posée par l'app elle-même (aucune aujourd'hui après une
        // pose) ne doit jamais estomper la file.
        XCTAssertFalse(PlantPlacementQueue.isSuspended(setAside: false, hasSelection: true, selectionIsVoluntary: false))
    }

    func testUnePlanteDuCatalogueMetLaFileEnRetrait() {
        XCTAssertTrue(PlantPlacementQueue.isSuspended(setAside: true, hasSelection: false, selectionIsVoluntary: false))
    }

    // MARK: Enregistrée avec le jardin

    func testLaFileEstEnregistreeAvecLeJardinEtRelue() throws {
        var f = try file(["cactus", "agave", "hibiscus"])
        f.didPlace(plantId: "cactus")
        let scene = PersistedARScene(savedAt: Date(), plants: [], pendingPlants: f.pendingPlants)
        let relue = try JSONDecoder().decode(PersistedARScene.self, from: JSONEncoder().encode(scene))
        XCTAssertEqual(relue.pendingPlants?.map(\.id), ["agave", "hibiscus"])
        let reprise = PlantPlacementQueue.restored(pending: relue.pendingPlants ?? [])
        XCTAssertEqual(reprise.total, 2)
        XCTAssertEqual(reprise.pendingPlants.map(\.id), ["agave", "hibiscus"])
    }

    func testUnJardinEnregistreAvantLaFileSeRelitSansFile() throws {
        // Un scene_{id}.json d'avant cette version n'a pas la clé.
        let ancien = #"{"savedAt": 0, "plants": []}"#
        let scene = try JSONDecoder().decode(PersistedARScene.self, from: Data(ancien.utf8))
        XCTAssertNil(scene.pendingPlants)
    }

    func testLaNormalisationDeLaSceneGardeLaFile() throws {
        let scene = PersistedARScene(savedAt: Date(), plants: [], pendingPlants: [try plante("agave", "Agave")])
        XCTAssertEqual(scene.normalizedToWorldFrame().pendingPlants?.map(\.id), ["agave"])
    }
}

// MARK: - La consigne nomme la plante en tête

final class ReticleHintQueueTests: XCTestCase {

    func testLaConsigneNommeLaPlanteEnTeteDeFile() {
        let etat = ReticleHintState.resolve(.init(reticle: .ready, hasChosenPlant: true, queueHeadName: "Hibiscus"))
        XCTAssertEqual(etat, .readyToPlantQueued("Hibiscus"))
        XCTAssertEqual(etat.text, L10n.f("AR_HINT_TAP_TO_PLANT_NAMED", "Hibiscus"))
        XCTAssertTrue(etat.text?.contains("Hibiscus") == true)
    }

    func testSansFileLaConsigneResteCelleDAvant() {
        XCTAssertEqual(ReticleHintState.resolve(.init(reticle: .ready, hasChosenPlant: true)), .readyToPlant)
    }

    func testViserUnePlantePrimeToujoursSurLaFile() {
        let etat = ReticleHintState.resolve(.init(reticle: .ready, hasChosenPlant: true, queueHeadName: "Hibiscus", aimsAtPlant: true))
        XCTAssertEqual(etat, .editPlant)
    }

    func testLesTextesDeLaFileSontTraduits() {
        for cle in ["AR_QUEUE_COUNTER_FORMAT", "AR_QUEUE_ACCESSIBILITY_FORMAT", "AR_QUEUE_SKIP", "AR_HINT_TAP_TO_PLANT_NAMED"] {
            XCTAssertNotEqual(L10n.t(cle), cle, cle)
        }
        // Quelle que soit la langue du simulateur : position, total et nom.
        let annonce = L10n.f("AR_QUEUE_ACCESSIBILITY_FORMAT", 4, 7, "hibiscus")
        XCTAssertTrue(annonce.contains("4") && annonce.contains("7") && annonce.contains("hibiscus"), annonce)
        XCTAssertTrue(L10n.plural("AR_QUEUE_DONE", 7).contains("7"))
        XCTAssertFalse(L10n.plural("AR_QUEUE_DONE", 1).contains("%"))
    }
}
