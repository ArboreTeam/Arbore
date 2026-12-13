import XCTest
@testable import ArboreUi

// GardenAutosaveTests
//
// Le jardin s'enregistre tout seul à chaque modification. Ce qui se teste ici,
// sans RA : le regroupement des enregistrements, ce qui se passe quand le
// réseau lâche, et la création unique d'un jardin qui n'a pas encore
// d'identifiant.

@MainActor
final class GardenAutosaveSchedulerTests: XCTestCase {

    /// Compte les enregistrements et rejoue une suite de résultats, puis reste
    /// sur le dernier.
    private final class Recorder {
        var calls: [Bool] = []
        var results: [GardenSaveResult?]
        var duration: TimeInterval = 0
        init(_ results: [GardenSaveResult?]) { self.results = results }

        func perform(_ force: Bool) async -> GardenSaveResult? {
            calls.append(force)
            if duration > 0 { try? await Task.sleep(for: .seconds(duration)) }
            return results.count > 1 ? results.removeFirst() : results[0]
        }
    }

    private func scheduler(
        _ recorder: Recorder,
        debounce: TimeInterval = 0.05,
        retryDelays: [TimeInterval] = [],
        maxDeferrals: Int = 6
    ) -> GardenAutosaveScheduler {
        GardenAutosaveScheduler(
            configuration: .init(debounce: debounce, retryDelays: retryDelays, maxDeferrals: maxDeferrals),
            perform: { force in await recorder.perform(force) }
        )
    }

    /// Attend la fin de toutes les attentes programmées, y compris celles
    /// qu'un enregistrement relance.
    private func settle(_ scheduler: GardenAutosaveScheduler, rounds: Int = 12) async {
        for _ in 0..<rounds {
            guard let task = scheduler.pending else { return }
            await task.value
            if scheduler.pending == task { return }
        }
    }

    /// Attend qu'une condition devienne vraie, sans parier sur une durée : la
    /// suite tourne dans l'app hôte, dont le fil principal est parfois occupé.
    private func waitUntil(timeout: TimeInterval = 5, _ condition: () -> Bool) async {
        let deadline = Date().addingTimeInterval(timeout)
        while !condition(), Date() < deadline {
            try? await Task.sleep(for: .milliseconds(10))
        }
    }

    // MARK: Regroupement

    func testUneModificationDeclencheUnEnregistrement() async {
        let recorder = Recorder([.synced])
        let scheduler = scheduler(recorder)
        scheduler.noteChange()
        XCTAssertTrue(scheduler.hasUnsavedChanges)
        await settle(scheduler)
        XCTAssertEqual(recorder.calls, [false])
        XCTAssertFalse(scheduler.hasUnsavedChanges)
    }

    func testUneRafaleDeModificationsNeDonneQuUnEnregistrement() async {
        let recorder = Recorder([.synced])
        let scheduler = scheduler(recorder)
        for _ in 0..<8 { scheduler.noteChange() }
        await settle(scheduler)
        XCTAssertEqual(recorder.calls.count, 1)
    }

    func testRienNEstEnregistreSansModification() async {
        let recorder = Recorder([.synced])
        let scheduler = scheduler(recorder)
        await settle(scheduler)
        XCTAssertTrue(recorder.calls.isEmpty)
    }

    func testUneModificationPendantLEnregistrementEnRelanceUn() async {
        let recorder = Recorder([.synced])
        recorder.duration = 0.15
        let scheduler = scheduler(recorder, debounce: 0.02)
        scheduler.noteChange()
        // Laisser le premier enregistrement démarrer, puis modifier à nouveau.
        await waitUntil { recorder.calls.count == 1 }
        scheduler.noteChange()
        await waitUntil { recorder.calls.count == 2 && !scheduler.hasUnsavedChanges }
        XCTAssertEqual(recorder.calls.count, 2, "la seconde modification doit être enregistrée à son tour")
        XCTAssertFalse(scheduler.hasUnsavedChanges)
    }

    // MARK: Scène pas prête

    func testUneScenePasPreteReporteLEnregistrement() async {
        let recorder = Recorder([nil, nil, .synced])
        let scheduler = scheduler(recorder)
        scheduler.noteChange()
        await settle(scheduler)
        XCTAssertEqual(recorder.calls, [false, false, false])
        XCTAssertFalse(scheduler.hasUnsavedChanges)
    }

