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
    func swipeBackEnabled() -> some View {
        background(SwipeBackEnabler().frame(width: 0, height: 0))
    }
}

private struct SwipeBackEnabler: UIViewControllerRepresentable {
    func makeUIViewController(context: Context) -> Controller { Controller() }
    func updateUIViewController(_ uiViewController: Controller, context: Context) {}

    final class Controller: UIViewController, UIGestureRecognizerDelegate {
        private weak var navigation: UINavigationController?
        private weak var previousDelegate: UIGestureRecognizerDelegate?
        private var wasEnabled = true

        override func viewDidAppear(_ animated: Bool) {
            super.viewDidAppear(animated)
            guard let navigation = navigationController,
                  let gesture = navigation.interactivePopGestureRecognizer,
                  gesture.delegate !== self else { return }
            self.navigation = navigation
            previousDelegate = gesture.delegate
            wasEnabled = gesture.isEnabled
            gesture.delegate = self
            gesture.isEnabled = true
        }

        override func viewWillDisappear(_ animated: Bool) {
            super.viewWillDisappear(animated)
            guard let gesture = navigation?.interactivePopGestureRecognizer,
                  gesture.delegate === self else { return }
            gesture.delegate = previousDelegate
            gesture.isEnabled = wasEnabled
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
            guard let navigation else { return false }
            guard navigation.transitionCoordinator == nil else { return false }
            return navigation.viewControllers.count > 1
        }
    }
}
