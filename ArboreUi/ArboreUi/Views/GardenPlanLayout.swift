import CoreGraphics
import Foundation

/// La géométrie du plan du jardin (UI Kit v0.20, « Mon jardin · Plan, avec
/// plusieurs plantes »), sans rien dessiner : cadrage, projection, cercles
/// adultes, plantes trop serrées, étiquettes qui se gênent, barre d'échelle.
///
/// Rien ici ne dépend de SwiftUI : tout se teste hors appareil.
enum GardenPlanLayout {

    /// Marge entre le contour et le bord du cadre, en points.
    static let fitMargin: CGFloat = 12
    /// Pas du quadrillage, en mètres.
    static let gridStep: Double = 0.5
    /// Diamètre d'une plante dont le catalogue ne donne pas la taille adulte.
    static let unknownDiameter: Double = 0.40
    /// Recouvrement de deux cercles adultes au-delà duquel les plantes sont
    /// « trop serrées », en mètres.
    static let crowdingThreshold: Double = 0.10

    // MARK: Cadrage

    /// Un cadrage : `scale` points par mètre, et le point du monde (x, z) placé
    /// au centre du cadre.
    struct Framing: Equatable {
        var scale: CGFloat
        var center: CGPoint

        /// Projette un point du monde (x, z), en mètres, dans le cadre.
        func project(x: Double, z: Double, in size: CGSize) -> CGPoint {
            CGPoint(x: size.width / 2 + (CGFloat(x) - center.x) * scale,
                    y: size.height / 2 + (CGFloat(z) - center.y) * scale)
        }
    }

    /// Une plante sur le plan : sa position (x, z) en mètres et son diamètre
    /// adulte s'il est connu.
    struct Plant: Equatable {
        let id: String
        let name: String
        let x: Double
        let z: Double
        let adultDiameter: Double?

        var drawnDiameter: Double { adultDiameter ?? GardenPlanLayout.unknownDiameter }
        var isDiameterKnown: Bool { adultDiameter != nil }
    }

    /// Le cadrage qui fait tenir le contour ET les cercles adultes dans le
    /// cadre, avec `fitMargin` tout autour. Sans contour ni plante, `nil`.
    static func fit(boundary: [(x: Double, z: Double)], plants: [Plant], in size: CGSize,
                    margin: CGFloat = fitMargin) -> Framing? {
        var minX = Double.infinity, maxX = -Double.infinity, minZ = Double.infinity, maxZ = -Double.infinity
        func etendre(_ x: Double, _ z: Double, _ r: Double = 0) {
            minX = min(minX, x - r); maxX = max(maxX, x + r)
            minZ = min(minZ, z - r); maxZ = max(maxZ, z + r)
        }
        boundary.forEach { etendre($0.x, $0.z) }
        plants.forEach { etendre($0.x, $0.z, $0.drawnDiameter / 2) }
        guard minX.isFinite, maxX.isFinite, size.width > 2 * margin, size.height > 2 * margin else { return nil }
        // Un jardin d'un seul point n'a pas d'étendue : au moins un mètre.
        let largeur = max(maxX - minX, 1), profondeur = max(maxZ - minZ, 1)
        let echelle = min((size.width - 2 * margin) / CGFloat(largeur),
                          (size.height - 2 * margin) / CGFloat(profondeur))
        return Framing(scale: echelle, center: CGPoint(x: (minX + maxX) / 2, y: (minZ + maxZ) / 2))
    }

    // MARK: Plantes trop serrées

    /// Deux plantes dont les cercles adultes se recouvrent trop.
    struct Crowding: Equatable {
        let first: Plant
        let second: Plant
        /// Recouvrement, en mètres : la distance dont il faut les écarter.
        let overlap: Double

        /// La distance à ajouter, arrondie aux 10 cm du dessus, en centimètres.
        var suggestedSpacingCm: Int {
            // Au centimètre près d'abord : 0,3 m calculé en 0,30000000004
            // remonterait sinon à 40 cm.
            let cm = (overlap * 100).rounded()
            return Int((cm / 10).rounded(.up)) * 10
        }
    }

    /// Les paires dont les cercles adultes se recouvrent de plus de
    /// `crowdingThreshold`, de la plus serrée à la moins serrée. Seules les
    /// plantes dont le diamètre adulte est CONNU comptent : un cercle de
    /// 40 cm par défaut n'autorise pas à dire que deux plantes se toucheront.
    static func crowding(_ plants: [Plant], threshold: Double = crowdingThreshold) -> [Crowding] {
        let connues = plants.filter(\.isDiameterKnown)
        var paires: [Crowding] = []
        for i in connues.indices {
            for j in connues.indices where j > i {
                let a = connues[i], b = connues[j]
                let distance = hypot(a.x - b.x, a.z - b.z)
                let recouvrement = (a.drawnDiameter + b.drawnDiameter) / 2 - distance
                if recouvrement > threshold {
                    paires.append(Crowding(first: a, second: b, overlap: recouvrement))
                }
            }
        }
        return paires.sorted { $0.overlap > $1.overlap }
    }

    // MARK: Étiquettes

    /// Les étiquettes à montrer : une étiquette qui en chevaucherait une autre
    /// déjà retenue est masquée. Les rectangles sont examinés dans l'ordre
    /// donné, donc par priorité : la plante sélectionnée d'abord, puis les plus
    /// grandes.
    static func visibleLabels(_ labels: [(id: String, frame: CGRect)], spacing: CGFloat = 4) -> Set<String> {
        var retenues: [CGRect] = []
        var ids = Set<String>()
        for etiquette in labels {
            let marge = etiquette.frame.insetBy(dx: -spacing / 2, dy: -spacing / 2)
            if retenues.contains(where: { $0.intersects(marge) }) { continue }
            retenues.append(marge)
            ids.insert(etiquette.id)
        }
        return ids
    }

    // MARK: Échelle

    /// La barre d'échelle : la plus grande longueur « ronde » (0,5, 1, 2, 5,
    /// 10 m) qui tient dans `maxWidth` points, au moins la plus petite.
    static func scaleBar(scale: CGFloat, maxWidth: CGFloat = 90) -> (meters: Double, width: CGFloat) {
        let rondes: [Double] = [0.5, 1, 2, 5, 10, 20]
        let choisie = rondes.last(where: { CGFloat($0) * scale <= maxWidth }) ?? rondes[0]
        return (choisie, CGFloat(choisie) * scale)
    }
}
