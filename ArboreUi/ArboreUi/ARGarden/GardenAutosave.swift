import Foundation

// Enregistrement automatique du jardin.
//
// Le jardin ne dépend plus d'un bouton : chaque modification de la scène (pose,
// déplacement, rotation, suppression, annulation) demande un enregistrement, et
// ce fichier décide QUAND il part. La vue RA, elle, sait seulement COMMENT
// écrire la scène et l'envoyer ; elle le fournit sous forme de fermeture.
//
// Rien ici ne touche à ARKit ni au réseau : tout se teste sans simulateur de RA.

/// Ce qu'un enregistrement a réellement produit.
enum GardenSaveResult: Equatable {
    /// La scène est sur l'appareil et le serveur l'a acceptée.
    case synced
    /// La scène est sur l'appareil, mais le serveur ne l'a pas reçue.
    /// `accountRequired` distingue la session invité, pour laquelle réessayer
    /// ne sert à rien, d'une panne de réseau.
    case localOnly(accountRequired: Bool)
}

/// Regroupe les demandes d'enregistrement et réessaie après un échec d'envoi.
///
/// Trois règles :
///  - une rafale de modifications ne produit qu'un enregistrement, lancé
///    `debounce` secondes après la dernière ;
///  - un seul enregistrement tourne à la fois, et une modification arrivée
///    pendant qu'il tourne en déclenche un autre ensuite ;
///  - un envoi refusé par le réseau est retenté, de plus en plus tard, sans
///    que l'utilisateur ait à refaire quoi que ce soit.
@MainActor
final class GardenAutosaveScheduler {

    struct Configuration {
        /// Silence exigé après la dernière modification avant d'enregistrer.
        var debounce: TimeInterval = 1.5
        /// Attentes successives avant de retenter un envoi échoué. La dernière
        /// valeur sert pour toutes les tentatives suivantes.
        var retryDelays: [TimeInterval] = [5, 15, 30]
        /// Nombre de reports acceptés quand la scène n'est pas prête (un
        /// modèle encore en chargement). Au-delà, on enregistre ce qu'on a :
        /// un modèle qui ne se charge jamais ne doit pas bloquer le jardin.
        var maxDeferrals: Int = 6
    }

    /// Enregistre la scène. Rend `nil` si elle n'est pas prête et que `force`
    /// est faux ; avec `force`, l'enregistrement a toujours lieu.
    typealias Perform = @MainActor (_ force: Bool) async -> GardenSaveResult?

    private let configuration: Configuration
    private let perform: Perform
    /// Appelé après chaque enregistrement abouti, pour l'affichage.
    var onSaved: ((GardenSaveResult) -> Void)?
    /// Appelé UNE fois quand toutes les nouvelles tentatives d'envoi ont
    /// échoué : le jardin reste sur l'appareil, et le dire est l'affaire de
    /// l'appelant. Rappelé seulement après une nouvelle modification.
    var onGaveUp: (() -> Void)?
    private var gaveUp = false

    private var isDirty = false
    private var isRunning = false
    private var deferrals = 0
    private var retryIndex = 0
    /// Vrai une fois la session reconnue comme invitée : le serveur refusera
    /// tous les envois, les retenter ne ferait que du bruit.
    private var remoteBlocked = false

    /// Attente en cours (regroupement ou nouvelle tentative), exposée aux tests
    /// pour qu'ils puissent attendre sa fin sans dormir à l'aveugle.
    private(set) var pending: Task<Void, Never>?
    private var running: Task<GardenSaveResult?, Never>?

    init(configuration: Configuration = Configuration(), perform: @escaping Perform) {
        self.configuration = configuration
        self.perform = perform
    }

    /// Vrai tant qu'une modification n'a pas encore été enregistrée.
    var hasUnsavedChanges: Bool { isDirty || isRunning }

    /// Signale que le jardin vient de changer.
    func noteChange() {
        isDirty = true
        retryIndex = 0
        gaveUp = false
        schedule(after: configuration.debounce)
    }

