import SceneKit
import UIKit
import simd

// Aperçu du replacement d'un jardin rouvert, dit en mots.
//
// Après le retracé, chaque ancienne plante est proposée à un nouvel
// emplacement. L'écran montrait une sphère par plante, sans nom, avec un titre
// (« 1 plante à surveiller ») qui ne comptait que les alertes et une position
// (« NORD ») qui n'était pas une orientation. Ici, chaque plante a son état en
// clair et sa position relative à ce que l'on voit.

/// État d'une plante replacée.
enum ReplacedPlantStatus: Equatable {
    /// Le tracé n'a presque pas changé autour d'elle.
    case inPlace
    /// Le tracé a changé de forme autour d'elle : son emplacement est à relire.
    case toCheck
    /// Son emplacement tombait hors du nouveau tracé : elle a été ramenée sur
    /// le bord.
    case outsideNewOutline

    /// - Parameters:
    ///   - wasOutsideNewOutline: le replacement a dû la ramener sur le bord.
    ///   - hasDistortionWarning: l'analyse de déformation a levé une alerte.
    init(wasOutsideNewOutline: Bool, hasDistortionWarning: Bool) {
        if wasOutsideNewOutline {
            self = .outsideNewOutline
        } else {
            self = hasDistortionWarning ? .toCheck : .inPlace
        }
    }

    var label: String {
        switch self {
        case .inPlace: return L10n.t("AR_REPLACED_STATUS_IN_PLACE")
        case .toCheck: return L10n.t("AR_REPLACED_STATUS_TO_CHECK")
        case .outsideNewOutline: return L10n.t("AR_REPLACED_STATUS_OUTSIDE")
        }
    }

    var needsAttention: Bool { self != .inPlace }

    /// Signe qui double le mot, pour qui ne distingue pas les couleurs :
    /// ✓ à sa place, ! à vérifier, ↘ hors du nouveau tracé.
    var glyph: String {
        switch self {
        case .inPlace: return "✓"
        case .toCheck: return "!"
        case .outsideNewOutline: return "↘"
        }
    }

    /// Couleur de l'état : vert, doré foncé, rouge (UI Kit v0.17).
    var tint: UIColor {
        switch self {
        case .inPlace: return ArboreDesign.ARGuideStyle.statusInPlace
        case .toCheck: return ArboreDesign.ARGuideStyle.statusToCheck
        case .outsideNewOutline: return ArboreDesign.ARGuideStyle.statusOutside
        }
    }
}

/// Où se trouve une plante dans le jardin, vu d'où se tient l'utilisateur :
/// « au fond à gauche », « au centre ». Ce n'est pas une orientation : la
/// boussole n'entre pas en jeu, seulement le point de vue.
enum GardenRelativeZone: String, CaseIterable, Equatable {
    case backLeft, back, backRight
    case left, center, right
    case frontLeft, front, frontRight

    var label: String {
        switch self {
        case .backLeft: return L10n.t("AR_ZONE_BACK_LEFT")
        case .back: return L10n.t("AR_ZONE_BACK")
        case .backRight: return L10n.t("AR_ZONE_BACK_RIGHT")
        case .left: return L10n.t("AR_ZONE_LEFT")
        case .center: return L10n.t("AR_ZONE_CENTER")
        case .right: return L10n.t("AR_ZONE_RIGHT")
        case .frontLeft: return L10n.t("AR_ZONE_FRONT_LEFT")
        case .front: return L10n.t("AR_ZONE_FRONT")
        case .frontRight: return L10n.t("AR_ZONE_FRONT_RIGHT")
        }
    }

    /// - Parameters:
    ///   - position: la plante, en (x, z).
    ///   - outline: le contour du jardin, en (x, z).
    ///   - viewer: l'utilisateur, en (x, z).
    static func zone(of position: SIMD2<Float>, outline: [SIMD2<Float>], viewer: SIMD2<Float>) -> GardenRelativeZone {
        guard !outline.isEmpty else { return .center }
        let centroid = outline.reduce(SIMD2<Float>(repeating: 0), +) / Float(outline.count)

        // « Au fond » = plus loin que le centre, dans l'axe du regard.
        var forward = centroid - viewer
        if simd_length(forward) < 1e-4 { forward = SIMD2<Float>(0, -1) }
        forward = simd_normalize(forward)
        // À droite du regard, dans le repère d'ARKit (x à droite, z vers soi).
        let right = SIMD2<Float>(-forward.y, forward.x)

        // Un tiers de la demi-étendue du jardin, avec un plancher : en dessous,
        // on est « au centre ».
        let reach = outline.map { simd_length($0 - centroid) }.max() ?? 0
        let threshold = max(reach / 3, 0.12)

        let offset = position - centroid
        let depth = simd_dot(offset, forward)
        let side = simd_dot(offset, right)

        let row = depth > threshold ? 0 : (depth < -threshold ? 2 : 1)
        let column = side < -threshold ? 0 : (side > threshold ? 2 : 1)
        let grid: [[GardenRelativeZone]] = [
            [.backLeft, .back, .backRight],
            [.left, .center, .right],
            [.frontLeft, .front, .frontRight]
        ]
        return grid[row][column]
    }
}

/// Une plante de l'aperçu, telle que l'interface la présente.
struct ReplacedPlantItem: Identifiable, Equatable {
    let id: Int
    let name: String
    let status: ReplacedPlantStatus
    let zone: GardenRelativeZone
}

