import Foundation

/// Le jardin est-il réellement enregistré côté serveur ?
///
/// La vue de placement appelle son `onValidated` dans deux cas : l'envoi final
/// a réussi, ou il a échoué et la scène n'est gardée que sur l'appareil. Vu de
/// l'appelant, les deux se ressemblent. Avant d'annoncer « Ton jardin est
/// prêt ! », on relit donc le jardin sur le serveur, qui est la source de
/// vérité, et on le compare à la scène que le placement vient d'écrire sur
/// disque.
///
/// La règle penche du côté du silence : au moindre doute (serveur injoignable,
/// scène illisible, réponse trop lente), ce n'est pas confirmé et rien ne
/// s'affiche. La fin du parcours, elle, n'attend jamais cette relecture :
/// voir `GardenCelebrationCoordinator`.
enum GardenSaveConfirmation {

    /// Coupe-circuit de l'écran de célébration. À `false`, aucune relecture
    /// n'est lancée et l'écran n'apparaît jamais.
    static let isCelebrationEnabled = true

    /// Délai au-delà duquel on renonce à confirmer.
    static let defaultTimeout: TimeInterval = 10

    /// Ce qu'on lit du jardin sur le serveur.
    struct ServerState: Equatable {
        let plantIDs: [String]
        let updatedAt: Date?
    }

    /// Décision pure.
    ///
    /// - `server` : l'état lu sur le serveur, `nil` s'il n'a pas pu être lu.
    /// - `localPlantIDs` : les plantes de la scène locale, `nil` si elle est
    ///   absente ou illisible.
    /// - `baselineUpdatedAt` : la date de modification du jardin sur le
    ///   serveur, relevée avant le placement.
    ///
    /// Le parcours crée le jardin sans plantes puis les envoie à la fin du
    /// placement. Retrouver sur le serveur les plantes de la scène prouve donc
    /// que l'envoi est passé. Sans aucune plante posée, cette preuve manque :
    /// il faut alors que la date de modification ait avancé depuis le relevé.
    static func isSaved(
        server: ServerState?,
        localPlantIDs: [String]?,
        baselineUpdatedAt: Date?
    ) -> Bool {
        guard let server, let localPlantIDs else { return false }
        guard server.plantIDs.sorted() == localPlantIDs.sorted() else { return false }
        if !localPlantIDs.isEmpty { return true }
        guard let baselineUpdatedAt, let updatedAt = server.updatedAt else { return false }
        return updatedAt > baselineUpdatedAt
    }

    /// Les identifiants des plantes de la scène enregistrée sur disque.
    static func localPlantIDs(sceneData: Data?) -> [String]? {
        guard let sceneData,
              let scene = try? JSONDecoder().decode(PersistedARScene.self, from: sceneData)
        else { return nil }
        return scene.plants.map(\.plantID)
    }

    /// Relit le jardin sur le serveur et rend la décision. `fetch` est
    /// injectable pour les tests ; une erreur ou un dépassement du délai
    /// valent « non confirmé ».
    static func confirm(
        gardenId: String,
        sceneData: Data?,
        baselineUpdatedAt: Date?,
        timeout: TimeInterval = defaultTimeout,
        fetch: @escaping @Sendable (String) async throws -> ServerState
    ) async -> Bool {
        guard let localIDs = localPlantIDs(sceneData: sceneData) else { return false }

        let server: ServerState? = await withTaskGroup(of: ServerState?.self) { group in
            group.addTask { try? await fetch(gardenId) }
            group.addTask {
                try? await Task.sleep(nanoseconds: UInt64(max(timeout, 0) * 1_000_000_000))
                return nil
            }
            let first = await group.next() ?? nil
            group.cancelAll()
            return first
        }

        return isSaved(server: server, localPlantIDs: localIDs, baselineUpdatedAt: baselineUpdatedAt)
    }

    /// Lecture réelle, par `GardenAPI`.
    static func fetchFromAPI(gardenId: String) async throws -> ServerState {
        let garden = try await GardenAPI.shared.getGarden(id: gardenId)
        return ServerState(plantIDs: garden.plants.map(\.plantId), updatedAt: garden.updatedAt)
    }
}
