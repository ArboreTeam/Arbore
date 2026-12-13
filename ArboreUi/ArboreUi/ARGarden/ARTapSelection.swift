import SwiftUI

// Sélection d'une plante posée par un simple toucher.
//
// Jusqu'ici, seule une pression longue sélectionnait une plante : rien ne
// l'annonçait, et un toucher sur une plante en posait une autre par-dessus.
// Le toucher regarde maintenant d'abord s'il tombe sur une plante. La pression
// longue continue de marcher.

/// Ce qu'un toucher fait à la sélection, avant toute pose.
enum ARTapSelectionRoute: Equatable {
    /// Le toucher tombe sur une plante qui n'est pas sélectionnée : la
    /// sélectionner (et lâcher la précédente).
    case select
    /// Le toucher tombe sur la plante déjà sélectionnée : rien à changer.
    case keep
    /// Le toucher tombe à côté alors qu'une plante a été sélectionnée
    /// volontairement : la désélectionner, sans rien poser.
    case deselect
    /// Ni plante touchée ni sélection volontaire : le toucher garde son
    /// comportement habituel (pose, ou choix de la plante).
    case passThrough

    /// - Parameter hasVoluntarySelection: vrai si la sélection en cours vient
    ///   d'un geste de l'utilisateur (toucher sur la plante, pression longue).
    ///   La plante sélectionnée d'office juste après sa pose ne compte pas :
    ///   son anneau n'est qu'un retour visuel, et le toucher suivant sur une
    ///   surface doit poser la plante suivante. Poser plusieurs plantes
    ///   d'affilée reste un toucher par plante.
    static func route(
        tappedPlant: Bool,
        tappedPlantIsSelected: Bool,
        hasVoluntarySelection: Bool
    ) -> ARTapSelectionRoute {
        if tappedPlant { return tappedPlantIsSelected ? .keep : .select }
        return hasVoluntarySelection ? .deselect : .passThrough
    }
}
