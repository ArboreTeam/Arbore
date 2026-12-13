import SceneKit
import simd

/// Assemble une plante telle qu'elle se montre en RA : son modèle, la correction
/// d'axe, et le pot qu'on lui pose quand elle est recoupée.
///
/// C'est la SEULE façon d'assembler une plante et son pot dans la RA. La plante
/// posée, son remplacement en haute définition et son fantôme dans l'aperçu du
/// replacement passent tous par ici : trois chargements distincts donnaient
/// trois plantes différentes, dont deux sans pot.
///
/// Rien ici ne dépend d'ARKit ni d'un écran : tout se teste hors appareil.
enum PlantAssembler {

    /// Noms des nœuds ajoutés, pour les retrouver sans dépendre de leur ordre.
    static let potNodeName = "arbore_pot"
    static let soilNodeName = "arbore_terre"

    /// Une plante assemblée, avant sa mise à l'échelle.
    struct Assembly {
        /// Porte l'échelle et le pivot ; c'est lui qu'on ajoute à la scène.
        let container: SCNNode
        /// Porte la géométrie et la correction d'axe. Le pot en est l'enfant.
        let wrapper: SCNNode
        /// Boîte de la PLANTE SEULE, sans son pot : sa hauteur est mesurée
        /// depuis la terre, le pot ne doit pas y entrer.
        let plantMin: SCNVector3
        let plantMax: SCNVector3
        /// Point le plus bas de l'ensemble, pot compris : c'est lui qui se
        /// pose au sol.
        let baseY: Float
        /// Vrai si un pot a été posé sous la plante.
        let hasPot: Bool

        /// Hauteur de la plante seule.
        var rawHeight: Float { plantMax.y - plantMin.y }

        /// Le nœud du pot, s'il y en a un.
        var potNode: SCNNode? { wrapper.childNode(withName: PlantAssembler.potNodeName, recursively: false) }

        /// Met l'ensemble à l'échelle et recale son pivot pour qu'il se pose
        /// par sa base (ou par son sommet, pour une plante suspendue).
        func place(scale: SCNVector3, attachByTop: Bool = false) {
            container.scale = scale
            container.pivot = SCNMatrix4MakeTranslation(0, scale.y * (attachByTop ? plantMax.y : baseY), 0)
        }
    }

    /// Assemble le modèle dans `container`.
    ///
    /// - Parameters:
    ///   - scene: le modèle chargé de la plante.
    ///   - container: le nœud qui recevra l'ensemble ; un nœud neuf par défaut.
    ///   - upAxis: « Z » pour un modèle dont la verticale est Z.
    ///   - pot: le pot à poser, pour une plante recoupée.
    ///   - potScene: le modèle chargé du pot. Sans lui, pas de pot.
    ///   - stripsBuiltInPot: retire le pot intégré des anciens modèles, pour
    ///     une plantation en pleine terre.
    static func assemble(
        scene: SCNScene,
        into container: SCNNode = SCNNode(),
        upAxis: String?,
        pot: PersistedPot?,
        potScene: SCNScene?,
        stripsBuiltInPot: Bool = false
    ) -> Assembly {
        let wrapper = SCNNode()
        for child in scene.rootNode.childNodes { wrapper.addChildNode(child) }
        if upAxis?.uppercased() == "Z" {
            wrapper.eulerAngles.x = -.pi / 2
        }
        container.addChildNode(wrapper)
        if stripsBuiltInPot { stripBuiltInPot(from: container) }

        let (plantMin, plantMax) = container.boundingBox

        // Le bas de l'ensemble est RELU sur le conteneur après l'attache, et
        // non calculé : le pot vit dans le repère du porteur, qui peut porter
        // une correction d'axe. SceneKit réunit les enfants en tenant compte
        // de leur transformation, la lecture reste juste.
        var baseY = plantMin.y
        var hasPot = false
        if let pot, let potScene, attachPot(pot, scene: potScene, to: wrapper) {
            baseY = container.boundingBox.min.y
            hasPot = true
        }
        return Assembly(
            container: container, wrapper: wrapper,
            plantMin: plantMin, plantMax: plantMax,
            baseY: baseY, hasPot: hasPot
        )
    }

    /// Charge le modèle d'un pot. À appeler hors du fil principal quand c'est
    /// possible : la lecture d'un fichier 3D prend du temps.
    static func loadPotScene(at url: URL?) -> SCNScene? {
        guard let url else { return nil }
        return try? SCNScene(url: url, options: nil)
    }

