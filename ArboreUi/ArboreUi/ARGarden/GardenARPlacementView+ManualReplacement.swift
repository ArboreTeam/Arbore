//
//  GardenARPlacementView+ManualReplacement.swift
//  ArboreUi
//
//  Extracted from GardenARPlacementView.swift (#188 P3.1).
//
//  Implements the "manual replacement" flow (issue #111) — the user
//  retraces the garden boundary by hand, we morph saved plants onto the
//  new boundary via Mean-Value-Coordinates, render them as ghosts in a
//  preview phase, and finally drop real plant anchors when they confirm.
//
//  All state used here lives on the Coordinator (the dedicated stored
//  properties for the OLD garden snapshot and the MorphedPlant queue).
//  Methods shared with the rest of the AR flow (placeObject,
//  removeAllPlantAnchors, deselectAll, applyOutlinesToAllPlants,
//  resolveLocalModelURL) are reached via the Coordinator's internal
//  access — see the "Internal access" comments in the main file.
//

import ARKit
import Foundation
import SceneKit
import UIKit
import simd

extension GardenARPlacementContainerView.Coordinator {

    /// Loads scene_{id}.json off the main thread; stores boundary +
    /// plants for use in the manual replacement flow. Independent of
    /// WorldMap.
    func loadOldGardenData(gardenId: String) {
        guard !oldDataLoaded else { return }
        let sceneURL = GardenLocalStore.sceneURL(for: gardenId)
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self = self else { return }
            var boundary: [SIMD3<Float>] = []
            var plants: [PersistedPlant] = []
            if FileManager.default.fileExists(atPath: sceneURL.path),
               let data = try? Data(contentsOf: sceneURL),
               let scene = try? JSONDecoder().decode(PersistedARScene.self, from: data).normalizedToWorldFrame() {
                plants = scene.plants
                boundary = (scene.boundaryPoints ?? []).compactMap { arr in
                    guard arr.count >= 3 else { return nil }
                    return SIMD3<Float>(arr[0], arr[1], arr[2])
                }
            }
            DispatchQueue.main.async {
                self.oldBoundaryPoints = boundary
                self.oldPersistedPlants = plants
                self.oldDataLoaded = true
            }
        }
    }

    @objc func handleEnterManualReplacement() {
        guard let arView = arView else { return }
        // Stop relying on automatic relocalization.
        cancelPendingRestore()
        pendingRestoreGardenId = nil
        didRestoreGarden = true
        DispatchQueue.main.async {
            self.parentProps?.isRelocating = false
            self.parentProps?.relocationPhase = .tracingBoundary
            self.parentProps?.newBoundaryPoints = []
            self.parentProps?.newBoundaryArea = 0
        }
        // Clean any partially restored plants (anchors + legacy nodes).
        removeAllPlantAnchors()
        arView.scene.rootNode.childNodes
            .filter { $0.name?.starts(with: "plant_") == true }
            .forEach { $0.removeFromParentNode() }
        // L'ancien tracé, en pointillés, pour mémoire.
        GardenOutlineRenderer.render(
            points: oldBoundaryPoints, kind: .former,
            named: Self.formerOutlineName, in: arView.scene
        )
        clearNewBoundaryVisuals()
    }

    @objc func handleCancelManualReplacement() {
        guard let arView = arView else { return }
        let phase = parentProps?.relocationPhase ?? .scanning
        switch phase {
        case .tracingBoundary:
            // Wipe everything and return to scanning.
            clearNewBoundaryVisuals()
            GardenOutlineRenderer.remove(named: Self.formerOutlineName, from: arView.scene)
            DispatchQueue.main.async {
                self.parentProps?.relocationPhase = .scanning
                self.parentProps?.isRelocating = true
                self.parentProps?.newBoundaryPoints = []
                self.parentProps?.newBoundaryArea = 0
            }
        case .morphingPreview:
            // Step back one phase: clear ghost plants, return to tracing.
            arView.scene.rootNode.childNodes
                .filter { $0.name?.starts(with: "ghost_morphed_") == true }
                .forEach { $0.removeFromParentNode() }
            DispatchQueue.main.async {
                self.parentProps?.relocationPhase = .tracingBoundary
                self.parentProps?.distortionWarnings = []
            }
        default:
            break
        }
    }

    func addBoundaryPoint(at transform: simd_float4x4) {
        let p = SIMD3<Float>(transform.columns.3.x, transform.columns.3.y, transform.columns.3.z)
        guard arView != nil else { return }

        // Rien n'est dessiné ici : le contour, coins compris, est redessiné
        // d'un bloc par `refreshNewBoundaryEdges`, via `GardenOutlineRenderer`.
        DispatchQueue.main.async {
            self.parentProps?.newBoundaryPoints.append(p)
            self.refreshNewBoundaryArea()
            self.refreshNewBoundaryEdges()
        }
        // Le même retour qu'à la création du jardin.
        ArboreFeedback.shared.play(.coinAjoute)
    }

    @objc func handleBoundaryUndoLast() {
        guard arView != nil else { return }
        DispatchQueue.main.async {
            if let _ = self.parentProps?.newBoundaryPoints.popLast() {
                self.refreshNewBoundaryArea()
                self.refreshNewBoundaryEdges()
            }
        }
    }

    @objc func handleValidateNewBoundary() {
        guard let props = parentProps, let arView = arView else { return }
        let newBoundary = props.newBoundaryPoints
        guard newBoundary.count >= 3 else { return }

        // Validate that the old garden's data finished loading from disk
        // (Issue #111 I1). Without it, GardenMorpher would silently
        // produce an empty result and the user would see nothing happen.
        guard oldDataLoaded else {
            AppLog.manualReplace.warning("validateNewBoundary blocked — old data not loaded yet")
            // Stay in tracingBoundary; the user can retry shortly.
            return
        }
        guard !oldPersistedPlants.isEmpty else {
            AppLog.manualReplace.warning("validateNewBoundary — old garden has no plants, nothing to morph")
            DispatchQueue.main.async {
                self.parentProps?.relocationPhase = .completed
            }
            return
        }
        guard !oldBoundaryPoints.isEmpty else {
            AppLog.manualReplace.warning("validateNewBoundary — old garden has no boundary, falling back to centroid placement")
            // Morpher's fallback path will place plants near the new
            // centroid; user can fine-tune in .adjusting.
            let result = GardenMorpher.morph(
                oldPlants: oldPersistedPlants,
                oldBoundary: [],
                newBoundary: newBoundary,
                floorY: averageY(of: newBoundary)
            )
            ArboreFeedback.shared.play(.traceValide)
            self.applyMorphResult(result, in: arView)
            return
        }

        // The old boundary may have a different vertex count than the new one;
        // if so, resample so MVC weights have matching arities.
        let resampled = resamplePolygon(oldBoundaryPoints, toCount: newBoundary.count)
        let result = GardenMorpher.morph(
            oldPlants: oldPersistedPlants,
            oldBoundary: resampled,
            newBoundary: newBoundary,
            floorY: averageY(of: newBoundary)
        )

        ArboreFeedback.shared.play(.traceValide)
        applyMorphResult(result, in: arView)
    }

    /// Renders morph result as ghost markers and transitions to
    /// `.morphingPreview`. Called from both the normal MVC path and
    /// the no-boundary fallback (Issue #111 I1).
    func applyMorphResult(_ result: MorphResult, in arView: ARSCNView) {
        arView.scene.rootNode.childNodes
            .filter { $0.name?.starts(with: "ghost_morphed_") == true }
            .forEach { $0.removeFromParentNode() }

        pendingMorphedPlants = result.morphedPlants

        // L'état et la place de chaque plante, dits en mots. La place se lit
        // d'où se tient l'utilisateur au moment de l'aperçu.
        let outline = (parentProps?.newBoundaryPoints ?? []).map { SIMD2<Float>($0.x, $0.z) }
        let camera = arView.session.currentFrame?.camera.transform.columns.3
        let viewer = camera.map { SIMD2<Float>($0.x, $0.z) }
            ?? (outline.first ?? SIMD2<Float>(repeating: 0))
        let items: [ReplacedPlantItem] = result.morphedPlants.enumerated().map { idx, mp in
            let position = SIMD2<Float>(mp.newTransform.columns.3.x, mp.newTransform.columns.3.z)
            return ReplacedPlantItem(
                id: idx,
                name: ARSelectedPlantCard.displayName(mp.plantName),
                status: ReplacedPlantStatus(
                    wasOutsideNewOutline: mp.wasOutsideNewOutline,
                    hasDistortionWarning: mp.warning != nil
                ),
                zone: GardenRelativeZone.zone(of: position, outline: outline, viewer: viewer)
            )
        }

        ghostGeneration += 1
        for (idx, mp) in result.morphedPlants.enumerated() {
            drawGhostMarker(for: mp, instanceIndex: idx, status: items[idx].status, in: arView.scene)
        }

        DispatchQueue.main.async {
            self.parentProps?.distortionWarnings = result.warnings
            self.parentProps?.visual.replacedPlants = items
            self.parentProps?.relocationPhase = .morphingPreview
        }
    }

    @objc func handleConfirmMorphedPlacement() {
        guard let arView = arView else { return }
        // Replacement confirmé : niveau validation du barème.
        ArboreFeedback.shared.play(.traceValide)

        // Take a snapshot of morphed transforms before any user adjustment.
        preMorphAdjustment.removeAll()

        // Hide old-boundary ghost outline and ghost markers.
        arView.scene.rootNode.childNodes
            .filter { $0.name?.starts(with: "ghost_morphed_") == true }
            .forEach { $0.removeFromParentNode() }
        GardenOutlineRenderer.remove(named: Self.formerOutlineName, from: arView.scene)
        clearNewBoundaryVisuals()

        // Instantiate real plants concurrently using the existing placement
        // pipeline. Iterate the MorphedPlant list directly — multiple
        // instances of the same catalog plant must each survive (was a
        // dedup bug: 5 Arecas collapsed to 1 because the dict key was
        // the catalog plantId).
        let snapshot = pendingMorphedPlants
        Task {
            await withTaskGroup(of: Void.self) { group in
                for mp in snapshot {
                    let persisted = mp.originalPlant
                    let transform = mp.newTransform
                    let finalScale = SCNVector3(persisted.scale[0], persisted.scale[1], persisted.scale[2])
                    group.addTask {
                        let potURL = await self.potModelURL(pour: persisted.pot)
                        do {
                            let url = try await ModelCacheManager.shared.getModelURL(for: persisted.modelURLString, forceDownload: false)
                            await MainActor.run {
                                // Propagate surface info so future
                                // restores can snap properly (Issue #111 B1).
                                self.placeObject(
                                    at: transform,
                                    modelURL: url,
                                    id: persisted.plantID,
                                    name: persisted.plantName,
                                    finalScale: finalScale,
                                    modelURLString: persisted.modelURLString,
                                    upAxis: persisted.upAxis,
                                    surfaceType: persisted.surfaceType,
                                    surfaceHeight: persisted.surfaceHeight,
                                    placementMode: ARPlacementMode.fromPersisted(persisted.placementMode),
                                    surfaceAnchor: persisted.surfaceAnchor,
                                    autoSelect: false,  // batch — entering .adjusting
                                    hasHeavy: persisted.hasHeavy == true,
                                    pot: persisted.pot,
                                    potModelURL: potURL
                                )
                            }
                        } catch {
                            if let fallback = await MainActor.run(body: { self.resolveLocalModelURL(persisted.modelURLString) }) {
                                await MainActor.run {
                                    self.placeObject(
                                        at: transform,
                                        modelURL: fallback,
                                        id: persisted.plantID,
                                        name: persisted.plantName,
                                        finalScale: finalScale,
                                        modelURLString: persisted.modelURLString,
                                        upAxis: persisted.upAxis,
                                        surfaceType: persisted.surfaceType,
                                        surfaceHeight: persisted.surfaceHeight,
                                        placementMode: ARPlacementMode.fromPersisted(persisted.placementMode),
                                        surfaceAnchor: persisted.surfaceAnchor,
                                        autoSelect: false,
                                        hasHeavy: persisted.hasHeavy == true,
                                        pot: persisted.pot,
                                        potModelURL: potURL
                                    )
                                }
                            }
                        }
                    }
                }
            }
            await MainActor.run {
                self.pendingMorphedPlants.removeAll()
                self.snapshotPreMorphAdjustment()
                self.parentProps?.relocationPhase = .adjusting
                self.applyOutlinesToAllPlants()
                // Le replacement confirmé est le nouvel état du jardin : il
                // s'enregistre dès que ses modèles sont dans la scène.
                self.noteGardenChanged()
            }
        }
    }

    @objc func handleRevertToMorphed() {
        guard let arView = arView else { return }
        // Issue #113 — plants are anchor children; walk one level deeper
        // and revert their world transform (not local).
        let plantNodes: [SCNNode] = arView.scene.rootNode.childNodes.flatMap { rootChild -> [SCNNode] in
            if rootChild.name?.starts(with: "plant_") == true { return [rootChild] }
            return rootChild.childNodes.filter { $0.name?.starts(with: "plant_") == true }
        }
        for node in plantNodes {
            let id = plantIdLocal(of: node)
            if let snapshot = preMorphAdjustment[id] {
                node.simdWorldTransform = snapshot
            }
        }
        deselectAll()
        // Revenir sur ses ajustements est une modification comme une autre.
        noteGardenChanged()
    }

    // MARK: - Helpers

    /// Noms des deux contours dans la scène du retracé.
    static let currentOutlineName = "manual_replacement_new_boundary_edges"
    static let formerOutlineName = "manual_replacement_old_boundary"

    func clearNewBoundaryVisuals() {
        guard let arView = arView else { return }
        GardenOutlineRenderer.remove(named: Self.currentOutlineName, from: arView.scene)
    }

    func refreshNewBoundaryArea() {
        let pts = parentProps?.newBoundaryPoints ?? []
        guard pts.count > 2 else {
            parentProps?.newBoundaryArea = 0
            return
        }
        var sum: Float = 0
        for i in 0..<pts.count {
            let j = (i + 1) % pts.count
            sum += (pts[i].x * pts[j].z) - (pts[i].z * pts[j].x)
        }
        parentProps?.newBoundaryArea = abs(sum) / 2
    }

    /// Redessine le tracé en cours. Le dessin lui-même appartient à
    /// `GardenOutlineRenderer`, le même que pour la création d'un jardin.
    func refreshNewBoundaryEdges() {
        guard let arView = arView else { return }
        GardenOutlineRenderer.render(
            points: parentProps?.newBoundaryPoints ?? [], kind: .current,
            named: Self.currentOutlineName, in: arView.scene
        )
    }

    /// Montre où une ancienne plante sera replacée.
    ///
    /// D'abord un repère nommé, posé tout de suite : un anneau au sol et une
    /// étiquette. Puis, dès que son modèle est disponible, le fantôme de la
    /// plante elle-même, translucide, à sa place et à sa taille. Si le modèle
    /// ne vient pas (hors ligne, fichier manquant), le repère reste.
    ///
    /// Le nom du nœud porte l'INDEX de l'instance : plusieurs exemplaires de
    /// la même plante ont chacun leur repère.
    func drawGhostMarker(
        for mp: MorphedPlant,
        instanceIndex: Int,
        status: ReplacedPlantStatus,
        in scene: SCNScene
    ) {
        let holder = SCNNode()
        holder.simdTransform = mp.newTransform
        holder.name = "ghost_morphed_\(instanceIndex)_\(mp.plantId)"

        let marker = GhostRenderer.cornerMarker(color: status.tint)
        marker.name = "ghost_marker"
        holder.addChildNode(marker)

        // Sans modèle, l'étiquette porte le nom : rien d'autre ne dit de
        // quelle plante il s'agit.
        let label = ReplacedPlantLabel.node(
            name: ARSelectedPlantCard.displayName(mp.plantName), status: status, in: arView
        )
        label.name = "ghost_label"
        label.simdPosition = SIMD3<Float>(0, 0.22, 0)
        holder.addChildNode(label)

        scene.rootNode.addChildNode(holder)

        let generation = ghostGeneration
        let persisted = mp.originalPlant
        Task { [weak self, weak holder] in
            guard let self,
                  let url = try? await ModelCacheManager.shared.getModelURL(
                    for: persisted.modelURLString, forceDownload: false
                  ) else { return }
            // Le pot se résout et se charge comme pour une plante posée : sur
            // le fil principal, comme `attachLoadedPlantScene`. Chargé en
            // parallèle hors du fil principal, il manquait à certains fantômes
            // alors que la plante validée l'avait (#996).
            let potURL = await self.potModelURL(pour: persisted.pot)
            let plant = await Task.detached(priority: .userInitiated) {
                try? SCNScene(url: url, options: nil)
            }.value
            await MainActor.run {
                // L'aperçu a pu être annulé, confirmé ou refait entre-temps.
                guard let holder, let plant,
                      generation == self.ghostGeneration, holder.parent != nil else { return }
                let potScene = PlantAssembler.loadPotScene(at: potURL)
                self.attachGhostModel(plant, potScene: potScene, to: holder, persisted: persisted, status: status)
            }
        }
    }

    /// Remplace le repère par le fantôme de la plante. Le fantôme n'a pas
    /// d'assemblage à lui : c'est la plante assemblée par `PlantAssembler`,
    /// pot compris, sur laquelle `GhostRenderer` pose la transparence et
    /// l'anneau en pointillés.
    private func attachGhostModel(
        _ scene: SCNScene, potScene: SCNScene?, to holder: SCNNode,
        persisted: PersistedPlant, status: ReplacedPlantStatus
    ) {
        let assembly = PlantAssembler.assemble(
            scene: scene,
            upAxis: persisted.upAxis,
            pot: persisted.pot,
            potScene: potScene,
            stripsBuiltInPot: parentProps?.wizard.spaceType == GardenSpaceType.garden.rawValue
        )
        guard assembly.rawHeight > 0 else { return }
        if PlantAssembler.potAttenduManquant(assembly, pot: persisted.pot) {
            // Niveau erreur : il reste dans les journaux d'un appareil, ce qui
            // n'était pas le cas jusqu'ici pour ce chemin (#996).
            AppLog.manualReplace.error("""
                ghost without its pot plant=\(persisted.plantName, privacy: .public) \
                pot=\(persisted.pot?.potID ?? "-", privacy: .public) \
                modelResolved=\(potScene != nil, privacy: .public)
                """)
        }
        let scale = SCNVector3(persisted.scale[0], persisted.scale[1], persisted.scale[2])
        let ghost = GhostRenderer.makeGhost(from: assembly, scale: scale)

        holder.childNode(withName: "ghost_marker", recursively: false)?.removeFromParentNode()
        holder.childNode(withName: "ghost_label", recursively: false)?.removeFromParentNode()
        holder.addChildNode(ghost)

        // Le fantôme dit lui-même de quelle plante il s'agit : l'étiquette ne
        // porte plus que l'état, au-dessus du feuillage.
        let label = ReplacedPlantLabel.node(name: nil, status: status, in: arView)
        label.name = "ghost_label"
        label.simdPosition = SIMD3<Float>(0, (assembly.plantMax.y - assembly.baseY) * scale.y + 0.06, 0)
        holder.addChildNode(label)
    }

    func snapshotPreMorphAdjustment() {
        guard let arView = arView else { return }
        preMorphAdjustment.removeAll()
        // Walk anchor children too (Issue #113).
        let plantNodes: [SCNNode] = arView.scene.rootNode.childNodes.flatMap { rootChild -> [SCNNode] in
            if rootChild.name?.starts(with: "plant_") == true { return [rootChild] }
            return rootChild.childNodes.filter { $0.name?.starts(with: "plant_") == true }
        }
        for node in plantNodes {
            let id = plantIdLocal(of: node)
            preMorphAdjustment[id] = node.simdWorldTransform
        }
    }

    // Identity readers — prefer KVC values stashed on the node
    // (audit item 7). Legacy fallback parses the name for older nodes
    // that pre-date the KVC migration. Suffix `Local` to avoid colliding
    // with similarly-named helpers on the Coordinator elsewhere.
    private func plantIdLocal(of node: SCNNode) -> String {
        if let id = node.arborePlantId { return id }
        let parts = (node.name ?? "").components(separatedBy: "_")
        return parts.count >= 2 ? parts[1] : (node.name ?? "")
    }

    func averageY(of points: [SIMD3<Float>]) -> Float {
        guard !points.isEmpty else { return 0 }
        return points.reduce(Float(0)) { $0 + $1.y } / Float(points.count)
    }

    /// Resamples a polygon to a target vertex count by uniform arc-length
    /// interpolation along its edges. Required because the OLD boundary may
    /// have a different number of vertices than the user-traced new one.
    func resamplePolygon(_ poly: [SIMD3<Float>], toCount target: Int) -> [SIMD3<Float>] {
        guard poly.count >= 2, target >= 3 else { return poly }
        if poly.count == target { return poly }

        // Total perimeter (closed polygon).
        var perimeter: Float = 0
        let n = poly.count
        for i in 0..<n {
            perimeter += simd_length(poly[(i + 1) % n] - poly[i])
        }
        guard perimeter > 1e-5 else { return poly }

        let step = perimeter / Float(target)
        var result: [SIMD3<Float>] = []
        var edgeIdx = 0
        var distAlongEdge: Float = 0
        var edgeStart = poly[0]
        var edgeEnd = poly[1 % n]
        var edgeLen = simd_length(edgeEnd - edgeStart)

        for i in 0..<target {
            let target = Float(i) * step
            while distAlongEdge + edgeLen < target && edgeIdx < n - 1 {
                distAlongEdge += edgeLen
                edgeIdx += 1
                edgeStart = poly[edgeIdx]
                edgeEnd = poly[(edgeIdx + 1) % n]
                edgeLen = simd_length(edgeEnd - edgeStart)
            }
            let t = edgeLen > 1e-5 ? (target - distAlongEdge) / edgeLen : 0
            result.append(edgeStart + (edgeEnd - edgeStart) * simd_clamp(t, 0, 1))
        }
        return result
    }
}