    func testApresTropDeReportsLEnregistrementEstForce() async {
        let recorder = Recorder([nil, nil, .synced])
        let scheduler = scheduler(recorder, maxDeferrals: 2)
        scheduler.noteChange()
        await settle(scheduler)
        XCTAssertEqual(recorder.calls, [false, false, true])
    }

    // MARK: Échec réseau

    func testUnEchecReseauEstRetenteSansNouvelleModification() async {
        let recorder = Recorder([.localOnly(accountRequired: false), .localOnly(accountRequired: false), .synced])
        let scheduler = scheduler(recorder, retryDelays: [0.02, 0.04])
        scheduler.noteChange()
        await settle(scheduler)
        XCTAssertEqual(recorder.calls.count, 3)
        XCTAssertFalse(scheduler.hasUnsavedChanges)
    }

    func testLAbandonDesNouvellesTentativesEstSignaleUneSeuleFois() async {
        // Toutes les tentatives échouent : la personne est prévenue une fois,
        // pas à chaque nouvelle tentative.
        let recorder = Recorder([.localOnly(accountRequired: false)])
        let scheduler = scheduler(recorder, retryDelays: [0.01, 0.01])
        var abandons = 0
        scheduler.onGaveUp = { abandons += 1 }
        scheduler.noteChange()
        await waitUntil { recorder.calls.count >= 6 }
        scheduler.cancel()
        XCTAssertEqual(abandons, 1)
        XCTAssertGreaterThanOrEqual(recorder.calls.count, 3)
    }

    func testPasDAbandonSignaleQuandUneTentativeReussit() async {
        let recorder = Recorder([.localOnly(accountRequired: false), .synced])
        let scheduler = scheduler(recorder, retryDelays: [0.01, 0.01])
        var abandons = 0
        scheduler.onGaveUp = { abandons += 1 }
        scheduler.noteChange()
        await settle(scheduler)
        XCTAssertEqual(abandons, 0)
    }

    func testUneSessionInviteNEstPasRetentee() async {
        let recorder = Recorder([.localOnly(accountRequired: true)])
        let scheduler = scheduler(recorder, retryDelays: [0.02])
        scheduler.noteChange()
        await settle(scheduler)
        try? await Task.sleep(for: .seconds(0.15))
        XCTAssertEqual(recorder.calls.count, 1)
    }

    func testLeResultatEstAnnonceMemeQuandLEnvoiEchoue() async {
        // La scène est sur l'appareil : le jardin est bien enregistré.
        let recorder = Recorder([.localOnly(accountRequired: true)])
        let scheduler = scheduler(recorder)
        var announced: [GardenSaveResult] = []
        scheduler.onSaved = { announced.append($0) }
        scheduler.noteChange()
        await settle(scheduler)
        XCTAssertEqual(announced, [.localOnly(accountRequired: true)])
    }

    // MARK: Sortie de la vue

    func testFlushEnregistreSansAttendreLeRegroupement() async {
        let recorder = Recorder([.synced])
        let scheduler = scheduler(recorder, debounce: 30)
        scheduler.noteChange()
        let result = await scheduler.flush()
        XCTAssertEqual(result, .synced)
        XCTAssertEqual(recorder.calls, [true])
        XCTAssertFalse(scheduler.hasUnsavedChanges)
    }

    func testFlushEnregistreMemeSansModificationEnAttente() async {
        // « Terminer » doit laisser le jardin enregistré quoi qu'il arrive.
        let recorder = Recorder([.synced])
        let scheduler = scheduler(recorder)
        _ = await scheduler.flush()
        XCTAssertEqual(recorder.calls, [true])
    }

    func testFlushRendLEchecDEnvoi() async {
        let recorder = Recorder([.localOnly(accountRequired: false)])
        let scheduler = scheduler(recorder)
        scheduler.noteChange()
        let result = await scheduler.flush()
        XCTAssertEqual(result, .localOnly(accountRequired: false))
        scheduler.cancel()
    }

    func testCancelAbandonneLEnregistrementEnAttente() async {
        let recorder = Recorder([.synced])
        let scheduler = scheduler(recorder)
        scheduler.noteChange()
        scheduler.cancel()
        try? await Task.sleep(for: .seconds(0.15))
        XCTAssertTrue(recorder.calls.isEmpty)
    }
}

// MARK: - Création unique du jardin

@MainActor
final class GardenRemoteIdentityTests: XCTestCase {

    private struct Offline: Error {}

