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
    /// « 2 plantes replacées, 1 à vérifier » ; sans plante à vérifier,
    /// « 2 plantes replacées ».
    static func title(for items: [ReplacedPlantItem]) -> String {
        let replaced = L10n.plural("AR_REPLACED_PLANTS_COUNT", items.count)
        let toCheck = items.filter(\.status.needsAttention).count
        guard toCheck > 0 else { return replaced }
        return replaced + ", " + L10n.plural("AR_PLANTS_TO_CHECK_COUNT", toCheck)
    }

    static func subtitle(for items: [ReplacedPlantItem]) -> String {
        items.contains(where: \.status.needsAttention)
            ? L10n.t("AR_REPLACED_CHECK_EXPLANATION")
            : L10n.t("AR_REPLACED_ALL_IN_PLACE")
    }
}

/// Étiquette flottante au-dessus d'un fantôme : le nom de la plante, et son
/// état s'il demande un regard. Toujours tournée vers la caméra.
enum ReplacedPlantLabel {

    static func text(name: String, status: ReplacedPlantStatus) -> String {
        status.needsAttention ? name + " · " + status.label : name
    }

    static func node(name: String, status: ReplacedPlantStatus) -> SCNNode {
        let image = render(text: text(name: name, status: status), needsAttention: status.needsAttention)
        // 5,5 cm de haut : lisible à un mètre sans masquer le jardin.
        let height: CGFloat = 0.055
        let plane = SCNPlane(width: height * image.size.width / image.size.height, height: height)
        let material = SCNMaterial()
        material.diffuse.contents = image
        material.lightingModel = .constant
        material.isDoubleSided = true
        material.writesToDepthBuffer = false
        plane.materials = [material]
        let node = SCNNode(geometry: plane)
        node.renderingOrder = 200
        node.constraints = [SCNBillboardConstraint()]
        return node
    }

    private static func render(text: String, needsAttention: Bool) -> UIImage {
        let font = UIFont.systemFont(ofSize: 34, weight: .bold)
        let ink = UIColor(ArboreDesign.Colors.textPrimaryLight)
        let attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: ink]
        let textSize = (text as NSString).size(withAttributes: attributes)
        let dot: CGFloat = needsAttention ? 22 : 0
        let gap: CGFloat = needsAttention ? 12 : 0
        let padding = CGSize(width: 26, height: 16)
        let size = CGSize(
            width: ceil(textSize.width + dot + gap + padding.width * 2),
            height: ceil(textSize.height + padding.height * 2)
        )
        return UIGraphicsImageRenderer(size: size).image { _ in
            let rect = CGRect(origin: .zero, size: size)
            UIColor(ArboreDesign.Colors.cardLight).withAlphaComponent(0.92).setFill()
            UIBezierPath(roundedRect: rect, cornerRadius: size.height / 2).fill()
            UIColor(ArboreDesign.Colors.borderLight).setStroke()
            let outline = UIBezierPath(roundedRect: rect.insetBy(dx: 1, dy: 1), cornerRadius: size.height / 2)
            outline.lineWidth = 2
            outline.stroke()
            if needsAttention {
                UIColor(ArboreDesign.Colors.danger).setFill()
                UIBezierPath(ovalIn: CGRect(
                    x: padding.width, y: (size.height - dot) / 2, width: dot, height: dot
                )).fill()
            }
            (text as NSString).draw(
                at: CGPoint(x: padding.width + dot + gap, y: padding.height),
                withAttributes: attributes
            )
        }
    }
}
