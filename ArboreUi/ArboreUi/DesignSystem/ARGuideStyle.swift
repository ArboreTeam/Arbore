import SwiftUI
import UIKit

extension ArboreDesign {

    /// Les valeurs visuelles de la RA, et leur seule source.
    ///
    /// Tout ce qui se dessine dans la scène 3D (réticule, tracé du jardin, coins,
    /// ancien tracé, anneau de sélection, repères de l'aperçu) prend ici ses
    /// couleurs et ses dimensions. Aucun écran n'en écrit en dur : c'est ce qui
    /// garantit qu'un tracé a le même rendu à la création d'un jardin et à son
    /// retracé (UI Kit v0.17, « Couleur guide de la RA »). Un contrôle de CI
    /// refuse toute couleur écrite en dur dans le code de la RA hors de ce
    /// fichier (`scripts/check-ar-hardcoded-colors.py`).
    ///
    /// Les couleurs sont fixes, sans variante sombre : elles se posent sur
    /// l'image de la caméra, pas sur un fond de l'app.
    enum ARGuideStyle {

        // MARK: Couleurs

        /// Couleur guide : réticule prêt, tracé et coins. Lisible sur un sol
        /// clair comme sombre grâce à son liseré.
        static let guide = UIColor(hex: "#3D7749")
        /// Liseré autour de tout ce qui porte la couleur guide.
        static let halo = UIColor(hex: "#FFFFFF")
        /// Réticule en recherche ou sur une surface refusée : neutre, l'état
        /// est dit par la consigne.
        static let neutral = UIColor(hex: "#FFFFFF")
        /// Ancien tracé, en pointillés.
        static let formerOutline = UIColor(hex: "#FFFFFF").withAlphaComponent(0.75)
        /// Anneau au pied de la plante sélectionnée, et son bord.
        static let selectionRing = UIColor(hex: "#FFFFFF")
        /// Après une pose, l'anneau de confirmation reste plein ce temps-là,
        /// en secondes, puis s'efface en `placementConfirmationFade`.
        static let placementConfirmationDuration: TimeInterval = 0.8
        static let placementConfirmationFade: TimeInterval = 0.35
        static let selectionRingEdge = UIColor(hex: "#234632").withAlphaComponent(0.55)
        /// Anneau en pointillés au pied d'un fantôme de l'aperçu.
        static let ghostRing = UIColor(hex: "#FFFFFF").withAlphaComponent(0.9)
        /// Terre visible dans un pot.
        static let soil = UIColor(hex: "#36261A")

        /// États d'une plante replacée, en texte foncé sur verre clair.
        static let statusInPlace = UIColor(hex: "#3D7749")
        static let statusToCheck = UIColor(hex: "#8A5A12")
        static let statusOutside = UIColor(hex: "#B4433E")
        /// Fond et texte des étiquettes posées dans la scène.
        static let labelBackground = UIColor(hex: "#FFFFFF").withAlphaComponent(0.92)
        static let labelText = UIColor(hex: "#1B1F1A")

        // MARK: Tracé du jardin

        /// Diamètre du tube du tracé, en mètres.
        static let outlineTubeDiameter: Float = 0.010
        /// Épaisseur du liseré autour du tube et des coins.
        static let haloThickness: Float = 0.003
        /// Diamètre d'un coin.
        static let cornerDiameter: Float = 0.025
        /// Hauteur du tracé au-dessus du sol : assez pour ne pas scintiller.
        static let outlineLift: Float = 0.006
        /// Diamètre du tube de l'ancien tracé, plus fin.
        static let formerTubeDiameter: Float = 0.006
        /// Pointillés de l'ancien tracé : longueur d'un tiret, puis du vide.
        static let dashLength: Float = 0.06
        static let dashGap: Float = 0.045

        // MARK: Réticule et anneaux

        static let reticleRingRadius: CGFloat = 0.08
        static let reticlePipeRadius: CGFloat = 0.005
        /// Opacité des fantômes de l'aperçu du replacement.
        static let ghostOpacity: CGFloat = 0.72
        /// Hauteur à l'écran des étiquettes de la scène, en points.
        static let labelScreenHeight: CGFloat = 24
    }
}