    /// Enregistre tout de suite, sans attendre le regroupement, et rend le
    /// résultat. Sert à la sortie de la vue : la dernière modification ne doit
    /// pas dépendre d'un délai que l'utilisateur ne voit pas.
    @discardableResult
    func flush() async -> GardenSaveResult {
        pending?.cancel()
        pending = nil
        // Laisser finir l'enregistrement en cours : deux écritures croisées
        // pourraient laisser sur le serveur la plus ancienne des deux.
        _ = await running?.value
        return await run(force: true) ?? .localOnly(accountRequired: false)
    }

    /// Abandonne les attentes en cours. Aucun enregistrement déjà lancé n'est
    /// interrompu.
    func cancel() {
        pending?.cancel()
        pending = nil
    }

    // MARK: - Mécanique

    private func schedule(after delay: TimeInterval) {
        pending?.cancel()
        pending = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(delay))
            guard !Task.isCancelled, let self else { return }
            await self.fire()
        }
    }

    private func fire() async {
        guard !isRunning else {
            // L'enregistrement en cours relancera de lui-même : `isDirty` est
            // resté vrai.
            return
        }
        let force = deferrals >= configuration.maxDeferrals
        _ = await run(force: force)
    }

    private func run(force: Bool) async -> GardenSaveResult? {
        isRunning = true
        isDirty = false
        let task = Task { @MainActor [perform] in await perform(force) }
        running = task
        let result = await task.value
        running = nil
        isRunning = false

        guard let result else {
            // Scène pas prête : rien n'a été écrit, la modification reste due.
            isDirty = true
            deferrals += 1
            schedule(after: configuration.debounce)
            return nil
        }
        deferrals = 0
        onSaved?(result)

        switch result {
        case .synced:
            retryIndex = 0
            remoteBlocked = false
            gaveUp = false
        case .localOnly(let accountRequired):
            if accountRequired { remoteBlocked = true }
        }

        if isDirty {
            // Une modification est arrivée pendant l'enregistrement.
            schedule(after: configuration.debounce)
        } else if case .localOnly = result, !remoteBlocked, !configuration.retryDelays.isEmpty {
            if retryIndex >= configuration.retryDelays.count, !gaveUp {
                gaveUp = true
                onGaveUp?()
            }
            let index = min(retryIndex, configuration.retryDelays.count - 1)
            retryIndex += 1
            isDirty = true
            schedule(after: configuration.retryDelays[index])
        }
        return result
    }
}

/// Jardins dont le dernier envoi au serveur a échoué.
///
/// La scène, elle, est déjà sur l'appareil : le jardin n'est pas perdu. Ce
/// registre sert seulement à renvoyer la liste des plantes au serveur plus
/// tard, quand la vue RA est fermée et qu'il n'y a plus personne pour
/// réessayer.
enum GardenPendingSync {

    private static let key = "arbore.garden.pendingSync"
    /// Au-delà, on renonce : un jardin supprimé ailleurs ou appartenant à un
    /// autre compte serait retenté à chaque ouverture de l'accueil.
    static let maxAttempts = 5

    static func pending(in defaults: UserDefaults = .standard) -> [String: Int] {
        (defaults.dictionary(forKey: key) as? [String: Int]) ?? [:]
    }

    static func mark(_ gardenId: String, in defaults: UserDefaults = .standard) {
        var table = pending(in: defaults)
        if table[gardenId] == nil { table[gardenId] = 0 }
        defaults.set(table, forKey: key)
    }

    static func clear(_ gardenId: String, in defaults: UserDefaults = .standard) {
        var table = pending(in: defaults)
        guard table.removeValue(forKey: gardenId) != nil else { return }
        defaults.set(table, forKey: key)
    }

    /// Les plantes telles que le serveur les attend.
    static func placedPlants(from plants: [PersistedPlant]) -> [PlacedPlantDTO] {
        plants.map { p in
            PlacedPlantDTO(
                plantId: p.plantID,
                x: Double(p.position[0]),
                y: Double(p.position[1]),
                z: Double(p.position[2]),
                note: p.plantName
            )
        }
    }

