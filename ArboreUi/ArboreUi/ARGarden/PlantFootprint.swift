import SceneKit
import simd

/// Emprise au sol d'un modèle de plante : là où poser l'anneau de sélection.
///
/// Le centre d'une plante n'est ni l'origine de son modèle, ni le centre de sa
/// boîte englobante : un feuillage qui penche tire la boîte loin du pot, et
/// l'anneau se retrouvait à côté. On regarde donc seulement la tranche basse
/// du modèle, celle qui touche le sol, et on centre sur elle.
struct PlantFootprint: Equatable {
    /// Centre de la base, dans le repère du nœud de référence.
    let center: SIMD3<Float>
    /// Rayon qui entoure la base.
    let radius: Float

    /// Part de la hauteur considérée comme « la base ».
    static let baseSliceRatio: Float = 0.12
    /// Au-delà, on échantillonne : le résultat ne change pas, le coût si.
    static let maxSamplesPerGeometry = 6_000

    /// Calcule l'emprise de `node` et de ses descendants, exprimée dans le
    /// repère de `reference`. `nil` si le modèle n'a aucune géométrie lisible.
    static func measure(_ node: SCNNode, in reference: SCNNode) -> PlantFootprint? {
        var points: [SIMD3<Float>] = []
        node.enumerateHierarchy { child, _ in
            guard let geometry = child.geometry else { return }
            for local in vertices(of: geometry) {
                let p = child.convertPosition(SCNVector3(local.x, local.y, local.z), to: reference)
                points.append(SIMD3<Float>(Float(p.x), Float(p.y), Float(p.z)))
            }
        }
        return measure(points: points)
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
        let limit = low + max(high - low, 0) * baseSliceRatio

        var minimum = SIMD2<Float>(repeating: .greatestFiniteMagnitude)
        var maximum = SIMD2<Float>(repeating: -.greatestFiniteMagnitude)
        for p in points where p.y <= limit {
            let flat = SIMD2<Float>(p.x, p.z)
            minimum = simd_min(minimum, flat)
            maximum = simd_max(maximum, flat)
        }
        guard minimum.x.isFinite, maximum.x.isFinite else { return nil }

        let center = (minimum + maximum) * 0.5
        let extent = maximum - minimum
        return PlantFootprint(
            center: SIMD3<Float>(center.x, low, center.y),
            radius: max(extent.x, extent.y) * 0.5
        )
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
