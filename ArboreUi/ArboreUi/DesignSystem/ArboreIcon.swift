import SwiftUI

/// Icône de la direction artistique « DA icônes v2 ».
///
/// Un seul composant pour toutes les icônes illustrées de l'app, et un seul
/// catalogue : `Assets.xcassets/Icons`, en SVG vectoriel (« Preserve Vector
/// Data »), nommé par **patte, concept, idée et variante** — jamais par écran.
/// Un même dessin sert à plusieurs endroits ; le nommer d'après le premier
/// écran qui l'emploie fige un accident.
///
/// La patte reste dans le nom parce qu'elle est discriminante : les semis
/// `seedling__idea-1-soil-sprout` et `seedling__idea-4-nursery-cup` existent
/// chacun en `p2-sticker-bold` et en `p2b-sticker-organic`, et les deux
/// versions sont employées.
///
/// # Règle d'usage
///
/// Une icône sert à **reconnaître**, pas à décorer. Si elle n'aide pas à
/// retrouver une ligne du regard, elle n'a rien à faire là.
///
///   - **Listes de navigation** (Profil, Réglages) : une icône par ligne,
///     comme les Réglages d'iOS.
///   - **Listes de contenu** (catalogue, plantes d'un jardin, problèmes de
///     santé, guide d'entretien) : **aucune icône par ligne**.
///   - **Tuiles de synthèse et tableaux de bord** (les quatre Essentiels, les
///     statistiques du jardin) : une icône par tuile.
///   - **En-têtes de section et de page** : une icône par en-tête.
///
/// Et la règle qui prime sur les autres : **ce qui est cliquable ne ressemble
/// jamais à ce qui informe**. Les tuiles Essentiels de la fiche plante restent
/// plates — ni ombre, ni relief — pour ne pas se confondre avec les lignes du
/// guide d'entretien, qui sont les seules à mener quelque part (friction n°12,
/// #880).
///
/// # Accessibilité
///
/// L'icône est **décorative par défaut** : `accessibilityHidden(true)`. Le
/// libellé voisin porte le sens, et VoiceOver ne doit pas lire deux fois la
/// même chose. Si une icône devait un jour être seule porteuse d'information,
/// c'est son conteneur qui doit porter le libellé, pas elle.
struct ArboreIcon: View {
    /// Nom de l'imageset dans `Assets.xcassets/Icons`.
    let name: String
    /// Taille du carré, en points. Les valeurs employées dans l'app sont
    /// 30, 38, 40, 42, 50 et 64, selon le composant porteur.
    var size: CGFloat

    init(_ name: String, size: CGFloat) {
        self.name = name
        self.size = size
    }

    var body: some View {
        Image(name)
            .resizable()
            // Les SVG sont conservés en vectoriel : l'interpolation de qualité
            // évite le crénelage quand la taille demandée tombe entre deux
            // rendus matriciels.
            .interpolation(.high)
            .scaledToFit()
            .frame(width: size, height: size)
            .accessibilityHidden(true)
            #if DEBUG
            .modifier(MockGardenReperageIcone(nom: name))
            #endif
    }
}

/// Les noms d'icônes employés dans l'app.
///
/// Un point d'entrée unique plutôt que des chaînes semées dans les vues : une
/// faute de frappe y devient une erreur de compilation, et le jour où une
/// icône change de dessin, il n'y a qu'un endroit à corriger.
///
/// Les noms suivent la table `docs/design-system/presets/DA-icones-v2/liste-icones.csv`.
enum ArboreIcons {
    // Pattes, pour la lisibilité des constantes ci-dessous.
    private static let organic = "p2b-sticker-organic"
    private static let bold = "p2-sticker-bold"

    // MARK: Nature et plantes
    static let semisPousse   = "\(bold)__seedling__idea-1-soil-sprout__v4-expressive"
    static let semisGodet    = "\(bold)__seedling__idea-4-nursery-cup__v4-expressive"
    static let semisTroisAges = "\(organic)__seedling__idea-3-three-stage__v4-expressive"
    /// Même dessin que `semisPousse`, mais en patte organique : employé par
    /// le substrat du guide Sol et le type de sol de la page Jardin.
    static let semisPousseOrganique = "\(organic)__seedling__idea-1-soil-sprout__v4-expressive"
    /// Même dessin que `semisGodet` en patte organique : entretien selon le
    /// cycle, et carte de l'offre du Profil.
    static let semisGodetOrganique = "\(organic)__seedling__idea-4-nursery-cup__v4-expressive"
    static let potMonstera   = "\(organic)__potted_plant__idea-2-monstera-pot__v4-expressive"
    static let potSuspendu   = "\(organic)__potted_plant__idea-4-hanging-planter__v4-expressive"
    static let fleurFanee    = "\(organic)__warning__idea-2-wilted-leaf__v4-expressive"

    // MARK: Lumière et climat
    static let soleilBadge   = "\(organic)__sun__idea-3-sunbeam-badge__v4-expressive"
    static let soleilHorizon = "\(organic)__sun__idea-2-horizon-glow__v4-expressive"
    static let soleilFenetre = "\(organic)__sun__idea-4-window-rays__v4-expressive"
    static let thermometre   = "\(organic)__thermometer__idea-3-comfort-dial__v4-expressive"
    /// Les trois expositions du questionnaire, qui se lisent en triade :
    /// un soleil plein, un soleil voilé, un nuage seul.
    static let soleilPlein   = "\(organic)__sun__idea-1-classic-sun__v4-expressive"
    static let soleilVoile   = "\(organic)__partly_sunny__idea-1-sun-cloud__v4-expressive"
    static let nuage         = "\(organic)__cloud__idea-1-soft-cloud__v4-expressive"
    static let sablierSoleil = "\(organic)__hourglass__idea-3-sun-clock__v4-expressive"
    static let boussole      = "\(organic)__compass__idea-1-classic-compass__v4-expressive"
    static let boussoleNord  = "\(organic)__compass__idea-3-north-arrow__v4-expressive"

