import SwiftUI
import UIKit

extension View {
    /// Rétablit le retour par balayage depuis le bord gauche (friction F5).
    ///
    /// Masquer le bouton retour natif, ou toute la barre de navigation, coupe
    /// aussi le geste : iOS le désactive avec le bouton. Les écrans qui ont leur
    /// propre bouton retour perdaient ainsi le réflexe iOS le plus courant.
    ///
    /// Le geste n'est rétabli que tant que cet écran est affiché, et rendu à
    /// UIKit dès qu'on le quitte. La vue RA et le questionnaire, qui ne portent
    /// pas ce modificateur, gardent le geste coupé : un balayage y ferait sortir
    /// de tout le parcours au lieu de revenir d'une étape.
    ///
    /// `enabled` à `false` refuse le geste sans rien désinstaller : un écran
    /// qui se verrouille le temps d'un enregistrement le repasse à `true`
    /// ensuite, sans toucher au délégué.
    func swipeBackEnabled(_ enabled: Bool = true) -> some View {
        background(SwipeBackEnabler(enabled: enabled).frame(width: 0, height: 0))
    }
}

private struct SwipeBackEnabler: UIViewControllerRepresentable {
    let enabled: Bool

    func makeUIViewController(context: Context) -> Controller {
        let controller = Controller()
        controller.enabled = enabled
        return controller
    }

    func updateUIViewController(_ uiViewController: Controller, context: Context) {
        uiViewController.enabled = enabled
    }

    final class Controller: UIViewController, UIGestureRecognizerDelegate {
        /// Lu à chaque geste, et non au moment de l'installation : la valeur
        /// change pendant que l'écran est affiché.
        var enabled = true

        private weak var navigation: UINavigationController?
        /// Les gestes de bord repris, avec ce qu'il faudra leur rendre.
        ///
        /// Pluriel, et c'est tout le sujet. `interactivePopGestureRecognizer`
        /// n'en rend qu'UN, alors que la vue conteneur en porte DEUX : celui de
        /// la pile où l'on se trouve, et celui d'une pile englobante qui n'a
        /// rien à dépiler. Le second refusait, et son refus emportait le
        /// premier — le geste ne commençait jamais.
        private var repris: [(geste: UIGestureRecognizer,
                              delegue: UIGestureRecognizerDelegate?,
                              etait: Bool)] = []

        override func viewDidAppear(_ animated: Bool) {
            super.viewDidAppear(animated)
            guard let navigation = navigationController,
                  let gesture = navigation.interactivePopGestureRecognizer,
                  gesture.delegate !== self else { return }
            self.navigation = navigation

            // Tous les gestes de bord de la vue qui porte le nôtre, et pas lui
            // seul : voir `repris`.
            let candidats = (gesture.view?.gestureRecognizers ?? [gesture])
                .filter { String(describing: type(of: $0)).contains("Parallax") }
            repris = (candidats.isEmpty ? [gesture] : candidats).map {
                let avant = ($0, $0.delegate, $0.isEnabled)
                $0.delegate = self
                $0.isEnabled = true
                return avant
            }
        }

        override func viewWillDisappear(_ animated: Bool) {
            super.viewWillDisappear(animated)
            for (geste, delegue, etait) in repris where geste.delegate === self {
                geste.delegate = delegue
                geste.isEnabled = etait
            }
            repris = []
            navigation = nil
        }

        /// Deux refus, et chacun évite de figer la pile de navigation.
        ///
        /// Sur l'écran racine, il n'y a rien à dépiler.
        ///
        /// Pendant une transition, le refus venait du délégué d'UIKit
        /// (`_UINavigationInteractiveTransition`). En prenant sa place on a pris
        /// sa décision sans reprendre ce refus : un balayage amorcé au milieu
        /// d'une animation de `push` ou de `pop` désaccorde la pile, et l'écran
        /// ne répond plus au retour.
        func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
            guard enabled else { return false }
            guard let navigation else { return false }
            guard navigation.transitionCoordinator == nil else { return false }
            return navigation.viewControllers.count > 1
        }
    }
}
