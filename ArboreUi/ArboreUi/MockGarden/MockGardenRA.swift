#if DEBUG
import Foundation

// Vue RA du jardin factice : `-mockGarden -mockScreen ra-consigne-<cas>`.
//
// Au simulateur il n'y a ni caméra ni surface : la vue RA s'ouvre sur un fond
// vide, et ce fichier lui dit dans quelle situation se croire. Il sert à
// vérifier la consigne sous le réticule, en particulier qu'il n'y en a jamais
// qu'une à l'écran (`ConsigneReticuleUITests`).
extension MockGarden {

    /// Une situation de la vue RA, vue par la consigne sous le réticule.
    enum ScenarioRA: String, CaseIterable {
        case recherche = "recherche"
        case surfaceImpossible = "impossible"
        case surfacePreteSansPlante = "surface-prete"
        case surfacePreteAvecPlante = "pret-a-planter"
        case planteVisee = "plante-visee"
        /// Viser une plante alors qu'aucune n'est choisie : le cas où deux
        /// capsules se superposaient.
        case planteViseeSansPlanteChoisie = "plante-visee-sans-choix"
        case planteSelectionnee = "plante-selectionnee"
        case trace = "trace"

        var ecran: String { MockGarden.prefixeConsigneRA + rawValue }
    }

    static let prefixeConsigneRA = "ra-consigne-"

    /// Le scénario demandé au lancement, s'il y en a un.
    static var scenarioRA: ScenarioRA? {
        guard let ecran = ecranDemande, ecran.hasPrefix(prefixeConsigneRA) else { return nil }
        return ScenarioRA(rawValue: String(ecran.dropFirst(prefixeConsigneRA.count)))
    }
}
#endif
