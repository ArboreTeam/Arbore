import Foundation

// Ce qu'un toucher déclenche dans la vue RA.
//
// L'app demandait de choisir la plante d'abord et la surface ensuite ; les
// utilisateurs font l'inverse, ils désignent l'endroit puis se demandent quoi y
// mettre. Toucher l'écran sans plante sélectionnée ouvre donc le sélecteur, et
// la plante choisie est posée là où le cercle de visée se trouvait au moment
// du toucher.
//
// La décision est isolée ici pour se tester sans RA.

enum SurfaceTapRoute: Equatable {
    /// Aucune surface sous le cercle de visée : rien de nouveau, le message
    /// habituel s'affiche.
    case noSurface
    /// Une plante déjà posée est en cours de manipulation : le toucher la
    /// relâche, comme avant.
    case releaseSelection
    /// Surface détectée, aucune plante choisie : ouvrir le sélecteur.
    case openPicker
    /// Surface détectée et plante choisie : poser, comme avant.
    case place
}

enum SurfaceTapRouting {
    static func route(
        hasSurfaceUnderReticle: Bool,
        hasSelectedPlant: Bool,
        isEditingPlacedPlant: Bool
    ) -> SurfaceTapRoute {
        guard hasSurfaceUnderReticle else { return .noSurface }
        if hasSelectedPlant { return .place }
        return isEditingPlacedPlant ? .releaseSelection : .openPicker
    }
}

/// La surface visée au moment du toucher, gardée le temps que l'utilisateur
/// choisisse sa plante.
///
/// Elle ne sert qu'une fois : la plante choisie y est posée, puis l'app
/// retrouve son fonctionnement habituel, où chaque toucher pose sous le cercle.
struct TouchedSurfaceMemory<Surface> {
    private var surface: Surface?

    init() {}

    var isArmed: Bool { surface != nil }

    /// Retient la surface touchée. Un nouveau toucher remplace le précédent.
    mutating func arm(_ surface: Surface) {
        self.surface = surface
    }

    /// Rend la surface retenue et l'oublie.
    mutating func consume() -> Surface? {
        defer { surface = nil }
        return surface
    }

    /// Le sélecteur a été fermé sans choix : il n'y a plus rien à poser.
    mutating func cancel() {
        surface = nil
    }
}