    /// Pose le pot sous une plante recoupée.
    ///
    /// La lèvre du pot s'aligne sur le socle mesuré, et le pot pend donc SOUS
    /// la ligne de terre de la plante : le bas de l'ensemble n'est plus celui
    /// de la plante. La lèvre est lue sur la boîte englobante du modèle de pot
    /// plutôt que déclarée : rien ne garantit où un pot place son origine.
    @discardableResult
    static func attachPot(_ pot: PersistedPot, scene: SCNScene, to porteur: SCNNode) -> Bool {
        guard let pose = pot.pose else { return false }
        let noeud = SCNNode()
        // Cloné : le même modèle de pot sert à plusieurs plantes.
        for enfant in scene.rootNode.childNodes { noeud.addChildNode(enfant.clone()) }

        let (_, potMax) = noeud.boundingBox
        let e = Float(pose.scale)
        noeud.scale = SCNVector3(e, e, e)
        // Lèvre du pot sur le socle, centre du pot sur le centre du socle.
        noeud.position = SCNVector3(Float(pose.x), Float(pose.y) - potMax.y * e, Float(pose.z))
        noeud.name = potNodeName

        // Disque de terre, pour combler l'anneau de paroi nue. L'atelier ne
        // garde la terre qu'à 75 % du rayon alors que le pot est posé à 100 % :
        // voir `DisqueDeTerre`.
        let rayonPose = Double(max(potMax.x, potMax.z)) * Double(e)
        let hauteurPose = Double(potMax.y) * Double(e)
        if let d = PlantPotComposer.disque(pose: pose, rayonExterieurPose: rayonPose, hauteurPose: hauteurPose) {
            let terre = SCNNode(geometry: SCNCylinder(radius: CGFloat(d.rayon), height: CGFloat(d.epaisseur)))
            let matiere = SCNMaterial()
            matiere.diffuse.contents = ArboreDesign.ARGuideStyle.soil
            matiere.roughness.contents = 0.95
            matiere.metalness.contents = 0.0
            terre.geometry?.materials = [matiere]
            terre.position = SCNVector3(Float(d.x), Float(d.y), Float(d.z))
            terre.name = soilNodeName
            porteur.addChildNode(terre)
        }
        // Attaché au porteur de la GÉOMÉTRIE, pas au conteneur : le socle est
        // mesuré dans le repère du modèle, et c'est le porteur qui subit la
        // correction d'axe. Au conteneur, un modèle en Z verrait son pot
        // rester à plat.
        porteur.addChildNode(noeud)
        return true
    }

    /// Retire le pot intégré d'un ancien modèle, pour planter en pleine terre.
    /// Les modèles recoupés n'en ont pas : rien ne leur est retiré.
    static func stripBuiltInPot(from root: SCNNode) {
        let removeKeywords = ["pot", "planter", "cachepot", "vase", "container", "stand", "legs"]

        func looksLikePot(_ node: SCNNode) -> Bool {
            let n = (node.name ?? "").lowercased()
            return removeKeywords.contains(where: { n.contains($0) })
        }

        // 1) Cas Livistona : ne pas supprimer le conteneur, juste ses sous-maillages.
        var planterTerraBase: SCNNode?
        root.enumerateChildNodes { node, _ in
            if node.name == "PLANTER_TERRA_BASE" { planterTerraBase = node }
        }
        if let base = planterTerraBase {
            var toRemove: [SCNNode] = []
            base.enumerateChildNodes { node, _ in
                let n = (node.name ?? "").lowercased()
                if n.contains("livistona") { return }
                if n.contains("planter") && node.geometry != nil { toRemove.append(node) }
            }
            toRemove.forEach { $0.removeFromParentNode() }
            return
        }

        // 2) Les nœuds qui ressemblent à un pot.
        var potNodes: [SCNNode] = []
        root.enumerateChildNodes { node, _ in
            if looksLikePot(node) { potNodes.append(node) }
        }

        // 3) Si le pot contient autre chose que du pot, on remonte ces enfants
        //    (la plante est dedans) ; sinon on le supprime.
        for pot in potNodes {
            guard let parent = pot.parent else { continue }
            let nonPotChildren = pot.childNodes.filter { !looksLikePot($0) }
            for child in nonPotChildren {
                let worldT = child.simdWorldTransform
                child.removeFromParentNode()
                parent.addChildNode(child)
                child.simdWorldTransform = worldT
            }
            pot.removeFromParentNode()
        }
    }
}
