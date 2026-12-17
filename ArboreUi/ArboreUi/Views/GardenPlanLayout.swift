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
    /// Diamètre d'une plante dont le catalogue ne donne ni la taille adulte
    /// ni sa catégorie de taille.
    static let unknownDiameter: Double = 0.40

    /// Diamètre ESTIMÉ d'après la catégorie de taille du catalogue, quand la
    /// largeur adulte manque : petite 30 cm, moyenne 60 cm, grande 120 cm.
    /// Ces catégories sont tirées de la hauteur adulte (médianes du catalogue
    /// au 14/12 : 40 cm, 150 cm et 300 cm de haut) ; la largeur reste une
    /// estimation, dessinée en pointillés et jamais comparée pour l'alerte.
    static func estimatedDiameter(for size: PlantCatalogSize?) -> Double? {
        switch size {
        case .small: return 0.30
        case .medium: return 0.60
        case .large: return 1.20
        default: return nil
        }
    }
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
        /// Diamètre estimé d'après la catégorie de taille, si la largeur
        /// adulte manque.
        var estimatedDiameter: Double? = nil

        /// Un diamètre NaN, infini, nul ou négatif compte comme absent : il
        /// donnerait un cercle impossible et un cadrage NaN.
        private var validAdult: Double? { GardenPlanLayout.validDiameter(adultDiameter) }
        private var validEstimated: Double? { GardenPlanLayout.validDiameter(estimatedDiameter) }

        var drawnDiameter: Double { validAdult ?? validEstimated ?? GardenPlanLayout.unknownDiameter }
        /// Seul un diamètre CONNU compte pour l'alerte « trop serrées ».
        var isDiameterKnown: Bool { validAdult != nil }
        var isDiameterEstimated: Bool { validAdult == nil && validEstimated != nil }
        /// Une position NaN ou infinie ne peut pas se dessiner.
        var hasFinitePosition: Bool { x.isFinite && z.isFinite }
    }

    // MARK: Valeurs sûres

    /// Le diamètre s'il est fini et strictement positif, sinon `nil`.
    static func validDiameter(_ d: Double?) -> Double? {
        guard let d, d.isFinite, d > 0 else { return nil }
        return d
    }

    /// `Int(v)` plante sur NaN ou l'infini : ici, `fallback` à la place, et
    /// borné aux limites d'`Int` pour les valeurs finies trop grandes.
    static func safeInt(_ v: Double, fallback: Int = 0) -> Int {
        guard v.isFinite else { return fallback }
        if v >= Double(Int.max) { return Int.max }
        if v <= Double(Int.min) { return Int.min }
        return Int(v)
    }

    /// Le point (x, z) d'une position [x, y, z], ou `nil` si elle a moins de
    /// trois coordonnées ou une coordonnée NaN ou infinie.
    static func groundPoint(_ position: [Float]) -> (x: Double, z: Double)? {
        guard position.count >= 3 else { return nil }
        let x = Double(position[0]), z = Double(position[2])
        guard x.isFinite, z.isFinite else { return nil }
        return (x, z)
    }

    /// Le contour au sol : les points [x, y, z] valides, dans l'ordre. Les
    /// points incomplets ou non finis sont écartés.
    static func groundBoundary(_ points: [[Float]]) -> [(x: Double, z: Double)] {
        points.compactMap(groundPoint)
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
        boundary.filter { $0.x.isFinite && $0.z.isFinite }.forEach { etendre($0.x, $0.z) }
        plants.filter(\.hasFinitePosition).forEach { etendre($0.x, $0.z, $0.drawnDiameter / 2) }
        guard minX.isFinite, maxX.isFinite, minZ.isFinite, maxZ.isFinite,
              size.width.isFinite, size.height.isFinite,
              size.width > 2 * margin, size.height > 2 * margin else { return nil }
        // Un jardin d'un seul point n'a pas d'étendue : au moins un mètre.
        let largeur = max(maxX - minX, 1), profondeur = max(maxZ - minZ, 1)
        let echelle = min((size.width - 2 * margin) / CGFloat(largeur),
                          (size.height - 2 * margin) / CGFloat(profondeur))
        guard echelle.isFinite, echelle > 0 else { return nil }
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
            return GardenPlanLayout.safeInt((cm / 10).rounded(.up)) * 10
        }
    }

    /// Les paires dont les cercles adultes se recouvrent de plus de
    /// `crowdingThreshold`, de la plus serrée à la moins serrée. Seules les
    /// plantes dont le diamètre adulte est CONNU comptent : un cercle de
    /// 40 cm par défaut n'autorise pas à dire que deux plantes se toucheront.
    static func crowding(_ plants: [Plant], threshold: Double = crowdingThreshold) -> [Crowding] {
        let connues = plants.filter { $0.isDiameterKnown && $0.hasFinitePosition }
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

    /// Un cercle de plante, à l'écran.
    struct ScreenCircle: Equatable {
        let id: String
        let center: CGPoint
        let radius: CGFloat
    }

    /// Les positions essayées pour une étiquette, dans l'ordre : sous le
    /// cercle, au-dessus, à droite, à gauche.
    static func labelCandidates(center: CGPoint, radius: CGFloat, size: CGSize, gap: CGFloat = 4) -> [CGRect] {
        let w = size.width, h = size.height
        return [
            CGRect(x: center.x - w / 2, y: center.y + radius + gap, width: w, height: h),
            CGRect(x: center.x - w / 2, y: center.y - radius - gap - h, width: w, height: h),
            CGRect(x: center.x + radius + gap, y: center.y - h / 2, width: w, height: h),
            CGRect(x: center.x - radius - gap - w, y: center.y - h / 2, width: w, height: h)
        ]
    }

    /// Place les étiquettes. Chaque étiquette essaie ses positions dans
    /// l'ordre et prend la première qui ne chevauche ni une étiquette déjà
    /// placée, ni le cercle d'une AUTRE plante, et qui reste dans `bounds` ;
    /// sans position libre, elle est masquée (absente du résultat). Les
    /// étiquettes sont examinées dans l'ordre donné, donc par priorité : la
    /// plante touchée d'abord, puis les plus grandes. Celle de `alwaysVisible`
    /// est toujours placée, à sa première position libre, sinon à la première.
    static func placeLabels(_ labels: [(id: String, candidates: [CGRect])],
                            circles: [ScreenCircle] = [],
                            bounds: CGRect? = nil,
                            alwaysVisible: String? = nil,
                            spacing: CGFloat = 4) -> [String: CGRect] {
        var retenues: [CGRect] = []
        var places: [String: CGRect] = [:]
        for etiquette in labels {
            func libre(_ cadre: CGRect) -> Bool {
                let marge = cadre.insetBy(dx: -spacing / 2, dy: -spacing / 2)
                if let bounds, !bounds.contains(cadre) { return false }
                if retenues.contains(where: { $0.intersects(marge) }) { return false }
                return !circles.contains { $0.id != etiquette.id && intersects(marge, $0) }
            }
            var choisi = etiquette.candidates.first(where: libre)
            if choisi == nil, etiquette.id == alwaysVisible { choisi = etiquette.candidates.first }
            guard let cadre = choisi else { continue }
            retenues.append(cadre.insetBy(dx: -spacing / 2, dy: -spacing / 2))
            places[etiquette.id] = cadre
        }
        return places
    }

    /// Les étiquettes visibles quand chacune n'a qu'une position possible.
    static func visibleLabels(_ labels: [(id: String, frame: CGRect)],
                              circles: [ScreenCircle] = [],
                              alwaysVisible: String? = nil,
                              spacing: CGFloat = 4) -> Set<String> {
        Set(placeLabels(labels.map { ($0.id, [$0.frame]) }, circles: circles,
                        alwaysVisible: alwaysVisible, spacing: spacing).keys)
    }

    /// Vrai si le rectangle touche l'intérieur du cercle.
    static func intersects(_ rect: CGRect, _ circle: ScreenCircle) -> Bool {
        let x = min(max(circle.center.x, rect.minX), rect.maxX)
        let y = min(max(circle.center.y, rect.minY), rect.maxY)
        return hypot(x - circle.center.x, y - circle.center.y) < circle.radius
    }

    // MARK: Cadrage modifié

    /// Vrai quand l'utilisateur a pincé ou déplacé le plan : c'est seulement
    /// alors que « Recentrer » a un effet, donc qu'il s'affiche.
    static func isAdjusted(zoom: CGFloat, pan: CGSize) -> Bool {
        abs(zoom - 1) > 0.001 || abs(pan.width) > 0.5 || abs(pan.height) > 0.5
    }

    // MARK: Échelle

    /// La barre d'échelle : la plus grande longueur « ronde » (de 5 cm à
    /// 50 m) qui tient dans `maxWidth` points. Les longueurs sous 50 cm
    /// servent au zoom : sans elles, 50 cm dépassaient l'écran et la barre
    /// élargissait tout le calque du plan.
    static func scaleBar(scale: CGFloat, maxWidth: CGFloat = 90) -> (meters: Double, width: CGFloat) {
        let rondes: [Double] = [0.05, 0.1, 0.2, 0.5, 1, 2, 5, 10, 20, 50]
        guard scale.isFinite, scale > 0 else { return (rondes[0], 0) }
        let choisie = rondes.last(where: { CGFloat($0) * scale <= maxWidth }) ?? rondes[0]
        return (choisie, CGFloat(choisie) * scale)
    }
}
