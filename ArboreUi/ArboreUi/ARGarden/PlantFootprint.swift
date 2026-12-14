import SceneKit
import simd

/// Emprise au sol d'un modèle de plante : là où poser l'anneau de sélection,
/// centré sous le pot et à peine plus large que lui.
///
/// Le centre d'une plante n'est ni l'origine de son modèle, ni le centre de sa
/// boîte englobante : un feuillage qui penche tire la boîte loin du pot. Et la
/// tranche basse d'un modèle n'est pas toujours le pot : les plantes recoupées
/// (« potless ») reçoivent le leur à part, leur propre base étant de la terre
/// et des feuilles basses, plus large et décalée.
///
/// Deux cas, donc :
///  - le pot est un nœud à part : on mesure LUI, en entier ;
///  - le pot fait partie du modèle : on prend le centre de la tranche la plus
///    basse, celle qui touche le sol, et un rayon qui ignore les feuilles
///    retombantes.
struct PlantFootprint: Equatable {
    /// Centre de la base, dans le repère du nœud de référence.
    let center: SIMD3<Float>
    /// Rayon du pot (ou de la base qui en tient lieu).
    let radius: Float

    /// Tranche qui touche le sol : donne le centre.
    static let contactSliceRatio: Float = 0.04
    /// Tranche du pot : donne le rayon.
    static let baseSliceRatio: Float = 0.12
    /// Part des points gardée pour le rayon : les feuilles qui retombent au
    /// niveau du pot sont rares et lointaines, on les écarte.
    static let radiusPercentile: Float = 0.85
    /// L'anneau est à peine plus large que le pot.
    static let ringScale: Float = 1.3
    /// Au-delà, on échantillonne : le résultat ne change pas, le coût si.
    static let maxSamplesPerGeometry = 6_000

    /// Rayon de l'anneau à tracer pour cette emprise.
    var ringRadius: Float { radius * Self.ringScale }

    /// Emprise d'un pot attaché à part : son centre et son plus grand rayon.
    static func measurePot(_ pot: SCNNode, in reference: SCNNode) -> PlantFootprint? {
        let points = collectPoints(of: pot, in: reference)
        guard let first = points.first else { return nil }
        var low = first.y
        var minimum = SIMD2<Float>(repeating: .greatestFiniteMagnitude)
        var maximum = SIMD2<Float>(repeating: -.greatestFiniteMagnitude)
        for p in points {
            low = min(low, p.y)
            minimum = simd_min(minimum, SIMD2<Float>(p.x, p.z))
            maximum = simd_max(maximum, SIMD2<Float>(p.x, p.z))
        }
        let center = (minimum + maximum) * 0.5
        let extent = maximum - minimum
        return PlantFootprint(
            center: SIMD3<Float>(center.x, low, center.y),
            radius: max(extent.x, extent.y) * 0.5
        )
    }

    /// Calcule l'emprise de `node` et de ses descendants, exprimée dans le
    /// repère de `reference`. `nil` si le modèle n'a aucune géométrie lisible.
    static func measure(_ node: SCNNode, in reference: SCNNode) -> PlantFootprint? {
        measure(points: collectPoints(of: node, in: reference))
    }

    static func collectPoints(of node: SCNNode, in reference: SCNNode) -> [SIMD3<Float>] {
        var points: [SIMD3<Float>] = []
        node.enumerateHierarchy { child, _ in
            guard let geometry = child.geometry else { return }
            for local in vertices(of: geometry) {
                let p = child.convertPosition(SCNVector3(local.x, local.y, local.z), to: reference)
                points.append(SIMD3<Float>(Float(p.x), Float(p.y), Float(p.z)))
            }
        }
        return points
    }

    /// Même calcul sur des points déjà exprimés dans le repère voulu (axe Y
    /// vers le haut).
    static func measure(points: [SIMD3<Float>]) -> PlantFootprint? {
        guard let first = points.first else { return nil }
        var low = first.y, high = first.y
        for p in points {
            low = min(low, p.y)
            high = max(high, p.y)
        }
        let height = max(high - low, 0)

        // Centre : la tranche qui touche le sol.
        let contactLimit = low + height * contactSliceRatio
        var minimum = SIMD2<Float>(repeating: .greatestFiniteMagnitude)
        var maximum = SIMD2<Float>(repeating: -.greatestFiniteMagnitude)
        for p in points where p.y <= contactLimit {
            let flat = SIMD2<Float>(p.x, p.z)
            minimum = simd_min(minimum, flat)
            maximum = simd_max(maximum, flat)
        }
        guard minimum.x.isFinite, maximum.x.isFinite else { return nil }
        let center = (minimum + maximum) * 0.5

        // Rayon : la tranche du pot, sans les points les plus lointains.
        let baseLimit = low + height * baseSliceRatio
        var distances = points.filter { $0.y <= baseLimit }
            .map { simd_length(SIMD2<Float>($0.x, $0.z) - center) }
        distances.sort()
        let index = min(distances.count - 1, Int(Float(distances.count) * radiusPercentile))
        let radius = distances.isEmpty ? 0 : distances[max(index, 0)]

        return PlantFootprint(center: SIMD3<Float>(center.x, low, center.y), radius: radius)
    }

    /// Sommets d'une géométrie, dans son repère, échantillonnés si besoin.
    static func vertices(of geometry: SCNGeometry) -> [SIMD3<Float>] {
        guard let source = geometry.sources(for: .vertex).first,
              source.usesFloatComponents,
              source.componentsPerVector >= 3,
              source.bytesPerComponent == MemoryLayout<Float>.size,
              source.vectorCount > 0 else { return [] }

        let stride = source.dataStride
        let offset = source.dataOffset
        let count = source.vectorCount
        let step = max(1, count / maxSamplesPerGeometry)
        var result: [SIMD3<Float>] = []
        result.reserveCapacity(count / step + 1)

        source.data.withUnsafeBytes { raw in
            var index = 0
            while index < count {
                let base = offset + index * stride
                guard base + 3 * MemoryLayout<Float>.size <= raw.count else { break }
                let x = raw.loadUnaligned(fromByteOffset: base, as: Float.self)
                let y = raw.loadUnaligned(fromByteOffset: base + 4, as: Float.self)
                let z = raw.loadUnaligned(fromByteOffset: base + 8, as: Float.self)
                if x.isFinite, y.isFinite, z.isFinite {
                    result.append(SIMD3<Float>(x, y, z))
                }
                index += step
            }
        }
        return result
    }
}