    /// Renvoie au serveur chaque jardin en attente, à partir de sa scène
    /// enregistrée sur l'appareil.
    ///
    /// - Parameters:
    ///   - loadScene: lit la scène d'un jardin ; `nil` si elle n'existe plus.
    ///   - send: envoie les plantes ; une erreur laisse le jardin en attente.
    static func retryAll(
        in defaults: UserDefaults = .standard,
        loadScene: (String) -> PersistedARScene? = GardenPendingSync.sceneOnDisk,
        send: (String, [PlacedPlantDTO]) async throws -> Void
    ) async {
        for (gardenId, attempts) in pending(in: defaults) {
            guard let scene = loadScene(gardenId) else {
                // Plus de scène : il n'y a plus rien à renvoyer.
                clear(gardenId, in: defaults)
                continue
            }
            do {
                try await send(gardenId, placedPlants(from: scene.plants))
                clear(gardenId, in: defaults)
            } catch {
                var table = pending(in: defaults)
                if attempts + 1 >= maxAttempts {
                    table.removeValue(forKey: gardenId)
                } else {
                    table[gardenId] = attempts + 1
                }
                defaults.set(table, forKey: key)
            }
        }
    }

    static func sceneOnDisk(_ gardenId: String) -> PersistedARScene? {
        // Un jardin enregistré sous un autre compte ne doit pas être renvoyé
        // avec la session courante.
        guard LocalDataOwnership.isVisibleInCurrentSession(gardenId),
              let data = try? Data(contentsOf: GardenLocalStore.sceneURL(for: gardenId)) else {
            return nil
        }
        return try? JSONDecoder().decode(PersistedARScene.self, from: data).normalizedToWorldFrame()
    }
}

/// Identifiant du jardin sur le serveur, et sa création s'il n'existe pas.
///
/// Dans le questionnaire, le jardin est créé au tracé du périmètre : il a déjà
/// son identifiant en arrivant dans la vue RA, et chaque enregistrement est une
/// mise à jour. Cette classe couvre l'autre cas, celui d'un jardin ouvert sans
/// identifiant : le premier enregistrement le crée, et aucun des suivants ne
/// doit le créer une seconde fois.
///
/// Le piège est la coupure réseau pendant la création : le serveur a pu
/// enregistrer le jardin sans que la réponse nous parvienne. Recréer à
/// l'aveugle donnerait deux jardins. Après une création qui a échoué, on relit
/// donc la liste des jardins avant toute nouvelle tentative, et on adopte celui
/// que la tentative précédente a laissé.
@MainActor
final class GardenRemoteIdentity {

    struct Resolution: Equatable {
        let id: String
        /// Vrai si l'appel vient de créer le jardin avec son contenu : aucune
        /// mise à jour n'est alors nécessaire.
        let created: Bool
    }

    enum Failure: Error { case missingIdentifier }

    /// Marge sur l'horloge du serveur, pour reconnaître un jardin créé par une
    /// tentative dont la réponse s'est perdue.
    static let clockSkew: TimeInterval = 120

    private(set) var gardenId: String?
    /// Date de la première tentative de création restée sans réponse.
    private var creationAttemptedAt: Date?

    init(existingId: String?) {
        let trimmed = existingId?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.gardenId = (trimmed?.isEmpty == false) ? trimmed : nil
    }

    func resolve(
        name: String,
        now: Date = Date(),
        create: () async throws -> String?,
        list: () async throws -> [GardenDTO]
    ) async throws -> Resolution {
        if let gardenId { return Resolution(id: gardenId, created: false) }

        if let attemptedAt = creationAttemptedAt {
            // Une création est restée sans réponse : le jardin existe peut-être
            // déjà. Si la liste est illisible, on ne crée pas : mieux vaut
            // réessayer plus tard que risquer un doublon.
            let threshold = attemptedAt.addingTimeInterval(-Self.clockSkew)
            let adopted = try await list()
                .filter { $0.name == name && ($0.createdAt ?? .distantPast) >= threshold }
                .max { ($0.createdAt ?? .distantPast) < ($1.createdAt ?? .distantPast) }
            if let id = adopted?.id {
                gardenId = id
                return Resolution(id: id, created: false)
            }
        } else {
            creationAttemptedAt = now
        }

        guard let id = try await create() else { throw Failure.missingIdentifier }
        gardenId = id
        return Resolution(id: id, created: true)
    }
}
