import Foundation
import SwiftUI
import SceneKit
import simd

/// Aides SceneKit de l'aperçu du replacement : repères et anneaux posés au
/// pied des fantômes, et l'apparence translucide d'une plante.
///
/// Le contour du jardin n'est plus dessiné ici : c'est le rôle de
/// `GardenOutlineRenderer`. Toutes les valeurs visuelles viennent
/// d'`ArboreDesign.ARGuideStyle`.
enum GhostRenderer {

    static let ghostNodeName = "ghost_overlay_material"

    // MARK: - Repères au pied des fantômes

    /// Repère au sol d'une plante de l'aperçu, tant que son fantôme n'est pas
    /// là : un anneau fin à plat, avec un point au centre.
    static func cornerMarker(color: UIColor) -> SCNNode {
        let style = ArboreDesign.ARGuideStyle.self
        let marker = SCNNode()
        let ring = SCNTorus(
            ringRadius: CGFloat(style.cornerDiameter) * 2.4,
            pipeRadius: CGFloat(style.outlineTubeDiameter) / 2)
        let dot = SCNSphere(radius: CGFloat(style.cornerDiameter) / 2)
        for geometry in [ring, dot] as [SCNGeometry] {
            geometry.firstMaterial?.diffuse.contents = color
            geometry.firstMaterial?.lightingModel = .constant
            marker.addChildNode(SCNNode(geometry: geometry))
        }
        return marker
    }

    /// Anneau en pointillés posé au pied d'un fantôme (UI Kit v0.17, « RA ·
    /// confirmer le placement »). Il dit que la plante n'est pas encore posée.
    static func dashedRing(radius: Float) -> SCNNode {
        let style = ArboreDesign.ARGuideStyle.self
        let ring = SCNNode()
        let dashCount = max(10, Int((2 * Float.pi * radius) / (style.dashLength + style.dashGap)))
        let step = 2 * Float.pi / Float(dashCount)
        let sweep = step * style.dashLength / (style.dashLength + style.dashGap)
        for index in 0..<dashCount {
            let start = Float(index) * step
            let a = SIMD3<Float>(cos(start) * radius, 0, sin(start) * radius)
            let b = SIMD3<Float>(cos(start + sweep) * radius, 0, sin(start + sweep) * radius)
            let length = simd_length(b - a)
            guard length > 1e-4 else { continue }
            let tube = SCNCylinder(radius: CGFloat(style.formerTubeDiameter) / 2, height: CGFloat(length))
            tube.firstMaterial?.diffuse.contents = style.ghostRing
            tube.firstMaterial?.lightingModel = .constant
            let node = SCNNode(geometry: tube)
            node.simdPosition = (a + b) / 2
            node.simdOrientation = simd_quatf(from: SIMD3<Float>(0, 1, 0), to: (b - a) / length)
            ring.addChildNode(node)
        }
        return ring
    }

    // MARK: - Fantôme d'une plante

    static let ghostModelName = "ghost_model"
    static let ghostRingName = "ghost_ring"

    /// Fait d'une plante assemblée son fantôme : la même plante, pot compris,
    /// rendue translucide, avec un anneau en pointillés au pied.
    ///
    /// Le fantôme n'ajoute rien à l'assemblage et n'en retire rien : il ne
    /// fait que l'habiller. L'anneau est mesuré comme celui de la sélection,
    /// sur le pot quand il y en a un.
    static func makeGhost(from assembly: PlantAssembler.Assembly, scale: SCNVector3) -> SCNNode {
        let container = assembly.container
        let footprint = assembly.potNode.flatMap { PlantFootprint.measurePot($0, in: container) }
            ?? PlantFootprint.measure(assembly.wrapper, in: container)
        if let footprint {
            let ring = dashedRing(radius: max(footprint.ringRadius, 0.04))
            ring.name = ghostRingName
            ring.simdPosition = footprint.center + SIMD3<Float>(0, 0.004, 0)
            container.addChildNode(ring)
        }
        assembly.place(scale: scale)
        // La transparence se pose sur le porteur : la plante ET son pot.
        // L'anneau, enfant du conteneur, reste net.
        assembly.wrapper.opacity = ArboreDesign.ARGuideStyle.ghostOpacity
        container.name = ghostModelName
        return container
    }

    // MARK: - Ghost plant materials

    /// Turns a plant node translucent + tinted to indicate preview state.
    /// We do NOT replace the geometry's materials in-place (that would be
    /// destructive). Instead we set the node's `opacity` and apply a tint by
    /// adding a colored emission material override via a flag.
    static func applyGhost(to node: SCNNode, tint: UIColor, opacity: Float = 0.55) {
        node.opacity = CGFloat(opacity)
        node.setValue(true, forKey: ghostNodeName)
        node.enumerateChildNodes { child, _ in
            child.enumerateHierarchy { sub, _ in
                if let materials = sub.geometry?.materials {
                    for m in materials {
                        // Save the original emission contents the first time so we can restore it.
                        if m.value(forKey: "originalEmission") == nil {
                            m.setValue(m.emission.contents ?? NSNull(), forKey: "originalEmission")
                        }
                        m.emission.contents = tint
                    }
                }
            }
        }
    }

    /// Restores a node that was previously made ghost.
    static func removeGhost(from node: SCNNode) {
        node.opacity = 1.0
        node.setValue(false, forKey: ghostNodeName)
        node.enumerateChildNodes { child, _ in
            child.enumerateHierarchy { sub, _ in
                if let materials = sub.geometry?.materials {
                    for m in materials {
                        if let original = m.value(forKey: "originalEmission") {
                            if original is NSNull {
                                m.emission.contents = nil
                            } else {
                                m.emission.contents = original
                            }
                            m.setValue(nil, forKey: "originalEmission")
                        }
                    }
                }
            }
        }
    }
}
