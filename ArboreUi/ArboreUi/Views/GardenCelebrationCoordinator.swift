import SwiftUI
import UIKit

/// Décide si l'écran « Ton jardin est prêt ! » s'affiche, et quand.
///
/// La fin du parcours de création ne l'attend pas : à la fermeture de la RA,
/// l'app revient à l'accueil comme elle l'a toujours fait. Pendant ce temps,
/// l'enregistrement est relu sur le serveur (`GardenSaveConfirmation`). S'il
/// est confirmé dans le délai, la célébration vient se poser par-dessus
/// l'écran où se trouve la personne. Dans tous les autres cas, rien ne
/// s'affiche et la vérification s'arrête :
///
///   - le jardin n'est gardé que sur l'appareil ;
///   - le serveur ne répond pas à temps ;
///   - la personne est déjà partie faire autre chose (autre onglet, autre
///     parcours). Ce départ est définitif : revenir ne relance rien.
@MainActor
final class GardenCelebrationCoordinator: ObservableObject {

    static let shared = GardenCelebrationCoordinator()

    struct Celebration: Equatable {
        let gardenId: String
        let plantCount: Int
        let spaceType: GardenSpaceType?
    }

    /// Où en est la personne quand on regarde.
    enum UserContext: Equatable {
        /// Le parcours qui vient de finir est encore en train de se fermer.
        case flowClosing
        /// Elle est sur l'écran de fin de parcours, sans rien d'ouvert.
        case idle
        /// Elle a lancé autre chose.
        case elsewhere
    }

    /// Délai, à compter de la fermeture de la RA, au-delà duquel on renonce.
    static let defaultTimeout: TimeInterval = 10

    @Published private(set) var celebration: Celebration?

    private var verification: Task<Void, Never>?

    /// Lance la vérification en arrière-plan. `context` et `confirm` sont
    /// injectés : la présentation réelle et le réseau en production, des
    /// doubles dans les tests.
    @discardableResult
    func verify(
        _ candidate: Celebration,
        timeout: TimeInterval = GardenCelebrationCoordinator.defaultTimeout,
        pollInterval: TimeInterval = 0.15,
        context: @escaping @MainActor () -> UserContext,
        confirm: @escaping @Sendable () async -> Bool
    ) -> Task<Void, Never> {
        verification?.cancel()
        celebration = nil

        let task = Task { @MainActor [weak self] in
            final class Result { var confirmed: Bool? }
            let result = Result()
            let confirmation = Task { @MainActor in
                let confirmed = await confirm()
                result.confirmed = confirmed
            }
            defer { confirmation.cancel() }

            let clock = ContinuousClock()
            let deadline = clock.now.advanced(by: .seconds(timeout))

            while clock.now < deadline {
                // Abandonnée entre deux relevés (`userStartedSomethingElse`).
                if Task.isCancelled { return }
                let current = context()
                // Partie ailleurs, même un instant : on n'affichera plus rien.
                if current == .elsewhere { return }
                if let confirmed = result.confirmed {
                    guard confirmed else { return }
                    if current == .idle, !Task.isCancelled {
                        self?.celebration = candidate
                        // Le serveur a confirmé : le jalon, une fois par jardin.
                        ArboreFeedback.shared.play(.jardinCree, key: candidate.gardenId)
                        return
                    }
                    // Confirmé, mais le parcours finit de se fermer : on
                    // attend qu'il ait libéré l'écran.
                }
                try? await Task.sleep(for: .seconds(pollInterval))
            }
        }
        verification = task
        return task
    }

    /// La personne vient de lancer autre chose par une navigation que la
    /// sonde de présentation ne voit pas (un nouveau parcours ou la liste des
    /// jardins, poussés depuis l'accueil). La vérification en attente est
    /// abandonnée pour de bon ; une célébration déjà affichée reste en place.
    func userStartedSomethingElse() {
        verification?.cancel()
        verification = nil
    }

    /// Ferme la célébration, ou abandonne une vérification en cours.
    func dismiss() {
        verification?.cancel()
        verification = nil
        celebration = nil
    }
}

/// Lit, dans la hiérarchie de présentation réelle, où en est la personne.
///
/// À sa création, la sonde retient les écrans modaux du parcours qui se
/// ferme. Tant que l'un d'eux est encore présenté, le parcours se ferme. Un
/// écran modal qui n'en fait pas partie, ou un changement d'onglet, signifie
/// que la personne est passée à autre chose.
///
/// Une navigation poussée dans l'onglet n'est pas un écran modal : la sonde
/// ne la voit pas. Les deux que l'accueil déclenche lui-même (nouveau
/// parcours, liste des jardins) sont signalées à part, par
/// `GardenCelebrationCoordinator.userStartedSomethingElse()`.
@MainActor
struct GardenCelebrationPresentationProbe {

    private final class WeakController {
        weak var controller: UIViewController?
        init(_ controller: UIViewController) { self.controller = controller }
    }

    private let closingFlow: [WeakController]
    private let endTab: TabSelection
    private let currentTab: @MainActor () -> TabSelection

    init(endTab: TabSelection, currentTab: @escaping @MainActor () -> TabSelection) {
        self.endTab = endTab
        self.currentTab = currentTab
        self.closingFlow = Self.presentedControllers().map(WeakController.init)
    }

    func context() -> GardenCelebrationCoordinator.UserContext {
        guard currentTab() == endTab else { return .elsewhere }
        let presented = Self.presentedControllers()
        if presented.isEmpty { return .idle }
        let closing = closingFlow.compactMap(\.controller)
        let foreign = presented.contains { controller in
            !closing.contains { $0 === controller }
        }
        return foreign ? .elsewhere : .flowClosing
    }

    /// Les écrans modaux actuellement présentés, du plus bas au plus haut.
    private static func presentedControllers() -> [UIViewController] {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let window = scenes.compactMap(\.keyWindow).first
            ?? scenes.flatMap(\.windows).first { $0.isKeyWindow }
        var chain: [UIViewController] = []
        var current = window?.rootViewController?.presentedViewController
        while let controller = current {
            chain.append(controller)
            current = controller.presentedViewController
        }
        return chain
    }
}