    // MARK: Eau
    static let arrosoir      = "\(organic)__droplet__idea-2-watering-can__v4-expressive"
    static let rosee         = "\(organic)__droplet__idea-3-dew-leaf__v4-expressive"
    static let gouttesDuo    = "\(organic)__droplet__idea-4-splash-duo__v4-expressive"
    /// Une seule goutte : « arrosage minimal », le niveau d'entretien le plus
    /// bas du questionnaire.
    static let goutteUnique  = "\(organic)__droplet__idea-1-single-drop__v4-expressive"
    static let vagues        = "\(organic)__water_wave__idea-1-clean-waves__v4-expressive"
    static let gouttesVagues = "\(organic)__water_wave__idea-2-drops-and-waves__v4-expressive"
    static let potDeborde    = "\(organic)__water_wave__idea-3-overflowing-pot__v4-expressive"

    // MARK: Sol et outils
    static let billesArgile  = "\(organic)__rock__idea-1-clay-pebbles__v4-expressive"
    static let motteLevee    = "\(organic)__arrows__idea-3-rootball-lift__v4-expressive"
    static let secateur      = "\(organic)__scissors__idea-3-scissors-leaf__v4-expressive"
    static let pulverisateur = "\(organic)__hammer_and_wrench__idea-3-spray-bottle__v4-expressive"
    /// Marteau et clé croisés : le niveau d'entretien exigeant du
    /// questionnaire, « prêt à y consacrer du temps ».
    static let outilsCroises = "\(organic)__hammer_and_wrench__idea-1-crossed-tools__v4-expressive"
    static let reglePlate    = "\(organic)__straight_ruler__idea-3-measured-square__v4-expressive"
    static let regleDeroulee = "\(organic)__triangular_ruler__idea-3-unrolled-tape__v4-expressive"

    // MARK: Santé
    static let trousseSoin   = "\(organic)__stethoscope__idea-2-care-kit__v4-expressive"
    static let alerteOctogone = "\(organic)__warning__idea-3-alert-octagon__v4-expressive"
    static let coccinelle    = "\(organic)__lady_beetle__idea-1-classic-ladybug__v4-expressive"
    static let bouclierCheck = "\(organic)__shield__idea-2-shield-check__v4-expressive"
    static let loupeAlerte   = "\(organic)__magnifying_glass__idea-3-loupe-alert__v4-expressive"
    static let appareilPhoto = "\(organic)__camera__idea-3-viewfinder-leaf__v4-expressive"

    // MARK: Temps et routines
    static let calendrierCoche = "\(organic)__calendar__idea-2-checked-page__v4-expressive"
    static let calendrierMois  = "\(organic)__spiral_calendar__idea-2-month-sheet__v4-expressive"
    static let agendaFeuille   = "\(organic)__spiral_calendar__idea-3-agenda-leaf__v4-expressive"
    static let calendrierSaisons = "\(organic)__tearoff_calendar__idea-3-sun-snow-calendar__v4-expressive"
    static let cloche          = "\(organic)__bell__idea-2-ringing-bell__v4-expressive"
    static let clocheCalendrier = "\(organic)__bell__idea-3-calendar-bell__v4-expressive"

    // MARK: Lieux
    static let salon         = "\(organic)__couch_and_lamp__idea-3-living-room__v4-expressive"
    static let immeuble      = "\(organic)__office_building__idea-3-apartment-block__v4-expressive"
    static let transat       = "\(organic)__umbrella_on_ground__idea-3-lounger-chair__v4-expressive"
    static let maisonJardin  = "\(organic)__house_with_garden__idea-1-cottage-tree__v4-expressive"
    static let balconJardin  = "\(organic)__house_with_garden__idea-2-balcony-garden__v4-expressive"

    // MARK: Sécurité du foyer
    static let patteBouclier = "\(organic)__paw_print__idea-2-paw-shield__v4-expressive"
    static let enfantBouclier = "\(organic)__child__idea-3-child-shield__v4-expressive"
    static let infoFeuille   = "\(organic)__information__idea-3-info-leaf__v4-expressive"

    // MARK: Profil et réglages
    static let carteProfil   = "\(organic)__identification_card__idea-3-profile-booklet__v4-expressive"
    static let cle           = "\(organic)__key__idea-3-keyhole-shield__v4-expressive"
    static let cadenas       = "\(organic)__locked__idea-3-sealed-leaf__v4-expressive"
    static let palette       = "\(organic)__artist_palette__idea-1-paint-palette__v4-expressive"
    static let accessibilite = "\(organic)__person_walking__idea-3-a11y-emblem__v4-expressive"

    // MARK: Divers
    static let bulleChat     = "\(organic)__speech_balloon__idea-2-chat-duo__v4-expressive"
    static let ampoule       = "\(organic)__light_bulb__idea-3-bulb-spark__v4-expressive"
    static let cerveauFeuille = "\(organic)__brain__idea-1-head-leaf__v4-expressive"

    // MARK: Gratification
    /// Cocarde à ruban : l'écran « Ton jardin est prêt ! », à la fin de la
    /// création d'un jardin.
    static let cocarde       = "\(organic)__trophy__idea-4-ribbon-rosette__v4-expressive"
}
