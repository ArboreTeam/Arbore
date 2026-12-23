import Foundation
import simd

/// Le contour qu'un enregistrement du jardin écrit, en local comme sur le
/// serveur, avec sa surface et son périmètre.
///
/// Les plantes sont toujours capturées dans le repère de la session RA en
/// cours. Le contour doit l'être aussi, sinon le plan 2D affiche deux repères
/// incompatibles (issue #997) :
/// - à la création, c'est le contour qui vient d'être mesuré ;
/// - après un replacement manuel, c'est le NOUVEAU contour tracé, dans le
///   repère de la nouvelle session : l'ancien est dans celui de la session
///   d'origine ;
/// - à la réouverture relocalisée par ARKit, l'ancien contour enregistré reste
///   valable, puisque la session a retrouvé l'ancien repère.
enum GardenSaveBoundary {

    enum Source: Equatable {
        case creation
        case replacement
        case existing
        case none
    }

    struct Resolved: Equatable {
        var points: [[Float]]
        var area: Float
        var perimeter: Float
        var source: Source
    }

    /// Vrai quand le contour tracé pendant un replacement manuel est celui du
    /// jardin. Il faut au moins trois points, et le replacement doit être
    /// validé : pendant le tracé et l'aperçu, les plantes ne sont pas encore
    /// déplacées dans ce contour.
    ///
    /// `.scanning` compte aussi : « Ajouter des plantes » après un replacement
    /// ramène la vue au placement ordinaire sans effacer le contour tracé, et
    /// les plantes restent dans le repère de la nouvelle session. Une
    /// réouverture relocalisée par ARKit, elle, n'a jamais de contour tracé.
    static func usesReplacement(phase: RelocationPhase, replacementBoundary: [SIMD3<Float>]) -> Bool {
        guard replacementBoundary.count >= 3 else { return false }
        switch phase {
        case .adjusting, .completed, .scanning: return true
        case .tracingBoundary, .morphingPreview: return false
        }
    }

    /// - Parameters:
    ///   - phase: la phase de relocalisation au moment de l'enregistrement.
    ///   - creationBoundary: le contour mesuré à la création (vide à la réouverture).
    ///   - creationArea, creationPerimeter: ses mesures.
    ///   - replacementBoundary: le contour tracé pendant un replacement manuel.
    ///   - replacementArea: sa surface si elle est déjà calculée (0 sinon).
    ///   - existing: relit l'enregistrement local existant, seulement si besoin.
    static func resolve(
        phase: RelocationPhase,
        creationBoundary: [SIMD3<Float>],
        creationArea: Float,
        creationPerimeter: Float,
        replacementBoundary: [SIMD3<Float>],
        replacementArea: Float,
        existing: () -> PersistedARScene?
    ) -> Resolved {
        if !creationBoundary.isEmpty {
            return Resolved(points: creationBoundary.map { [$0.x, $0.y, $0.z] },
                            area: creationArea, perimeter: creationPerimeter, source: .creation)
        }
        if usesReplacement(phase: phase, replacementBoundary: replacementBoundary) {
            let area = replacementArea > 0 ? replacementArea : areaXZ(replacementBoundary)
            return Resolved(points: replacementBoundary.map { [$0.x, $0.y, $0.z] },
                            area: area, perimeter: perimeterXZ(replacementBoundary), source: .replacement)
        }
        if let scene = existing() {
            return Resolved(points: scene.boundaryPoints ?? [],
                            area: scene.area ?? creationArea,
                            perimeter: scene.perimeter ?? creationPerimeter,
                            source: .existing)
        }
        return Resolved(points: [], area: creationArea, perimeter: creationPerimeter, source: .none)
    }

    /// Surface au sol (plan XZ) d'un polygone fermé, en m².
    static func areaXZ(_ points: [SIMD3<Float>]) -> Float {
        guard points.count > 2 else { return 0 }
        var sum: Float = 0
        for i in points.indices {
            let next = points[(i + 1) % points.count]
            sum += points[i].x * next.z - points[i].z * next.x
        }
        return abs(sum) / 2
    }

    /// Périmètre au sol (plan XZ) d'un polygone fermé, en mètres : la somme
    /// de ses côtés, comme à la mesure d'un nouveau jardin.
    static func perimeterXZ(_ points: [SIMD3<Float>]) -> Float {
        guard points.count > 1 else { return 0 }
        var total: Float = 0
        for i in points.indices {
            let next = points[(i + 1) % points.count]
            total += simd_length(SIMD2<Float>(next.x - points[i].x, next.z - points[i].z))
        }
        // Deux points : un seul segment, pas un aller-retour.
        return points.count == 2 ? total / 2 : total
    }
}