    /// Un serveur de poche : il compte les jardins créés, et peut perdre la
    /// réponse d'une création après l'avoir enregistrée.
    private final class FakeServer {
        var gardens: [GardenDTO] = []
        var createCalls = 0
        var listCalls = 0
        /// Enregistre le jardin, puis coupe avant de répondre.
        var dropsCreateResponse = false
        /// Coupe avant d'avoir rien enregistré.
        var isOffline = false

        func create(name: String) throws -> String? {
            createCalls += 1
            if isOffline { throw Offline() }
            let id = "srv-\(gardens.count + 1)"
            gardens.append(GardenDTO(
                id: id, uid: "u1", name: name,
                wizard: GardenWizardDTO(style: "", spaceType: "", exposure: nil, maintenance: nil,
                                        safety: [], soil: nil, scanMethod: nil),
                plants: [], thumbnailKey: nil, measurements: nil,
                createdAt: Date(), updatedAt: Date()
            ))
            if dropsCreateResponse { throw Offline() }
            return id
        }

        func list() throws -> [GardenDTO] {
            listCalls += 1
            if isOffline { throw Offline() }
            return gardens
        }
    }

    private func resolve(_ identity: GardenRemoteIdentity, on server: FakeServer,
                         name: String = "Mon jardin") async throws -> GardenRemoteIdentity.Resolution {
        try await identity.resolve(
            name: name,
            create: { try server.create(name: name) },
            list: { try server.list() }
        )
    }

    func testUnJardinDejaCreeNEstJamaisRecree() async throws {
        // Le cas du questionnaire : l'identifiant existe avant le premier
        // enregistrement, qui est donc une mise à jour.
        let server = FakeServer()
        let identity = GardenRemoteIdentity(existingId: "srv-existant")
        for _ in 0..<3 {
            let resolution = try await resolve(identity, on: server)
            XCTAssertEqual(resolution, .init(id: "srv-existant", created: false))
        }
        XCTAssertEqual(server.createCalls, 0)
    }

    func testUnIdentifiantVideCompteCommeAbsent() async throws {
        let server = FakeServer()
        let identity = GardenRemoteIdentity(existingId: "  ")
        let resolution = try await resolve(identity, on: server)
        XCTAssertTrue(resolution.created)
        XCTAssertEqual(server.createCalls, 1)
    }

    func testLePremierEnregistrementCreeLeJardinLesSuivantsLeMettentAJour() async throws {
        let server = FakeServer()
        let identity = GardenRemoteIdentity(existingId: nil)
        let first = try await resolve(identity, on: server)
        XCTAssertEqual(first, .init(id: "srv-1", created: true))
        for _ in 0..<4 {
            let next = try await resolve(identity, on: server)
            XCTAssertEqual(next, .init(id: "srv-1", created: false))
        }
        XCTAssertEqual(server.createCalls, 1)
        XCTAssertEqual(server.gardens.count, 1)
    }

    func testUneCreationDontLaReponseSePerdNeDonnePasDeDoublon() async throws {
        // Coupure réseau au pire moment : le serveur a créé le jardin, mais
        // l'app ne le sait pas. La nouvelle tentative doit retrouver ce
        // jardin, pas en créer un second.
        let server = FakeServer()
        server.dropsCreateResponse = true
        let identity = GardenRemoteIdentity(existingId: nil)

        do {
            _ = try await resolve(identity, on: server)
            XCTFail("la première tentative devait échouer")
        } catch {}
        XCTAssertNil(identity.gardenId)
        XCTAssertEqual(server.gardens.count, 1)

        server.dropsCreateResponse = false
        let retried = try await resolve(identity, on: server)
        XCTAssertEqual(retried, .init(id: "srv-1", created: false), "le jardin existant est adopté")
        XCTAssertEqual(server.createCalls, 1, "aucune seconde création")
        XCTAssertEqual(server.gardens.count, 1, "un seul jardin sur le serveur")
    }

    func testUneCreationJamaisArriveeEstRetentee() async throws {
        // La coupure a eu lieu avant le serveur : il n'y a rien à adopter, la
        // nouvelle tentative crée le jardin, une seule fois.
        let server = FakeServer()
        server.isOffline = true
        let identity = GardenRemoteIdentity(existingId: nil)
        do { _ = try await resolve(identity, on: server); XCTFail() } catch {}
        XCTAssertTrue(server.gardens.isEmpty)

        server.isOffline = false
        let retried = try await resolve(identity, on: server)
        XCTAssertEqual(retried, .init(id: "srv-1", created: true))
        XCTAssertEqual(server.gardens.count, 1)
    }

