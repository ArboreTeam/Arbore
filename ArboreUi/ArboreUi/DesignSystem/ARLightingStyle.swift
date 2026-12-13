import CoreGraphics

extension ArboreDesign {

    /// Les valeurs de l'éclairage de la scène RA, et leur seule source.
    ///
    /// Une lumière collée à la caméra n'accroche aucun relief : elle éclaire
    /// chaque surface de face, et une céramique mate en ressort lisse et
    /// blanche. La scène reçoit donc une lumière principale venue du haut et
    /// un peu de côté, comme une fenêtre ou un ciel, par-dessus l'ambiance
    /// qu'ARKit estime dans la pièce.
    enum ARLightingStyle {
        /// Intensité de la lumière principale, en lumens. L'ambiance d'ARKit
        /// vaut environ 1000 dans une pièce bien éclairée : la lumière
        /// principale la complète sans la doubler.
        static let keyIntensity: CGFloat = 800
        /// Température de couleur, en kelvins : un blanc de jour, neutre.
        static let keyTemperature: CGFloat = 6000
        /// Hauteur de la lumière au-dessus de l'horizon, en degrés : assez
        /// haute pour ne pas raser, assez basse pour modeler les volumes.
        static let keyElevationDegrees: Float = 55
        /// Écart sur le côté, en degrés : c'est lui qui fait ressortir les
        /// reliefs d'une surface vue de face.
        static let keyAzimuthDegrees: Float = 35
    }
}
