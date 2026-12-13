import CoreGraphics

extension ArboreDesign {

    /// Les valeurs de l'éclairage de la scène RA, et leur seule source.
    ///
    /// Une lumière collée à la caméra n'accroche aucun relief : elle éclaire
    /// chaque surface de face, et une céramique mate en ressort lisse et
    /// blanche. La scène reçoit donc une lumière principale venue du haut et
    /// un peu de côté, comme une fenêtre ou un ciel.
    ///
    /// Sa direction est fixe : c'est elle qui donne le relief. Son intensité et
    /// sa température, elles, suivent ce qu'ARKit estime de la pièce, entre des
    /// bornes : une lumière fixe, trop forte et trop chaude, rendait le
    /// feuillage jaune et brillant comme du plastique.
    enum ARLightingStyle {

        // MARK: Direction (fixe)

        /// Hauteur de la lumière au-dessus de l'horizon, en degrés : assez
        /// haute pour ne pas raser, assez basse pour modeler les volumes.
        static let keyElevationDegrees: Float = 55
        /// Écart sur le côté, en degrés : c'est lui qui fait ressortir les
        /// reliefs d'une surface vue de face.
        static let keyAzimuthDegrees: Float = 35

        // MARK: Intensité (suit la pièce)

        /// L'intensité ambiante qu'ARKit donne pour une pièce normalement
        /// éclairée, en lumens. C'est le point de référence.
        static let neutralAmbientIntensity: CGFloat = 1000
        /// Intensité de la lumière principale dans cette pièce de référence,
        /// et tant qu'ARKit n'a rien estimé. Elle varie ensuite en proportion
        /// de l'ambiance mesurée.
        static let keyBaseIntensity: CGFloat = 420
        /// Plancher : même dans la pénombre, le relief reste lisible.
        static let keyMinIntensity: CGFloat = 120
        /// Plafond : au-delà, les feuilles brillent comme du plastique.
        static let keyMaxIntensity: CGFloat = 560

        // MARK: Température (suit la pièce)

        /// Blanc neutre, en kelvins : la valeur tant qu'ARKit n'a rien estimé.
        static let neutralTemperature: CGFloat = 6500
        /// Plancher : dans une pièce très chaude, la lumière ne jaunit pas
        /// au-delà.
        static let keyMinTemperature: CGFloat = 5200
        /// Plafond : sous un ciel couvert, elle ne bleuit pas au-delà.
        static let keyMaxTemperature: CGFloat = 7000

        // MARK: Ombre au sol

        /// Opacité de l'ombre portée, de 0 (invisible) à 1 (noire). Faible :
        /// une ombre de plante posée dans une vraie pièce se devine, elle ne
        /// découpe pas le sol.
        static let shadowOpacity: CGFloat = 0.32
        /// Flou du bord de l'ombre (rayon d'échantillonnage). Plus il est
        /// grand, plus le bord est doux.
        static let shadowBlur: CGFloat = 7
        /// Nombre d'échantillons du flou. En dessous de 8 le bord se strie ;
        /// au-dessus de 16 le coût monte sans gain visible.
        static let shadowSampleCount: Int = 12
        /// Côté de la carte d'ombre, en pixels. Une seule carte pour toute la
        /// scène : c'est le principal coût de l'ombre.
        static let shadowMapSize: CGFloat = 1024
        /// Distance, en mètres, au-delà de laquelle plus aucune ombre n'est
        /// calculée. Un jardin tient dans ce rayon autour du téléphone.
        static let shadowMaxDistance: CGFloat = 8
        /// Taille du plan qui reçoit l'ombre, en proportion de la place que
        /// l'ombre peut prendre (l'emprise de la plante, plus sa hauteur
        /// projetée par la lumière). Au-dessus de 1 pour que le bord flou ne
        /// soit jamais coupé net par le bord du plan.
        static let shadowPlaneScale: Float = 1.2
        /// Hauteur du plan au-dessus du sol, en mètres : juste assez pour ne
        /// pas scintiller avec lui.
        static let shadowPlaneLift: Float = 0.002

        // MARK: Suivi

        /// Part du chemin faite à chaque image vers la valeur estimée. Petite :
        /// l'estimation d'ARKit tremble, la lumière ne doit pas clignoter.
        static let followSmoothing: CGFloat = 0.08
    }
}