    func testSansListeLisibleOnNeCreePasALAveugle() async throws {
        let server = FakeServer()
        server.dropsCreateResponse = true
        let identity = GardenRemoteIdentity(existingId: nil)
        do { _ = try await resolve(identity, on: server); XCTFail() } catch {}

        // Toujours hors ligne : la liste échoue, on ne tente pas de création.
        server.dropsCreateResponse = false
        server.isOffline = true
        do { _ = try await resolve(identity, on: server); XCTFail() } catch {}
        XCTAssertEqual(server.createCalls, 1)
    }

    func testUnJardinPlusAncienDuMemeNomNEstPasAdopte() async throws {
        // Un autre jardin porte le même nom depuis longtemps : ce n'est pas
        // celui de la tentative perdue.
        let server = FakeServer()
        _ = try server.create(name: "Mon jardin")
        server.gardens[0].createdAt = Date().addingTimeInterval(-3600)
        server.createCalls = 0

        server.isOffline = true
        let identity = GardenRemoteIdentity(existingId: nil)
        do { _ = try await resolve(identity, on: server); XCTFail() } catch {}

        server.isOffline = false
        let retried = try await resolve(identity, on: server)
        XCTAssertEqual(retried, .init(id: "srv-2", created: true))
    }
}

// MARK: - Renvoi après une panne

final class GardenPendingSyncTests: XCTestCase {

    private struct Offline: Error {}
    private var defaults: UserDefaults!
    private let suite = "GardenPendingSyncTests"

    override func setUp() {
        super.setUp()
        UserDefaults().removePersistentDomain(forName: suite)
        defaults = UserDefaults(suiteName: suite)
    }

    override func tearDown() {
        UserDefaults().removePersistentDomain(forName: suite)
        super.tearDown()
    }

    private func scene(plantCount: Int) -> PersistedARScene {
        PersistedARScene(savedAt: Date(), plants: [], boundaryPoints: [], area: 0, perimeter: 0)
    }

    func testUnJardinMarqueEstRenvoyePuisOublie() async {
        GardenPendingSync.mark("g1", in: defaults)
        var sent: [String] = []
        await GardenPendingSync.retryAll(
            in: defaults,
            loadScene: { _ in self.scene(plantCount: 0) },
            send: { id, _ in sent.append(id) }
        )
        XCTAssertEqual(sent, ["g1"])
        XCTAssertTrue(GardenPendingSync.pending(in: defaults).isEmpty)
    }

    func testUnEnvoiEchoueResteEnAttente() async {
        GardenPendingSync.mark("g1", in: defaults)
        await GardenPendingSync.retryAll(
            in: defaults,
            loadScene: { _ in self.scene(plantCount: 0) },
            send: { _, _ in throw Offline() }
        )
        XCTAssertEqual(GardenPendingSync.pending(in: defaults), ["g1": 1])
    }

    func testOnRenonceApresTropDEchecs() async {
        GardenPendingSync.mark("g1", in: defaults)
        for _ in 0..<GardenPendingSync.maxAttempts {
            await GardenPendingSync.retryAll(
                in: defaults,
                loadScene: { _ in self.scene(plantCount: 0) },
                send: { _, _ in throw Offline() }
            )
        }
        XCTAssertTrue(GardenPendingSync.pending(in: defaults).isEmpty)
    }

    func testSansSceneIlNYARienARenvoyer() async {
        GardenPendingSync.mark("g1", in: defaults)
        var sent = 0
        await GardenPendingSync.retryAll(
            in: defaults,
            loadScene: { _ in nil },
            send: { _, _ in sent += 1 }
        )
        XCTAssertEqual(sent, 0)
        XCTAssertTrue(GardenPendingSync.pending(in: defaults).isEmpty)
    }

    func testMarquerDeuxFoisNeRemetPasLeCompteurAZero() async {
        GardenPendingSync.mark("g1", in: defaults)
        await GardenPendingSync.retryAll(
            in: defaults,
            loadScene: { _ in self.scene(plantCount: 0) },
            send: { _, _ in throw Offline() }
        )
        GardenPendingSync.mark("g1", in: defaults)
        XCTAssertEqual(GardenPendingSync.pending(in: defaults), ["g1": 1])
    }

    func testRienEnAttenteNEnvoieRien() async {
        var sent = 0
        await GardenPendingSync.retryAll(in: defaults, loadScene: { _ in nil }, send: { _, _ in sent += 1 })
        XCTAssertEqual(sent, 0)
    }
}