/// Les textes de synthèse de l'aperçu.
enum ReplacementSummary {
    /// « 1 à sa place, 1 à vérifier » : deux comptes disjoints, dont la somme
    /// fait le total de la liste. Sans plante à vérifier, « 2 plantes
    /// replacées ».
    ///
    /// « 2 plantes replacées, 2 à vérifier » se lisait comme deux catégories
    /// et laissait chercher quatre plantes dans une liste de deux (#1000).
    static func title(for items: [ReplacedPlantItem]) -> String {
        let toCheck = items.filter(\.status.needsAttention).count
        guard toCheck > 0 else { return L10n.plural("AR_REPLACED_PLANTS_COUNT", items.count) }
        return L10n.plural("AR_PLANTS_IN_PLACE_COUNT", items.count - toCheck)
            + ", " + L10n.plural("AR_PLANTS_TO_CHECK_COUNT", toCheck)
    }

    static func subtitle(for items: [ReplacedPlantItem]) -> String {
        items.contains(where: \.status.needsAttention)
            ? L10n.t("AR_REPLACED_CHECK_EXPLANATION")
            : L10n.t("AR_REPLACED_ALL_IN_PLACE")
    }
}

/// Étiquette posée au-dessus d'un fantôme : une petite capsule qui dit son état.
///
/// Elle garde la même taille à l'écran quelle que soit la distance, fait
/// toujours face à l'utilisateur et ne sort pas de l'écran : une étiquette
/// fixée dans l'espace grossissait jusqu'à déborder dès qu'on s'approchait.
enum ReplacedPlantLabel {

    /// Texte de l'étiquette. Au-dessus d'un fantôme, l'état seul, comme dans
    /// le kit ; sur un repère sans modèle, le nom d'abord, puisque rien d'autre
    /// ne dit de quelle plante il s'agit.
    static func text(name: String?, status: ReplacedPlantStatus) -> String {
        guard let name else { return status.label }
        return name + " · " + status.label
    }

    /// - Parameters:
    ///   - name: nom à afficher, ou `nil` pour l'état seul.
    ///   - view: la vue qui rend la scène, pour mesurer l'écran.
    static func node(name: String?, status: ReplacedPlantStatus, in view: SCNView?) -> SCNNode {
        let image = render(text: text(name: name, status: status), status: status)
        let aspect = image.size.width / image.size.height
        // Hauteur unitaire : la contrainte ci-dessous fixe l'échelle réelle.
        let plane = SCNPlane(width: aspect, height: 1)
        let material = SCNMaterial()
        material.diffuse.contents = image
        material.lightingModel = .constant
        material.isDoubleSided = true
        material.readsFromDepthBuffer = false
        material.writesToDepthBuffer = false
        plane.materials = [material]
        let node = SCNNode(geometry: plane)
        node.renderingOrder = 200
        node.constraints = [screenFixed(aspect: aspect, in: view)]
        return node
    }

    /// Garde l'étiquette à taille fixe à l'écran, face à la caméra, dans l'écran.
    private static func screenFixed(aspect: CGFloat, in view: SCNView?) -> SCNConstraint {
        let height = ArboreDesign.ARGuideStyle.labelScreenHeight
        return SCNTransformConstraint(inWorldSpace: true) { [weak view] node, transform in
            guard let view, let camera = view.pointOfView, let parent = node.parent else { return transform }
            // Point d'ancrage : là où le parent a posé l'étiquette.
            let anchor = parent.convertPosition(node.position, to: nil)
            let projected = view.projectPoint(anchor)
            guard projected.z > 0, projected.z < 1 else { return transform }

            // Ce que vaut un point d'écran, en mètres, à cette profondeur.
            let origin = view.unprojectPoint(projected)
            let above = view.unprojectPoint(SCNVector3(projected.x, projected.y - 1, projected.z))
            let unit = simd_length(SIMD3<Float>(above.x - origin.x, above.y - origin.y, above.z - origin.z))
            guard unit.isFinite, unit > 0 else { return transform }

            // Ramener l'étiquette dans l'écran si elle en sort.
            let size = view.bounds.size
            let halfWidth = Float(height * aspect / 2) + 8
            let halfHeight = Float(height / 2) + 8
            let x = min(max(projected.x, halfWidth), Float(size.width) - halfWidth)
            let y = min(max(projected.y, halfHeight + 50), Float(size.height) - halfHeight)
            let position = view.unprojectPoint(SCNVector3(x, y, projected.z))

            var matrix = camera.simdWorldTransform
            let scale = unit * Float(height)
            matrix.columns.0 *= scale
            matrix.columns.1 *= scale
            matrix.columns.2 *= scale
            matrix.columns.3 = SIMD4<Float>(position.x, position.y, position.z, 1)
            return SCNMatrix4(matrix)
        }
    }

    private static func render(text: String, status: ReplacedPlantStatus) -> UIImage {
        let style = ArboreDesign.ARGuideStyle.self
        let font = UIFont.systemFont(ofSize: 33, weight: .bold)
        let glyph = status.glyph as NSString
        let glyphAttributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: status.tint]
        let textAttributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: style.labelText]
        let glyphSize = glyph.size(withAttributes: glyphAttributes)
        let textSize = (text as NSString).size(withAttributes: textAttributes)
        let gap: CGFloat = 10
        let padding = CGSize(width: 26, height: 14)
        let size = CGSize(
            width: ceil(glyphSize.width + gap + textSize.width + padding.width * 2),
            height: ceil(max(glyphSize.height, textSize.height) + padding.height * 2)
        )
        return UIGraphicsImageRenderer(size: size).image { _ in
            let rect = CGRect(origin: .zero, size: size)
            style.labelBackground.setFill()
            UIBezierPath(roundedRect: rect, cornerRadius: size.height / 2).fill()
            glyph.draw(at: CGPoint(x: padding.width, y: padding.height), withAttributes: glyphAttributes)
            (text as NSString).draw(
                at: CGPoint(x: padding.width + glyphSize.width + gap, y: padding.height),
                withAttributes: textAttributes
            )
        }
    }
}
