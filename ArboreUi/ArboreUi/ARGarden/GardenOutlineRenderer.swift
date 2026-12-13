import SceneKit
import simd

/// Dessine le contour d'un jardin dans la scène : le seul composant qui le fait.
///
/// Il reçoit des points et dit de quel tracé il s'agit ; il rend les nœuds à
/// poser dans la scène. Il ne connaît aucun écran, ne garde aucun état et n'a
/// aucune valeur à lui : couleurs et dimensions viennent d'`ARGuideStyle`. La
/// création d'un jardin et le retracé d'un jardin rouvert l'appellent tous
/// deux, ce qui leur donne le même rendu par construction.
enum GardenOutlineRenderer {

    /// De quel tracé il s'agit.
    enum Kind: Equatable {
        /// Le tracé que l'utilisateur est en train de poser, ou vient de
        /// poser : trait plein en couleur guide, liseré blanc, un point par coin.
        case current
        /// L'ancien tracé d'un jardin rouvert, pour mémoire : pointillés, sans
        /// coins.
        case former
    }

    /// Noms des nœuds produits, pour que les tests lisent le rendu sans
    /// dépendre de l'ordre des enfants.
    enum NodeName {
        static let tube = "outline.tube"
        static let tubeHalo = "outline.tube.halo"
        static let corner = "outline.corner"
        static let cornerHalo = "outline.corner.halo"
        static let dash = "outline.dash"
    }

    /// Construit le contour. Le polygone est fermé à partir de trois points.
    ///
    /// - Returns: un nœud parent, à ajouter tel quel à la scène.
    static func node(points: [SIMD3<Float>], kind: Kind) -> SCNNode {
        let style = ArboreDesign.ARGuideStyle.self
        let root = SCNNode()
        let lifted = points.map { $0 + SIMD3<Float>(0, style.outlineLift, 0) }

        switch kind {
        case .current:
            for (start, end) in segments(of: lifted) {
                let radius = style.outlineTubeDiameter / 2
                if let halo = tube(from: start, to: end, radius: radius + style.haloThickness,
                                   color: style.halo, inverted: true) {
                    halo.name = NodeName.tubeHalo
                    root.addChildNode(halo)
                }
                if let line = tube(from: start, to: end, radius: radius, color: style.guide, inverted: false) {
                    line.name = NodeName.tube
                    root.addChildNode(line)
                }
            }
            for point in lifted {
                let radius = style.cornerDiameter / 2
                let halo = sphere(at: point, radius: radius + style.haloThickness, color: style.halo, inverted: true)
                halo.name = NodeName.cornerHalo
                root.addChildNode(halo)
                let corner = sphere(at: point, radius: radius, color: style.guide, inverted: false)
                corner.name = NodeName.corner
                root.addChildNode(corner)
            }

        case .former:
            for (start, end) in segments(of: lifted) {
                for (dashStart, dashEnd) in dashes(from: start, to: end) {
                    if let dash = tube(from: dashStart, to: dashEnd, radius: style.formerTubeDiameter / 2,
                                       color: style.formerOutline, inverted: false) {
                        dash.name = NodeName.dash
                        root.addChildNode(dash)
                    }
                }
            }
        }
        return root
    }

    /// Remplace, dans `scene`, le contour nommé `name` par celui de `points`.
    /// Sans point, le contour est seulement retiré.
    @discardableResult
    static func render(points: [SIMD3<Float>], kind: Kind, named name: String, in scene: SCNScene) -> SCNNode? {
        remove(named: name, from: scene)
        guard !points.isEmpty else { return nil }
        let outline = node(points: points, kind: kind)
        outline.name = name
        scene.rootNode.addChildNode(outline)
        return outline
    }

    static func remove(named name: String, from scene: SCNScene) {
        scene.rootNode.childNodes
            .filter { $0.name == name }
            .forEach { $0.removeFromParentNode() }
    }

    // MARK: - Géométrie

    /// Les côtés du contour : ouvert à deux points, fermé à partir de trois.
    static func segments(of points: [SIMD3<Float>]) -> [(SIMD3<Float>, SIMD3<Float>)] {
        guard points.count >= 2 else { return [] }
        var result: [(SIMD3<Float>, SIMD3<Float>)] = []
        for index in 0..<(points.count - 1) {
            result.append((points[index], points[index + 1]))
        }
        if points.count >= 3, let last = points.last, let first = points.first {
            result.append((last, first))
        }
        return result
    }

    /// Découpe un côté en tirets, selon le motif d'`ARGuideStyle`.
    static func dashes(from a: SIMD3<Float>, to b: SIMD3<Float>) -> [(SIMD3<Float>, SIMD3<Float>)] {
        let style = ArboreDesign.ARGuideStyle.self
        let length = simd_length(b - a)
        guard length > 1e-4, style.dashLength > 0 else { return [] }
        let direction = (b - a) / length
        var result: [(SIMD3<Float>, SIMD3<Float>)] = []
        var start: Float = 0
        while start < length {
            let end = min(start + style.dashLength, length)
            result.append((a + direction * start, a + direction * end))
            start += style.dashLength + style.dashGap
        }
        return result
    }

    /// Matière sans éclairage : la couleur guide ne doit pas varier avec la
    /// lumière de la pièce. `inverted` ne garde que les faces arrière, ce qui
    /// fait d'un volume un peu plus gros un liseré autour du volume qu'il
    /// entoure, quel que soit l'angle de vue.
    private static func material(_ color: UIColor, inverted: Bool) -> SCNMaterial {
        let material = SCNMaterial()
        material.diffuse.contents = color
        material.lightingModel = .constant
        material.cullMode = inverted ? .front : .back
        return material
    }

    private static func tube(
        from start: SIMD3<Float>, to end: SIMD3<Float>, radius: Float, color: UIColor, inverted: Bool
    ) -> SCNNode? {
        let vector = end - start
        let length = simd_length(vector)
        guard length > 1e-4 else { return nil }
        let cylinder = SCNCylinder(radius: CGFloat(radius), height: CGFloat(length))
        cylinder.materials = [material(color, inverted: inverted)]
        let node = SCNNode(geometry: cylinder)
        node.simdPosition = (start + end) / 2
        // SCNCylinder est aligné sur Y. Le cas exactement opposé n'a pas de
        // rotation unique : on en choisit une.
        let direction = vector / length
        node.simdOrientation = simd_dot(direction, SIMD3<Float>(0, 1, 0)) < -0.9999
            ? simd_quatf(angle: .pi, axis: SIMD3<Float>(1, 0, 0))
            : simd_quatf(from: SIMD3<Float>(0, 1, 0), to: direction)
        return node
    }

    private static func sphere(at position: SIMD3<Float>, radius: Float, color: UIColor, inverted: Bool) -> SCNNode {
        let sphere = SCNSphere(radius: CGFloat(radius))
        sphere.materials = [material(color, inverted: inverted)]
        let node = SCNNode(geometry: sphere)
        node.simdPosition = position
        return node
    }
}
