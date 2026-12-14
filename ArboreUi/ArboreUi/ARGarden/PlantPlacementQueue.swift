import Foundation

/// Les plantes cochées au jardin suggéré, en attente d'être posées en RA
/// (UI Kit v0.19, « RA · plantes à placer »).
///
/// Chaque toucher sur une surface pose la plante en tête, puis passe à la
/// suivante. « Passer » renvoie la tête en fin de file ; toucher une vignette
/// la met en tête. Une plante dont le modèle se télécharge encore ne peut pas
/// être en tête : la tête est la première plante PRÊTE de la file.
///
/// Rien ici ne dépend de la RA ni de l'écran : tout se teste hors appareil.
struct PlantPlacementQueue: Equatable {

    /// L'état du modèle 3D d'une plante de la file.
    enum ModelState: Equatable {
        case downloading
        case ready(URL?)
        /// Le téléchargement a échoué : la plante reste dans la file, on la
        /// posera avec le modèle de secours, comme le sélecteur le fait.
        case failed
    }

    struct Entry: Equatable, Identifiable {
        let plant: Plant
        var model: ModelState
        var id: String { plant.id }
        var isReady: Bool {
            if case .downloading = model { return false }
            return true
        }

        static func == (a: Entry, b: Entry) -> Bool { a.plant.id == b.plant.id && a.model == b.model }
    }

    /// Les plantes restant à poser, dans l'ordre.
    private(set) var entries: [Entry]
    /// Nombre total de plantes de la file au départ : sert au compteur « 4/7 ».
    private(set) var total: Int
    /// Nombre de plantes déjà posées depuis la file.
    private(set) var placedCount = 0
    /// Vrai pendant qu'une plante posée est sélectionnée : la file est
    /// suspendue, sans être vidée.
    var isSuspended = false

    /// Quand la file est suspendue (estompée, sans poser) : pendant une
    /// sélection VOLONTAIRE d'une plante posée, ou quand une plante du
    /// catalogue a pris la main. Jamais après une simple pose : la plante
    /// posée n'est pas sélectionnée, le toucher suivant pose la suivante.
    static func isSuspended(setAside: Bool, hasSelection: Bool, selectionIsVoluntary: Bool) -> Bool {
        setAside || (hasSelection && selectionIsVoluntary)
    }

    init(plants: [Plant]) {
        // Une même plante cochée deux fois ne fait qu'une entrée.
        var vues = Set<String>()
        entries = plants.filter { vues.insert($0.id).inserted }.map { Entry(plant: $0, model: .downloading) }
        total = entries.count
    }

    /// Reprend une file enregistrée avec le jardin : les plantes non posées.
    /// Le compteur repart de ces plantes-là.
    static func restored(pending plants: [Plant]) -> PlantPlacementQueue {
        PlantPlacementQueue(plants: plants)
    }

    static let empty = PlantPlacementQueue(plants: [])

    var isEmpty: Bool { entries.isEmpty }

    /// La plante qui sera posée au prochain toucher : la première prête.
    var head: Entry? { entries.first(where: \.isReady) }

    /// Vrai si la file a une tête et n'est pas suspendue : un toucher posera.
    var isActive: Bool { !isSuspended && head != nil }

    /// Rang de la tête dans le compteur, à partir de 1 (« 4/7 »).
    var headPosition: Int { min(placedCount + 1, total) }

    /// Les plantes à poser, dans l'ordre, pour l'enregistrement du jardin.
    var pendingPlants: [Plant] { entries.map(\.plant) }

    // MARK: Modèles

    /// Le modèle d'une plante est prêt (ou son téléchargement a échoué).
    mutating func markModel(_ state: ModelState, for plantId: String) {
        guard let i = entries.firstIndex(where: { $0.id == plantId }) else { return }
        entries[i].model = state
    }

    // MARK: Gestes

    /// La plante en tête vient d'être posée : elle sort de la file.
    /// Rend vrai si c'était bien elle (une plante posée depuis le sélecteur
    /// ne touche pas à la file).
    @discardableResult
    mutating func didPlace(plantId: String) -> Bool {
        guard let tete = head, tete.id == plantId,
              let i = entries.firstIndex(where: { $0.id == plantId }) else { return false }
        entries.remove(at: i)
        placedCount += 1
        return true
    }

    /// « Passer » : la tête part en fin de file.
    mutating func skipHead() {
        guard let tete = head, entries.count > 1,
              let i = entries.firstIndex(where: { $0.id == tete.id }) else { return }
        let entree = entries.remove(at: i)
        entries.append(entree)
    }

    /// Une vignette touchée passe en tête, si son modèle est prêt.
    /// Rend faux si elle ne peut pas être en tête.
    @discardableResult
    mutating func promote(plantId: String) -> Bool {
        guard let i = entries.firstIndex(where: { $0.id == plantId }), entries[i].isReady else { return false }
        let entree = entries.remove(at: i)
        entries.insert(entree, at: 0)
        return true
    }
}
